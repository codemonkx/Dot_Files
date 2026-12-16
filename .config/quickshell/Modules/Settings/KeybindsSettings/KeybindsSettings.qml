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

    readonly property var groupedBinds: {
        let q = filterText.trim().toLowerCase();
        let cat = selectedCategory;
        let groupsMap = {};
        let groupOrder = [];

        for (let i = 0; i < allBinds.length; i++) {
            let b = allBinds[i];
            if (cat !== "All" && b.category !== cat)
                continue;
            if (q !== ""
                && b.keys.toLowerCase().indexOf(q) === -1
                && b.title.toLowerCase().indexOf(q) === -1
                && b.category.toLowerCase().indexOf(q) === -1)
                continue;
            if (!groupsMap[b.category]) {
                groupsMap[b.category] = [];
                groupOrder.push(b.category);
            }
            groupsMap[b.category].push(b);
        }

        let result = [];
        for (let j = 0; j < groupOrder.length; j++) {
            let name = groupOrder[j];
            result.push({
                "category": name,
                "items": groupsMap[name]
            });
        }
        return result;
    }

    function categoryIcon(cat) {
        let c = cat.toLowerCase();
        if (c.indexOf("app") !== -1) return "apps";
        if (c.indexOf("window") !== -1) return "monitor";
        if (c.indexOf("volume") !== -1) return "volume";
        if (c.indexOf("bright") !== -1) return "sun";
        if (c.indexOf("media") !== -1) return "music";
        if (c.indexOf("tool") !== -1) return "sliders";
        return "keyboard";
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
        if (k === Qt.Key_Shift || k === Qt.Key_Control || k === Qt.Key_Alt
            || k === Qt.Key_Meta || k === Qt.Key_Super_L || k === Qt.Key_Super_R
            || k === Qt.Key_AltGr || k === Qt.Key_CapsLock)
            return null;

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
            + "def humanize(act):\n"
            + "    dirs = {'l': 'Left', 'r': 'Right', 'u': 'Up', 'd': 'Down'}\n"
            + "    m = re.search(r'direction\\s*=\\s*\"([lrud])\"', act)\n"
            + "    d = dirs.get(m.group(1), '') if m else ''\n"
            + "    mw = re.search(r'workspace\\s*=\\s*\"?([+\\-e0-9]+)\"?', act)\n"
            + "    w = mw.group(1) if mw else ''\n"
            + "    if 'hl.dsp.focus' in act and w:\n"
            + "        if w == '+1': return 'Next Workspace'\n"
            + "        if w == '-1': return 'Previous Workspace'\n"
            + "        if w == 'e+1': return 'Next Active Workspace (Scroll)'\n"
            + "        if w == 'e-1': return 'Previous Active Workspace (Scroll)'\n"
            + "        return 'Switch to Workspace ' + w\n"
            + "    if 'window.move' in act and w:\n"
            + "        return 'Move Window to Workspace ' + w\n"
            + "    if 'hl.dsp.focus' in act and d: return 'Focus Window ' + d\n"
            + "    if 'window.move' in act and d: return 'Move Window ' + d\n"
            + "    if 'window.swap' in act and d: return 'Swap Window ' + d\n"
            + "    if 'window.resize' in act:\n"
            + "        if 'x = -' in act: return 'Resize Window Left'\n"
            + "        if 'x = ' in act and 'x = 0' not in act: return 'Resize Window Right'\n"
            + "        if 'y = -' in act: return 'Resize Window Up'\n"
            + "        return 'Resize Window Down'\n"
            + "    if 'touchpad.sh on' in act: return 'Enable Touchpad'\n"
            + "    if 'touchpad.sh off' in act: return 'Disable Touchpad'\n"
            + "    if 'touchpad.sh toggle' in act: return 'Toggle Touchpad'\n"
            + "    if 'powerMenu' in act: return 'Toggle Power Menu'\n"
            + "    if 'brightnessctl' in act:\n"
            + "        return 'Brightness Down' if '10%-' in act else 'Brightness Up'\n"
            + "    return ''\n"
            + "p = pathlib.Path.home() / '.config/hypr/keybinds.lua'\n"
            + "lines = p.read_text().splitlines() if p.exists() else []\n"
            + "out = []\n"
            + "cur_cat = 'General'\n"
            + "pending_desc = ''\n"
            + "i = 0\n"
            + "while i < len(lines):\n"
            + "    s = lines[i].strip()\n"
            + "    if s.startswith('-- ##'):\n"
            + "        cur_cat = s[5:].strip()\n"
            + "        i += 1; continue\n"
            + "    if s.startswith('-- #'):\n"
            + "        pending_desc = s[4:].strip()\n"
            + "        i += 1; continue\n"
            + "    if s.startswith('hl.bind('):\n"
            + "        key_line = i\n"
            + "        m = re.match(r'^hl\\.bind\\((.+?),\\s*(.+)$', s)\n"
            + "        if m:\n"
            + "            k_expr, act_expr = m.group(1), m.group(2)\n"
            + "        else:\n"
            + "            if i + 1 < len(lines):\n"
            + "                key_line = i + 1\n"
            + "                k_expr = lines[i + 1].strip().rstrip(',')\n"
            + "                act_expr = ' '.join(lines[i+2:i+5])\n"
            + "            else:\n"
            + "                k_expr, act_expr = '', ''\n"
            + "        k = k_expr.replace('mainMod ..', 'SUPER').replace('mainMod', 'SUPER').replace('\"', '').replace('..', '').strip()\n"
            + "        k = re.sub(r'\\s*\\+\\s*', ' + ', k)\n"
            + "        k = re.sub(r'\\s+', ' ', k)\n"
            + "        if k and 'mouse:' not in k and 'workspace' not in k_expr.lower():\n"
            + "            parts = [pt.strip() for pt in k.split('+') if pt.strip()]\n"
            + "            title = pending_desc if pending_desc else (humanize(act_expr) or k)\n"
            + "            out.append({'line': key_line, 'keys': k, 'parts': parts, 'title': title, 'category': cur_cat})\n"
            + "        pending_desc = ''\n"
            + "    i += 1\n"
            + "cats = ['All']\n"
            + "for b in out:\n"
            + "    if b['category'] not in cats:\n"
            + "        cats.append(b['category'])\n"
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

    // Search, Filter & Quick Actions Bar
    AppGroup {
        title: "Shortcut Filter"
        icon: "keyboard"

        RowLayout {
            Layout.fillWidth: true
            spacing: Constants.sizeSm

            ThemedTextField {
                Layout.fillWidth: true
                placeholderText: "Search by action or key (e.g. Terminal, Screenshot, SUPER + V)..."
                text: root.filterText
                onTextChanged: root.filterText = text
            }

            ThemedButton {
                text: "Overlay"
                onClicked: AppState.openWidget("minflair_keybinds")
            }

            ThemedButton {
                text: "Edit File"
                onClicked: Quickshell.execDetached(["xdg-open", Quickshell.env("HOME") + "/.config/hypr/keybinds.lua"])
            }
        }

        ThemedSelect {
            label: "Category"
            description: root.allBinds.length + " shortcuts configured in keybinds.lua"
            comboWidth: 220
            model: root.categories
            currentIndex: {
                let idx = model.indexOf(root.selectedCategory);
                return idx !== -1 ? idx : 0;
            }
            onActivated: (index) => {
                if (index >= 0 && index < model.length)
                    root.selectedCategory = model[index];
            }
        }
    }

    ThemedText {
        visible: root.groupedBinds.length === 0
        text: root.allBinds.length === 0 ? "Loading keybinds..." : "No matching shortcuts found."
        customSize: Constants.sizeSm
        color: Theme.muted
        horizontalAlignment: Text.AlignHCenter
        Layout.fillWidth: true
    }

    // Grouped Shortcut Cards (one AppGroup per category, matching Settings style)
    Repeater {
        model: root.groupedBinds

        delegate: AppGroup {
            title: modelData.category
            icon: root.categoryIcon(modelData.category)

            Repeater {
                model: modelData.items

                delegate: Item {
                    readonly property bool isRecording: root.recordingLine === modelData.line

                    Layout.fillWidth: true
                    Layout.preferredHeight: 46

                    RowLayout {
                        anchors.fill: parent
                        spacing: Constants.sizeMd

                        ThemedText {
                            text: modelData.title
                            customSize: Constants.sizeMd
                            font.weight: Font.Medium
                            color: isRecording ? Theme.accent : Theme.fg
                            elide: Text.ElideRight
                            Layout.fillWidth: true
                        }

                        // Recording state pill
                        Rectangle {
                            visible: isRecording
                            implicitWidth: recLbl.implicitWidth + 24
                            implicitHeight: 30
                            radius: 8
                            color: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.16)
                            border.width: 1
                            border.color: Theme.accent
                            Layout.alignment: Qt.AlignVCenter

                            ThemedText {
                                id: recLbl

                                anchors.centerIn: parent
                                text: "Press keys... (Esc to cancel)"
                                customSize: Constants.sizeXs
                                font.weight: Font.DemiBold
                                color: Theme.accent
                            }
                        }

                        // Clickable keycap combination
                        Rectangle {
                            visible: !isRecording
                            implicitWidth: capsRow.implicitWidth + 12
                            implicitHeight: 30
                            radius: 8
                            color: capsMouse.containsMouse
                                ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.12)
                                : "transparent"
                            border.width: capsMouse.containsMouse ? 1 : 0
                            border.color: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.4)
                            Layout.alignment: Qt.AlignVCenter

                            RowLayout {
                                id: capsRow

                                anchors.centerIn: parent
                                spacing: 4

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
                                            implicitHeight: 24
                                            radius: 6
                                            color: Theme.bgTertiary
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

                            MouseArea {
                                id: capsMouse

                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    root.recordingLine = modelData.line;
                                    keyCaptureItem.forceActiveFocus();
                                }
                            }
                        }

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
                }
            }
        }
    }
}
