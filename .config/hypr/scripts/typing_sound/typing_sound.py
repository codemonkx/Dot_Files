#!/usr/bin/env python3
"""typing_sound.py — low-latency mechanical keypress sounds.

Reads keyboard events directly from /dev/input (read-only) via evdev and plays
per-key WAV samples through pygame-ce (PipeWire/PulseAudio/ALSA).

Python 3.14 compatible: no 3.15-only syntax.

Layout of the sound pack (WayClick-compatible):

    <pack>/config.json   {"mappings": {"<linux keycode>": "file.wav"}, "defaults": ["a.wav"]}
    <pack>/*.wav
"""

from __future__ import annotations

import argparse
import ctypes
import ctypes.util
import json
import os
import random
import select
import signal
import struct
import sys
import threading
import time
from pathlib import Path

os.environ.setdefault("PYGAME_HIDE_SUPPORT_PROMPT", "1")
os.environ.setdefault("SDL_AUDIODRIVER", "pipewire,pulseaudio,alsa")
os.environ.setdefault("PULSE_PROP", 'application.name="typing-sound"')

import evdev  # noqa: E402
import pygame  # noqa: E402

EV_KEY = 1
EV_ABS = 3
ABS_MT_POSITION_X = 0x35
BTN_TOOL_FINGER = 0x145

DEFAULT_PACK = Path("~/.config/typing-sound/audio_pack_1")
SAMPLE_RATE = 48000
MIX_CHANNELS = 16
# Fallback hotplug poll, only used when inotify is unavailable.
RESCAN_SECONDS = 1.0
# Follow-up scan after a hotplug event, so a device that is still being
# initialised by udev is picked up as soon as it is readable.
DEBOUNCE_SECONDS = 0.25
# Upper bound on select() so signals are noticed promptly when idle.
SIGNAL_POLL_SECONDS = 1.0
BUFFER_CANDIDATES = (128, 256, 512)
TOUCHPAD_KEYWORDS = (
    "touchpad",
    "trackpad",
    "glidepoint",
    "clickpad",
    "magic trackpad",
)
# Fn-row/media keys are delivered by firmware hotkey devices, not by the
# keyboard itself. They are real key presses but expose no letter keys, so
# match them by name instead of by keyboard capabilities.
HOTKEY_DEVICE_KEYWORDS = (
    "asus wmi hotkeys",
    "asus wireless radio control",
    "video bus",
    "intel hid events",
)
# Some Fn keys are reported by more than one firmware interface; ignore a
# repeat of the same keycode from another device within this window.
DUPLICATE_WINDOW_SECONDS = 0.03
# Fn+F10 (touchpad toggle) is one physical press, but besides
# KEY_TOUCHPAD_TOGGLE the firmware also sends a synthetic Ctrl+Meta+F24 chord
# from the keyboard. Without this, one press plays four overlapping clicks.
COMBO_TRIGGER_KEYCODES = frozenset({evdev.ecodes.KEY_TOUCHPAD_TOGGLE})
COMBO_SYNTHETIC_KEYCODES = frozenset(
    (evdev.ecodes.KEY_LEFTCTRL, evdev.ecodes.KEY_LEFTMETA, evdev.ecodes.KEY_F24)
)
COMBO_SUPPRESS_SECONDS = 0.05
# Fn+F9 emulates the Windows Win+P display switch. While Fn is held the
# firmware presses Meta once, then every F9 tap sends only P (and value=2
# autorepeat while F9 itself is held). Unlike every other Fn key, this is not a
# single keycode, so it needs the chord handled explicitly: click for the Meta
# press, skip exactly the first P (which belongs to that same press), then click
# every later P. No timing gap is involved, so fast repeated taps still click.
CHORD_MODIFIER_KEYCODES = frozenset({evdev.ecodes.KEY_LEFTMETA})
CHORD_KEY_KEYCODES = frozenset({evdev.ecodes.KEY_P})
# Fn+F5 (fan/performance mode) is handled entirely by firmware: it changes the
# ACPI platform profile and emits no input event. Watch the sysfs attributes so
# the key still clicks, and report it as KEY_FN_F5 so the pack can map it.
PLATFORM_PROFILE_FILES = (
    Path("/sys/firmware/acpi/platform_profile"),
    Path("/sys/devices/platform/asus-nb-wmi/throttle_thermal_policy"),
)
PLATFORM_PROFILE_KEYCODE = getattr(evdev.ecodes, "KEY_FN_F5", 470)

