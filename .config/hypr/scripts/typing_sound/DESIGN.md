# Typing Sound — Design

## Understanding summary

- Build a local typing-sound feature for the user's CachyOS + Hyprland setup.
- Toggle it on/off with `SUPER + U`.
- Enable automatically at Hyprland login; the keybind stops/starts it during the session.
- Download Dusky's WayClick soundpack collection and use its default pack.
- Play sounds for physical keyboard and firmware-hotkey presses only; touchpads, touchscreens and mice stay silent.
- Non-goals: no Dusky TUI, no Dusky Center integration, no keypress logging/analytics, no OSD key display.

## Assumptions

- Target is a single-user, single-machine desktop with one or more keyboards.
- Low latency matters: target roughly 3–10 ms keypress-to-sound.
- Idle CPU should stay minimal; no per-key subprocesses and no per-key disk I/O.
- `pygame-ce` and `evdev` are acceptable dependencies.
- The user already belongs to the `input` group.
- No network access is required at runtime after the soundpack download.
- Keycodes are processed in memory only; nothing is persisted or transmitted.
- Python 3.14 is the target interpreter (no Python 3.15 `lazy import` syntax).

## Decision log

| # | Decision | Alternatives considered | Why |
|---|---|---|---|
| 1 | Compact Python daemon adapted from WayClick | Full WayClick port; `keyd` + `pw-play` | Small surface area, proven audio path, no root service, low latency. |
| 2 | Toggle with `SUPER + U` | `SUPER + SHIFT + U`; another combo | Matches Dusky and is unused in the current config. |
| 3 | Start automatically at login | Off until toggled; remember last state | User explicitly chose automatic start. |
| 4 | Download Dusky soundpacks | Generate clicks; user-provided files | User chose the Dusky sound. |
| 5 | Keyboard + firmware-hotkey device filtering | All EV_KEY events; configurable allow/deny | Avoids phantom touchpad/touchscreen sounds while still clicking the Fn row. |
| 6 | Python venv + `pygame-ce` + `evdev` | System packages; `pw-play` per key; other audio libs | Isolated, reproducible, low-latency, no packaging conflicts. |
| 7 | `pygame-ce` mixer at 48 kHz / 128 samples / 16 channels, with 256/512 fallback | Single fixed buffer | Low latency by default without crackle on weaker audio setups. |
| 8 | Autostart via `autostart.lua`, stop via `hyprland.shutdown` | systemd user unit; login hook | Keeps the feature inside the existing dotfiles/Hyprland workflow. |
| 9 | Scripts live in `.config/hypr/scripts/typing_sound/` | `user_scripts/`; system-wide location | Fits the user's existing script layout and stays versioned. |
| 10 | Sound packs live in `~/.config/typing-sound/<pack>/` | `~/.config/wayclick/`; `~/.local/share/` | Clear ownership and WayClick-compatible `config.json` layout. |
| 11 | No desktop notifications by default | Notify on every toggle | Keeps toggling quiet; log + `status` provide troubleshooting. |
| 12 | Play only on `EV_KEY` value `1` | Also play on release/autorepeat | Prevents doubled sounds and machine-gun effects while holding keys. |
| 13 | Detect Fn+F5 via inotify on the ACPI platform profile | Ignore it; poll sysfs; require `asusd` | The key emits no input event, so sysfs is the only signal. inotify is immediate, needs no daemon and no extra dependency. |

## Final design

### Layout

```
~/.config/hypr/scripts/typing_sound/
├── typing_sound.py   # long-running daemon
├── toggle.sh         # start/stop/toggle/status/restart
├── setup.sh          # venv + dependencies + soundpack download
├── DESIGN.md         # this document
└── README.md         # usage and troubleshooting (implementation phase)
```

Runtime paths:

- venv: `~/.local/share/typing-sound/venv`
- sound pack: `~/.config/typing-sound/audio_pack_1/`
- PID/lock: `$XDG_RUNTIME_DIR/typing-sound.pid`, `$XDG_RUNTIME_DIR/typing-sound.lock`
- ready flag: `$XDG_RUNTIME_DIR/typing-sound.ready`
- log: `~/.local/state/typing-sound.log`

