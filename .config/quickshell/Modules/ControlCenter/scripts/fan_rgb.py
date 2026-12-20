#!/usr/bin/env python3
"""Read and control ASUS fan thermal policy, live RPMs, and keyboard RGB."""

from __future__ import annotations

import json
import os
import signal
import subprocess
import sys
from pathlib import Path

WMI_DIR = Path("/sys/devices/platform/asus-nb-wmi")
THERMAL_FILE = WMI_DIR / "throttle_thermal_policy"
KBD_DIR = Path("/sys/class/leds/asus::kbd_backlight")
BRIGHTNESS_FILE = KBD_DIR / "brightness"
MAX_BRIGHTNESS_FILE = KBD_DIR / "max_brightness"
RGB_MODE_FILE = KBD_DIR / "kbd_rgb_mode"
STATE_FILE = Path.home() / ".cache" / "quickshell" / "kbd_rgb.json"
MUSIC_SCRIPT = Path(__file__).resolve().parent / "rgb_music_sync.py"
MUSIC_PID_FILE = Path(f"/run/user/{os.getuid()}/kbd_rgb_music.pid")
KEY_SCRIPT = Path(__file__).resolve().parent / "rgb_key_reactive.py"
KEY_PID_FILE = Path(f"/run/user/{os.getuid()}/kbd_rgb_key.pid")
EVDEV_PYTHON = Path.home() / ".local" / "share" / "typing-sound" / "venv" / "bin" / "python"

THERMAL_TO_NAME = {0: "balanced", 1: "turbo", 2: "quiet"}
NAME_TO_THERMAL = {"balanced": 0, "turbo": 1, "quiet": 2}


def _read_int(path: Path, default: int = 0) -> int:
    try:
        return int(path.read_text().strip())
    except (OSError, ValueError):
        return default


def _find_hwmon_dir() -> Path | None:
    hw = WMI_DIR / "hwmon"
    if not hw.is_dir():
        return None
    for child in sorted(hw.iterdir()):
        if (child / "fan1_input").is_file():
            return child
    return None


def _load_rgb_state() -> dict:
    default = {"mode": 0, "r": 122, "g": 162, "b": 247, "speed": 1, "musicSync": False, "keyReactive": False}
    if STATE_FILE.is_file():
        try:
            data = json.loads(STATE_FILE.read_text())
            for k in ("mode", "r", "g", "b", "speed"):
                if k in data:
                    default[k] = int(data[k])
            for k in ("musicSync", "keyReactive"):
                if k in data:
                    default[k] = bool(data[k])
        except (OSError, ValueError, TypeError):
            pass
    return default


def _is_pid_running(pid_file: Path) -> bool:
    if not pid_file.is_file():
        return False
    try:
        pid = int(pid_file.read_text().strip())
        os.kill(pid, 0)
        return True
    except (OSError, ValueError):
        return False


def _stop_pid(pid_file: Path) -> None:
    if pid_file.is_file():
        try:
            pid = int(pid_file.read_text().strip())
            os.kill(pid, signal.SIGTERM)
        except (OSError, ValueError):
            pass
        try:
            pid_file.unlink()
        except OSError:
            pass


def _is_music_running() -> bool:
    return _is_pid_running(MUSIC_PID_FILE)


def _stop_music_sync() -> None:
    _stop_pid(MUSIC_PID_FILE)


def _start_music_sync() -> None:
    if _is_music_running():
        return
    _stop_key_reactive()
    proc = subprocess.Popen(
        [sys.executable, str(MUSIC_SCRIPT)],
        stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL,
        start_new_session=True,
    )
    MUSIC_PID_FILE.parent.mkdir(parents=True, exist_ok=True)
    MUSIC_PID_FILE.write_text(f"{proc.pid}\n")


def _is_key_running() -> bool:
    return _is_pid_running(KEY_PID_FILE)


def _stop_key_reactive() -> None:
    _stop_pid(KEY_PID_FILE)


def _start_key_reactive() -> None:
    if _is_key_running():
        return
    _stop_music_sync()
    py_bin = str(EVDEV_PYTHON) if EVDEV_PYTHON.is_file() else sys.executable
    proc = subprocess.Popen(
        [py_bin, "-B", str(KEY_SCRIPT)],
        stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL,
        start_new_session=True,
    )
    KEY_PID_FILE.parent.mkdir(parents=True, exist_ok=True)
    KEY_PID_FILE.write_text(f"{proc.pid}\n")


def _save_rgb_state(state: dict) -> None:
    STATE_FILE.parent.mkdir(parents=True, exist_ok=True)
    STATE_FILE.write_text(json.dumps(state) + "\n")