IN_CREATE = 0x00000100
IN_DELETE = 0x00000200
IN_MOVED_FROM = 0x00000040
IN_MOVED_TO = 0x00000080
IN_ATTRIB = 0x00000004
IN_MODIFY = 0x00000002
IN_DELETE_SELF = 0x00000400
IN_MOVE_SELF = 0x00000800
IN_IGNORED = 0x00008000
INOTIFY_MASK = (
    IN_CREATE
    | IN_DELETE
    | IN_MOVED_FROM
    | IN_MOVED_TO
    | IN_ATTRIB
    | IN_DELETE_SELF
    | IN_MOVE_SELF
)
INOTIFY_EVENT = struct.Struct("iIII")  # wd, mask, cookie, name_len

LETTER_CODES = tuple(
    getattr(evdev.ecodes, f"KEY_{letter}") for letter in "ABCDEFGHIJKLMNOPQRSTUVWXYZ"
)

_running = True


def log(message: str) -> None:
    print(message, flush=True)


def _describe_sender(pid: int) -> str:
    try:
        cmd = (
            Path(f"/proc/{pid}/cmdline")
            .read_bytes()
            .replace(b"\0", b" ")
            .decode(errors="replace")
            .strip()
        )
    except OSError:
        return f"pid {pid}"
    return f"pid {pid} ({cmd})" if cmd else f"pid {pid}"


def _watch_stop_signals() -> None:
    """Handle SIGINT/SIGTERM and log who sent the signal.

    The signals are blocked in every thread so sigwaitinfo can report si_pid;
    an unexplained kill then arrives with the sender's command line instead of
    leaving no trace.
    """
    global _running
    info = signal.sigwaitinfo({signal.SIGINT, signal.SIGTERM})
    try:
        name = signal.Signals(info.si_signo).name
    except ValueError:
        name = str(info.si_signo)
    sender = _describe_sender(getattr(info, "si_pid", 0))
    log(f"Received {name} from {sender}; shutting down")
    _running = False


_LIBC: ctypes.CDLL | None = None


def _libc() -> ctypes.CDLL:
    """Load libc once with the inotify prototypes we need."""
    global _LIBC
    if _LIBC is None:
        libc = ctypes.CDLL(ctypes.util.find_library("c") or "libc.so.6", use_errno=True)
        libc.inotify_init1.argtypes = (ctypes.c_int,)
        libc.inotify_init1.restype = ctypes.c_int
        libc.inotify_add_watch.argtypes = (
            ctypes.c_int,
            ctypes.c_char_p,
            ctypes.c_uint32,
        )
        libc.inotify_add_watch.restype = ctypes.c_int
        _LIBC = libc
    return _LIBC


class DeviceWatcher:
    """inotify watch on /dev/input for keyboard hotplug.

    Polling /dev/input every second meant opening every input device to read
    its capabilities, which blocked the event loop for ~100 ms per scan. A
    keystroke arriving during a scan was heard late. Watching the directory
    instead keeps the loop free and reacts to a plug/unplug immediately.
    """

    def __init__(self, directory: str = "/dev/input") -> None:
        libc = _libc()
        fd = libc.inotify_init1(os.O_NONBLOCK | os.O_CLOEXEC)
        if fd < 0:
            errno = ctypes.get_errno()
            raise OSError(errno, f"inotify_init1: {os.strerror(errno)}")
        watch = libc.inotify_add_watch(fd, os.fsencode(directory), INOTIFY_MASK)
        if watch < 0:
            errno = ctypes.get_errno()
            os.close(fd)
            raise OSError(
                errno, f"inotify_add_watch({directory}): {os.strerror(errno)}"
            )
        self.fd = fd
        self.directory = directory

    def fileno(self) -> int:
        return self.fd

    def drain(self) -> None:
        """Consume pending events without blocking."""
        while True:
            try:
                chunk = os.read(self.fd, 65536)
            except BlockingIOError:
                return
            except OSError:
                return
            if not chunk:
                return
            offset = 0
            while offset + INOTIFY_EVENT.size <= len(chunk):
                _wd, mask, _cookie, name_len = INOTIFY_EVENT.unpack_from(chunk, offset)
                offset += INOTIFY_EVENT.size + name_len
                if mask & IN_IGNORED:
                    self._rearm()

    def _rearm(self) -> None:
        watch = _libc().inotify_add_watch(
            self.fd, os.fsencode(self.directory), INOTIFY_MASK
        )
        if watch < 0:
            log(f"[WARN] Lost inotify watch on {self.directory}")

    def close(self) -> None:
        try:
            os.close(self.fd)
        except OSError:
            pass