### Integration

In `.config/hypr/autostart.lua`:

```lua
hl.on("hyprland.start", function()
    -- existing entries...
    hl.exec_cmd("$HOME/.config/hypr/scripts/typing_sound/toggle.sh start")
end)

hl.on("hyprland.shutdown", function()
    hl.exec_cmd("$HOME/.config/hypr/scripts/typing_sound/toggle.sh stop")
end)
```

In `.config/hypr/keybinds.lua`:

```lua
hl.bind(mainMod .. " + U", hl.dsp.exec_cmd("$HOME/.config/hypr/scripts/typing_sound/toggle.sh toggle"))
```

### Lifecycle

`toggle.sh` subcommands:

- `start` — start if stopped.
- `stop` — stop if running.
- `toggle` — no-argument behavior used by the keybind.
- `status` — exit 0 when running, 1 when stopped.
- `restart` — stop then start.

Start/stop rules:

1. Acquire a `flock` to serialize rapid toggles.
2. Validate a running PID with `/proc/<pid>/stat` start time and the daemon path in `/proc/<pid>/cmdline`.
3. Stop with `SIGTERM`, wait up to ~3 s, then `SIGKILL`.
4. Start the venv Python detached with `setsid`/`nohup`; redirect output to the log.
5. Wait up to ~5 s for the ready flag written after mixer init and first device scan.
6. Report failure in the log and return non-zero; the next toggle retries.
7. On `hyprland.shutdown`, stop the daemon.

### Daemon

Startup:

1. Load and validate `config.json` (`mappings`, `defaults`).
2. Preload referenced WAV files.
3. Build a dense keycode→sound table plus a sparse fallback.
4. Initialize `pygame-ce` mixer: 48 kHz, stereo, 128-sample buffer, 16 channels; retry 256/512 on failure.
5. Scan `/dev/input` and open eligible devices read-only.

Device filter:

- Must expose `EV_KEY`.
- Must have keyboard-like coverage of standard keycodes.
- Skip devices exposing `ABS_MT_POSITION_X` or `BTN_TOOL_FINGER`.
- Skip device names containing `touchpad`, `trackpad`, `glidepoint`, `clickpad`.
- Also accept firmware hotkey devices by name (`Asus WMI hotkeys`, `Asus Wireless Radio Control`, `Video Bus`, `Intel HID events`); they expose real Fn-row keycodes but no letters.
- De-duplicate the same keycode from multiple devices within 0.03 s, because firmware often reports one physical press through several interfaces.
- Watch `/dev/input` with inotify for hotplug; fall back to a 1 s poll only if inotify is unavailable.

Fn+F5 design note: on this ASUS TUF the fan/performance key is handled
entirely by firmware. It writes `/sys/firmware/acpi/platform_profile` (and the
legacy `throttle_thermal_policy`) and emits no input event, so no `/dev/input`
reader can see it. The daemon adds an inotify watch on those two attributes and
plays the synthetic keycode `470` (`KEY_FN_F5`) on a change. Firmware writes
both attributes in the same millisecond, so the normal 0.03 s de-dupe collapses
them into one click. Verified: one press → one `IN_MODIFY` pair → one
`Played keycode 470`. Caveat: any other writer of `platform_profile`
(`power-profiles-daemon`, a manual `powerprofilesctl set`) also produces a
click, because the kernel exposes no way to tell who wrote it.

Fn+F10 design note: one physical press emits `KEY_TOUCHPAD_TOGGLE` (530) from
`Asus WMI hotkeys` and, ~5 ms later, a synthetic `Ctrl+Meta+F24` chord (29, 125,
194) from the keyboard. Four plays of the same sample overlap into a thicker,
louder click. The loop buffers each select() batch, sorts it by kernel
timestamp, and for 0.05 s after a `COMBO_TRIGGER_KEYCODES` event ignores the
`COMBO_SYNTHETIC_KEYCODES`. Verified with injected uinput devices: the burst
produces one `Played keycode 530`, while a real Ctrl and A still play 29 and 30.

