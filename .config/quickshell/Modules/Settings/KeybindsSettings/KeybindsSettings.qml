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
    property var categories: ["All"]
    property string selectedCategory: "All"
    property string filterText: ""
    property int recordingLine: -1

    readonly property var filteredBinds: {
        let q = filterText.trim().toLowerCase();
        let cat = selectedCategory;
        let out = [];
        for (let i = 0; i < allBinds.length; i++) {
            let b = allBinds[i];
            if (cat !== "All" && b.category !== cat)
                continue;
            if (q !== ""
                && b.keys.toLowerCase().indexOf(q) === -1
                && b.title.toLowerCase().indexOf(q) === -1
                && b.category.toLowerCase().indexOf(q) === -1)
                continue;
            out.push(b);
        }
        return out;
    }

    function reloadKeybinds() {
        keybindsProc.running = false;
        keybindsProc.running = true;
    }

    function applyNewKeybind(lineNum, comboParts) {
        let luaExpr = "";
        if (comboParts.length > 0 && comboParts[0] === "SUPER") {
            let rest = comboParts.slice(1).join(" + ");
            luaExpr = rest !== "" ? ("mainMod .. \" + " + rest + "\"") : "mainMod";
        } else {
            luaExpr = "\"" + comboParts.join(" + ") + "\"";
        }
        root.recordingLine = -1;
        updateBindProc.running = false;
        updateBindProc.command = [
            "python3", "-c",
            "import re, sys, pathlib\n"
            + "p = pathlib.Path.home() / '.config/hypr/keybinds.lua'\n"
            + "lines = p.read_text().splitlines(True)\n"
            + "idx = int(sys.argv[1])\n"
            + "new_expr = sys.argv[2]\n"
            + "if 0 <= idx < len(lines):\n"
            + "    line = lines[idx]\n"
            + "    if 'hl.bind(' in line:\n"
            + "        lines[idx] = re.sub(r'(hl\\.bind\\(\\s*)(.+?)(\\s*,)', lambda m: m.group(1) + new_expr + m.group(3), line, count=1)\n"
            + "    else:\n"
            + "        lines[idx] = re.sub(r'^(\\s*)(.+?)(\\s*,\\s*)$', lambda m: m.group(1) + new_expr + m.group(3), line, count=1)\n"
            + "    p.write_text(''.join(lines))\n",
            String(lineNum),
            luaExpr
        ];
        updateBindProc.running = true;
    }

    function keyEventToCombo(event) {
        let k = event.key;
        // Ignore standalone modifier key presses
        if (k === Qt.Key_Shift || k === Qt.Key_Control || k === Qt.Key_Alt
            || k === Qt.Key_Meta || k === Qt.Key_Super_L || k === Qt.Key_Super_R
            || k === Qt.Key_AltGr || k === Qt.Key_CapsLock)
            return null;

        // Escape alone cancels recording
        if (k === Qt.Key_Escape && event.modifiers === Qt.NoModifier)
            return "CANCEL";

        let parts = [];
        if (event.modifiers & Qt.MetaModifier) parts.push("SUPER");
        if (event.modifiers & Qt.ControlModifier) parts.push("CTRL");
        if (event.modifiers & Qt.AltModifier) parts.push("ALT");
        if (event.modifiers & Qt.ShiftModifier) parts.push("SHIFT");

        let keyName = "";
        if (k >= Qt.Key_A && k <= Qt.Key_Z) {
            keyName = String.fromCharCode(k);
        } else if (k >= Qt.Key_0 && k <= Qt.Key_9) {
            keyName = String.fromCharCode(k);
        } else if (k >= Qt.Key_F1 && k <= Qt.Key_F12) {
            keyName = "F" + (k - Qt.Key_F1 + 1);
        } else {
            const specialMap = {};
            specialMap[Qt.Key_Return] = "Return";
            specialMap[Qt.Key_Enter] = "Return";
            specialMap[Qt.Key_Space] = "SPACE";
            specialMap[Qt.Key_Escape] = "Escape";
            specialMap[Qt.Key_Tab] = "Tab";
            specialMap[Qt.Key_Backspace] = "BackSpace";
            specialMap[Qt.Key_Delete] = "Delete";
            specialMap[Qt.Key_Up] = "Up";
            specialMap[Qt.Key_Down] = "Down";
            specialMap[Qt.Key_Left] = "Left";
            specialMap[Qt.Key_Right] = "Right";
            specialMap[Qt.Key_Home] = "Home";
            specialMap[Qt.Key_End] = "End";
            specialMap[Qt.Key_PageUp] = "Page_Up";
            specialMap[Qt.Key_PageDown] = "Page_Down";
            specialMap[Qt.Key_Minus] = "minus";
            specialMap[Qt.Key_Equal] = "equal";
            specialMap[Qt.Key_BracketLeft] = "bracketleft";
            specialMap[Qt.Key_BracketRight] = "bracketright";
            specialMap[Qt.Key_Slash] = "slash";
            specialMap[Qt.Key_Backslash] = "backslash";
            specialMap[Qt.Key_Comma] = "comma";
            specialMap[Qt.Key_Period] = "period";
            specialMap[Qt.Key_Semicolon] = "semicolon";
            specialMap[Qt.Key_Apostrophe] = "apostrophe";
            specialMap[Qt.Key_QuoteLeft] = "grave";
            keyName = specialMap[k] || "";
        }

        if (keyName === "")
            return null;

        parts.push(keyName);
        return parts;
    }

    Component.onCompleted: reloadKeybinds()

    // Global key capture item while recording a keybind
    Item {
        id: keyCaptureItem

        focus: root.recordingLine !== -1
        Keys.onPressed: (event) => {
            if (root.recordingLine === -1)
                return;
            event.accepted = true;
            let res = root.keyEventToCombo(event);
            if (res === "CANCEL") {
                root.recordingLine = -1;
            } else if (res !== null) {
                root.applyNewKeybind(root.recordingLine, res);
            }
        }
    }

    Process {
        id: updateBindProc

        onExited: function(code) {
            if (code === 0) {
                Quickshell.execDetached(["hyprctl", "reload"]);
                root.reloadKeybinds();
            }
        }
    }

    Process {
        id: keybindsProc

        command: ["python3", "-c",
            "import re, json, pathlib\n"
            + "p = pathlib.Path.home() / '.config/hypr/keybinds.lua'\n"
            + "lines = p.read_text().splitlines() if p.exists() else []\n"
            + "out = []\n"
            + "cats = ['All']\n"
            + "cur_cat = 'General'\n"
            + "pending_desc = ''\n"
            + "i = 0\n"
            + "while i < len(lines):\n"
            + "    s = lines[i].strip()\n"
            + "    if s.startswith('-- ##'):\n"
            + "        cur_cat = s[5:].strip()\n"
            + "        if cur_cat and cur_cat not in cats: cats.append(cur_cat)\n"
            + "        i += 1; continue\n"
            + "    if s.startswith('-- #'):\n"
            + "        pending_desc = s[4:].strip()\n"
            + "        i += 1; continue\n"
            + "    if s.startswith('hl.bind('):\n"
            + "        key_line = i\n"
            + "        m = re.match(r'^hl\\.bind\\((.+?),\\s*(.+)$', s)\n"
            + "        if m:\n"
            + "            k_expr = m.group(1)\n"
            + "        else:\n"
            + "            if i + 1 < len(lines):\n"
            + "                key_line = i + 1\n"
            + "                k_expr = lines[i + 1].strip().rstrip(',')\n"
            + "            else:\n"
            + "                k_expr = ''\n"
            + "        k = k_expr.replace('mainMod ..', 'SUPER').replace('mainMod', 'SUPER').replace('\"', '').replace('..', '').strip()\n"
            + "        k = re.sub(r'\\s*\\+\\s*', ' + ', k)\n"
            + "        k = re.sub(r'\\s+', ' ', k)\n"
            + "        # Skip special numeric workspace loops or mouse binds\n"
            + "        if k and 'mouse:' not in k and 'workspace' not in k_expr.lower():\n"
            + "            parts = [pt.strip() for pt in k.split('+') if pt.strip()]\n"
            + "            title = pending_desc if pending_desc else k\n"
            + "            out.append({'line': key_line, 'keys': k, 'parts': parts, 'title': title, 'category': cur_cat})\n"
            + "        pending_desc = ''\n"
            + "    i += 1\n"
            + "print(json.dumps({'categories': cats, 'binds': out}))"
        ]
        onExited: function(code) {
            if (code === 0) {
                try {
                    let parsed = JSON.parse(keybindsOut.text.trim());
                    root.categories = parsed.categories || ["All"];
                    root.allBinds = parsed.binds || [];
                } catch (e) {}
            }
        }
        stdout: StdioCollector { id: keybindsOut }
    }

    AppGroup {
        title: "Keyboard Shortcuts"
        icon: "command"
        showDividers: false

        RowLayout {
            Layout.fillWidth: true
            spacing: Constants.sizeSm

            ThemedTextField {
                Layout.fillWidth: true
                placeholderText: "Search shortcuts (e.g. Terminal, Screenshot, SUPER + V)..."
                text: root.filterText
                onTextChanged: root.filterText = text
            }

            ThemedButton {
                text: "Overlay (SUPER+K)"
                onClicked: AppState.openWidget("minflair_keybinds")
            }

            ThemedButton {
                text: "Open File"
                onClicked: Quickshell.execDetached(["xdg-open", Quickshell.env("HOME") + "/.config/hypr/keybinds.lua"])
            }
        }

        // Category Filter Pills
        Flow {
            Layout.fillWidth: true
            spacing: 6

            Repeater {
                model: root.categories

                delegate: Rectangle {
                    readonly property bool isCatActive: modelData === root.selectedCategory

                    implicitWidth: catTxt.implicitWidth + 20
                    implicitHeight: 28
                    radius: 14
                    color: isCatActive
                        ? Theme.accent
                        : (catMouse.containsMouse ? Theme.bgSecondary : Theme.bgTertiary)
                    border.width: 1
                    border.color: isCatActive ? Theme.accent : Theme.border

                    ThemedText {
                        id: catTxt

                        anchors.centerIn: parent
                        text: modelData
                        customSize: Constants.sizeXs
                        font.weight: isCatActive ? Font.DemiBold : Font.Medium
                        color: isCatActive ? Theme.bg : Theme.fg
                    }

                    MouseArea {
                        id: catMouse

                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.selectedCategory = modelData
                    }
                }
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
            spacing: 6
            visible: root.filteredBinds.length > 0

            Repeater {
                model: root.filteredBinds

                delegate: Rectangle {
                    readonly property bool isRecording: root.recordingLine === modelData.line

                    Layout.fillWidth: true
                    Layout.preferredHeight: 56
                    radius: 12
                    color: isRecording
                        ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.14)
                        : (rowMouse.containsMouse ? Theme.bgSecondary : Theme.bgTertiary)
                    border.width: 1
                    border.color: isRecording ? Theme.accent : Theme.border

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: Constants.sizeMd
                        anchors.rightMargin: Constants.sizeSm
                        spacing: Constants.sizeMd

                        // Left: Human-readable title + category
                        ColumnLayout {
                            Layout.fillWidth: true
                            Layout.alignment: Qt.AlignVCenter
                            spacing: 2

                            ThemedText {
                                text: modelData.title
                                customSize: Constants.sizeMd
                                font.weight: Font.Medium
                                color: Theme.fg
                                elide: Text.ElideRight
                                Layout.fillWidth: true
                            }

                            ThemedText {
                                text: isRecording ? "Press new key combination now (Esc to cancel)..." : modelData.category
                                customSize: Constants.sizeXs
                                color: isRecording ? Theme.accent : Theme.muted
                                font.weight: isRecording ? Font.Medium : Font.Normal
                            }
                        }

                        // Middle: Individual Keycap Badges
                        RowLayout {
                            visible: !isRecording
                            spacing: 4
                            Layout.alignment: Qt.AlignVCenter

                            Repeater {
                                model: modelData.parts

                                delegate: RowLayout {
                                    spacing: 4

                                    ThemedText {
                                        visible: index > 0
                                        text: "+"
                                        customSize: Constants.sizeXs
                                        color: Theme.muted
                                    }

                                    Rectangle {
                                        implicitWidth: capTxt.implicitWidth + 14
                                        implicitHeight: 26
                                        radius: 6
                                        color: Theme.bgSecondary
                                        border.width: 1
                                        border.color: Theme.border

                                        ThemedText {
                                            id: capTxt

                                            anchors.centerIn: parent
                                            text: modelData
                                            customSize: Constants.sizeXs
                                            font.bold: true
                                            color: Theme.fg
                                        }
                                    }
                                }
                            }
                        }

                        // Right: Edit / Cancel button
                        ThemedButton {
                            text: isRecording ? "Cancel" : "Edit"
                            onClicked: {
                                if (isRecording) {
                                    root.recordingLine = -1;
                                } else {
                                    root.recordingLine = modelData.line;
                                    keyCaptureItem.forceActiveFocus();
                                }
                            }
                        }
                    }

                    MouseArea {
                        id: rowMouse

                        anchors.fill: parent
                        hoverEnabled: true
                        acceptedButtons: Qt.NoButton
                    }
                }
            }
        }
    }
}