def cmd_status() -> None:
    hw = _find_hwmon_dir()
    cpu_rpm = _read_int(hw / "fan1_input", 0) if hw else 0
    gpu_rpm = _read_int(hw / "fan2_input", 0) if hw else 0
    thermal = _read_int(THERMAL_FILE, 0)
    brightness = _read_int(BRIGHTNESS_FILE, 0)
    max_brightness = _read_int(MAX_BRIGHTNESS_FILE, 3)
    rgb = _load_rgb_state()
    print(json.dumps({
        "cpuRpm": cpu_rpm,
        "gpuRpm": gpu_rpm,
        "fanMode": THERMAL_TO_NAME.get(thermal, "balanced"),
        "brightness": brightness,
        "maxBrightness": max_brightness,
        "mode": rgb["mode"],
        "r": rgb["r"],
        "g": rgb["g"],
        "b": rgb["b"],
        "speed": rgb["speed"],
        "musicSync": _is_music_running(),
        "keyReactive": _is_key_running(),
    }))


def cmd_fan(mode: str) -> None:
    val = NAME_TO_THERMAL.get(mode.strip().lower())
    if val is None:
        print(f"Unknown fan mode: {mode}", file=sys.stderr)
        sys.exit(1)
    THERMAL_FILE.write_text(f"{val}\n")
    cmd_status()


def cmd_brightness(val_str: str) -> None:
    _stop_music_sync()
    _stop_key_reactive()
    max_b = _read_int(MAX_BRIGHTNESS_FILE, 3)
    val = max(0, min(max_b, int(float(val_str))))
    BRIGHTNESS_FILE.write_text(f"{val}\n")
    st = _load_rgb_state()
    st["musicSync"] = False
    st["keyReactive"] = False
    _save_rgb_state(st)
    cmd_status()


def cmd_rgb(mode_s: str, r_s: str, g_s: str, b_s: str, speed_s: str = "1") -> None:
    _stop_music_sync()
    _stop_key_reactive()
    mode = int(mode_s)
    r = max(0, min(255, int(r_s)))
    g = max(0, min(255, int(g_s)))
    b = max(0, min(255, int(b_s)))
    speed = max(0, min(2, int(speed_s)))
    RGB_MODE_FILE.write_text(f"1 {mode} {r} {g} {b} {speed}\n")
    # Ensure keyboard backlight is visible if currently off
    if _read_int(BRIGHTNESS_FILE, 0) == 0:
        BRIGHTNESS_FILE.write_text("2\n")
    _save_rgb_state({"mode": mode, "r": r, "g": g, "b": b, "speed": speed, "musicSync": False, "keyReactive": False})
    cmd_status()


def cmd_music(state_str: str) -> None:
    enable = state_str.strip().lower() in {"1", "true", "on", "enable"}
    st = _load_rgb_state()
    if enable:
        _start_music_sync()
        st["musicSync"] = True
        st["keyReactive"] = False
    else:
        _stop_music_sync()
        st["musicSync"] = False
        # Restore static color when turning off music sync
        RGB_MODE_FILE.write_text(f"1 {st['mode']} {st['r']} {st['g']} {st['b']} {st['speed']}\n")
    _save_rgb_state(st)
    cmd_status()


def cmd_key(state_str: str) -> None:
    enable = state_str.strip().lower() in {"1", "true", "on", "enable"}
    st = _load_rgb_state()
    if enable:
        _start_key_reactive()
        st["keyReactive"] = True
        st["musicSync"] = False
    else:
        _stop_key_reactive()
        st["keyReactive"] = False
        RGB_MODE_FILE.write_text(f"1 {st['mode']} {st['r']} {st['g']} {st['b']} {st['speed']}\n")
    _save_rgb_state(st)
    cmd_status()


def main() -> None:
    if len(sys.argv) < 2:
        cmd_status()
        return
    action = sys.argv[1]
    if action == "status":
        cmd_status()
    elif action == "fan" and len(sys.argv) >= 3:
        cmd_fan(sys.argv[2])
    elif action == "brightness" and len(sys.argv) >= 3:
        cmd_brightness(sys.argv[2])
    elif action == "rgb" and len(sys.argv) >= 6:
        cmd_rgb(sys.argv[2], sys.argv[3], sys.argv[4], sys.argv[5], sys.argv[6] if len(sys.argv) >= 7 else "1")
    elif action == "music" and len(sys.argv) >= 3:
        cmd_music(sys.argv[2])
    elif action == "key" and len(sys.argv) >= 3:
        cmd_key(sys.argv[2])
    else:
        print(f"Unknown command: {sys.argv[1:]}", file=sys.stderr)
        sys.exit(1)


if __name__ == "__main__":
    main()
