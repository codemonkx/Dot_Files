import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import qs.Core
import qs.Core.Components
import qs.Core.Services
import qs.Modules.Settings.Components

Item {
    id: root

    property var allBinds: []
    property var categories: ["All"]
    property string selectedCategory: "All"
    property string filterText: ""
    property int recordingLine: -1
    property bool showAddForm: false
    property bool recordingNewKey: false
    property var newComboParts: []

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

    function addNewShortcut(title, cmdText, comboParts) {
        let luaExpr = "";
        if (comboParts.length > 0 && comboParts[0] === "SUPER") {
            let rest = comboParts.slice(1).join(" + ");
            luaExpr = rest !== "" ? ("mainMod .. \" + " + rest + "\"") : "mainMod";
        } else {
            luaExpr = "\"" + comboParts.join(" + ") + "\"";
        }
        root.showAddForm = false;
        root.recordingNewKey = false;
        root.newComboParts = [];
        addTitleField.text = "";
        addCmdField.text = "";

        updateBindProc.running = false;
        updateBindProc.command = [
            "python3", "-c",
            "import json, sys, pathlib\n"
            + "p = pathlib.Path.home() / '.config/hypr/keybinds.lua'\n"
            + "txt = p.read_text()\n"
            + "title = sys.argv[1].strip()\n"
            + "cmd = sys.argv[2].strip()\n"
            + "expr = sys.argv[3]\n"
            + "block = f'-- # {title}\\nhl.bind({expr}, hl.dsp.exec_cmd({json.dumps(cmd)}))\\n'\n"
            + "if '-- ## Custom Shortcuts' not in txt:\n"
            + "    if not txt.endswith('\\n'): txt += '\\n'\n"
            + "    txt += '\\n-- ## Custom Shortcuts\\n\\n'\n"
            + "txt += block\n"
            + "p.write_text(txt)\n",
            title,
            cmdText,
            luaExpr
        ];
        updateBindProc.running = true;
    }

    function deleteShortcut(lineNum) {
        updateBindProc.running = false;
        updateBindProc.command = [
            "python3", "-c",
            "import sys, pathlib\n"
            + "p = pathlib.Path.home() / '.config/hypr/keybinds.lua'\n"
            + "lines = p.read_text().splitlines(True)\n"
            + "idx = int(sys.argv[1])\n"
            + "if 0 <= idx < len(lines):\n"
            + "    del_start = idx - 1 if (idx > 0 and lines[idx - 1].strip().startswith('-- #')) else idx\n"
            + "    del lines[del_start:idx + 1]\n"
            + "    p.write_text(''.join(lines))\n",
            String(lineNum)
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

        focus: root.recordingLine !== -1 || root.recordingNewKey
        Keys.onPressed: (event) => {
            if (root.recordingLine === -1 && !root.recordingNewKey)
                return;
            event.accepted = true;
            let res = root.keyEventToCombo(event);
            if (res === "CANCEL") {
                root.recordingLine = -1;
                root.recordingNewKey = false;
            } else if (res !== null) {
                if (root.recordingNewKey) {
                    root.newComboParts = res;
                    root.recordingNewKey = false;
                } else {
                    root.applyNewKeybind(root.recordingLine, res);
                }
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
            + "            title = pending_desc if pending_desc else (humanize(act_expr) or k)\n"
            + "            out.append({'line': key_line, 'keys': k, 'title': title, 'category': cur_cat})\n"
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

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: Constants.size2Xl
        spacing: Constants.sizeLg

        // Centered max-width container matching AppContainer (880px)
        ColumnLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.maximumWidth: 880
            Layout.alignment: Qt.AlignHCenter
            spacing: Constants.sizeLg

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
                        text: root.showAddForm ? "Close" : "+ Add Shortcut"
                        onClicked: {
                            root.showAddForm = !root.showAddForm;
                            root.recordingNewKey = false;
                        }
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

                // Inline Add New Shortcut Form
                Rectangle {
                    visible: root.showAddForm
                    Layout.fillWidth: true
                    implicitHeight: addFormCol.implicitHeight + Constants.sizeLg * 2
                    radius: Constants.sizeSm
                    color: Theme.bgTertiary
                    border.width: 1
                    border.color: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.35)

                    ColumnLayout {
                        id: addFormCol

                        anchors.fill: parent
                        anchors.margins: Constants.sizeLg
                        spacing: Constants.sizeSm

                        ThemedText {
                            text: "New Custom Shortcut"
                            customSize: Constants.sizeMd
                            font.bold: true
                            color: Theme.fg
                        }

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: Constants.sizeSm

                            ThemedTextField {
                                id: addTitleField

                                Layout.fillWidth: true
                                placeholderText: "Name (e.g. Open Discord)"
                            }

                            ThemedTextField {
                                id: addCmdField

                                Layout.fillWidth: true
                                placeholderText: "Command (e.g. discord)"
                            }
                        }

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: Constants.sizeSm

                            Rectangle {
                                Layout.fillWidth: true
                                implicitHeight: 34
                                radius: 8
                                color: root.recordingNewKey
                                    ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.20)
                                    : Theme.bgSecondary
                                border.width: 1
                                border.color: root.recordingNewKey ? Theme.accent : Theme.border

                                ThemedText {
                                    anchors.centerIn: parent
                                    text: root.recordingNewKey
                                        ? "Press key combination now (Esc to cancel)..."
                                        : (root.newComboParts.length > 0 ? root.newComboParts.join(" + ") : "Click here and press key combination...")
                                    customSize: Constants.sizeSm
                                    font.bold: root.newComboParts.length > 0 || root.recordingNewKey
                                    color: root.recordingNewKey || root.newComboParts.length > 0 ? Theme.accent : Theme.muted
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        root.recordingLine = -1;
                                        root.recordingNewKey = true;
                                        keyCaptureItem.forceActiveFocus();
                                    }
                                }
                            }

                            ThemedButton {
                                text: "Add"
                                enabled: addTitleField.text.trim() !== ""
                                    && addCmdField.text.trim() !== ""
                                    && root.newComboParts.length > 0
                                onClicked: root.addNewShortcut(addTitleField.text, addCmdField.text, root.newComboParts)
                            }
                        }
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

            // Fast virtualized ListView for all shortcuts
            Rectangle {
                Layout.fillWidth: true
                Layout.fillHeight: true
                radius: Constants.sizeMd
                color: Theme.bgSecondary
                border.width: 1
                border.color: Theme.border
                clip: true

                ThemedText {
                    anchors.centerIn: parent
                    visible: root.filteredBinds.length === 0
                    text: root.allBinds.length === 0 ? "Loading keybinds..." : "No matching shortcuts found."
                    customSize: Constants.sizeMd
                    color: Theme.muted
                }

                ListView {
                    id: bindsListView

                    anchors.fill: parent
                    anchors.margins: Constants.sizeSm
                    clip: true
                    spacing: 4
                    boundsBehavior: Flickable.StopAtBounds
                    maximumFlickVelocity: 4000
                    flickDeceleration: 2500
                    cacheBuffer: 400
                    model: root.filteredBinds
                    visible: root.filteredBinds.length > 0

                    ScrollBar.vertical: ScrollBar {
                        policy: ScrollBar.AsNeeded
                    }

                    section.property: "category"
                    section.criteria: ViewSection.FullString
                    section.delegate: Item {
                        width: bindsListView.width
                        height: 36

                        ThemedText {
                            anchors.left: parent.left
                            anchors.leftMargin: Constants.sizeSm
                            anchors.verticalCenter: parent.verticalCenter
                            text: section.toUpperCase()
                            customSize: Constants.sizeXs
                            font.bold: true
                            font.letterSpacing: 1
                            color: Theme.accent
                        }
                    }

                    delegate: Rectangle {
                        readonly property bool isRecording: root.recordingLine === modelData.line

                        width: bindsListView.width - 10
                        height: 54
                        radius: 10
                        color: isRecording
                            ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.14)
                            : (rowHover.hovered ? Theme.bgTertiary : "transparent")
                        border.width: isRecording ? 1 : 0
                        border.color: Theme.accent

                        HoverHandler {
                            id: rowHover
                        }

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: Constants.sizeMd
                            anchors.rightMargin: Constants.sizeSm
                            spacing: Constants.sizeMd

                            ThemedText {
                                text: modelData.title
                                customSize: Constants.sizeMd
                                font.weight: Font.Medium
                                color: isRecording ? Theme.accent : Theme.fg
                                elide: Text.ElideRight
                                Layout.fillWidth: true
                            }

                            // Readable keycap pill (click to rebind)
                            Rectangle {
                                implicitWidth: keyText.implicitWidth + 24
                                implicitHeight: 32
                                radius: 8
                                color: isRecording
                                    ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.22)
                                    : (keyMouse.containsMouse ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.15) : Theme.bgTertiary)
                                border.width: 1
                                border.color: isRecording || keyMouse.containsMouse ? Theme.accent : Theme.border
                                Layout.alignment: Qt.AlignVCenter

                                ThemedText {
                                    id: keyText

                                    anchors.centerIn: parent
                                    text: isRecording ? "Press keys... (Esc to cancel)" : modelData.keys
                                    customSize: Constants.sizeSm
                                    font.bold: true
                                    color: isRecording ? Theme.accent : Theme.fg
                                }

                                MouseArea {
                                    id: keyMouse

                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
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

                            ThemedButton {
                                text: isRecording ? "Cancel" : "Edit"
                                onClicked: {
                                    if (isRecording) {
                                        root.recordingLine = -1;
                                    } else {
                                        root.recordingNewKey = false;
                                        root.recordingLine = modelData.line;
                                        keyCaptureItem.forceActiveFocus();
                                    }
                                }
                            }

                            ThemedButton {
                                text: "Delete"
                                visible: modelData.category === "Custom Shortcuts"
                                onClicked: root.deleteShortcut(modelData.line)
                            }
                        }
                    }
                }
            }
        }
    }
}