class FileChangeWatcher:
    """inotify watch on sysfs attributes that stand in for a key press.

    Fn+F5 on ASUS laptops cycles the fan profile and writes the ACPI platform
    profile, but never emits an input event. Watching the attribute lets that
    key click like the rest of the Fn row. Firmware writes both the ACPI and
    the legacy ASUS attribute, so callers de-duplicate the resulting click.
    """

    def __init__(self, paths: tuple[Path, ...]) -> None:
        libc = _libc()
        fd = libc.inotify_init1(os.O_NONBLOCK | os.O_CLOEXEC)
        if fd < 0:
            errno = ctypes.get_errno()
            raise OSError(errno, f"inotify_init1: {os.strerror(errno)}")
        self.fd = fd
        self.paths = paths
        self.names: dict[int, str] = {}
        self._arm()

    def _arm(self) -> None:
        for path in self.paths:
            if not path.exists():
                continue
            watch = _libc().inotify_add_watch(
                self.fd, os.fsencode(str(path)), IN_MODIFY | IN_ATTRIB
            )
            if watch < 0:
                log(f"[WARN] Cannot watch {path}: {os.strerror(ctypes.get_errno())}")
                continue
            self.names[watch] = str(path)

    def fileno(self) -> int:
        return self.fd

    def drain(self) -> bool:
        """Consume pending events; True if a watched file changed."""
        changed = False
        while True:
            try:
                chunk = os.read(self.fd, 65536)
            except BlockingIOError:
                return changed
            except OSError:
                return changed
            if not chunk:
                return changed
            offset = 0
            while offset + INOTIFY_EVENT.size <= len(chunk):
                wd, mask, _cookie, name_len = INOTIFY_EVENT.unpack_from(chunk, offset)
                offset += INOTIFY_EVENT.size + name_len
                if mask & IN_IGNORED:
                    path = self.names.pop(wd, None)
                    if path is not None:
                        log(f"[WARN] Lost watch on {path}")
                elif mask & (IN_MODIFY | IN_ATTRIB):
                    changed = True

    def close(self) -> None:
        try:
            os.close(self.fd)
        except OSError:
            pass


