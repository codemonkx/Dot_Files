#!/usr/bin/env python3
"""Manage typing sound packs in ~/.config/typing-sound/."""

from __future__ import annotations

import json
import re
import shutil
import subprocess
import sys
import wave
from pathlib import Path

BASE_DIR = Path.home() / ".config" / "typing-sound"
ACTIVE_FILE = BASE_DIR / "active_pack"
VOLUME_FILE = BASE_DIR / "volume"
AUTOSTART_FILE = BASE_DIR / "autostart"
TOGGLE_SH = Path(__file__).resolve().parent / "toggle.sh"
BUILTIN_PACK = "audio_pack_1"

NATIVE_EXTS = {".wav", ".ogg"}
CONVERT_EXTS = {".mp3", ".flac", ".m4a", ".opus", ".aac"}
ALL_AUDIO_EXTS = NATIVE_EXTS | CONVERT_EXTS

# Web KeyboardEvent.code -> Linux evdev keycode
WEB_CODE_TO_EVDEV: dict[str, int] = {
    "Escape": 1, "Digit1": 2, "Digit2": 3, "Digit3": 4, "Digit4": 5,
    "Digit5": 6, "Digit6": 7, "Digit7": 8, "Digit8": 9, "Digit9": 10,
    "Digit0": 11, "Minus": 12, "Equal": 13, "Backspace": 14, "Tab": 15,
    "KeyQ": 16, "KeyW": 17, "KeyE": 18, "KeyR": 19, "KeyT": 20,
    "KeyY": 21, "KeyU": 22, "KeyI": 23, "KeyO": 24, "KeyP": 25,
    "BracketLeft": 26, "BracketRight": 27, "Enter": 28, "ControlLeft": 29,
    "KeyA": 30, "KeyS": 31, "KeyD": 32, "KeyF": 33, "KeyG": 34,
    "KeyH": 35, "KeyJ": 36, "KeyK": 37, "KeyL": 38, "Semicolon": 39,
    "Quote": 40, "Backquote": 41, "ShiftLeft": 42, "Backslash": 43,
    "KeyZ": 44, "KeyX": 45, "KeyC": 46, "KeyV": 47, "KeyB": 48,
    "KeyN": 49, "KeyM": 50, "Comma": 51, "Period": 52, "Slash": 53,
    "ShiftRight": 54, "AltLeft": 56, "Space": 57, "CapsLock": 58,
    "F1": 59, "F2": 60, "F3": 61, "F4": 62, "F5": 63, "F6": 64,
    "F7": 65, "F8": 66, "F9": 67, "F10": 68, "F11": 87, "F12": 88,
    "ControlRight": 97, "AltRight": 100, "Home": 102, "ArrowUp": 103,
    "PageUp": 104, "ArrowLeft": 105, "ArrowRight": 106, "End": 107,
    "ArrowDown": 108, "PageDown": 109, "Insert": 110, "Delete": 111,
    "MetaLeft": 125, "MetaRight": 126,
}


def sanitize_name(name: str) -> str:
    cleaned = re.sub(r"[^A-Za-z0-9._-]+", "_", name.strip()).strip("._-")
    return cleaned or "custom_pack"


def _list_audio_files(pack_dir: Path, exts: set[str] = ALL_AUDIO_EXTS) -> list[Path]:
    return sorted(
        p for p in pack_dir.iterdir()
        if p.is_file() and p.suffix.lower() in exts
    )


def _convert_non_native_audio(pack_dir: Path) -> None:
    for src in _list_audio_files(pack_dir, CONVERT_EXTS):
        dest = src.with_suffix(".wav")
        if not dest.exists():
            subprocess.run(
                ["ffmpeg", "-y", "-i", str(src), "-ar", "48000", "-ac", "1", str(dest)],
                check=False,
                stdout=subprocess.DEVNULL,
                stderr=subprocess.DEVNULL,
            )


def _ensure_wav_sprite(src: Path, tmp_wav: Path) -> Path:
    if src.suffix.lower() == ".wav":
        return src
    subprocess.run(
        ["ffmpeg", "-y", "-i", str(src), "-ar", "48000", "-ac", "1", str(tmp_wav)],
        check=True,
        stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL,
    )
    return tmp_wav


