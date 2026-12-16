<div align="center">

# ❄️ Minflair — Hyprland + Quickshell Desktop

A modern, fluid, and dynamically themed Linux desktop environment powered by **Hyprland (Lua 0.57+)** and **Quickshell (Minflair 2.3.0)**.

[![Hyprland](https://img.shields.io/badge/Hyprland-0.57+-00ADEF?style=for-the-badge&logo=archlinux&logoColor=white)](https://hyprland.org)
[![Quickshell](https://img.shields.io/badge/Quickshell-0.3.2+-89B4FA?style=for-the-badge&logo=qt&logoColor=white)](https://quickshell.outfoxxed.me)
[![Theming](https://img.shields.io/badge/Theming-Dynamic%20Wallpaper%20Palette-6590CC?style=for-the-badge)](.config/quickshell/Core/Theme.qml)
[![License](https://img.shields.io/badge/License-MIT-blue?style=for-the-badge)](LICENSE)

<br/>

<img src="assets/desktop_showcase.png" alt="Desktop Showcase" width="100%"/>

</div>

<br/>

---

## ✨ Interface Showcase

<table>
  <tr>
    <td width="50%" align="center">
      <b>🎛️ Control Center</b><br/>
      <i>Hero Connectivity Tiles, Compact Toggles & Sliders</i><br/><br/>
      <img src="assets/control_panel_card.png" width="350" />
    </td>
    <td width="50%" align="center">
      <b>⚙️ Minflair Settings</b><br/>
      <i>Live Hyprland, Bar, Wallpaper & Theme Controls</i><br/><br/>
      <img src="assets/settings_panel_card.png" width="350" />
    </td>
  </tr>
  <tr>
    <td width="50%" align="center">
      <b>🚀 Application Launcher</b><br/>
      <i>Centered search & categorized quick launch</i><br/><br/>
      <img src="assets/app_launcher_view.png" width="480" />
    </td>
    <td width="50%" align="center">
      <b>🖼️ Animated Wallpaper Selector</b><br/>
      <i>Grid explorer, folder picker & cross-fade engine</i><br/><br/>
      <img src="assets/wallpaper_selector_view.png" width="480" />
    </td>
  </tr>
  <tr>
    <td width="50%" align="center">
      <b>🎵 Media Player</b><br/>
      <i>Interactive playback, Cava visualizer & album art glow</i><br/><br/>
      <img src="assets/media_player_view.png" width="480" />
    </td>
    <td width="50%" align="center">
      <b>📺 Native Screen Share Picker</b><br/>
      <i>Dynamic-themed picker for Displays, Windows & Regions</i><br/><br/>
      <img src="assets/screenshare_picker_card.png" width="480" />
    </td>
  </tr>
</table>

---

## 🌟 Desktop Features & Architecture

- **Modular Hyprland (0.57+ Lua):**
  - Native Hyprland Lua configuration split into `hyprland.lua`, `animations.lua`, `autostart.lua`, `envs.lua`, `keybinds.lua`, `monitors.lua`, `monitors_user.lua`, `userprefs.lua`, `windowrules.lua`, and `colors.lua`.
  - Aligned `16px` window rounding and `5px`/`10px` gaps matching QuickShell's card and drawer radii.
  - `hypridle.conf` configured for `qs ipc call lockScreen lock`, `dpms` power management, and suspend.

- **Modular Quickshell Architecture (Minflair 2.3.0):**
  - **Bar Styles:** Switch seamlessly between **Convex** (curved top-attached panels), **Island** (floating pill bar), and **Gaming** mode (`DisplayProfileService`).
  - **Unified Top-Right Drawer (`ConvexRightHost`):** Control Center, Notification Center, and System Tray menus all drop cleanly from the top-right bar with dynamic sizing.
  - **Top Bar (`Modules/Bar/`):** Workspaces, music/clock/calendar center notch, compact `SystemStatsPill` (CPU, RAM, GPU, Battery icons + hover temp tooltip), status capsule, and power button.
  - **Control Center (`Modules/ControlCenter/`):** Hero Wi-Fi & Bluetooth tiles with sub-pages, compact Night Light (`hyprsunset`), Caffeine (`systemd-inhibit`), Game Mode (`gamemoded` auto-detection), and Battery Limit toggles, plus Brightness/Volume/Mic sliders and Power Profile selector.
  - **Dynamic Wallpaper Theming (`Core/Theme.qml` + `Scripts/theme/`):** Extracts palettes from the active wallpaper and applies them across QuickShell, Hyprland (`colors.lua` / `colors.conf`), GTK, Qt, Kitty, Btop, Neovim, Starship, and SDDM.
  - **Native LockScreen (`Modules/LockScreen/`):** `WlSessionLock` integrated via `qs ipc call lockScreen lock` / `toggle` (with dynamic-themed `hyprlock.conf` fallback).
  - **Native Screen Share Picker (`ScreenSharePicker.qml` + `share_picker.sh`):** Custom `xdg-desktop-portal-hyprland` picker (`xdph.conf`) supporting Displays, Windows, and `slurp` Regions.
  - **Standalone Apps & Utilities:** Launcher, Clipboard (`cliphist`), Wallpaper Selector (`awww-daemon`), ScreenCapture, Minflair Settings, Keybinds Cheat Sheet, Package Manager, Pomodoro, and Typing Sound (`scripts/typing_sound/`).

- **Dual-GPU Battery & Performance Optimization (`environment.d/gpu.conf`):**
  - Configured with `AQ_DRM_DEVICES=/dev/dri/card2:/dev/dri/card1` to drive desktop compositing on the power-efficient Intel integrated GPU while keeping the NVIDIA discrete GPU available on demand.

- **Terminal & Shell:**
  - **Ghostty** configured with `gtk-single-instance = true` for instant window spawns, paired with **Zsh**, **Starship**, **Zoxide**, **Fnm**, and lazy-loaded **Conda**.

---

## ⌨️ Keybindings Reference

### Applications & Window Management
| Shortcut | Action |
| :--- | :--- |
| <kbd>SUPER</kbd> + <kbd>T</kbd> | Launch Primary Terminal (`ghostty`) |
| <kbd>SUPER</kbd> + <kbd>Shift</kbd> + <kbd>Return</kbd> | Launch Floating Terminal |
| <kbd>SUPER</kbd> + <kbd>E</kbd> | Open File Manager (`nautilus`) |
| <kbd>SUPER</kbd> + <kbd>B</kbd> | Open Web Browser (`brave` / `firefox` / `chromium`) |
| <kbd>SUPER</kbd> + <kbd>U</kbd> | Toggle Typing Sound |
| <kbd>SUPER</kbd> + <kbd>Q</kbd> | Close Active Window |
| <kbd>SUPER</kbd> + <kbd>Shift</kbd> + <kbd>M</kbd> | Exit Hyprland |
| <kbd>SUPER</kbd> + <kbd>L</kbd> | Toggle Lock Screen (`qs ipc call lockScreen toggle`) |
| <kbd>SUPER</kbd> + <kbd>Shift</kbd> + <kbd>W</kbd> | Toggle Floating Mode |
| <kbd>SUPER</kbd> + <kbd>F</kbd> | Toggle Maximized Window |
| <kbd>SUPER</kbd> + <kbd>Shift</kbd> + <kbd>F</kbd> | Toggle True Fullscreen |
| <kbd>SUPER</kbd> + <kbd>N</kbd> / <kbd>SUPER</kbd> + <kbd>Shift</kbd> + <kbd>N</kbd> | Minimize Window / Toggle Minimized Scratchpad |
| <kbd>SUPER</kbd> + <kbd>A</kbd> | Switch Keyboard Layout |
| <kbd>SUPER</kbd> + <kbd>R</kbd> | Restart Quickshell (`qs -n`) |

### Quickshell Widgets & Apps
| Shortcut | Action |
| :--- | :--- |
| <kbd>SUPER</kbd> + <kbd>SPACE</kbd> | Toggle Application Launcher |
| <kbd>Ctrl</kbd> + <kbd>Alt</kbd> + <kbd>S</kbd> | Toggle Control Center |
| <kbd>Ctrl</kbd> + <kbd>Alt</kbd> + <kbd>N</kbd> | Toggle Notifications Center |
| <kbd>Ctrl</kbd> + <kbd>Alt</kbd> + <kbd>D</kbd> | Toggle Dashboard |
| <kbd>Ctrl</kbd> + <kbd>Alt</kbd> + <kbd>M</kbd> | Toggle Music Player |
| <kbd>Ctrl</kbd> + <kbd>Alt</kbd> + <kbd>C</kbd> | Toggle Calendar |
| <kbd>Ctrl</kbd> + <kbd>Alt</kbd> + <kbd>F</kbd> | Toggle System Usage |
| <kbd>SUPER</kbd> + <kbd>V</kbd> | Toggle Clipboard History |
| <kbd>SUPER</kbd> + <kbd>W</kbd> | Toggle Wallpaper Selector |
| <kbd>SUPER</kbd> + <kbd>Shift</kbd> + <kbd>S</kbd> | Interactive Screenshot |
| <kbd>SUPER</kbd> + <kbd>Esc</kbd> *(or <kbd>Ctrl</kbd>+<kbd>Alt</kbd>+<kbd>X</kbd>)* | Toggle Power Menu |
| <kbd>SUPER</kbd> + <kbd>S</kbd> | Open Minflair Settings |
| <kbd>SUPER</kbd> + <kbd>K</kbd> | Open Keybinds Cheat Sheet |
| <kbd>Ctrl</kbd> + <kbd>Alt</kbd> + <kbd>P</kbd> | Open Package Manager |
| <kbd>Ctrl</kbd> + <kbd>Alt</kbd> + <kbd>T</kbd> | Open Pomodoro Timer |
| <kbd>SUPER</kbd> + <kbd>Shift</kbd> + <kbd>C</kbd> | Color Picker (`hyprpicker -a`) |

### Media & Hardware Controls
| Shortcut | Action |
| :--- | :--- |
| <kbd>XF86AudioRaiseVolume</kbd> / <kbd>LowerVolume</kbd> | Adjust Volume (with OSD) |
| <kbd>XF86AudioMute</kbd> / <kbd>XF86AudioMicMute</kbd> | Toggle Speaker / Microphone Mute |
| <kbd>XF86MonBrightnessUp</kbd> / <kbd>Down</kbd> | Adjust Brightness (with OSD) |
| <kbd>XF86AudioPlay</kbd> / <kbd>Next</kbd> / <kbd>Prev</kbd> / <kbd>Stop</kbd> | Media Playback Controls |
| <kbd>Caps_Lock</kbd> / <kbd>Num_Lock</kbd> | Keyboard Lock OSD |
| <kbd>SUPER</kbd> + <kbd>Ctrl</kbd> + <kbd>T</kbd> | Toggle Touchpad |

---

## 📂 Repository Layout

```
.
├── .config/
│   ├── environment.d/      # Dual-GPU (AQ_DRM_DEVICES) & environment variables
│   ├── hypr/               # Modular Hyprland Lua configuration
│   │   ├── hyprland.lua    # Entry point & module loader
│   │   ├── animations.lua  # Bezier curves & window/workspace animations
│   │   ├── autostart.lua   # Daemons & background services
│   │   ├── envs.lua        # Cursor & Qt platform theme env vars
│   │   ├── keybinds.lua    # Desktop, hardware & Quickshell IPC keybinds
│   │   ├── monitors.lua    # Display configuration (+ monitors_user.lua)
│   │   ├── userprefs.lua   # Gaps, rounding, input, cursor & device settings
│   │   ├── windowrules.lua # Floating rules, sizing & layer rules
│   │   ├── colors.lua/conf # Dynamic theme colors (generated by Quickshell)
│   │   ├── hypridle.conf   # Idle lock, DPMS & suspend configuration
│   │   ├── hyprlock.conf   # Fallback screen locker (sources colors.conf)
│   │   ├── xdph.conf       # xdg-desktop-portal-hyprland custom picker config
│   │   ├── share_picker.sh # XDPH -> Quickshell ScreenSharePicker bridge
│   │   └── scripts/        # Volume, brightness, touchpad, lock & typing sound
│   ├── quickshell/         # Modular Quickshell desktop environment (Minflair)
│   │   ├── Core/           # Components, Constants, Theme, Services & Windows
│   │   ├── Modules/        # Bar, ControlCenter, Launcher, LockScreen, Settings, etc.
│   │   ├── Scripts/        # System & dynamic theme generator/applier scripts
│   │   ├── assets/         # SVG icons & vector assets
│   │   ├── ScreenSharePicker.qml # Native XDPH screen/window/region picker
│   │   ├── shell.qml       # Main Quickshell entrypoint & IPC router
│   │   └── .legacy/        # Archived legacy root QML files
│   ├── ghostty/            # Ghostty terminal config & theme
│   ├── gtk-3.0/ & gtk-4.0/ # GTK theming
│   ├── fastfetch/          # Fastfetch config
│   ├── cava/               # Audio visualizer config
│   └── btop/               # System monitor config & theme
├── assets/                 # Showcase screenshots
├── install.sh              # Automated interactive installer
├── uninstall.sh            # Backup restorer & uninstaller
└── README.md               # Documentation & setup guide
```

---

## 🚀 Installation & Setup

1. **Clone the repository:**
   ```bash
   git clone https://github.com/codemonkx/Dot_Files.git ~/Dot_Files
   cd ~/Dot_Files
   ```

2. **Symlink to `~/.config/`:**
   ```bash
   ln -sfn ~/Dot_Files/.config/hypr ~/.config/hypr
   ln -sfn ~/Dot_Files/.config/quickshell ~/.config/quickshell
   ln -sfn ~/Dot_Files/.config/environment.d ~/.config/environment.d
   ln -sfn ~/Dot_Files/.config/ghostty ~/.config/ghostty
   ```

3. **Install Core Packages (Arch / CachyOS):**
   ```bash
   sudo pacman -S hyprland hypridle hyprlock xdg-desktop-portal-hyprland pipewire wireplumber brightnessctl power-profiles-daemon bluez bluez-utils wl-clipboard cliphist slurp ghostty zsh starship nautilus polkit-gnome fastfetch btop
   yay -S quickshell-git awww-daemon hyprpicker hyprsunset
   ```

4. **Reload Environment:**
   ```bash
   hyprctl reload
   systemctl --user restart xdg-desktop-portal-hyprland
   ```

---

## 👤 Author

- **GitHub:** [@codemonkx](https://github.com/codemonkx)
- **Email:** [nithinx002@gmail.com](mailto:nithinx002@gmail.com)