class Playback:
    """Preloaded keycode -> Sound table with a random fallback set."""

    def __init__(self, pack_dir: Path, debug: bool = False) -> None:
        self.debug = debug
        self.keymap: dict[int, pygame.mixer.Sound] = {}
        self.defaults: tuple[pygame.mixer.Sound, ...] = ()
        self._volume_file = Path.home() / ".config" / "typing-sound" / "volume"
        self._volume: float = 1.0
        self._vol_mtime: float = -1.0
        self._vol_last_check: float = 0.0
        self._refresh_volume(force=True)

        config_file = pack_dir / "config.json"
        try:
            config = json.loads(config_file.read_text(encoding="utf-8"))
        except (OSError, ValueError) as exc:
            raise SystemExit(f"[CONFIG ERROR] Cannot load {config_file}: {exc}")

        if not isinstance(config, dict):
            raise SystemExit("[CONFIG ERROR] config.json must be a JSON object.")

        mappings = config.get("mappings", {})
        defaults = config.get("defaults", [])
        if not isinstance(mappings, dict):
            raise SystemExit("[CONFIG ERROR] 'mappings' must be an object.")
        if not isinstance(defaults, list):
            raise SystemExit("[CONFIG ERROR] 'defaults' must be an array.")

        raw_map: dict[int, str] = {}
        for key, filename in mappings.items():
            try:
                code = int(key)
            except (TypeError, ValueError):
                raise SystemExit(f"[CONFIG ERROR] Invalid keycode: {key!r}")
            if code < 0:
                raise SystemExit(f"[CONFIG ERROR] Keycodes must be >= 0: {code}")
            if not isinstance(filename, str) or not filename.strip():
                raise SystemExit(f"[CONFIG ERROR] Invalid filename for keycode {code}")
            raw_map[code] = filename.strip()

        default_names = []
        for filename in defaults:
            if not isinstance(filename, str) or not filename.strip():
                raise SystemExit("[CONFIG ERROR] Invalid entry in 'defaults'.")
            default_names.append(filename.strip())

        sounds: dict[str, pygame.mixer.Sound] = {}
        for filename in set(raw_map.values()) | set(default_names):
            path = pack_dir / filename
            if not path.is_file():
                log(f"[WARN] Missing wav: {filename}")
                continue
            try:
                sounds[filename] = pygame.mixer.Sound(str(path))
            except pygame.error as exc:
                log(f"[WARN] Failed to load {filename}: {exc}")

        if not sounds:
            raise SystemExit(
                f"[AUDIO ERROR] No sounds loaded from {pack_dir}. "
                "Check config.json and the .wav files."
            )

        for code, filename in raw_map.items():
            sound = sounds.get(filename)
            if sound is not None:
                self.keymap[code] = sound
        self.defaults = tuple(sounds[name] for name in default_names if name in sounds)

        log(f"[INFO] Loaded {len(sounds)} sound(s) from {pack_dir}")

    def _refresh_volume(self, force: bool = False) -> None:
        now = time.monotonic()
        if not force and (now - self._vol_last_check) < 0.25:
            return
        self._vol_last_check = now
        try:
            st = self._volume_file.stat()
            if force or st.st_mtime != self._vol_mtime:
                self._vol_mtime = st.st_mtime
                raw = int(self._volume_file.read_text(encoding="utf-8").strip())
                self._volume = max(0.0, min(1.0, raw / 100.0))
        except (OSError, ValueError):
            if force:
                self._volume = 1.0

    def play(self, code: int) -> None:
        self._refresh_volume()
        sound = self.keymap.get(code)
        if sound is None:
            if not self.defaults:
                if self.debug:
                    log(f"[DEBUG] No mapping and no defaults for keycode {code}")
                return
            sound = (
                self.defaults[0]
                if len(self.defaults) == 1
                else random.choice(self.defaults)
            )
        sound.set_volume(self._volume)
        sound.play()
        if self.debug:
            log(f"[DEBUG] Played keycode {code}")


def init_mixer() -> int:
    last_error: pygame.error | None = None
    for buffer_size in BUFFER_CANDIDATES:
        try:
            pygame.mixer.init(
                frequency=SAMPLE_RATE, size=-16, channels=2, buffer=buffer_size
            )
            pygame.mixer.set_num_channels(MIX_CHANNELS)
            rate = pygame.mixer.get_init()[0]
            latency = buffer_size / rate * 1000.0
            log(
                f"[AUDIO] buffer={buffer_size} samples (~{latency:.1f} ms) | "
                f"rate={rate} Hz | channels={MIX_CHANNELS}"
            )
            return buffer_size
        except pygame.error as exc:
            last_error = exc
            try:
                pygame.mixer.quit()
            except pygame.error:
                pass
    raise SystemExit(f"[AUDIO ERROR] Mixer init failed: {last_error}")


def is_keyboard(caps: dict[int, list[int]], name: str) -> bool:
    keys = set(caps.get(EV_KEY, ()))
    lower_name = name.casefold()
    if any(keyword in lower_name for keyword in TOUCHPAD_KEYWORDS):
        return False
    if EV_ABS in caps and ABS_MT_POSITION_X in caps and BTN_TOOL_FINGER in keys:
        return False
    letter_count = sum(1 for code in LETTER_CODES if code in keys)
    return letter_count >= 8 and evdev.ecodes.KEY_SPACE in keys


