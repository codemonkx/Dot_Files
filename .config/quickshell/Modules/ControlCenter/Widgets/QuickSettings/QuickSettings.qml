import "Components"
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Services.Pipewire
import qs.Core
import qs.Core.Components
import qs.Core.Services
import qs.Core.Windows
import qs.Modules.ControlCenter.Widgets.QuickSettings.Components

Item {
    id: root

    property bool quickSettingsOpen: false
    property var notificationService
    property int activePageIndex: 0
    property real extraExpandedHeight: 0
    property string expandedAudioTab: ""
    readonly property string activeOutputTitle: (audioOutputIndex >= 0 && audioOutputEntries[audioOutputIndex]) ? audioOutputEntries[audioOutputIndex].title : "Output"
    readonly property string activeMicTitle: (micInputIndex >= 0 && micInputEntries[micInputIndex]) ? micInputEntries[micInputIndex].title : "Default"
    // Microphone input selection: one entry per source/port pair, so the
    // internal mic and a plugged-in headset mic show up as separate choices.
    property var micInputEntries: []
    readonly property var micInputLabels: micInputEntries.map(function (entry) {
        return entry.title;
    })
    property int micInputIndex: -1
    property var audioOutputEntries: []
    readonly property var audioOutputLabels: audioOutputEntries.map(function (entry) {
        return entry.title;
    })
    property int audioOutputIndex: -1
    readonly property var appAudioStreams: {
        let out = [];
        let nodes = Pipewire.nodes ? Pipewire.nodes.values : null;
        if (!nodes)
            return out;

        for (let i = 0; i < nodes.length; i++) {
            let n = nodes[i];
            if (!n || !n.isStream || !n.audio)
                continue;

            let mclass = (n.properties && n.properties["media.class"]) ? String(n.properties["media.class"]) : "";
            if (mclass !== "" && mclass.indexOf("Input") !== -1)
                continue;

            out.push(n);
        }
        return out;
    }

    // Track stream nodes without reading n.properties/n.audio inside the tracker
    // binding, avoiding a bind/unbind loop when PipeWire enumerates node props.
    PwObjectTracker {
        objects: {
            if (!root.quickSettingsOpen || root.expandedAudioTab !== "output" || !Pipewire.nodes || !Pipewire.nodes.values)
                return [];

            let out = [];
            let vals = Pipewire.nodes.values;
            for (let i = 0; i < vals.length; i++) {
                let n = vals[i];
                if (n && n.isStream)
                    out.push(n);
            }
            return out;
        }
    }

    function refreshAudioOutputs() {
        audioOutputsProc.running = true;
    }

    function applyAudioOutputs(textStr) {
        if (!textStr)
            return;

        let defSection = textStr.indexOf("===DEFAULT===");
        let sinkSection = textStr.indexOf("===SINKS===");
        if (defSection === -1 || sinkSection === -1)
            return;

        let defSink = textStr.substring(defSection + 13, sinkSection).trim();
        let jsonStr = textStr.substring(sinkSection + 11).trim();
        let raw;
        try {
            raw = JSON.parse(jsonStr);
        } catch (e) {
            console.log("audio output parse error:", e);
            return;
        }

        let entries = [];
        for (let i = 0; i < raw.length; i++) {
            let s = raw[i];
            let name = s.name || "";
            let desc = s.description || name;
            let activePort = s.active_port || "";
            let ports = s.ports || [];
            let isDefaultSink = (name === defSink);

            if (ports.length > 1) {
                for (let j = 0; j < ports.length; j++) {
                    let p = ports[j];
                    let pname = p.name || "";
                    let pdesc = p.description || pname;
                    let cur = isDefaultSink && pname === activePort;
                    let avail = p.availability !== "not available";
                    entries.push({
                        sinkName: name,
                        portName: pname,
                        title: pdesc,
                        subtitle: cur ? "Active" : (avail ? desc : "Not plugged in"),
                        isCurrent: cur,
                        available: avail
                    });
                }
            } else {
                entries.push({
                    sinkName: name,
                    portName: "",
                    title: desc,
                    subtitle: isDefaultSink ? "Active" : "Available",
                    isCurrent: isDefaultSink,
                    available: true
                });
            }
        }

        entries.sort((a, b) => ((b.isCurrent ? 1 : 0) - (a.isCurrent ? 1 : 0)) || ((b.available ? 1 : 0) - (a.available ? 1 : 0)));
        root.audioOutputEntries = entries;

        let idx = -1;
        for (let i = 0; i < entries.length; i++) {
            if (entries[i].isCurrent) {
                idx = i;
                break;
            }
        }
        root.audioOutputIndex = idx;
    }

    function selectAudioOutput(index) {
        if (index < 0 || index >= audioOutputEntries.length)
            return;

        let entry = audioOutputEntries[index];
        Quickshell.execDetached(["pactl", "set-default-sink", entry.sinkName]);
        if (entry.portName && entry.portName !== "")
            Quickshell.execDetached(["pactl", "set-sink-port", entry.sinkName, entry.portName]);

        outputRefreshTimer.restart();
    }

    function refreshMicInputs() {
        micInputsProc.running = true;
    }

    function applyMicInputs(textStr) {
        if (!textStr)
            return;

        let defSection = textStr.indexOf("===DEFAULT===");
        let srcSection = textStr.indexOf("===SOURCES===");
        if (defSection === -1 || srcSection === -1)
            return;

        let defSource = textStr.substring(defSection + 13, srcSection).trim();
        let jsonStr = textStr.substring(srcSection + 13).trim();
        let raw;
        try {
            raw = JSON.parse(jsonStr);
        } catch (e) {
            console.log("mic input parse error:", e);
            return;
        }

        let entries = [];
        for (let i = 0; i < raw.length; i++) {
            let s = raw[i];
            let name = s.name || "";
            if (s.monitor_source || name.indexOf(".monitor") !== -1)
                continue;

            let desc = s.description || name;
            let activePort = s.active_port || "";
            let ports = s.ports || [];
            let isDefaultSource = (name === defSource);

            if (ports.length > 1) {
                for (let j = 0; j < ports.length; j++) {
                    let p = ports[j];
                    let pname = p.name || "";
                    let pdesc = p.description || pname;
                    let cur = isDefaultSource && pname === activePort;
                    let avail = p.availability !== "not available";
                    entries.push({
                        sourceName: name,
                        portName: pname,
                        title: pdesc,
                        subtitle: cur ? "Active" : (avail ? desc : "Not plugged in"),
                        isCurrent: cur,
                        available: avail
                    });
                }
            } else {
                entries.push({
                    sourceName: name,
                    portName: "",
                    title: desc,
                    subtitle: isDefaultSource ? "Active" : "Available",
                    isCurrent: isDefaultSource,
                    available: true
                });
            }
        }

        entries.sort((a, b) => ((b.isCurrent ? 1 : 0) - (a.isCurrent ? 1 : 0)) || ((b.available ? 1 : 0) - (a.available ? 1 : 0)));
        root.micInputEntries = entries;

        let idx = -1;
        for (let i = 0; i < entries.length; i++) {
            if (entries[i].isCurrent) {
                idx = i;
                break;
            }
        }
        root.micInputIndex = idx;
    }

    function selectMicInput(index) {
        if (index < 0 || index >= micInputEntries.length)
            return;

        let entry = micInputEntries[index];
        Quickshell.execDetached(["pactl", "set-default-source", entry.sourceName]);
        if (entry.portName && entry.portName !== "")
            Quickshell.execDetached(["pactl", "set-source-port", entry.sourceName, entry.portName]);

        micRefreshTimer.restart();
    }

    Process {
        id: micInputsProc

        command: ["sh", "-c", "echo '===DEFAULT==='; pactl get-default-source 2>/dev/null; echo '===SOURCES==='; pactl -f json list sources 2>/dev/null"]
        stdout: StdioCollector {
            onStreamFinished: root.applyMicInputs(text)
        }

    }

    Process {
        id: audioOutputsProc

        command: ["sh", "-c", "echo '===DEFAULT==='; pactl get-default-sink 2>/dev/null; echo '===SINKS==='; pactl -f json list sinks 2>/dev/null"]
        stdout: StdioCollector {
            onStreamFinished: root.applyAudioOutputs(text)
        }

    }

    Timer {
        id: outputRefreshTimer

        interval: 350
        repeat: false
        onTriggered: root.refreshAudioOutputs()
    }

    Timer {
        id: micRefreshTimer

        interval: 350
        repeat: false
        onTriggered: root.refreshMicInputs()
    }

    Component.onCompleted: {
        refreshMicInputs();
        refreshAudioOutputs();
    }

    function resetView() {
        root.activePageIndex = 0;
        root.expandedAudioTab = "";
    }

    onQuickSettingsOpenChanged: {
        if (!quickSettingsOpen) {
            resetPageTimer.restart();
        } else {
            resetPageTimer.stop();
            root.resetView();
            root.refreshMicInputs();
            root.refreshAudioOutputs();
        }
    }
    implicitWidth: Math.max(376, mainPage.implicitWidth)
    implicitHeight: {
        if (activePageIndex === 0)
            return mainPage.implicitHeight;
        if (activePageIndex === 3)
            return fanHeaderRow.implicitHeight + fanRgbContainer.spacing + fanRgbPage.contentTotalHeight + 4;
        return Math.max(mainPage.implicitHeight + extraExpandedHeight, 520);
    }

    Timer {
        id: resetPageTimer

        interval: Math.round(300 * Constants.durationFactor)
        repeat: false
        onTriggered: {
            if (!root.quickSettingsOpen)
                root.resetView();

        }
    }

    Item {
        id: stackContainer

        anchors.fill: parent
        clip: true

        ColumnLayout {
            id: mainPage

            width: parent.width
            spacing: 10
            x: root.activePageIndex === 0 ? 0 : -parent.width

            // Hero Row: 2x2 Icon-Only Box (Game Mode, Night Light, Caffeine, DND) + Stacked Wi-Fi / Bluetooth
            RowLayout {
                id: topSplitRow

                Layout.fillWidth: true
                spacing: 10

                // 2x2 Icon-Only Bento Box (zero visible text)
                Rectangle {
                    id: quickModesBox

                    Layout.preferredWidth: 1
                    Layout.fillWidth: true
                    implicitHeight: 124
                    radius: 24
                    color: Theme.bgSecondary
                    border.width: 1
                    border.color: Qt.rgba(Theme.fg.r, Theme.fg.g, Theme.fg.b, 0.06)

                    GridLayout {
                        anchors.fill: parent
                        anchors.margins: 11
                        columns: 2
                        rowSpacing: 10
                        columnSpacing: 10

                        // Game Mode
                        Rectangle {
                            readonly property bool active: DisplayProfileService.gameModeActive

                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            radius: 23
                            color: active
                                ? (gameBoxMouse.containsMouse ? Qt.lighter(Theme.accent, 1.06) : Theme.accent)
                                : Qt.rgba(Theme.fg.r, Theme.fg.g, Theme.fg.b, gameBoxMouse.containsMouse ? 0.14 : 0.08)
                            border.width: active ? 0 : 1
                            border.color: Qt.rgba(Theme.fg.r, Theme.fg.g, Theme.fg.b, 0.06)
                            scale: gameBoxMouse.pressed ? 0.94 : 1

                            SvgIcon {
                                anchors.centerIn: parent
                                flat: true
                                icon: parent.active ? "gamepad-filled" : "gamepad"
                                iconSize: 19
                                iconColor: parent.active ? Theme.bg : Theme.fg
                            }

                            ToolTip.visible: gameBoxMouse.containsMouse
                            ToolTip.delay: 500
                            ToolTip.text: "Game Mode: " + (parent.active ? "On" : "Off")

                            MouseArea {
                                id: gameBoxMouse

                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    DisplayProfileService.autoActivatedByDaemon = false;
                                    DisplayProfileService.gameModeActive = !DisplayProfileService.gameModeActive;
                                }
                            }

                            Behavior on color {
                                ColorAnimation { duration: Constants.animFast }
                            }
                            Behavior on scale {
                                NumberAnimation { duration: Constants.animFast; easing.type: Easing.OutQuad }
                            }
                        }

                        // Night Light
                        Rectangle {
                            readonly property bool active: DisplayProfileService.nightLightActive

                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            radius: 23
                            color: active
                                ? (nightBoxMouse.containsMouse ? Qt.lighter(Theme.accent, 1.06) : Theme.accent)
                                : Qt.rgba(Theme.fg.r, Theme.fg.g, Theme.fg.b, nightBoxMouse.containsMouse ? 0.14 : 0.08)
                            border.width: active ? 0 : 1
                            border.color: Qt.rgba(Theme.fg.r, Theme.fg.g, Theme.fg.b, 0.06)
                            scale: nightBoxMouse.pressed ? 0.94 : 1

                            SvgIcon {
                                anchors.centerIn: parent
                                flat: true
                                icon: parent.active ? "moon-filled" : "moon"
                                iconSize: 19
                                iconColor: parent.active ? Theme.bg : Theme.fg
                            }

                            ToolTip.visible: nightBoxMouse.containsMouse
                            ToolTip.delay: 500
                            ToolTip.text: "Night Light: " + (parent.active ? "On" : "Off")

                            MouseArea {
                                id: nightBoxMouse

                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: DisplayProfileService.nightLightActive = !DisplayProfileService.nightLightActive
                            }

                            Behavior on color {
                                ColorAnimation { duration: Constants.animFast }
                            }
                            Behavior on scale {
                                NumberAnimation { duration: Constants.animFast; easing.type: Easing.OutQuad }
                            }
                        }

                        // Caffeine
                        Rectangle {
                            readonly property bool active: DisplayProfileService.caffeineActive

                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            radius: 23
                            color: active
                                ? (caffeineBoxMouse.containsMouse ? Qt.lighter(Theme.accent, 1.06) : Theme.accent)
                                : Qt.rgba(Theme.fg.r, Theme.fg.g, Theme.fg.b, caffeineBoxMouse.containsMouse ? 0.14 : 0.08)
                            border.width: active ? 0 : 1
                            border.color: Qt.rgba(Theme.fg.r, Theme.fg.g, Theme.fg.b, 0.06)
                            scale: caffeineBoxMouse.pressed ? 0.94 : 1

                            SvgIcon {
                                anchors.centerIn: parent
                                flat: true
                                icon: parent.active ? "coffee-filled" : "coffee"
                                iconSize: 19
                                iconColor: parent.active ? Theme.bg : Theme.fg
                            }

                            ToolTip.visible: caffeineBoxMouse.containsMouse
                            ToolTip.delay: 500
                            ToolTip.text: "Caffeine: " + (parent.active ? "On" : "Off")

                            MouseArea {
                                id: caffeineBoxMouse

                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: DisplayProfileService.caffeineActive = !DisplayProfileService.caffeineActive
                            }

                            Behavior on color {
                                ColorAnimation { duration: Constants.animFast }
                            }
                            Behavior on scale {
                                NumberAnimation { duration: Constants.animFast; easing.type: Easing.OutQuad }
                            }
                        }

                        // Do Not Disturb
                        Rectangle {
                            readonly property bool active: root.notificationService && root.notificationService.dndEnabled

                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            radius: 23
                            color: active
                                ? (dndBoxMouse.containsMouse ? Qt.lighter(Theme.accent, 1.06) : Theme.accent)
                                : Qt.rgba(Theme.fg.r, Theme.fg.g, Theme.fg.b, dndBoxMouse.containsMouse ? 0.14 : 0.08)
                            border.width: active ? 0 : 1
                            border.color: Qt.rgba(Theme.fg.r, Theme.fg.g, Theme.fg.b, 0.06)
                            scale: dndBoxMouse.pressed ? 0.94 : 1

                            SvgIcon {
                                anchors.centerIn: parent
                                flat: true
                                icon: parent.active ? "bell-off" : "bell"
                                iconSize: 19
                                iconColor: parent.active ? Theme.bg : Theme.fg
                            }

                            ToolTip.visible: dndBoxMouse.containsMouse
                            ToolTip.delay: 500
                            ToolTip.text: "Do Not Disturb: " + (parent.active ? "On" : "Off")

                            MouseArea {
                                id: dndBoxMouse

                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    if (root.notificationService)
                                        root.notificationService.dndEnabled = !root.notificationService.dndEnabled;
                                }
                            }

                            Behavior on color {
                                ColorAnimation { duration: Constants.animFast }
                            }
                            Behavior on scale {
                                NumberAnimation { duration: Constants.animFast; easing.type: Easing.OutQuad }
                            }
                        }
                    }
                }

                // Right Connectivity Stack (Wi-Fi + Bluetooth, matches 124px box height)
                ColumnLayout {
                    Layout.preferredWidth: 1
                    Layout.fillWidth: true
                    spacing: 8

                    WifiControl {
                        id: wifiControl

                        Layout.fillWidth: true
                        implicitHeight: 58
                        isVisible: root.quickSettingsOpen
                        expanded: root.activePageIndex === 1
                        onMenuClicked: {
                            if (isActive)
                                root.activePageIndex = 1;
                        }
                        onIsActiveChanged: {
                            if (!isActive && root.activePageIndex === 1)
                                root.activePageIndex = 0;
                        }
                    }

                    BluetoothControl {
                        id: btControl

                        Layout.fillWidth: true
                        implicitHeight: 58
                        isVisible: root.quickSettingsOpen
                        expanded: root.activePageIndex === 2
                        onMenuClicked: {
                            if (isActive)
                                root.activePageIndex = 2;
                        }
                        onIsActiveChanged: {
                            if (!isActive && root.activePageIndex === 2)
                                root.activePageIndex = 0;
                        }
                    }
                }
            }

            // Hardware Row: Fan & RGB + Charge Limit (aligned 2-col split)
            RowLayout {
                id: hwCaptureRow

                Layout.fillWidth: true
                spacing: 8

                Rectangle {
                    id: fanRgbTile

                    Layout.preferredWidth: 1
                    Layout.fillWidth: true
                    implicitHeight: 54
                    radius: 22
                    color: fanTileMouse.containsMouse ? Theme.bgTertiary : Theme.bgSecondary
                    border.width: 1
                    border.color: fanTileMouse.containsMouse
                        ? Qt.rgba(Theme.fg.r, Theme.fg.g, Theme.fg.b, 0.14)
                        : Qt.rgba(Theme.fg.r, Theme.fg.g, Theme.fg.b, 0.05)

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 11
                        anchors.rightMargin: 9
                        spacing: 6

                        SvgIcon {
                            flat: true
                            icon: "tune"
                            iconSize: 18
                            iconColor: fanTileMouse.containsMouse ? Theme.fg : Theme.muted
                            Layout.alignment: Qt.AlignVCenter
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            Layout.alignment: Qt.AlignVCenter
                            spacing: 0

                            ThemedText {
                                text: "Fan & RGB"
                                customSize: Constants.sizeSm
                                font.weight: Font.DemiBold
                                color: Theme.fg
                                elide: Text.ElideRight
                                Layout.fillWidth: true
                            }

                            ThemedText {
                                text: (fanRgbPage.fanMode.charAt(0).toUpperCase() + fanRgbPage.fanMode.slice(1))
                                    + " " + fanRgbPage.cpuRpm + " RPM"
                                customSize: 10
                                color: Theme.muted
                                elide: Text.ElideRight
                                Layout.fillWidth: true
                            }
                        }

                        Rectangle {
                            width: 9
                            height: 9
                            radius: 5
                            color: Qt.rgba(fanRgbPage.rgbR / 255, fanRgbPage.rgbG / 255, fanRgbPage.rgbB / 255, 1.0)
                        }

                        SvgIcon {
                            flat: true
                            icon: "chevron-right"
                            iconSize: 13
                            iconColor: Theme.muted
                        }
                    }

                    MouseArea {
                        id: fanTileMouse

                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.activePageIndex = 3
                    }
                }

                BatteryLimitControl {
                    id: batteryLimitBtn

                    Layout.preferredWidth: 1
                    Layout.fillWidth: true
                    implicitHeight: 54
                    isVisible: root.quickSettingsOpen
                }
            }

            // Clean Material Sliders (Brightness + Volume)
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 8

                BrightnessSlider {
                    Layout.fillWidth: true
                    implicitHeight: 36
                    isVisible: root.quickSettingsOpen
                }

                VolumeSlider {
                    id: volumeSlider

                    Layout.fillWidth: true
                    implicitHeight: 36
                }
            }

            // Side-by-Side Material Tiles: Audio Output | Microphone Input
            RowLayout {
                id: audioSplitRow

                Layout.fillWidth: true
                spacing: 8

                // Audio Output Tile
                Rectangle {
                    id: outTile

                    readonly property bool open: root.expandedAudioTab === "output"

                    Layout.preferredWidth: 1
                    Layout.fillWidth: true
                    implicitHeight: 56
                    radius: open ? 18 : 22
                    color: open
                        ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.22)
                        : (outTileMouse.containsMouse ? Theme.bgTertiary : Theme.bgSecondary)
                    border.width: 1
                    border.color: open
                        ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.65)
                        : (outTileMouse.containsMouse ? Qt.rgba(Theme.fg.r, Theme.fg.g, Theme.fg.b, 0.14) : Qt.rgba(Theme.fg.r, Theme.fg.g, Theme.fg.b, 0.05))
                    scale: outTileMouse.pressed ? 0.97 : 1

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 8
                        anchors.rightMargin: 8
                        spacing: 7

                        // Clickable Output Mute Circle
                        Rectangle {
                            width: 32
                            height: 32
                            radius: 16
                            color: volumeSlider.muted
                                ? Theme.accent
                                : (outIconMouse.containsMouse ? Theme.bg : Qt.rgba(Theme.fg.r, Theme.fg.g, Theme.fg.b, 0.09))
                            Layout.alignment: Qt.AlignVCenter

                            SvgIcon {
                                anchors.centerIn: parent
                                flat: true
                                icon: volumeSlider.muted ? "volume-off" : "volume"
                                iconSize: 15
                                iconColor: volumeSlider.muted ? Theme.bg : Theme.fg
                            }

                            ToolTip.visible: outIconMouse.containsMouse
                            ToolTip.delay: 450
                            ToolTip.text: volumeSlider.muted ? "Unmute Audio" : "Mute Audio"

                            MouseArea {
                                id: outIconMouse

                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: volumeSlider.iconClicked()
                            }
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            Layout.alignment: Qt.AlignVCenter
                            spacing: 1

                            ThemedText {
                                text: volumeSlider.muted ? "Out Muted" : "Output"
                                customSize: Constants.sizeSm
                                font.weight: Font.Bold
                                color: Theme.fg
                                elide: Text.ElideRight
                                Layout.fillWidth: true
                            }

                            ThemedText {
                                text: root.activeOutputTitle
                                customSize: 11
                                color: Qt.rgba(Theme.fg.r, Theme.fg.g, Theme.fg.b, 0.78)
                                elide: Text.ElideRight
                                Layout.fillWidth: true
                            }
                        }

                        SvgIcon {
                            flat: true
                            icon: "chevron-down"
                            iconSize: 13
                            iconColor: outTile.open ? Theme.accent : Qt.rgba(Theme.fg.r, Theme.fg.g, Theme.fg.b, 0.70)
                            rotation: outTile.open ? 180 : 0

                            Behavior on rotation {
                                NumberAnimation { duration: Constants.animFast }
                            }
                        }
                    }

                    MouseArea {
                        id: outTileMouse

                        anchors.left: parent.left
                        anchors.leftMargin: 42
                        anchors.right: parent.right
                        anchors.top: parent.top
                        anchors.bottom: parent.bottom
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (root.expandedAudioTab === "output") {
                                root.expandedAudioTab = "";
                            } else {
                                root.refreshAudioOutputs();
                                root.expandedAudioTab = "output";
                            }
                        }
                    }

                    Behavior on radius {
                        NumberAnimation { duration: Constants.animFast }
                    }
                    Behavior on scale {
                        NumberAnimation { duration: Constants.animFast; easing.type: Easing.OutQuad }
                    }
                }

                // Microphone Input Tile (Left icon = quick mute, Tile = mic level & input picker)
                Rectangle {
                    id: micTile

                    readonly property bool open: root.expandedAudioTab === "input"
                    readonly property bool isMuted: AudioService.micMuted

                    Layout.preferredWidth: 1
                    Layout.fillWidth: true
                    implicitHeight: 56
                    radius: (open || isMuted) ? 18 : 22
                    color: {
                        if (isMuted)
                            return micBodyMouse.containsMouse ? Qt.lighter(Theme.accent, 1.06) : Theme.accent;
                        if (open)
                            return Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.22);
                        return micBodyMouse.containsMouse ? Theme.bgTertiary : Theme.bgSecondary;
                    }
                    border.width: isMuted ? 0 : 1
                    border.color: open
                        ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.65)
                        : (micBodyMouse.containsMouse ? Qt.rgba(Theme.fg.r, Theme.fg.g, Theme.fg.b, 0.14) : Qt.rgba(Theme.fg.r, Theme.fg.g, Theme.fg.b, 0.05))
                    scale: (micBodyMouse.pressed || micIconMouse.pressed) ? 0.97 : 1

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 8
                        anchors.rightMargin: 8
                        spacing: 7

                        // Clickable Mic Mute Pill Badge
                        Rectangle {
                            width: 32
                            height: 32
                            radius: 16
                            color: micTile.isMuted
                                ? Qt.rgba(Theme.bg.r, Theme.bg.g, Theme.bg.b, 0.18)
                                : (micIconMouse.containsMouse ? Theme.bg : Qt.rgba(Theme.fg.r, Theme.fg.g, Theme.fg.b, 0.09))
                            Layout.alignment: Qt.AlignVCenter

                            SvgIcon {
                                anchors.centerIn: parent
                                flat: true
                                icon: micTile.isMuted ? "microphone-off" : "microphone"
                                iconSize: 15
                                iconColor: micTile.isMuted ? Theme.bg : Theme.fg
                            }

                            ToolTip.visible: micIconMouse.containsMouse
                            ToolTip.delay: 450
                            ToolTip.text: micTile.isMuted ? "Unmute Mic" : "Mute Mic"

                            MouseArea {
                                id: micIconMouse

                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: AudioService.setMicMuted(!AudioService.micMuted)
                            }
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            Layout.alignment: Qt.AlignVCenter
                            spacing: 1

                            ThemedText {
                                text: micTile.isMuted ? "Mic Muted" : ("Mic · " + Math.round(AudioService.micVolume) + "%")
                                customSize: Constants.sizeSm
                                font.weight: Font.Bold
                                color: micTile.isMuted ? Theme.bg : Theme.fg
                                elide: Text.ElideRight
                                Layout.fillWidth: true
                            }

                            ThemedText {
                                text: root.activeMicTitle
                                customSize: 11
                                color: micTile.isMuted
                                    ? Qt.rgba(Theme.bg.r, Theme.bg.g, Theme.bg.b, 0.88)
                                    : Qt.rgba(Theme.fg.r, Theme.fg.g, Theme.fg.b, 0.78)
                                elide: Text.ElideRight
                                Layout.fillWidth: true
                            }
                        }

                        SvgIcon {
                            flat: true
                            icon: "chevron-down"
                            iconSize: 13
                            iconColor: micTile.isMuted
                                ? Theme.bg
                                : (micTile.open ? Theme.accent : Qt.rgba(Theme.fg.r, Theme.fg.g, Theme.fg.b, 0.70))
                            rotation: micTile.open ? 180 : 0

                            Behavior on rotation {
                                NumberAnimation { duration: Constants.animFast }
                            }
                        }
                    }

                    MouseArea {
                        id: micBodyMouse

                        anchors.left: parent.left
                        anchors.leftMargin: 42
                        anchors.right: parent.right
                        anchors.top: parent.top
                        anchors.bottom: parent.bottom
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (root.expandedAudioTab === "input") {
                                root.expandedAudioTab = "";
                            } else {
                                root.refreshMicInputs();
                                root.expandedAudioTab = "input";
                            }
                        }
                    }

                    Behavior on radius {
                        NumberAnimation { duration: Constants.animFast }
                    }
                    Behavior on scale {
                        NumberAnimation { duration: Constants.animFast; easing.type: Easing.OutQuad }
                    }
                }
            }

            // Expandable Audio Output / Microphone Input Card
            Rectangle {
                visible: root.expandedAudioTab !== ""
                Layout.fillWidth: true
                implicitHeight: expandedAudioCol.implicitHeight + 18
                radius: 20
                color: Theme.bgSecondary
                border.width: 1
                border.color: Qt.rgba(Theme.fg.r, Theme.fg.g, Theme.fg.b, 0.06)

                ColumnLayout {
                    id: expandedAudioCol

                    anchors.fill: parent
                    anchors.margins: 9
                    spacing: 8

                    RowLayout {
                        Layout.fillWidth: true
                        Layout.leftMargin: 4
                        Layout.rightMargin: 2

                        ThemedText {
                            text: root.expandedAudioTab === "output" ? "Output Devices" : "Microphone Level & Input"
                            customSize: Constants.sizeSm
                            font.bold: true
                            color: Theme.fg
                            Layout.fillWidth: true
                        }

                        Rectangle {
                            width: 22
                            height: 22
                            radius: 11
                            color: closeAudioMouse.containsMouse ? Theme.bgTertiary : "transparent"

                            SvgIcon {
                                anchors.centerIn: parent
                                flat: true
                                icon: "x"
                                iconSize: 12
                                iconColor: Theme.muted
                            }

                            MouseArea {
                                id: closeAudioMouse

                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.expandedAudioTab = ""
                            }
                        }
                    }

                    ControlSlider {
                        id: micSlider

                        visible: root.expandedAudioTab === "input"
                        Layout.fillWidth: true
                        implicitHeight: 34
                        trackColor: Theme.bg
                        isMuted: AudioService.micMuted
                        value: AudioService.micVolume
                        icon: AudioService.micMuted ? "microphone-off" : "microphone"
                        onMoved: (val) => {
                            if (AudioService.micMuted)
                                AudioService.setMicMuted(false);

                            AudioService.setMicVolume(val);
                        }
                        onIconClicked: AudioService.setMicMuted(!AudioService.micMuted)
                    }

                    Repeater {
                        model: root.expandedAudioTab === "output" ? root.audioOutputEntries : root.micInputEntries

                        delegate: Rectangle {
                            readonly property bool isCur: modelData.isCurrent === true
                            readonly property bool isAvail: modelData.available !== false

                            Layout.fillWidth: true
                            implicitHeight: 40
                            radius: 14
                            opacity: isAvail ? 1.0 : 0.55
                            color: isCur
                                ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.22)
                                : (devRowMouse.containsMouse ? Theme.bgTertiary : Theme.bg)
                            border.width: isCur ? 1 : 0
                            border.color: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.55)

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 12
                                anchors.rightMargin: 12
                                spacing: 8

                                Rectangle {
                                    width: 8
                                    height: 8
                                    radius: 4
                                    color: isCur ? Theme.accent : Qt.rgba(Theme.fg.r, Theme.fg.g, Theme.fg.b, 0.28)
                                }

                                ThemedText {
                                    text: modelData.title || ""
                                    customSize: Constants.sizeSm
                                    font.weight: isCur ? Font.Bold : Font.Medium
                                    color: Theme.fg
                                    elide: Text.ElideRight
                                    Layout.fillWidth: true
                                }

                                ThemedText {
                                    visible: !isAvail
                                    text: "Unplugged"
                                    customSize: 11
                                    color: Qt.rgba(Theme.fg.r, Theme.fg.g, Theme.fg.b, 0.72)
                                }

                                SvgIcon {
                                    visible: isCur
                                    flat: true
                                    icon: "check"
                                    iconSize: 14
                                    iconColor: Theme.accent
                                }
                            }

                            MouseArea {
                                id: devRowMouse

                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    if (root.expandedAudioTab === "output")
                                        root.selectAudioOutput(index);
                                    else
                                        root.selectMicInput(index);
                                }
                            }
                        }
                    }

                    // Per-App Volume Sliders (shown in Output drawer when apps are playing audio)
                    ColumnLayout {
                        visible: root.expandedAudioTab === "output" && root.appAudioStreams.length > 0
                        Layout.fillWidth: true
                        Layout.topMargin: 6
                        spacing: 8

                        Rectangle {
                            Layout.fillWidth: true
                            height: 1
                            color: Qt.rgba(Theme.fg.r, Theme.fg.g, Theme.fg.b, 0.08)
                        }

                        ThemedText {
                            text: "App Volumes"
                            customSize: Constants.sizeSm
                            font.bold: true
                            color: Theme.fg
                            Layout.leftMargin: 4
                        }

                        Repeater {
                            model: root.appAudioStreams

                            delegate: ColumnLayout {
                                readonly property string rawAppKey: {
                                    let props = modelData.properties || {};
                                    let name = props["application.name"] ? String(props["application.name"]) : (modelData.description || modelData.name || "App");
                                    let m = name.match(/^PipeWire ALSA \[(.+)\]$/i);
                                    if (m && m[1])
                                        return m[1];
                                    if (props["application.process.binary"])
                                        return String(props["application.process.binary"]);
                                    return name;
                                }
                                readonly property string streamName: {
                                    let clean = rawAppKey.replace(/[-_]+/g, " ").trim();
                                    if (clean.length === 0)
                                        return "App";
                                    return clean.replace(/\b\w/g, function(c) { return c.toUpperCase(); });
                                }

                                Layout.fillWidth: true
                                spacing: 4

                                RowLayout {
                                    Layout.fillWidth: true
                                    Layout.leftMargin: 4
                                    Layout.rightMargin: 4
                                    spacing: 6

                                    Image {
                                        id: streamIconImg

                                        Layout.preferredWidth: 16
                                        Layout.preferredHeight: 16
                                        sourceSize: Qt.size(24, 24)
                                        source: Quickshell.iconPath(rawAppKey.toLowerCase(), true)
                                        fillMode: Image.PreserveAspectFit
                                        visible: status === Image.Ready
                                    }

                                    SvgIcon {
                                        Layout.preferredWidth: 16
                                        Layout.preferredHeight: 16
                                        icon: "music"
                                        iconSize: 13
                                        iconColor: Theme.muted
                                        flat: true
                                        visible: !streamIconImg.visible
                                    }

                                    ThemedText {
                                        text: streamName
                                        customSize: 12
                                        font.weight: Font.Medium
                                        color: Theme.fg
                                        elide: Text.ElideRight
                                        Layout.fillWidth: true
                                    }
                                }

                                ControlSlider {
                                    Layout.fillWidth: true
                                    implicitHeight: 28
                                    trackColor: Theme.bg
                                    isMuted: modelData.audio ? modelData.audio.muted : false
                                    value: modelData.audio ? Math.round(modelData.audio.volume * 100) : 0
                                    icon: (modelData.audio && modelData.audio.muted) ? "volume-off" : "volume"
                                    onMoved: (val) => {
                                        if (!modelData.audio)
                                            return ;
                                        if (modelData.audio.muted)
                                            modelData.audio.muted = false;
                                        modelData.audio.volume = Math.max(0, Math.min(1, val / 100));
                                    }
                                    onIconClicked: {
                                        if (modelData.audio)
                                            modelData.audio.muted = !modelData.audio.muted;
                                    }
                                }
                            }
                        }
                    }
                }
            }

            Behavior on x {
                enabled: root.quickSettingsOpen

                NumberAnimation {
                    duration: Constants.animNormal
                    easing.type: Easing.OutCubic
                }

            }

        }

        ColumnLayout {
            id: wifiPage

            spacing: Constants.sizeSm
            width: parent.width
            height: parent.height
            x: root.activePageIndex === 1 ? 0 : parent.width

            RowLayout {
                Layout.fillWidth: true

                SvgIconButton {
                    icon: "chevron-left"
                    iconSize: Constants.sizeLg
                    flat: true
                    onClicked: root.activePageIndex = 0
                }

                ThemedText {
                    text: "Wi-Fi Networks"
                    customSize: Constants.sizeMd
                    font.bold: true
                    Layout.fillWidth: true
                }

                SvgIconButton {
                    icon: "reload"
                    iconSize: Constants.sizeMd
                    flat: true
                    onClicked: wifiControl.scan()
                    visible: wifiControl.isActive

                    RotationAnimation on rotation {
                        from: 0
                        to: 360
                        duration: Constants.animExpressive * 2
                        loops: Animation.Infinite
                        running: wifiControl.isScanning && Constants.durationFactor > 0
                    }

                }

            }

            WifiList {
                id: wifiListWidget

                Layout.fillWidth: true
                Layout.fillHeight: true
                isVisible: root.quickSettingsOpen
                expanded: root.activePageIndex === 1
                isActive: wifiControl.isActive
                wifiList: wifiControl.wifiList
                isScanning: wifiControl.isScanning
                isConnecting: wifiControl.isConnecting
                connectError: wifiControl.connectError
                onConnect: (ssid, password) => {
                    return wifiControl.connect(ssid, password);
                }
                onRefreshRequested: {
                    wifiControl.scan(true);
                }

                Connections {
                    function onConnectSucceeded() {
                        wifiListWidget.pendingSsid = "";
                    }

                    target: wifiControl
                }
            }

            Behavior on x {
                enabled: root.quickSettingsOpen

                NumberAnimation {
                    duration: Constants.animNormal
                    easing.type: Easing.OutCubic
                }

            }

        }

        ColumnLayout {
            id: bluetoothPage

            spacing: Constants.sizeSm
            width: parent.width
            height: parent.height
            x: root.activePageIndex === 2 ? 0 : parent.width

            RowLayout {
                Layout.fillWidth: true
                spacing: Constants.sizeSm

                SvgIconButton {
                    icon: "chevron-left"
                    iconSize: Constants.sizeLg
                    flat: true
                    onClicked: root.activePageIndex = 0
                }

                ThemedText {
                    text: "Bluetooth Devices"
                    customSize: Constants.sizeMd
                    font.bold: true
                    Layout.fillWidth: true
                }

                SvgIconButton {
                    icon: "reload"
                    iconSize: Constants.sizeMd
                    flat: true
                    onClicked: btControl.scan()
                    visible: btControl.isActive

                    RotationAnimation on rotation {
                        from: 0
                        to: 360
                        duration: Constants.animExpressive * 2
                        loops: Animation.Infinite
                        running: btControl.isScanning && Constants.durationFactor > 0
                    }

                }

            }

            BluetoothList {
                Layout.fillWidth: true
                Layout.fillHeight: true
                isVisible: root.quickSettingsOpen
                expanded: root.activePageIndex === 2
                isActive: btControl.isActive
                btList: btControl.btList
                isScanning: btControl.isScanning
                onConnect: (mac) => {
                    return btControl.connect(mac);
                }
                onRefreshRequested: {
                    btControl.scan();
                }
            }

            Behavior on x {
                enabled: root.quickSettingsOpen

                NumberAnimation {
                    duration: Constants.animNormal
                    easing.type: Easing.OutCubic
                }

            }

        }

        ColumnLayout {
            id: fanRgbContainer

            spacing: 10
            width: parent.width
            height: parent.height
            x: root.activePageIndex === 3 ? 0 : parent.width

            RowLayout {
                id: fanHeaderRow

                Layout.fillWidth: true
                spacing: 8

                Rectangle {
                    width: 34
                    height: 34
                    radius: 17
                    color: fanBackMouse.containsMouse ? Theme.bgTertiary : Theme.bgSecondary
                    border.width: 1
                    border.color: Qt.rgba(Theme.fg.r, Theme.fg.g, Theme.fg.b, 0.06)

                    SvgIcon {
                        anchors.centerIn: parent
                        flat: true
                        icon: "chevron-left"
                        iconSize: 16
                        iconColor: Theme.fg
                    }

                    MouseArea {
                        id: fanBackMouse

                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.activePageIndex = 0
                    }
                }

                ThemedText {
                    text: "Fan & RGB Keyboard"
                    customSize: Constants.sizeMd
                    font.bold: true
                    color: Theme.fg
                    Layout.fillWidth: true
                }

                Rectangle {
                    width: 34
                    height: 34
                    radius: 17
                    color: fanReloadMouse.containsMouse ? Theme.bgTertiary : Theme.bgSecondary
                    border.width: 1
                    border.color: Qt.rgba(Theme.fg.r, Theme.fg.g, Theme.fg.b, 0.06)

                    SvgIcon {
                        anchors.centerIn: parent
                        flat: true
                        icon: "reload"
                        iconSize: 15
                        iconColor: Theme.fg
                    }

                    MouseArea {
                        id: fanReloadMouse

                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: fanRgbPage.refresh()
                    }
                }
            }

            FanRgbPage {
                id: fanRgbPage

                Layout.fillWidth: true
                Layout.fillHeight: true
                active: root.quickSettingsOpen && root.activePageIndex === 3
            }

            Behavior on x {
                enabled: root.quickSettingsOpen

                NumberAnimation {
                    duration: Constants.animNormal
                    easing.type: Easing.OutCubic
                }
            }
        }

    }

}
