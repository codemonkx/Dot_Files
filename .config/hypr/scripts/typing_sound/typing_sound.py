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
import json
import os
import random
import select
import signal
import sys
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
RESCAN_SECONDS = 1.0
BUFFER_CANDIDATES = (128, 256, 512)
TOUCHPAD_KEYWORDS = (
    "touchpad",
    "trackpad",
    "glidepoint",
    "clickpad",
    "magic trackpad",
)

LETTER_CODES = tuple(
    getattr(evdev.ecodes, f"KEY_{letter}") for letter in "ABCDEFGHIJKLMNOPQRSTUVWXYZ"
)

_running = True


def log(message: str) -> None:
    print(message, flush=True)


def _handle_signal(_signum: int, _frame: object) -> None:
    global _running
    _running = False


class Playback:
    """Preloaded keycode -> Sound table with a random fallback set."""

    def __init__(self, pack_dir: Path, debug: bool = False) -> None:
        self.debug = debug
        self.keymap: dict[int, pygame.mixer.Sound] = {}
        self.defaults: tuple[pygame.mixer.Sound, ...] = ()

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

    def play(self, code: int) -> None:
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
            if EV_KEY not in caps or not is_keyboard(caps, name):
                dev.close()
                continue
            devices[path] = dev
            log(f"[+] Connected: {name} ({path})")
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
    next_scan = 0.0

    try:
        while _running:
            now = time.monotonic()
            if now >= next_scan:
                scan_devices(devices)
                next_scan = now + RESCAN_SECONDS
                if devices and not ready_written:
                    write_ready(ready_file)
                    ready_written = True
                    log(f"[CORE] Monitoring {len(devices)} keyboard device(s)")

            if not devices:
                time.sleep(min(RESCAN_SECONDS, max(0.0, next_scan - time.monotonic())))
                continue

            fds = {dev.fileno(): path for path, dev in devices.items()}
            timeout = max(0.0, next_scan - time.monotonic())
            try:
                readable, _, _ = select.select(list(fds), [], [], timeout)
            except (OSError, ValueError):
                readable = []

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
                        if event.type == EV_KEY and event.value == 1:
                            playback.play(event.code)
                except OSError:
                    close_device(devices, path)

            if not devices and _running:
                log("[WARN] No keyboard devices currently attached")
    finally:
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

    signal.signal(signal.SIGINT, _handle_signal)
    signal.signal(signal.SIGTERM, _handle_signal)

    pack_dir = Path(args.pack).expanduser()
    return run(pack_dir, args.ready_file, args.debug)


if __name__ == "__main__":
    sys.exit(main())