def is_hotkey_device(name: str) -> bool:
    """True for firmware hotkey interfaces (Fn row, media keys)."""
    lower_name = name.casefold()
    return any(keyword in lower_name for keyword in HOTKEY_DEVICE_KEYWORDS)


def write_ready(ready_file: str) -> None:
    if not ready_file:
        return
    path = Path(ready_file).expanduser()
    path.parent.mkdir(parents=True, exist_ok=True)
    tmp = path.with_name(f".{path.name}.{os.getpid()}.tmp")
    tmp.write_text(f"ready {os.getpid()}\n", encoding="utf-8")
    os.replace(tmp, path)


def remove_ready(ready_file: str) -> None:
    if not ready_file:
        return
    try:
        Path(ready_file).expanduser().unlink()
    except OSError:
        pass


def close_device(devices: dict[str, evdev.InputDevice], path: str) -> None:
    dev = devices.pop(path, None)
    if dev is not None:
        try:
            dev.close()
        except OSError:
            pass
        log(f"[-] Disconnected: {path}")


def scan_devices(devices: dict[str, evdev.InputDevice]) -> None:
    try:
        current = set(evdev.list_devices(writable=False))
    except OSError as exc:
        log(f"[WARN] Cannot list input devices: {exc}")
        return

    for path in list(devices):
        if path not in current:
            close_device(devices, path)

    for path in current:
        if path in devices:
            continue
        dev: evdev.InputDevice | None = None
        try:
            dev = evdev.InputDevice(path, readonly=True)
            caps = dev.capabilities(absinfo=False)
            name = dev.name or "<unnamed>"
            keyboard = is_keyboard(caps, name)
            if EV_KEY not in caps or not (keyboard or is_hotkey_device(name)):
                dev.close()
                continue
            devices[path] = dev
            log(f"[+] Connected: {name} ({path}, {'keyboard' if keyboard else 'hotkeys'})")
            dev = None
        except OSError:
            continue
        except PermissionError:
            log(f"[WARN] Permission denied opening {path}; are you in the input group?")
        finally:
            if dev is not None:
                try:
                    dev.close()
                except OSError:
                    pass


