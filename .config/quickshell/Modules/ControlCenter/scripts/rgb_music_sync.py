#!/usr/bin/env python3
"""Audio-reactive RGB keyboard brightness sync using cava (keeps static color)."""

from __future__ import annotations

import json
import os
import signal
import subprocess
import tempfile
import time
from pathlib import Path

KBD_DIR = Path("/sys/class/leds/asus::kbd_backlight")
BRIGHTNESS_FILE = KBD_DIR / "brightness"
RGB_MODE_FILE = KBD_DIR / "kbd_rgb_mode"
STATE_FILE = Path.home() / ".cache" / "quickshell" / "kbd_rgb.json"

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


def _write_static_rgb(r: int, g: int, b: int) -> None:
    try:
        RGB_MODE_FILE.write_text(f"1 0 {r} {g} {b} 1\n")
    except OSError:
        pass


def main() -> None:
    signal.signal(signal.SIGTERM, _handle_sig)
    signal.signal(signal.SIGINT, _handle_sig)

    cava_cfg = (
        "[general]\n"
        "framerate = 20\n"
        "bars = 4\n"
        "autosens = 1\n"
        "[input]\n"
        "method = pulse\n"
        "source = auto\n"
        "[output]\n"
        "method = raw\n"
        "channels = mono\n"
        "raw_target = /dev/stdout\n"
        "data_format = ascii\n"
        "ascii_max_range = 100\n"
        "bar_delimiter = 59\n"
        "[smoothing]\n"
        "monstercat = 1\n"
        "gravity = 120\n"
    )

    with tempfile.NamedTemporaryFile("w", suffix=".conf", delete=False) as tf:
        tf.write(cava_cfg)
        cfg_path = tf.name

    proc = subprocess.Popen(
        ["cava", "-p", cfg_path],
        stdout=subprocess.PIPE,
        stderr=subprocess.DEVNULL,
        text=True,
        bufsize=1,
    )

    last_b = -1
    last_rgb = (-1, -1, -1)
    last_color_check = 0.0
    last_sound_ts = 0.0

    # Apply static color once on start
    base = _load_base_color()
    _write_static_rgb(*base)
    last_rgb = base

    try:
        assert proc.stdout is not None
        for line in proc.stdout:
            if not _running:
                break
            parts = [p for p in line.strip().split(";") if p]
            if len(parts) < 4:
                continue
            try:
                bass = int(parts[0])
                peak = max(int(parts[0]), int(parts[1]), int(parts[2]), int(parts[3]))
            except ValueError:
                continue

            now = time.monotonic()

            # Periodically pick up color changes if the user selects a new swatch
            if (now - last_color_check) >= 0.5:
                last_color_check = now
                cur_base = _load_base_color()
                if cur_base != last_rgb:
                    _write_static_rgb(*cur_base)
                    last_rgb = cur_base

            if peak >= 4:
                last_sound_ts = now
                if bass >= 55 or peak >= 70:
                    target_b = 3
                elif peak >= 25:
                    target_b = 2
                else:
                    target_b = 1
            else:
                if (now - last_sound_ts) > 1.2:
                    target_b = 1
                else:
                    target_b = 0

            if target_b != last_b:
                _write_brightness(target_b)
                last_b = target_b
    finally:
        proc.terminate()
        try:
            proc.wait(timeout=1.5)
        except subprocess.TimeoutExpired:
            proc.kill()
        try:
            os.unlink(cfg_path)
        except OSError:
            pass


if __name__ == "__main__":
    main()
