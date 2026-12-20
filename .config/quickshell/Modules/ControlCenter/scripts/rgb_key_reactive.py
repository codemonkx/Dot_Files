#!/usr/bin/env python3
"""Key-reactive RGB keyboard effect using evdev (reacts to every keypress)."""

from __future__ import annotations

import colorsys
import json
import os
import select
import signal
import time
from pathlib import Path

import evdev

KBD_DIR = Path("/sys/class/leds/asus::kbd_backlight")
BRIGHTNESS_FILE = KBD_DIR / "brightness"
RGB_MODE_FILE = KBD_DIR / "kbd_rgb_mode"
STATE_FILE = Path.home() / ".cache" / "quickshell" / "kbd_rgb.json"

EV_KEY = 1
_running = True


def _handle_sig(_signum, _frame) -> None:
    global _running
    _running = False


def _load_base_color() -> tuple[int, int, int]:
    if STATE_FILE.is_file():
        try:
            d = json.loads(STATE_FILE.read_text())
            return int(d.get("r", 122)), int(d.get("g", 162)), int(d.get("b", 247))
        except (OSError, ValueError, TypeError):
            pass
    return 122, 162, 247


def _write_brightness(val: int) -> None:
    try:
        BRIGHTNESS_FILE.write_text(f"{val}\n")
    except OSError:
        pass


def _write_rgb(r: int, g: int, b: int) -> None:
    try:
        RGB_MODE_FILE.write_text(f"1 0 {r} {g} {b} 1\n")
    except OSError:
        pass


def _open_keyboards() -> dict[int, evdev.InputDevice]:
    devs: dict[int, evdev.InputDevice] = {}
    for p in sorted(Path("/dev/input").glob("event*")):
        try:
            dev = evdev.InputDevice(str(p))
            caps = dev.capabilities()
            if EV_KEY in caps:
                keys = set(caps[EV_KEY])
                # Pick devices with actual letter/Enter keys
                if evdev.ecodes.KEY_A in keys or evdev.ecodes.KEY_ENTER in keys:
                    devs[dev.fd] = dev
                else:
                    dev.close()
            else:
                dev.close()
        except OSError:
            pass
    return devs


def main() -> None:
    signal.signal(signal.SIGTERM, _handle_sig)
    signal.signal(signal.SIGINT, _handle_sig)

    devs = _open_keyboards()
    hue = 0.0
    last_press = 0.0
    last_b = -1
    last_rgb = (-1, -1, -1)

    try:
        while _running:
            if not devs:
                time.sleep(0.5)
                devs = _open_keyboards()
                continue

            rlist, _, _ = select.select(list(devs.keys()), [], [], 0.1)
            pressed = False
            for fd in rlist:
                dev = devs.get(fd)
                if dev is None:
                    continue
                try:
                    for ev in dev.read():
                        if ev.type == EV_KEY and ev.value == 1:
                            pressed = True
                except OSError:
                    try:
                        dev.close()
                    except OSError:
                        pass
                    devs.pop(fd, None)

            now = time.monotonic()
            if pressed:
                last_press = now
                hue = (hue + 0.085) % 1.0
                rf, gf, bf = colorsys.hsv_to_rgb(hue, 0.95, 1.0)
                rgb = (int(rf * 255), int(gf * 255), int(bf * 255))
                if rgb != last_rgb:
                    _write_rgb(*rgb)
                    last_rgb = rgb
                if last_b != 3:
                    _write_brightness(3)
                    last_b = 3
            else:
                elapsed = now - last_press if last_press > 0 else 999.0
                if elapsed > 0.65:
                    base = _load_base_color()
                    if last_rgb != base:
                        _write_rgb(*base)
                        last_rgb = base
                    if last_b != 1:
                        _write_brightness(1)
                        last_b = 1
                elif elapsed > 0.25 and last_b != 2:
                    _write_brightness(2)
                    last_b = 2
    finally:
        for dev in devs.values():
            try:
                dev.close()
            except OSError:
                pass


if __name__ == "__main__":
    main()
