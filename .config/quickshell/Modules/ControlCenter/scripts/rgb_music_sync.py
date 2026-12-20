#!/usr/bin/env python3
"""Smooth percentage-based audio-reactive RGB sync using cava (keeps static color)."""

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
MAX_BRIGHTNESS_FILE = KBD_DIR / "max_brightness"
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


def _set_max_brightness() -> None:
    try:
        max_b = MAX_BRIGHTNESS_FILE.read_text().strip() if MAX_BRIGHTNESS_FILE.is_file() else "3"
        BRIGHTNESS_FILE.write_text(f"{max_b}\n")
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
        "framerate = 30\n"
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
        "gravity = 100\n"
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

    # Keep hardware brightness at max so 0-255 RGB scaling gives full smooth 0-100% range
    _set_max_brightness()

    base = _load_base_color()
    last_color_check = 0.0
    last_sound_ts = 0.0
    smooth_pct = 0.20
    last_rgb = (-1, -1, -1)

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
                mids = int(parts[1])
                peak = max(bass, mids, int(parts[2]), int(parts[3]))
            except ValueError:
                continue

            now = time.monotonic()

            if (now - last_color_check) >= 0.5:
                last_color_check = now
                base = _load_base_color()

            if peak >= 3:
                last_sound_ts = now
                # Weight bass + peak into a 6%..100% target percentage
                raw_pct = min(1.0, max(0.06, (bass * 0.6 + peak * 0.4) / 100.0))
                # Fast attack, smooth decay
                alpha = 0.55 if raw_pct > smooth_pct else 0.22
                smooth_pct = smooth_pct + alpha * (raw_pct - smooth_pct)
            else:
                target_idle = 0.20 if (now - last_sound_ts) > 1.5 else 0.05
                smooth_pct = smooth_pct + 0.15 * (target_idle - smooth_pct)

            r = max(0, min(255, round(base[0] * smooth_pct)))
            g = max(0, min(255, round(base[1] * smooth_pct)))
            b = max(0, min(255, round(base[2] * smooth_pct)))
            rgb = (r, g, b)

            if rgb != last_rgb:
                _write_static_rgb(r, g, b)
                last_rgb = rgb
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
