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

    property var allBinds: []
    property string filterText: ""

    readonly property var filteredBinds: {
        let q = filterText.trim().toLowerCase();
        if (q === "")
            return allBinds;
        let out = [];
        for (let i = 0; i < allBinds.length; i++) {
            let b = allBinds[i];
            if (b.keys.toLowerCase().indexOf(q) !== -1 || b.action.toLowerCase().indexOf(q) !== -1)
                out.push(b);
        }
        return out;
    }

    Component.onCompleted: keybindsProc.running = true

    Process {
        id: keybindsProc

        command: ["python3", "-c",
            "import re, json, pathlib\n"
            + "p = pathlib.Path.home() / '.config/hypr/keybinds.lua'\n"
            + "txt = p.read_text() if p.exists() else ''\n"
            + "out = []\n"
            + "for line in txt.splitlines():\n"
            + "    s = line.strip()\n"
            + "    if not s or s.startswith('--'): continue\n"
            + "    m = re.match(r'^hl\\.bind\\((.+?),\\s*(hl\\.dsp\\..+)\\)\\s*$', s)\n"
            + "    if not m: continue\n"
            + "    k = m.group(1).replace('mainMod .. ', 'SUPER ').replace('\"', '').replace('..', '').strip()\n"
            + "    k = re.sub(r'\\s+', ' ', k)\n"
            + "    act = m.group(2)\n"
            + "    act = re.sub(r'^hl\\.dsp\\.', '', act)\n"
            + "    act = act.replace('exec_cmd(', '').replace('\"', '').rstrip(')')\n"
            + "    out.append({'keys': k, 'action': act})\n"
            + "print(json.dumps(out))"
        ]
        onExited: function(code) {
            if (code === 0) {
                try {
                    root.allBinds = JSON.parse(keybindsOut.text.trim());
                } catch (e) {}
            }
        }
        stdout: StdioCollector { id: keybindsOut }
    }

    AppGroup {
        title: "Hyprland Keybinds"
        icon: "keyboard"
        showDividers: false

        RowLayout {
            Layout.fillWidth: true
            spacing: Constants.sizeSm

            ThemedTextField {
                Layout.fillWidth: true
                placeholderText: "Filter shortcuts or commands (e.g. SUPER, workspace, clipboard)..."
                text: root.filterText
                onTextChanged: root.filterText = text
            }

            ThemedButton {
                text: "Open Overlay (SUPER+K)"
                onClicked: AppState.openWidget("minflair_keybinds")
            }

            ThemedButton {
                text: "Edit File"
                onClicked: Quickshell.execDetached(["xdg-open", Quickshell.env("HOME") + "/.config/hypr/keybinds.lua"])
            }
        }

        ThemedText {
            visible: root.filteredBinds.length === 0
            text: root.allBinds.length === 0 ? "Loading keybinds..." : "No matching shortcuts found."
            customSize: Constants.sizeSm
            color: Theme.muted
            Layout.fillWidth: true
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 4
            visible: root.filteredBinds.length > 0

            Repeater {
                model: root.filteredBinds

                delegate: Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 44
                    radius: Constants.sizeXs
                    color: Theme.bgTertiary
                    border.width: 1
                    border.color: Theme.border

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: Constants.sizeMd
                        anchors.rightMargin: Constants.sizeMd
                        spacing: Constants.sizeMd

                        Rectangle {
                            implicitWidth: keyLbl.implicitWidth + 16
                            implicitHeight: 26
                            radius: 6
                            color: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.14)
                            border.width: 1
                            border.color: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.35)

                            ThemedText {
                                id: keyLbl

                                anchors.centerIn: parent
                                text: modelData.keys
                                customSize: Constants.sizeXs
                                font.bold: true
                                color: Theme.accent
                            }
                        }

                        ThemedText {
                            text: modelData.action
                            customSize: Constants.sizeSm
                            color: Theme.fg
                            elide: Text.ElideRight
                            Layout.fillWidth: true
                        }
                    }
                }
            }
        }
    }
}
