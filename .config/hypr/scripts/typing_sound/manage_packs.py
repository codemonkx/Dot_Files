#!/usr/bin/env python3
"""Manage typing sound packs in ~/.config/typing-sound/."""

from __future__ import annotations

import json
import os
import re
import shutil
import subprocess
import sys
from pathlib import Path

BASE_DIR = Path.home() / ".config" / "typing-sound"
ACTIVE_FILE = BASE_DIR / "active_pack"
VOLUME_FILE = BASE_DIR / "volume"
TOGGLE_SH = Path(__file__).resolve().parent / "toggle.sh"
BUILTIN_PACK = "audio_pack_1"


def sanitize_name(name: str) -> str:
    cleaned = re.sub(r"[^A-Za-z0-9._-]+", "_", name.strip()).strip("._-")
    return cleaned or "custom_pack"


def ensure_config(pack_dir: Path) -> bool:
    cfg = pack_dir / "config.json"
    wavs = sorted(p.name for p in pack_dir.glob("*.wav"))
    if cfg.is_file():
        return True
    if not wavs:
        return False
    cfg.write_text(json.dumps({"mappings": {}, "defaults": wavs}, indent=2) + "\n")
    return True


def find_sample(pack_dir: Path) -> str:
    for candidate in ("key1.wav", "space1.wav", "sound.wav"):
        p = pack_dir / candidate
        if p.is_file():
            return str(p)
    wavs = sorted(pack_dir.glob("*.wav"))
    return str(wavs[0]) if wavs else ""


def get_active_pack() -> str:
    if ACTIVE_FILE.is_file():
        val = ACTIVE_FILE.read_text().strip()
        if val and (BASE_DIR / val / "config.json").is_file():
            return val
    return BUILTIN_PACK


def restart_if_running() -> None:
    if TOGGLE_SH.is_file():
        res = subprocess.run([str(TOGGLE_SH), "status"], capture_output=True)
        if res.returncode == 0:
            subprocess.run([str(TOGGLE_SH), "restart"], check=False)


def get_volume() -> int:
    if VOLUME_FILE.is_file():
        try:
            return max(0, min(100, int(VOLUME_FILE.read_text().strip())))
        except ValueError:
            pass
    return 100


def cmd_volume(val_str: str) -> None:
    try:
        vol = max(0, min(100, int(float(val_str))))
    except ValueError:
        print(f"Invalid volume: {val_str}", file=sys.stderr)
        sys.exit(1)
    BASE_DIR.mkdir(parents=True, exist_ok=True)
    VOLUME_FILE.write_text(f"{vol}\n")
    cmd_list()


def cmd_list() -> None:
    BASE_DIR.mkdir(parents=True, exist_ok=True)
    active = get_active_pack()
    packs = []
    for entry in sorted(BASE_DIR.iterdir()):
        if not entry.is_dir():
            continue
        if not ensure_config(entry):
            continue
        wavs = list(entry.glob("*.wav"))
        packs.append({
            "name": entry.name,
            "wavCount": len(wavs),
            "sample": find_sample(entry),
            "builtin": entry.name == BUILTIN_PACK,
        })
    print(json.dumps({"active": active, "volume": get_volume(), "packs": packs}))


def cmd_select(name: str) -> None:
    pack_dir = BASE_DIR / name
    if not ensure_config(pack_dir):
        print(f"Invalid sound pack: {name}", file=sys.stderr)
        sys.exit(1)
    BASE_DIR.mkdir(parents=True, exist_ok=True)
    ACTIVE_FILE.write_text(name + "\n")
    restart_if_running()
    cmd_list()


def _install_audio(src: Path, dest_wav: Path) -> None:
    if src.suffix.lower() == ".wav":
        shutil.copy2(src, dest_wav)
    else:
        subprocess.run(
            ["ffmpeg", "-y", "-i", str(src), "-ar", "48000", "-ac", "1", str(dest_wav)],
            check=True,
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
        )


def cmd_import_file(src_path: str, custom_name: str = "") -> None:
    src = Path(src_path).expanduser().resolve()
    if not src.is_file():
        print(f"File not found: {src}", file=sys.stderr)
        sys.exit(1)
    name = sanitize_name(custom_name or src.stem)
    pack_dir = BASE_DIR / name
    pack_dir.mkdir(parents=True, exist_ok=True)
    dest_wav = pack_dir / "sound.wav"
    _install_audio(src, dest_wav)
    cfg = pack_dir / "config.json"
    cfg.write_text(json.dumps({"mappings": {}, "defaults": ["sound.wav"]}, indent=2) + "\n")
    ACTIVE_FILE.write_text(name + "\n")
    restart_if_running()
    cmd_list()


def cmd_import_folder(src_dir: str, custom_name: str = "") -> None:
    src = Path(src_dir).expanduser().resolve()
    if not src.is_dir():
        print(f"Folder not found: {src}", file=sys.stderr)
        sys.exit(1)
    name = sanitize_name(custom_name or src.name)
    pack_dir = BASE_DIR / name
    if pack_dir.exists():
        shutil.rmtree(pack_dir)
    shutil.copytree(src, pack_dir)
    if not ensure_config(pack_dir):
        shutil.rmtree(pack_dir, ignore_errors=True)
        print("Folder contains no .wav files or config.json", file=sys.stderr)
        sys.exit(1)
    ACTIVE_FILE.write_text(name + "\n")
    restart_if_running()
    cmd_list()


def cmd_delete(name: str) -> None:
    if name == BUILTIN_PACK:
        print("Cannot delete built-in pack", file=sys.stderr)
        sys.exit(1)
    pack_dir = BASE_DIR / name
    if pack_dir.is_dir():
        shutil.rmtree(pack_dir)
    if get_active_pack() == name:
        ACTIVE_FILE.write_text(BUILTIN_PACK + "\n")
        restart_if_running()
    cmd_list()


def main() -> None:
    if len(sys.argv) < 2:
        sys.exit(1)
    action = sys.argv[1]
    if action == "list":
        cmd_list()
    elif action == "select" and len(sys.argv) >= 3:
        cmd_select(sys.argv[2])
    elif action == "import-file" and len(sys.argv) >= 3:
        cmd_import_file(sys.argv[2], sys.argv[3] if len(sys.argv) >= 4 else "")
    elif action == "import-folder" and len(sys.argv) >= 3:
        cmd_import_folder(sys.argv[2], sys.argv[3] if len(sys.argv) >= 4 else "")
    elif action == "delete" and len(sys.argv) >= 3:
        cmd_delete(sys.argv[2])
    elif action == "volume" and len(sys.argv) >= 3:
        cmd_volume(sys.argv[2])
    else:
        print(f"Unknown command: {sys.argv[1:]}", file=sys.stderr)
        sys.exit(1)


if __name__ == "__main__":
    main()