def _slice_mechvibes_sprite(pack_dir: Path, data: dict) -> bool:
    """Convert Mechvibes v1/v2 single-file sprite pack into per-key WAV files."""
    is_v2 = "definitions" in data and "audio_file" in data
    is_v1 = "defines" in data and "sound" in data
    if not (is_v2 or is_v1):
        return False

    sprite_name = data.get("audio_file") if is_v2 else data.get("sound")
    if not isinstance(sprite_name, str) or not sprite_name:
        return False
    sprite_path = pack_dir / sprite_name
    if not sprite_path.is_file():
        return False

    tmp_wav = pack_dir / "__sprite_tmp.wav"
    wav_path = _ensure_wav_sprite(sprite_path, tmp_wav)

    slices: list[tuple[str, float, float]] = []
    if is_v2:
        for key_name, entry in (data.get("definitions") or {}).items():
            timings = entry.get("timing") if isinstance(entry, dict) else None
            if not timings or not isinstance(timings[0], list) or len(timings[0]) < 2:
                continue
            start_ms, end_ms = float(timings[0][0]), float(timings[0][1])
            if end_ms > start_ms:
                slices.append((str(key_name), start_ms, end_ms - start_ms))
    else:
        for key_name, val in (data.get("defines") or {}).items():
            if not isinstance(val, list) or len(val) < 2:
                continue
            start_ms, dur_ms = float(val[0]), float(val[1])
            if dur_ms > 0:
                slices.append((str(key_name), start_ms, dur_ms))

    if not slices:
        if tmp_wav.exists():
            tmp_wav.unlink()
        return False

    mappings: dict[str, str] = {}
    defaults: list[str] = []

    with wave.open(str(wav_path), "rb") as wf:
        nch = wf.getnchannels()
        sampwidth = wf.getsampwidth()
        fr = wf.getframerate()
        nframes = wf.getnframes()
        raw = wf.readframes(nframes)
        frame_bytes = nch * sampwidth

        for idx, (key_name, start_ms, dur_ms) in enumerate(slices):
            start_f = max(0, min(nframes, int(start_ms * fr / 1000.0)))
            end_f = max(start_f + 1, min(nframes, int((start_ms + dur_ms) * fr / 1000.0)))
            chunk = raw[start_f * frame_bytes : end_f * frame_bytes]
            if not chunk:
                continue
            out_name = f"slice_{sanitize_name(key_name)}.wav"
            with wave.open(str(pack_dir / out_name), "wb") as out_wf:
                out_wf.setnchannels(nch)
                out_wf.setsampwidth(sampwidth)
                out_wf.setframerate(fr)
                out_wf.writeframes(chunk)

            ev_code = WEB_CODE_TO_EVDEV.get(key_name)
            if ev_code is not None:
                mappings[str(ev_code)] = out_name
            if key_name.startswith("Key") or len(defaults) < 8:
                defaults.append(out_name)

    if tmp_wav.exists():
        tmp_wav.unlink()
    # Remove the unsplit sprite file so it is never picked up as a single key sound
    if sprite_path.exists():
        sprite_path.unlink()

    if not defaults:
        return False

    (pack_dir / "config.json").write_text(
        json.dumps({"mappings": mappings, "defaults": defaults}, indent=2) + "\n"
    )
    return True


def ensure_config(pack_dir: Path) -> bool:
    if not pack_dir.is_dir():
        return False
    cfg = pack_dir / "config.json"
    if cfg.is_file():
        try:
            data = json.loads(cfg.read_text(encoding="utf-8"))
        except (OSError, ValueError):
            data = {}
        if isinstance(data, dict):
            if "mappings" in data or "defaults" in data:
                return True
            if _slice_mechvibes_sprite(pack_dir, data):
                return True

    _convert_non_native_audio(pack_dir)
    native_files = [p.name for p in _list_audio_files(pack_dir, NATIVE_EXTS)]
    if not native_files:
        return False
    cfg.write_text(json.dumps({"mappings": {}, "defaults": native_files}, indent=2) + "\n")
    return True


