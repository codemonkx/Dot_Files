import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import qs.Core
import qs.Core.Components

Item {
    id: root

    property bool active: false
    property int cpuRpm: 0
    property int gpuRpm: 0
    property string fanMode: "balanced"
    property int kbdBrightness: 2
    property int rgbMode: 0
    property int rgbR: 122
    property int rgbG: 162
    property int rgbB: 247
    property int rgbSpeed: 1
    property bool musicSync: false
    readonly property real contentTotalHeight: contentCol.implicitHeight

    readonly property string _scriptPath: Quickshell.env("HOME") + "/.config/quickshell/Modules/ControlCenter/scripts/fan_rgb.py"
    readonly property var colorPresets: [
        { "name": "Red",    "r": 255, "g": 59,  "b": 48  },
        { "name": "Orange", "r": 255, "g": 149, "b": 0   },
        { "name": "Yellow", "r": 255, "g": 214, "b": 10  },
        { "name": "Green",  "r": 52,  "g": 199, "b": 89  },
        { "name": "Cyan",   "r": 50,  "g": 215, "b": 235 },
        { "name": "Blue",   "r": 64,  "g": 156, "b": 255 },
        { "name": "Purple", "r": 175, "g": 82,  "b": 222 },
        { "name": "White",  "r": 255, "g": 255, "b": 255 }
    ]
    readonly property var effectsList: [
        { "id": 0,  "label": "Static" },
        { "id": 1,  "label": "Breathing" },
        { "id": 2,  "label": "Cycle" },
        { "id": 10, "label": "Pulse" }
    ]
    readonly property var fanOptions: [
        { "id": "quiet",    "label": "Quiet" },
        { "id": "balanced", "label": "Balanced" },
        { "id": "turbo",    "label": "Turbo" }
    ]
    readonly property var brightnessOptions: [
        { "val": 0, "label": "Off" },
        { "val": 1, "label": "Low" },
        { "val": 2, "label": "Med" },
        { "val": 3, "label": "High" }
    ]
    readonly property var speedOptions: [
        { "val": 0, "label": "Slow" },
        { "val": 1, "label": "Med" },
        { "val": 2, "label": "Fast" }
    ]

    readonly property int fanIndex: {
        for (let i = 0; i < fanOptions.length; i++) {
            if (fanOptions[i].id === fanMode)
                return i;
        }
        return 1;
    }
    readonly property int effectIndex: {
        for (let i = 0; i < effectsList.length; i++) {
            if (effectsList[i].id === rgbMode)
                return i;
        }
        return 0;
    }

    function refresh() {
        runAction(["status"]);
    }

    function runAction(args) {
        cmdProc.running = false;
        cmdProc.command = ["python3", root._scriptPath].concat(args);
        cmdProc.running = true;
    }

    function applyColor(r, g, b) {
        root.rgbR = r;
        root.rgbG = g;
        root.rgbB = b;
        runAction(["color", String(r), String(g), String(b)]);
    }

    function applyRgb(mode, r, g, b, speed) {
        root.rgbMode = mode;
        root.rgbR = r;
        root.rgbG = g;
        root.rgbB = b;
        root.rgbSpeed = speed;
        runAction(["rgb", String(mode), String(r), String(g), String(b), String(speed)]);
    }

    onActiveChanged: {
        if (active)
            refresh();
    }

    Component.onCompleted: refresh()

    Timer {
        interval: 2000
        repeat: true
        running: root.active
        onTriggered: root.refresh()
    }

    Process {
        id: cmdProc

        onExited: function(code) {
            if (code === 0) {
                try {
                    let d = JSON.parse(cmdOut.text.trim());
                    root.cpuRpm = d.cpuRpm || 0;
                    root.gpuRpm = d.gpuRpm || 0;
                    root.fanMode = d.fanMode || "balanced";
                    root.kbdBrightness = d.brightness !== undefined ? d.brightness : 2;
                    root.rgbMode = d.mode !== undefined ? d.mode : 0;
                    root.rgbR = d.r !== undefined ? d.r : 122;
                    root.rgbG = d.g !== undefined ? d.g : 162;
                    root.rgbB = d.b !== undefined ? d.b : 247;
                    root.rgbSpeed = d.speed !== undefined ? d.speed : 1;
                    root.musicSync = d.musicSync === true;
                } catch (e) {}
            }
        }

        stdout: StdioCollector { id: cmdOut }
    }

    Flickable {
        anchors.fill: parent
        clip: true
        contentWidth: width
        contentHeight: contentCol.implicitHeight
        boundsBehavior: Flickable.StopAtBounds

        ColumnLayout {
            id: contentCol

            width: parent.width
            spacing: 10

            // Fan Speed Tonal Card
            Rectangle {
                Layout.fillWidth: true
                implicitHeight: fanCol.implicitHeight + 24
                radius: 22
                color: Theme.bgSecondary
                border.width: 1
                border.color: Qt.rgba(Theme.fg.r, Theme.fg.g, Theme.fg.b, 0.06)

                ColumnLayout {
                    id: fanCol

                    anchors.fill: parent
                    anchors.margins: 12
                    spacing: 10

                    RowLayout {
                        Layout.fillWidth: true
                        Layout.leftMargin: 2
                        Layout.rightMargin: 2

                        ThemedText {
                            text: "Fan Speed"
                            customSize: Constants.sizeMd
                            font.bold: true
                            color: Theme.fg
                            Layout.fillWidth: true
                        }

                        ThemedText {
                            text: "CPU " + root.cpuRpm + "  •  GPU " + root.gpuRpm + " RPM"
                            customSize: Constants.sizeSm
                            color: Qt.rgba(Theme.fg.r, Theme.fg.g, Theme.fg.b, 0.72)
                            font.weight: Font.Medium
                        }
                    }

                    // Material 3 Segmented Pill Bar with Sliding Active Pill
                    Rectangle {
                        Layout.fillWidth: true
                        implicitHeight: 38
                        radius: 19
                        color: Theme.bg
                        border.width: 1
                        border.color: Qt.rgba(Theme.fg.r, Theme.fg.g, Theme.fg.b, 0.06)

                        Item {
                            id: fanTrack

                            readonly property real segGap: 3
                            readonly property real segW: (width - segGap * 2) / 3

                            anchors.fill: parent
                            anchors.margins: 3

                            Rectangle {
                                x: root.fanIndex * (fanTrack.segW + fanTrack.segGap)
                                width: Math.max(0, fanTrack.segW)
                                height: fanTrack.height
                                radius: 16
                                color: Theme.accent

                                Behavior on x {
                                    NumberAnimation { duration: 220; easing.type: Easing.OutCubic }
                                }
                            }

                            RowLayout {
                                anchors.fill: parent
                                spacing: fanTrack.segGap

                                Repeater {
                                    model: root.fanOptions

                                    delegate: Item {
                                        readonly property bool isCurrent: root.fanMode === modelData.id

                                        Layout.preferredWidth: 1
                                        Layout.fillWidth: true
                                        Layout.fillHeight: true

                                        ThemedText {
                                            anchors.centerIn: parent
                                            text: modelData.label
                                            customSize: Constants.sizeSm
                                            font.weight: isCurrent ? Font.Bold : Font.Medium
                                            color: isCurrent ? Theme.bg : (fanMouse.containsMouse ? Theme.fg : Qt.rgba(Theme.fg.r, Theme.fg.g, Theme.fg.b, 0.70))

                                            Behavior on color {
                                                ColorAnimation { duration: 160 }
                                            }
                                        }

                                        MouseArea {
                                            id: fanMouse

                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: {
                                                root.fanMode = modelData.id;
                                                root.runAction(["fan", modelData.id]);
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // RGB Keyboard Tonal Card
            Rectangle {
                Layout.fillWidth: true
                implicitHeight: rgbCol.implicitHeight + 24
                radius: 22
                color: Theme.bgSecondary
                border.width: 1
                border.color: Qt.rgba(Theme.fg.r, Theme.fg.g, Theme.fg.b, 0.06)

                ColumnLayout {
                    id: rgbCol

                    anchors.fill: parent
                    anchors.margins: 12
                    spacing: 12

                    RowLayout {
                        Layout.fillWidth: true
                        Layout.leftMargin: 2

                        ThemedText {
                            text: "RGB Keyboard"
                            customSize: Constants.sizeMd
                            font.bold: true
                            color: Theme.fg
                            Layout.fillWidth: true
                        }

                        // Match Theme Pill Button
                        Rectangle {
                            implicitWidth: themeRow.implicitWidth + 18
                            implicitHeight: 28
                            radius: 14
                            color: tMouse.containsMouse
                                ? Qt.rgba(Theme.fg.r, Theme.fg.g, Theme.fg.b, 0.14)
                                : Theme.bg
                            border.width: 1
                            border.color: Qt.rgba(Theme.fg.r, Theme.fg.g, Theme.fg.b, 0.12)

                            RowLayout {
                                id: themeRow

                                anchors.centerIn: parent
                                spacing: 6

                                Rectangle {
                                    width: 10
                                    height: 10
                                    radius: 5
                                    color: Qt.rgba(root.rgbR / 255, root.rgbG / 255, root.rgbB / 255, 1.0)
                                    border.width: 1
                                    border.color: Qt.rgba(Theme.fg.r, Theme.fg.g, Theme.fg.b, 0.25)
                                }

                                ThemedText {
                                    text: "Match Theme"
                                    customSize: 11
                                    font.weight: Font.DemiBold
                                    color: Theme.fg
                                }
                            }

                            MouseArea {
                                id: tMouse

                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.applyColor(
                                    Math.round(Theme.accent.r * 255),
                                    Math.round(Theme.accent.g * 255),
                                    Math.round(Theme.accent.b * 255)
                                )
                            }
                        }
                    }

                    // Brightness Segmented Pill
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 6

                        ThemedText {
                            text: "Brightness"
                            customSize: 11
                            color: Qt.rgba(Theme.fg.r, Theme.fg.g, Theme.fg.b, 0.72)
                            font.weight: Font.Medium
                            Layout.leftMargin: 2
                        }

                        Rectangle {
                            Layout.fillWidth: true
                            implicitHeight: 36
                            radius: 18
                            color: Theme.bg
                            border.width: 1
                            border.color: Qt.rgba(Theme.fg.r, Theme.fg.g, Theme.fg.b, 0.06)

                            Item {
                                id: brightTrack

                                readonly property real segGap: 3
                                readonly property real segW: (width - segGap * 3) / 4

                                anchors.fill: parent
                                anchors.margins: 3

                                Rectangle {
                                    x: Math.max(0, Math.min(3, root.kbdBrightness)) * (brightTrack.segW + brightTrack.segGap)
                                    width: Math.max(0, brightTrack.segW)
                                    height: brightTrack.height
                                    radius: 15
                                    color: Theme.accent

                                    Behavior on x {
                                        NumberAnimation { duration: 220; easing.type: Easing.OutCubic }
                                    }
                                }

                                RowLayout {
                                    anchors.fill: parent
                                    spacing: brightTrack.segGap

                                    Repeater {
                                        model: root.brightnessOptions

                                        delegate: Item {
                                            readonly property bool isCur: root.kbdBrightness === modelData.val

                                            Layout.preferredWidth: 1
                                            Layout.fillWidth: true
                                            Layout.fillHeight: true

                                            ThemedText {
                                                anchors.centerIn: parent
                                                text: modelData.label
                                                customSize: Constants.sizeSm
                                                font.weight: isCur ? Font.Bold : Font.Medium
                                                color: isCur ? Theme.bg : (bMouse.containsMouse ? Theme.fg : Qt.rgba(Theme.fg.r, Theme.fg.g, Theme.fg.b, 0.70))

                                                Behavior on color {
                                                    ColorAnimation { duration: 160 }
                                                }
                                            }

                                            MouseArea {
                                                id: bMouse

                                                anchors.fill: parent
                                                hoverEnabled: true
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: {
                                                    root.kbdBrightness = modelData.val;
                                                    root.runAction(["brightness", String(modelData.val)]);
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // Color Swatches
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 6

                        ThemedText {
                            text: "Color"
                            customSize: 11
                            color: Qt.rgba(Theme.fg.r, Theme.fg.g, Theme.fg.b, 0.72)
                            font.weight: Font.Medium
                            Layout.leftMargin: 2
                        }

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 6

                            Repeater {
                                model: root.colorPresets

                                delegate: Item {
                                    readonly property bool isSelected: Math.abs(root.rgbR - modelData.r) < 6
                                        && Math.abs(root.rgbG - modelData.g) < 6
                                        && Math.abs(root.rgbB - modelData.b) < 6

                                    Layout.fillWidth: true
                                    implicitHeight: 34

                                    Rectangle {
                                        anchors.centerIn: parent
                                        width: 28
                                        height: 28
                                        radius: 14
                                        color: Qt.rgba(modelData.r / 255, modelData.g / 255, modelData.b / 255, 1.0)
                                        border.width: isSelected ? 2 : 1
                                        border.color: isSelected ? Theme.fg : Qt.rgba(Theme.fg.r, Theme.fg.g, Theme.fg.b, 0.25)
                                        scale: isSelected ? 1.12 : (cMouse.containsMouse ? 1.08 : 1.0)

                                        Behavior on scale {
                                            NumberAnimation { duration: 150; easing.type: Easing.OutQuad }
                                        }
                                    }

                                    MouseArea {
                                        id: cMouse

                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: root.applyColor(modelData.r, modelData.g, modelData.b)
                                    }
                                }
                            }
                        }
                    }

                    // Lighting Effects Segmented Pill
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 8

                        ThemedText {
                            text: "Effect"
                            customSize: 11
                            color: Qt.rgba(Theme.fg.r, Theme.fg.g, Theme.fg.b, 0.72)
                            font.weight: Font.Medium
                            Layout.leftMargin: 2
                        }

                        Rectangle {
                            Layout.fillWidth: true
                            implicitHeight: 36
                            radius: 18
                            color: Theme.bg
                            border.width: 1
                            border.color: Qt.rgba(Theme.fg.r, Theme.fg.g, Theme.fg.b, 0.06)

                            Item {
                                id: effectTrack

                                readonly property real segGap: 3
                                readonly property real segW: (width - segGap * 3) / 4

                                anchors.fill: parent
                                anchors.margins: 3

                                Rectangle {
                                    visible: !root.musicSync
                                    x: root.effectIndex * (effectTrack.segW + effectTrack.segGap)
                                    width: Math.max(0, effectTrack.segW)
                                    height: effectTrack.height
                                    radius: 15
                                    color: Theme.accent

                                    Behavior on x {
                                        NumberAnimation { duration: 220; easing.type: Easing.OutCubic }
                                    }
                                }

                                RowLayout {
                                    anchors.fill: parent
                                    spacing: effectTrack.segGap

                                    Repeater {
                                        model: root.effectsList

                                        delegate: Item {
                                            readonly property bool isCur: !root.musicSync && root.rgbMode === modelData.id

                                            Layout.preferredWidth: 1
                                            Layout.fillWidth: true
                                            Layout.fillHeight: true

                                            ThemedText {
                                                anchors.centerIn: parent
                                                text: modelData.label
                                                customSize: Constants.sizeSm
                                                font.weight: isCur ? Font.Bold : Font.Medium
                                                color: isCur ? Theme.bg : (eMouse.containsMouse ? Theme.fg : Qt.rgba(Theme.fg.r, Theme.fg.g, Theme.fg.b, 0.70))

                                                Behavior on color {
                                                    ColorAnimation { duration: 160 }
                                                }
                                            }

                                            MouseArea {
                                                id: eMouse

                                                anchors.fill: parent
                                                hoverEnabled: true
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: {
                                                    root.musicSync = false;
                                                    root.applyRgb(modelData.id, root.rgbR, root.rgbG, root.rgbB, root.rgbSpeed);
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }

                        // Speed row (shown for animated effects)
                        Rectangle {
                            visible: !root.musicSync && root.rgbMode !== 0
                            Layout.fillWidth: true
                            implicitHeight: 34
                            radius: 17
                            color: Theme.bg
                            border.width: 1
                            border.color: Qt.rgba(Theme.fg.r, Theme.fg.g, Theme.fg.b, 0.06)

                            Item {
                                id: speedTrack

                                readonly property real segGap: 3
                                readonly property real segW: (width - segGap * 2) / 3

                                anchors.fill: parent
                                anchors.margins: 3

                                Rectangle {
                                    x: Math.max(0, Math.min(2, root.rgbSpeed)) * (speedTrack.segW + speedTrack.segGap)
                                    width: Math.max(0, speedTrack.segW)
                                    height: speedTrack.height
                                    radius: 14
                                    color: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.24)
                                    border.width: 1
                                    border.color: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.50)

                                    Behavior on x {
                                        NumberAnimation { duration: 220; easing.type: Easing.OutCubic }
                                    }
                                }

                                RowLayout {
                                    anchors.fill: parent
                                    spacing: speedTrack.segGap

                                    Repeater {
                                        model: root.speedOptions

                                        delegate: Item {
                                            readonly property bool isCur: root.rgbSpeed === modelData.val

                                            Layout.preferredWidth: 1
                                            Layout.fillWidth: true
                                            Layout.fillHeight: true

                                            ThemedText {
                                                anchors.centerIn: parent
                                                text: modelData.label
                                                customSize: 11
                                                font.weight: isCur ? Font.Bold : Font.Medium
                                                color: isCur ? Theme.accent : Qt.rgba(Theme.fg.r, Theme.fg.g, Theme.fg.b, 0.72)
                                            }

                                            MouseArea {
                                                anchors.fill: parent
                                                hoverEnabled: true
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: root.applyRgb(root.rgbMode, root.rgbR, root.rgbG, root.rgbB, modelData.val)
                                            }
                                        }
                                    }
                                }
                            }
                        }

                        // Music Sync Material You Pill Toggle
                        Rectangle {
                            Layout.fillWidth: true
                            implicitHeight: 46
                            radius: root.musicSync ? 18 : 23
                            color: root.musicSync
                                ? (musicMouse.containsMouse ? Qt.lighter(Theme.accent, 1.06) : Theme.accent)
                                : (musicMouse.containsMouse ? Theme.bgTertiary : Theme.bg)
                            border.width: root.musicSync ? 0 : 1
                            border.color: Qt.rgba(Theme.fg.r, Theme.fg.g, Theme.fg.b, 0.08)
                            scale: musicMouse.pressed ? 0.98 : 1

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 14
                                anchors.rightMargin: 14
                                spacing: 10

                                SvgIcon {
                                    flat: true
                                    icon: "music"
                                    iconSize: 16
                                    iconColor: root.musicSync ? Theme.bg : Theme.accent
                                }

                                ThemedText {
                                    text: "Music Sync (Audio Reactive)"
                                    customSize: Constants.sizeSm
                                    font.weight: Font.DemiBold
                                    color: root.musicSync ? Theme.bg : Theme.fg
                                    Layout.fillWidth: true
                                }

                                ThemedText {
                                    text: root.musicSync ? "On" : "Off"
                                    customSize: 11
                                    font.weight: Font.Bold
                                    color: root.musicSync ? Theme.bg : Qt.rgba(Theme.fg.r, Theme.fg.g, Theme.fg.b, 0.65)
                                }
                            }

                            MouseArea {
                                id: musicMouse

                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    let next = !root.musicSync;
                                    root.musicSync = next;
                                    root.runAction(["music", next ? "on" : "off"]);
                                }
                            }

                            Behavior on color {
                                ColorAnimation { duration: Constants.animFast }
                            }
                            Behavior on radius {
                                NumberAnimation { duration: Constants.animFast }
                            }
                            Behavior on scale {
                                NumberAnimation { duration: Constants.animFast; easing.type: Easing.OutQuad }
                            }
                        }
                    }
                }
            }
        }
    }
}