def run(pack_dir: Path, ready_file: str, debug: bool) -> int:
    init_mixer()
    playback = Playback(pack_dir, debug=debug)

    devices: dict[str, evdev.InputDevice] = {}
    ready_written = False
    warned_empty = False
    last_played: dict[int, float] = {}

    def mark_ready() -> None:
        nonlocal ready_written
        if devices and not ready_written:
            write_ready(ready_file)
            ready_written = True
            log(f"[CORE] Monitoring {len(devices)} key device(s)")

    def play_if_new(code: int) -> None:
        """Play a keycode unless the same one just played.

        Firmware often reports one physical press through several interfaces;
        the duplicate window keeps that to a single click.
        """
        now = time.monotonic()
        last = last_played.get(code)
        if last is None or now - last >= DUPLICATE_WINDOW_SECONDS:
            last_played[code] = now
            playback.play(code)

    watcher: DeviceWatcher | None
    try:
        watcher = DeviceWatcher("/dev/input")
        log("[CORE] Watching /dev/input for hotplug (inotify)")
    except OSError as exc:
        watcher = None
        log(
            f"[WARN] inotify unavailable ({exc}); "
            f"falling back to {RESCAN_SECONDS:.0f}s polling"
        )

    profile_watcher: FileChangeWatcher | None
    try:
        profile_watcher = FileChangeWatcher(PLATFORM_PROFILE_FILES)
    except OSError as exc:
        profile_watcher = None
        log(f"[WARN] Cannot watch platform profile: {exc}")
    else:
        if profile_watcher.names:
            log("[CORE] Watching ACPI platform profile for Fn+F5")
        else:
            profile_watcher.close()
            profile_watcher = None

    next_scan: float | None = None
    combo_suppress_until = 0.0
    chord_modifier: int | None = None
    chord_skip_first_key = False

    try:
        scan_devices(devices)
        mark_ready()
        if watcher is None:
            next_scan = time.monotonic() + RESCAN_SECONDS

        while _running:
            if next_scan is not None and time.monotonic() >= next_scan:
                scan_devices(devices)
                mark_ready()
                next_scan = (
                    time.monotonic() + RESCAN_SECONDS if watcher is None else None
                )

            fds = {dev.fileno(): path for path, dev in devices.items()}
            watch_fds = list(fds)
            timeout = SIGNAL_POLL_SECONDS
            if watcher is not None:
                watch_fds.append(watcher.fileno())
            if profile_watcher is not None:
                watch_fds.append(profile_watcher.fileno())
            if next_scan is not None:
                timeout = min(timeout, max(0.0, next_scan - time.monotonic()))

            try:
                readable, _, _ = select.select(watch_fds, [], [], timeout)
            except (OSError, ValueError):
                readable = []

            if watcher is not None and watcher.fileno() in readable:
                watcher.drain()
                scan_devices(devices)
                mark_ready()
                next_scan = time.monotonic() + DEBOUNCE_SECONDS
                # The scan may have added or closed devices.
                fds = {dev.fileno(): path for path, dev in devices.items()}

            if profile_watcher is not None and profile_watcher.fileno() in readable:
                if profile_watcher.drain():
                    play_if_new(PLATFORM_PROFILE_KEYCODE)

            batch: list[tuple[float, int, int]] = []
            for fd in readable:
                path = fds.get(fd)
                if path is None:
                    continue
                dev = devices.get(path)
                if dev is None:
                    continue
                try:
                    while True:
                        event = dev.read_one()
                        if event is None:
                            break
                        if event.type == EV_KEY:
                            batch.append((event.timestamp(), event.code, event.value))
                except OSError:
                    close_device(devices, path)

            # Play in kernel timestamp order, so a hotkey trigger is seen before
            # the synthetic chord the firmware emits a few milliseconds later.
            for _stamp, code, value in sorted(batch):
                if value == 0:
                    if code == chord_modifier:
                        chord_modifier = None
                        chord_skip_first_key = False
                    continue
                if value != 1:
                    # value=2 is kernel autorepeat. Holding a key clicks once.
                    continue
                now = time.monotonic()
                if code in COMBO_TRIGGER_KEYCODES:
                    combo_suppress_until = now + COMBO_SUPPRESS_SECONDS
                    play_if_new(code)
                elif now < combo_suppress_until and code in COMBO_SYNTHETIC_KEYCODES:
                    continue
                elif chord_modifier is not None and code in CHORD_KEY_KEYCODES:
                    # The first P belongs to the press that already clicked for
                    # Meta. Every later P is another F9 tap while Fn is held, so
                    # it clicks immediately; no gap is required.
                    if chord_skip_first_key:
                        chord_skip_first_key = False
                        continue
                    play_if_new(code)
                else:
                    if code in CHORD_MODIFIER_KEYCODES and chord_modifier is None:
                        chord_modifier = code
                        chord_skip_first_key = True
                    play_if_new(code)

            if devices:
                warned_empty = False
            elif _running and not warned_empty:
                log("[WARN] No key devices currently attached")
                warned_empty = True
    finally:
        if watcher is not None:
            watcher.close()
        if profile_watcher is not None:
            profile_watcher.close()
        for path in list(devices):
            close_device(devices, path)
        remove_ready(ready_file)
        try:
            pygame.mixer.quit()
        except pygame.error:
            pass
    return 0


def main() -> int:
    parser = argparse.ArgumentParser(description="Mechanical keypress sound daemon")
    parser.add_argument(
        "pack",
        nargs="?",
        default=str(DEFAULT_PACK),
        help="Sound pack directory containing config.json and .wav files",
    )
    parser.add_argument("--debug", action="store_true", help="Print keycodes played")
    parser.add_argument(
        "--ready-file",
        default=os.environ.get("TYPING_SOUND_READY", ""),
        help="Path written once audio and devices are ready",
    )
    args = parser.parse_args()

    signal.pthread_sigmask(signal.SIG_BLOCK, {signal.SIGINT, signal.SIGTERM})
    threading.Thread(target=_watch_stop_signals, daemon=True).start()

    pack_dir = Path(args.pack).expanduser()
    return run(pack_dir, args.ready_file, args.debug)


if __name__ == "__main__":
    sys.exit(main())