Fn+F9 design note: unlike every other Fn key, this one is not a single keycode.
The firmware emulates the Windows Win+P display switch: while Fn is held it sends
`Meta` down **once**, every F9 tap sends only `P`, and `Meta` is released only
when Fn is released. A held F9 adds `value=2` autorepeat events.

Earlier versions tried to infer taps from timing. Skipping every `P` while Meta
was held made later taps silent; requiring a quiet gap between `P` presses fixed
slow taps but muted fast ones, which is not how other keys behave. The daemon no
longer uses timing: it clicks for the Meta press, skips exactly the first `P`
(which belongs to that same press), and clicks every later `P` immediately.
`value=2` autorepeat still never clicks, and the normal 30 ms de-dupe still
merges the same event seen on two devices. Verified with injected uinput: Meta
plus eleven P taps (5 at 120 ms and 6 at 60 ms spacing) play 125 + 11×25, and
holding Fn+F9 plays only 125. Real Ctrl/A/Meta+U/P still play 29/30/125+22/25.

Fn-alone design note: the Fn key itself can never click on this laptop. None of
the 13 input devices advertises `KEY_FN` (464) in its key capabilities, and the
keyboard is PS/2 (`i8042`), so Fn is consumed by the keyboard controller before
it becomes an input event; only a second key makes the controller emit a
rewritten scancode. Measured with a `/proc/interrupts` probe: three A presses
produced tight bursts up to 16 interrupts per 250 ms sample, while five Fn presses
produced only the same even 1-per-250 ms trickle the line shows when idle (no
press-shaped burst). Fn alone is therefore a silent modifier like Shift or Ctrl;
the only theoretical route is root-level polling of the embedded controller,
which is model-specific, misses fast taps, and is not implemented.

Hotplug design note: the old 1 s poll opened every input device to read its
capabilities, which blocked the event loop for 100–120 ms per scan and delayed
keystrokes typed at that moment (measured p99 ≈ 80 ms). inotify removes the
periodic scan entirely, so typing is never interrupted; a plug/unplug triggers
one scan plus a 0.25 s follow-up to cover udev setup races. Measured after the
change: p99 ≈ 0.4 ms, max ≈ 1.7 ms, idle CPU unchanged.

Event handling:

- Play only `EV_KEY` with `value == 1`.
- Ignore release and autorepeat.
- Use a random `defaults` sound for unmapped keycodes.
- No key logging; optional `--debug` prints keycodes only when explicitly requested.

### Sound pack

- `setup.sh` downloads `https://github.com/dusklinux/wayclick_soundpacks/archive/refs/heads/main.zip`.
- Extracts the default `audio_pack_1` into `~/.config/typing-sound/audio_pack_1/`.
- Keeps the WayClick `config.json` + WAV layout, so other packs can be swapped in.
- Download failure preserves any existing pack and exits non-zero.

### Failure handling

- Missing venv/pack: log “run setup first”; toggle retries later.
- No eligible keyboard: daemon exits with a clear log line.
- Audio init failure: daemon exits with the mixer error; no silent failure.
- Missing `input` group: explicit permission message.
- Stale/recycled PID: treated as stopped; never kills an unrelated process.
- Partial download: cleaned up; previous pack left intact.

### Testing

1. `bash -n toggle.sh setup.sh`; compile-check the Python.
2. `setup.sh`; `toggle.sh start`; confirm exactly one process.
3. Type on internal and external keyboards; confirm touchpad taps are silent.
4. Hammer `SUPER + U`; then `kill -9` the daemon and toggle again.
5. Relogin/reboot; confirm autostart and `toggle.sh status`.
6. Inspect the log for skipped devices and audio-buffer fallback.
7. Optional: `evtest` to verify device identity while diagnosing.

### Rollback

- `toggle.sh stop`.
- Remove the two Hyprland integration edits.
- Delete `~/.config/hypr/scripts/typing_sound/`, `~/.config/typing-sound/`, and `~/.local/share/typing-sound/`.
- Revert the dotfiles commit if desired.
