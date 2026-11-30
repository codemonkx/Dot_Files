# Typing Sound

Mechanical keypress sounds for Hyprland, adapted from Dusky's WayClick feature.

A small Python daemon reads key events from `/dev/input` (read-only) and
plays per-key WAV samples through `pygame-ce` (PipeWire → PulseAudio → ALSA).
It also listens to firmware hotkey devices, so the Fn row (mic mute, fan,
brightness, display, sleep, airplane, media) clicks too. Touchpads,
touchscreens and mice are ignored.

Fn+F5 (fan/performance mode) is special: the firmware changes the ACPI
platform profile and emits no input event at all. The daemon watches
`/sys/firmware/acpi/platform_profile` and plays keycode `470` (`KEY_FN_F5`) for
it, so it clicks like the rest of the row.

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

Fn+F5 is reported as keycode `470` (`KEY_FN_F5`), so a pack can give it a
dedicated sample by adding `"470": "key1.wav"` to `mappings`. Without an
explicit mapping it uses the pack defaults like any other unmapped key.

## Configuration

Edit `typing_sound.py`:

- `SAMPLE_RATE` (default 48000)
- `MIX_CHANNELS` (default 16)
- `BUFFER_CANDIDATES` (default 128 → 256 → 512 fallback)
- `DEBOUNCE_SECONDS` (default 0.25 s follow-up scan after a hotplug event)
- `RESCAN_SECONDS` (1.0 s poll, only used if inotify is unavailable)
- `TOUCHPAD_KEYWORDS` (name filter)
- `HOTKEY_DEVICE_KEYWORDS` (firmware hotkey device names, e.g. the Fn row)
- `DUPLICATE_WINDOW_SECONDS` (0.03 s de-dupe for keys reported twice)
- `COMBO_TRIGGER_KEYCODES` (keycodes whose firmware emits a synthetic chord)
- `COMBO_SYNTHETIC_KEYCODES` (chord codes suppressed after a trigger)
- `COMBO_SUPPRESS_SECONDS` (suppression window, default 0.05 s)
- `CHORD_MODIFIER_KEYCODES` / `CHORD_KEY_KEYCODES` (modifier+key pairs the firmware fakes, e.g. Meta+P for Fn+F9; the Meta press clicks and every later P clicks, with no gap requirement)
- `PLATFORM_PROFILE_FILES` (sysfs attributes that signal Fn+F5)
- `PLATFORM_PROFILE_KEYCODE` (synthetic keycode for Fn+F5, default 470)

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
| Fn-row key silent | Run with `--debug`; most Fn keys print a keycode. Fn+F5 has no key event and is detected via `platform_profile` instead. A key that prints nothing at all is handled purely in firmware |
| Fn alone is silent | Expected: no device reports `KEY_FN`; the keyboard controller consumes it, so Fn acts as a silent modifier like Shift. Only Fn+key combinations produce events |
| Duplicate sounds | Increase `DUPLICATE_WINDOW_SECONDS`; firmware often reports one press from several devices |
| One key sounds thicker/doubled | The firmware adds a synthetic chord: Fn+F10 sends `KEY_TOUCHPAD_TOGGLE` + `Ctrl+Meta+F24`; Fn+F9 emulates `Meta+P` and repeats P while held. Add the trigger to `COMBO_TRIGGER_KEYCODES`, or the modifier/key pair to `CHORD_MODIFIER_KEYCODES` / `CHORD_KEY_KEYCODES` |
| Fn+F5 clicks on its own | Something else (e.g. `powerprofilesctl`) changed the profile; the Fn+F5 click follows any platform-profile write |
| Touchpad clicks audible | Add its name keyword to `TOUCHPAD_KEYWORDS` |
| Wrong pack loaded | Ensure `~/.config/typing-sound/audio_pack_1/config.json` exists |

## Uninstall

```bash
toggle.sh stop
rm -rf ~/.config/hypr/scripts/typing_sound
rm -rf ~/.config/typing-sound ~/.local/share/typing-sound
# remove the two lines from autostart.lua and the SUPER + U bind from keybinds.lua
```
