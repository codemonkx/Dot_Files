import QtQuick
import Quickshell
import Quickshell.Io
import qs.Core
import qs.Core.Services
pragma Singleton

Item {
    id: root

    property bool hasExternal: false
    property string internalName: "eDP-1"
    property string externalName: ""
    property string externalDesc: ""
    property string currentMode: "laptop"

    readonly property string _scriptPath: Quickshell.env("HOME") + "/.config/quickshell/Scripts/system/display_mode.py"

    function refreshStatus() {
        statusProc.running = false;
        statusProc.command = ["python3", root._scriptPath, "status"];
        statusProc.running = true;
    }

    function applyMode(mode) {
        applyProc.running = false;
        applyProc.command = ["python3", root._scriptPath, "apply", mode];
        applyProc.running = true;
    }

    Component.onCompleted: refreshStatus()

    Process {
        id: statusProc

        onExited: function(code) {
            if (code === 0) {
                try {
                    let d = JSON.parse(statusOut.text.trim());
                    root.hasExternal = d.hasExternal === true;
                    root.internalName = d.internal || "eDP-1";
                    root.externalName = d.external || "";
                    root.externalDesc = d.externalDesc || "";
                    root.currentMode = d.currentMode || "laptop";
                } catch (e) {}
            }
        }

        stdout: StdioCollector { id: statusOut }
    }

    Process {
        id: applyProc

        onExited: function(code) {
            if (code === 0) {
                try {
                    let d = JSON.parse(applyOut.text.trim());
                    root.hasExternal = d.hasExternal === true;
                    root.internalName = d.internal || "eDP-1";
                    root.externalName = d.external || "";
                    root.externalDesc = d.externalDesc || "";
                    root.currentMode = d.currentMode || "laptop";
                } catch (e) {}
            }
        }

        stdout: StdioCollector { id: applyOut }
    }

    // Listen to Hyprland socket2 for external monitor plug-in events
    Process {
        id: hotplugProc

        running: true
        command: [
            "python3", "-u", "-c",
            "import os, socket, sys\n"
            + "sig = os.environ.get('HYPRLAND_INSTANCE_SIGNATURE', '')\n"
            + "rt = os.environ.get('XDG_RUNTIME_DIR', '/tmp')\n"
            + "sock_path = os.path.join(rt, 'hypr', sig, '.socket2.sock')\n"
            + "if not sig or not os.path.exists(sock_path):\n"
            + "    sys.exit(0)\n"
            + "s = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)\n"
            + "s.connect(sock_path)\n"
            + "buf = ''\n"
            + "while True:\n"
            + "    chunk = s.recv(4096)\n"
            + "    if not chunk: break\n"
            + "    buf += chunk.decode('utf-8', errors='replace')\n"
            + "    while '\\n' in buf:\n"
            + "        line, buf = buf.split('\\n', 1)\n"
            + "        if line.startswith('monitoradded>>'):\n"
            + "            name = line.split('>>', 1)[1].strip()\n"
            + "            if name and not name.startswith('eDP') and not name.startswith('HEADLESS'):\n"
            + "                print('ADDED:' + name, flush=True)\n"
            + "        elif line.startswith('monitoraddedv2>>'):\n"
            + "            parts = line.split('>>', 1)[1].split(',')\n"
            + "            name = parts[1].strip() if len(parts) >= 2 else ''\n"
            + "            if name and not name.startswith('eDP') and not name.startswith('HEADLESS'):\n"
            + "                print('ADDED:' + name, flush=True)\n"
            + "        elif line.startswith('monitorremoved>>'):\n"
            + "            print('REMOVED', flush=True)\n"
        ]

        stdout: SplitParser {
            onRead: (data) => {
                let s = (data || "").trim();
                if (s.startsWith("ADDED:")) {
                    popupDelayTimer.restart();
                } else if (s === "REMOVED") {
                    root.refreshStatus();
                    if (AppState.isWidgetOpen("displaySwitcher"))
                        AppState.closeWidget("displaySwitcher");
                }
            }
        }
    }

    // Small delay so Hyprland finishes registering the new monitor before we query it
    Timer {
        id: popupDelayTimer

        interval: 450
        repeat: false
        onTriggered: {
            root.refreshStatus();
            AppState.openWidget("displaySwitcher");
        }
    }

    Timer {
        id: restartWatchdog

        interval: 3000
        repeat: true
        running: !hotplugProc.running
        onTriggered: hotplugProc.running = true
    }
}
