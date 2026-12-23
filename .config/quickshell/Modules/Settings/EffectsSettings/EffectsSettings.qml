import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import qs.Core
import qs.Core.Components
import qs.Core.Services
import qs.Modules.Settings.Components

AppContainer {
    id: root

    property int lockMinutes: 10
    property int dpmsMinutes: 15
    property int suspendMinutes: 20

    function saveHypridle() {
        let lines = [
            "general {",
            "  lock_cmd = qs ipc call lockScreen lock",
            "  before_sleep_cmd = qs ipc call lockScreen lock",
            "  after_sleep_cmd = hyprctl dispatch dpms on",
            "  ignore_dbus_inhibit = true",
            "}",
            ""
        ];
        if (root.lockMinutes > 0) {
            lines.push("listener {");
            lines.push("  timeout = " + (root.lockMinutes * 60));
            lines.push("  on-timeout = qs ipc call lockScreen lock");
            lines.push("}");
            lines.push("");
        }
        if (root.dpmsMinutes > 0) {
            lines.push("listener {");
            lines.push("  timeout = " + (root.dpmsMinutes * 60));
            lines.push("  on-timeout = hyprctl dispatch dpms off");
            lines.push("  on-resume = hyprctl dispatch dpms on");
            lines.push("}");
            lines.push("");
        }
        if (root.suspendMinutes > 0) {
            lines.push("listener {");
            lines.push("  timeout = " + (root.suspendMinutes * 60));
            lines.push("  on-timeout = systemctl suspend");
            lines.push("  on-resume = hyprctl dispatch dpms on");
            lines.push("}");
            lines.push("");
        }
        let body = lines.join("\n");
        Quickshell.execDetached(["sh", "-c",
            "cat << 'EOF' > \"$HOME/.config/hypr/hypridle.conf.tmp\"\n" + body + "EOF\n"
            + "mv -f \"$HOME/.config/hypr/hypridle.conf.tmp\" \"$HOME/.config/hypr/hypridle.conf\" && "
            + "killall -q hypridle; setsid hypridle >/dev/null 2>&1 < /dev/null &"
        ]);
    }

    Component.onCompleted: hypridleReadProc.running = true

    Process {
        id: hypridleReadProc

        command: ["python3", "-c",
            "import re, json, pathlib\n"
            + "p = pathlib.Path.home() / '.config/hypr/hypridle.conf'\n"
            + "txt = p.read_text() if p.exists() else ''\n"
            + "res = {'lock': 0, 'dpms': 0, 'suspend': 0}\n"
            + "for blk in re.findall(r'listener\\s*\\{([^}]*)\\}', txt, re.S):\n"
            + "    m = re.search(r'timeout\\s*=\\s*(\\d+)', blk)\n"
            + "    if not m: continue\n"
            + "    mins = max(0, round(int(m.group(1)) / 60))\n"
            + "    if 'lockScreen' in blk: res['lock'] = mins\n"
            + "    elif 'dpms off' in blk: res['dpms'] = mins\n"
            + "    elif 'suspend' in blk: res['suspend'] = mins\n"
            + "print(json.dumps(res))"
        ]
        onExited: function(code) {
            if (code === 0) {
                try {
                    let obj = JSON.parse(hypridleOut.text.trim());
                    root.lockMinutes = obj.lock !== undefined ? obj.lock : 10;
                    root.dpmsMinutes = obj.dpms !== undefined ? obj.dpms : 15;
                    root.suspendMinutes = obj.suspend !== undefined ? obj.suspend : 20;
                } catch (e) {}
            }
        }
        stdout: StdioCollector { id: hypridleOut }
    }

    AppGroup {
        title: "Animations"
        icon: "sparkles"

        SettingSpinBox {
            label: "Global Animation Speed"
            description: "Control UI transition and fade speed"
            from: 0
            to: 2
            stepSize: 0.1
            value: HyprlandService.enableAnimations ? HyprlandService.animationSpeedFactor : 0
            suffix: "x"
            decimals: 1
            allowOff: true
            offText: "Off"
            onMoved: (val) => {
                if (val <= 0.001) {
                    HyprlandService.enableAnimations = false;
                } else {
                    if (!HyprlandService.enableAnimations)
                        HyprlandService.enableAnimations = true;

                    HyprlandService.animationSpeedFactor = Number(val.toFixed(1));
                }
            }
        }

    }

    AppGroup {
        title: "Compositor Effects"
        icon: "hyprland"

        SettingSpinBox {
            label: "Global Opacity"
            description: "Transparency of windows and shell"
            from: 50
            to: 100
            stepSize: 5
            value: HyprlandService.hyprActiveOpacity
            defaultValue: 100
            suffix: "%"
            onMoved: (val) => {
                let intVal = Math.round(val);
                HyprlandService.hyprActiveOpacity = intVal;
                HyprlandService.hyprInactiveOpacity = intVal;
                HyprlandService.applyHyprlandSettings();
                Theme.bgOpacity = intVal / 100;
                Theme.saveScheme();
            }
        }

        SettingToggle {
            label: "Enable Window & Panel Blur"
            description: "Off by default: blurring the shell surfaces costs frame time on integrated GPUs"
            bindTarget: HyprlandService
            bindProperty: "hyprBlur"
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: Constants.sizeMd
            enabled: HyprlandService.hyprBlur
            opacity: enabled ? 1 : 0.5

            SettingSpinBox {
                label: "Blur Size"
                from: 1
                to: 15
                stepSize: 1
                value: HyprlandService.hyprBlurSize
                defaultValue: 6
                onMoved: (val) => {
                    HyprlandService.hyprBlurSize = Math.round(val);
                }
            }

            SettingSpinBox {
                label: "Blur Passes"
                from: 1
                to: 10
                stepSize: 1
                value: HyprlandService.hyprBlurPasses
                defaultValue: 4
                onMoved: (val) => {
                    HyprlandService.hyprBlurPasses = Math.round(val);
                }
            }

        }

        SettingToggle {
            label: "Enable Window & Shell Shadows"
            bindTarget: HyprlandService
            bindProperty: "hyprShadow"
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: Constants.sizeMd
            enabled: HyprlandService.hyprShadow
            opacity: enabled ? 1 : 0.5

            SettingSpinBox {
                label: "Shadow Range"
                from: 1
                to: 60
                stepSize: 1
                value: HyprlandService.hyprShadowRange
                defaultValue: 20
                suffix: "px"
                onMoved: (val) => {
                    HyprlandService.hyprShadowRange = Math.round(val);
                }
            }

            SettingSpinBox {
                label: "Shadow Render Power"
                from: 1
                to: 4
                stepSize: 1
                value: HyprlandService.hyprShadowRenderPower
                defaultValue: 2
                onMoved: (val) => {
                    HyprlandService.hyprShadowRenderPower = Math.round(val);
                }
            }

        }

    }

    AppGroup {
        title: "Night Light & Screen"
        icon: "moon"

        SettingToggle {
            label: "Night Light / Color Temp"
            description: "Off uses Cool (normal) tone; On switches to Warm Night Light via hyprsunset"
            bindTarget: DisplayProfileService
            bindProperty: "nightLightActive"
        }

        SettingSpinBox {
            label: "Warm Temperature (On)"
            description: "Color temperature used when Night Light is turned On"
            from: 2500
            to: 6500
            stepSize: 250
            defaultValue: 4500
            suffix: " K"
            decimals: 0
            value: DisplayProfileService.nightLightTemperature
            onMoved: (val) => {
                DisplayProfileService.nightLightTemperature = Math.round(val);
            }
        }

        SettingSpinBox {
            label: "Cool Temperature (Off / Normal)"
            description: "Color temperature used when Night Light is Off"
            from: 6500
            to: 9500
            stepSize: 250
            defaultValue: 9500
            suffix: " K"
            decimals: 0
            value: DisplayProfileService.nightLightCoolTemperature
            onMoved: (val) => {
                DisplayProfileService.nightLightCoolTemperature = Math.round(val);
            }
        }

        SettingToggle {
            label: "Keep Screen Awake (Caffeine)"
            description: "Inhibit idle lock and suspend while enabled"
            bindTarget: DisplayProfileService
            bindProperty: "caffeineActive"
        }

    }

    AppGroup {
        title: "Power & Idle Timeouts"
        icon: "clock"

        SettingSpinBox {
            label: "Lock Screen After"
            description: "Minutes of inactivity before locking (0 to disable)"
            from: 0
            to: 60
            stepSize: 1
            defaultValue: 10
            suffix: " min"
            decimals: 0
            allowOff: true
            offText: "Never"
            value: root.lockMinutes
            onMoved: (val) => {
                root.lockMinutes = Math.round(val);
                root.saveHypridle();
            }
        }

        SettingSpinBox {
            label: "Turn Off Screen After"
            description: "Minutes before turning off display power (DPMS)"
            from: 0
            to: 90
            stepSize: 1
            defaultValue: 15
            suffix: " min"
            decimals: 0
            allowOff: true
            offText: "Never"
            value: root.dpmsMinutes
            onMoved: (val) => {
                root.dpmsMinutes = Math.round(val);
                root.saveHypridle();
            }
        }

        SettingSpinBox {
            label: "Suspend System After"
            description: "Minutes before putting the laptop to sleep"
            from: 0
            to: 120
            stepSize: 5
            defaultValue: 20
            suffix: " min"
            decimals: 0
            allowOff: true
            offText: "Never"
            value: root.suspendMinutes
            onMoved: (val) => {
                root.suspendMinutes = Math.round(val);
                root.saveHypridle();
            }
        }

    }

}