def find_sample(pack_dir: Path) -> str:
    for candidate in (
        "key1.wav", "key1.ogg", "space1.wav", "space1.ogg",
        "sound.wav", "sound.ogg", "a.wav", "a.ogg", "space.wav", "space.ogg",
        "slice_KeyA.wav", "slice_Space.wav",
    ):
        p = pack_dir / candidate
        if p.is_file():
            return str(p)
    files = _list_audio_files(pack_dir, NATIVE_EXTS)
    return str(files[0]) if files else ""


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

    for root_dir in [BASE_DIR] + [p for p in BASE_DIR.rglob("*") if p.is_dir()]:
        rel_parts = root_dir.relative_to(BASE_DIR).parts
        if not rel_parts or len(rel_parts) > 3:
            continue
        if any(part.startswith(".") or part == "__MACOSX" for part in rel_parts):
            continue
        if (root_dir / "config.json").is_file() or _list_audio_files(root_dir, ALL_AUDIO_EXTS):
            ensure_config(root_dir)

    for cfg in sorted(BASE_DIR.rglob("config.json")):
        pack_dir = cfg.parent
        rel_parts = pack_dir.relative_to(BASE_DIR).parts
        if not rel_parts or len(rel_parts) > 3:
            continue
        if any(part.startswith(".") or part == "__MACOSX" for part in rel_parts):
            continue
        if pack_dir in seen:
            continue
        audio_files = _list_audio_files(pack_dir, NATIVE_EXTS)
        if not audio_files:
            continue
        seen.add(pack_dir)
        pack_id = pack_dir.relative_to(BASE_DIR).as_posix()
        display_name = pack_dir.name.replace("_", " ").replace("-", " ")
        packs.append({
            "id": pack_id,
            "name": pack_dir.name,
            "label": f"{display_name} ({len(audio_files)})",
            "wavCount": len(audio_files),
            "sample": find_sample(pack_dir),
            "builtin": pack_id == BUILTIN_PACK,
        })

    packs.sort(key=lambda x: (0 if x["builtin"] else 1, x["name"].lower()))
    return packs


def get_autostart() -> bool:
    if AUTOSTART_FILE.is_file():
        val = AUTOSTART_FILE.read_text().strip().lower()
        return val not in {"0", "false", "off", "disabled"}
    return True


def cmd_autostart(val_str: str) -> None:
    enabled = val_str.strip().lower() in {"1", "true", "on", "enabled"}
    BASE_DIR.mkdir(parents=True, exist_ok=True)
    AUTOSTART_FILE.write_text("enabled\n" if enabled else "disabled\n")
    cmd_list()


def cmd_list() -> None:
    print(json.dumps({
        "active": get_active_pack(),
        "volume": get_volume(),
        "autostart": get_autostart(),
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


def _install_audio(src: Path, pack_dir: Path) -> str:
    ext = src.suffix.lower()
    if ext in NATIVE_EXTS:
        dest_name = f"sound{ext}"
        shutil.copy2(src, pack_dir / dest_name)
        return dest_name
    dest_name = "sound.wav"
    subprocess.run(
        ["ffmpeg", "-y", "-i", str(src), "-ar", "48000", "-ac", "1", str(pack_dir / dest_name)],
        check=True,
        stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL,
    )
    return dest_name


def cmd_import_file(src_path: str, custom_name: str = "") -> None:
    src = Path(src_path).expanduser().resolve()
    if not src.is_file():
        print(f"File not found: {src}", file=sys.stderr)
        sys.exit(1)
    name = sanitize_name(custom_name or src.stem)
    pack_dir = BASE_DIR / name
    pack_dir.mkdir(parents=True, exist_ok=True)
    dest_name = _install_audio(src, pack_dir)
    cfg = pack_dir / "config.json"
    cfg.write_text(json.dumps({"mappings": {}, "defaults": [dest_name]}, indent=2) + "\n")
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
        print("Folder contains no supported audio files (.wav, .ogg, .mp3, .flac, .m4a)", file=sys.stderr)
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
    elif action == "autostart" and len(sys.argv) >= 3:
        cmd_autostart(sys.argv[2])
    else:
        print(f"Unknown command: {sys.argv[1:]}", file=sys.stderr)
        sys.exit(1)


if __name__ == "__main__":
    main()
