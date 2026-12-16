#!/usr/bin/env python3
"""Manage typing sound packs in ~/.config/typing-sound/."""

from __future__ import annotations

import json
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
    if cfg.is_file():
        return True
    wavs = sorted(p.name for p in pack_dir.glob("*.wav"))
    if not wavs:
        return False
    cfg.write_text(json.dumps({"mappings": {}, "defaults": wavs}, indent=2) + "\n")
    return True


def find_sample(pack_dir: Path) -> str:
    for candidate in ("key1.wav", "space1.wav", "sound.wav", "a.wav", "space.wav"):
        p = pack_dir / candidate
        if p.is_file():
            return str(p)
    wavs = sorted(pack_dir.glob("*.wav"))
    return str(wavs[0]) if wavs else ""


def _resolve_pack_dir(pack_id: str) -> Path:
    p = (BASE_DIR / pack_id).resolve()
    base = BASE_DIR.resolve()
    if p == base or base not in p.parents:
        raise ValueError(f"Invalid pack path: {pack_id}")
    return p


def get_active_pack() -> str:
    if ACTIVE_FILE.is_file():
        val = ACTIVE_FILE.read_text().strip()
        if val:
            try:
                if (_resolve_pack_dir(val) / "config.json").is_file():
                    return val
            except ValueError:
                pass
    return BUILTIN_PACK


def get_volume() -> int:
    if VOLUME_FILE.is_file():
        try:
            return max(0, min(100, int(VOLUME_FILE.read_text().strip())))
        except ValueError:
            pass
    return 100


def restart_if_running() -> None:
    if TOGGLE_SH.is_file():
        res = subprocess.run([str(TOGGLE_SH), "status"], capture_output=True)
        if res.returncode == 0:
            subprocess.run([str(TOGGLE_SH), "restart"], check=False)


def _discover_packs() -> list[dict]:
    BASE_DIR.mkdir(parents=True, exist_ok=True)
    seen: set[Path] = set()
    packs: list[dict] = []

    # First ensure any top-level folder with .wav files has config.json
    for entry in BASE_DIR.iterdir():
        if entry.is_dir():
            ensure_config(entry)

    # Discover all config.json up to 3 levels deep (supports nested repo folders)
    for cfg in sorted(BASE_DIR.rglob("config.json")):
        pack_dir = cfg.parent
        rel_parts = pack_dir.relative_to(BASE_DIR).parts
        if not rel_parts or len(rel_parts) > 3:
            continue
        if any(part.startswith(".") or part == "__MACOSX" for part in rel_parts):
            continue
        if pack_dir in seen:
            continue
        wavs = list(pack_dir.glob("*.wav"))
        if not wavs:
            continue
        seen.add(pack_dir)
        pack_id = pack_dir.relative_to(BASE_DIR).as_posix()
        display_name = pack_dir.name.replace("_", " ").replace("-", " ")
        packs.append({
            "id": pack_id,
            "name": pack_dir.name,
            "label": f"{display_name} ({len(wavs)})",
            "wavCount": len(wavs),
            "sample": find_sample(pack_dir),
            "builtin": pack_id == BUILTIN_PACK,
        })

    packs.sort(key=lambda x: (0 if x["builtin"] else 1, x["name"].lower()))
    return packs


def cmd_list() -> None:
    print(json.dumps({
        "active": get_active_pack(),
        "volume": get_volume(),
        "packs": _discover_packs(),
    }))


def cmd_select(pack_id: str) -> None:
    try:
        pack_dir = _resolve_pack_dir(pack_id)
    except ValueError as exc:
        print(str(exc), file=sys.stderr)
        sys.exit(1)
    if not ensure_config(pack_dir):
        print(f"Invalid sound pack: {pack_id}", file=sys.stderr)
        sys.exit(1)
    BASE_DIR.mkdir(parents=True, exist_ok=True)
    ACTIVE_FILE.write_text(pack_id + "\n")
    restart_if_running()
    cmd_list()


def cmd_volume(val_str: str) -> None:
    try:
        vol = max(0, min(100, int(float(val_str))))
    except ValueError:
        print(f"Invalid volume: {val_str}", file=sys.stderr)
        sys.exit(1)
    BASE_DIR.mkdir(parents=True, exist_ok=True)
    VOLUME_FILE.write_text(f"{vol}\n")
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


def cmd_delete(pack_id: str) -> None:
    if pack_id == BUILTIN_PACK:
        print("Cannot delete built-in pack", file=sys.stderr)
        sys.exit(1)
    try:
        pack_dir = _resolve_pack_dir(pack_id)
    except ValueError as exc:
        print(str(exc), file=sys.stderr)
        sys.exit(1)
    if pack_dir.is_dir():
        shutil.rmtree(pack_dir)
    if get_active_pack() == pack_id:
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
