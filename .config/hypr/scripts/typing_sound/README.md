# Typing Sound

Mechanical keypress sounds for Hyprland, adapted from Dusky's WayClick feature.

A small Python daemon reads keyboard events from `/dev/input` (read-only) and
plays per-key WAV samples through `pygame-ce` (PipeWire → PulseAudio → ALSA).
Touchpads, touchscreens and mice are ignored.

## Setup

Run once:

```bash
~/.config/hypr/scripts/typing_sound/setup.sh
```

This creates the venv at `~/.local/share/typing-sound/venv`, installs
`evdev` + `pygame-ce`, and downloads the Dusky soundpack collection into
`~/.config/typing-sound/audio_pack_1/`. It is safe to re-run; an existing
sound pack is left untouched.

Requires membership in the `input` group (already the case here):

```bash
sudo usermod -aG input "$USER"   # then log out and back in
```

## Usage

```bash
toggle.sh            # toggle (same as SUPER + U)
toggle.sh start
toggle.sh stop
toggle.sh status     # exit 0 = running, 1 = stopped
toggle.sh restart
```

`SUPER + U` toggles the daemon. It starts automatically on Hyprland login and
stops on logout.

## Files and paths

| Purpose | Path |
|---|---|
| Daemon | `~/.config/hypr/scripts/typing_sound/typing_sound.py` |
| Toggle | `~/.config/hypr/scripts/typing_sound/toggle.sh` |
| Setup | `~/.config/hypr/scripts/typing_sound/setup.sh` |
| Design notes | `~/.config/hypr/scripts/typing_sound/DESIGN.md` |
| Venv | `~/.local/share/typing-sound/venv` |
| Sound pack | `~/.config/typing-sound/audio_pack_1/` |
| Log | `~/.local/state/typing-sound.log` |
| PID / lock / ready | `$XDG_RUNTIME_DIR/typing-sound.*` |

## Sound packs

The pack format is WayClick-compatible:

```
config.json   { "mappings": { "<linux keycode>": "key1.wav" }, "defaults": ["key1.wav"] }
*.wav
```

To use a different pack, download the collection
(`https://github.com/dusklinux/wayclick_soundpacks`), copy the chosen pack
folder (for example `cherry_mx_red_pbt/`) over
`~/.config/typing-sound/audio_pack_1/`, then run `toggle.sh restart`. Any
WayClick-compatible pack works as-is.

## Configuration

Edit `typing_sound.py`:

- `SAMPLE_RATE` (default 48000)
- `MIX_CHANNELS` (default 16)
- `BUFFER_CANDIDATES` (default 128 → 256 → 512 fallback)
- `DEBOUNCE_SECONDS` (default 0.25 s follow-up scan after a hotplug event)
- `RESCAN_SECONDS` (1.0 s poll, only used if inotify is unavailable)
- `TOUCHPAD_KEYWORDS` (name filter)

Run the daemon manually with `--debug` to print played keycodes:

```bash
~/.local/share/typing-sound/venv/bin/python \
  ~/.config/hypr/scripts/typing_sound/typing_sound.py --debug \
  ~/.config/typing-sound/audio_pack_1
```

## Troubleshooting

| Symptom | Check |
|---|---|
| No sound | `toggle.sh status`, then `tail -n 40 ~/.local/state/typing-sound.log` |
| Permission denied | `id -nG \| tr ' ' '\n' \| grep input` |
| Crackles / pops | Raise `BUFFER_CANDIDATES` order or run at a higher buffer |
| No sound after replug | Hotplug is detected in ~0.1 s; if it stays silent, `toggle.sh restart` and check the log |
| Touchpad clicks audible | Add its name keyword to `TOUCHPAD_KEYWORDS` |
| Wrong pack loaded | Ensure `~/.config/typing-sound/audio_pack_1/config.json` exists |

## Uninstall

```bash
toggle.sh stop
rm -rf ~/.config/hypr/scripts/typing_sound
rm -rf ~/.config/typing-sound ~/.local/share/typing-sound
# remove the two lines from autostart.lua and the SUPER + U bind from keybinds.lua
```
