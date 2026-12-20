import "Components"
import QtQuick
import QtQuick.Controls
import QtQuick.Effects
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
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
    readonly property real primaryDiskUsage: (SystemStats.disks && SystemStats.disks.length > 0) ? (SystemStats.disks[0].usage || 0) : 0
    readonly property bool hasActiveMedia: MprisService.activePlayer !== null && (((MprisService.activePlayer.trackTitle || "").trim() !== "") || ((MprisService.activePlayer.trackArtist || "").trim() !== ""))
    readonly property int notifCount: (notificationService && notificationService.historyList) ? notificationService.historyList.count : 0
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
    implicitWidth: mainPage.implicitWidth
    implicitHeight: mainPage.implicitHeight + (activePageIndex !== 0 ? extraExpandedHeight : 0)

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
            spacing: 8
            x: root.activePageIndex === 0 ? 0 : -parent.width

            // Reference Header: Large Clock + Date on left, 3 circular action buttons on right
            RowLayout {
                Layout.fillWidth: true
                Layout.topMargin: 2
                Layout.bottomMargin: 2
                spacing: 8

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 0

                    ThemedText {
                        text: Qt.formatDateTime(SystemInfoService.currentTime, "HH:mm")
                        customSize: 22
                        font.bold: true
                        color: Theme.fg
                    }

                    ThemedText {
                        text: Qt.formatDateTime(SystemInfoService.currentTime, "dddd, MMMM d")
                        customSize: 11
                        color: Theme.muted
                    }
                }

                // Settings Circle Button
                Rectangle {
                    width: 34
                    height: 34
                    radius: 17
                    color: settingsBtnMouse.containsMouse ? Theme.bgTertiary : Theme.bgSecondary
                    border.width: 1
                    border.color: settingsBtnMouse.containsMouse ? Theme.accent : Theme.border

                    SvgIcon {
                        anchors.centerIn: parent
                        flat: true
                        icon: "tune"
                        iconSize: 15
                        iconColor: settingsBtnMouse.containsMouse ? Theme.accent : Theme.fg
                    }

                    MouseArea {
                        id: settingsBtnMouse

                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            AppState.closeWidget("controlCenter");
                            AppState.openWidget("minflair_settings");
                        }
                    }
                }

                // Lock Screen Circle Button
                Rectangle {
                    width: 34
                    height: 34
                    radius: 17
                    color: lockBtnMouse.containsMouse ? Theme.bgTertiary : Theme.bgSecondary
                    border.width: 1
                    border.color: lockBtnMouse.containsMouse ? Theme.accent : Theme.border

                    SvgIcon {
                        anchors.centerIn: parent
                        flat: true
                        icon: "lock"
                        iconSize: 15
                        iconColor: lockBtnMouse.containsMouse ? Theme.accent : Theme.fg
                    }

                    MouseArea {
                        id: lockBtnMouse

                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            AppState.closeWidget("controlCenter");
                            Quickshell.execDetached(["qs", "ipc", "call", "lockScreen", "lock"]);
                        }
                    }
                }

                // Power Menu Circle Button
                Rectangle {
                    width: 34
                    height: 34
                    radius: 17
                    color: powerBtnMouse.containsMouse ? Theme.bgTertiary : Theme.bgSecondary
                    border.width: 1
                    border.color: powerBtnMouse.containsMouse ? Theme.accent : Theme.border

                    SvgIcon {
                        anchors.centerIn: parent
                        flat: true
                        icon: "power"
                        iconSize: 15
                        iconColor: powerBtnMouse.containsMouse ? Theme.accent : Theme.fg
                    }

                    MouseArea {
                        id: powerBtnMouse

                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            AppState.closeWidget("controlCenter");
                            AppState.openWidget("powerMenu");
                        }
                    }
                }
            }

            // Reference 2x2 Pill Grid (Wi-Fi, Bluetooth, Do Not Disturb, Caffeine)
            GridLayout {
                id: topPillGrid

                Layout.fillWidth: true
                columns: 2
                rowSpacing: 8
                columnSpacing: 8

                WifiControl {
                    id: wifiControl

                    Layout.fillWidth: true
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

                QuickSettingsTile {
                    id: dndPill

                    Layout.fillWidth: true
                    isActive: root.notificationService && root.notificationService.dndEnabled
                    icon: isActive ? "bell-off" : "bell"
                    label: "Do Not Disturb"
                    subtitle: isActive ? "On" : "Off"
                    onClicked: {
                        if (root.notificationService)
                            root.notificationService.dndEnabled = !root.notificationService.dndEnabled;
                    }
                }

                CaffeineControl {
                    id: caffeineBtn

                    Layout.fillWidth: true
                }
            }

            // Full-Width Fan & RGB Keyboard Pill
            Rectangle {
                id: fanRgbTile

                Layout.fillWidth: true
                implicitHeight: 48
                radius: 24
                color: fanTileMouse.containsMouse ? Theme.bgTertiary : Theme.bgSecondary
                border.width: 1
                border.color: fanTileMouse.containsMouse ? Theme.accent : Theme.border

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 9
                    anchors.rightMargin: 14
                    spacing: 10

                    Rectangle {
                        width: 32
                        height: 32
                        radius: 16
                        color: Theme.bgTertiary
                        Layout.alignment: Qt.AlignVCenter

                        SvgIcon {
                            anchors.centerIn: parent
                            flat: true
                            icon: "tune"
                            iconSize: 15
                            iconColor: Theme.accent
                        }
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        Layout.alignment: Qt.AlignVCenter
                        spacing: 0

                        ThemedText {
                            text: "Fan & RGB Keyboard"
                            customSize: Constants.sizeSm
                            font.weight: Font.DemiBold
                            color: Theme.fg
                            elide: Text.ElideRight
                            Layout.fillWidth: true
                        }

                        ThemedText {
                            text: (fanRgbPage.fanMode.charAt(0).toUpperCase() + fanRgbPage.fanMode.slice(1))
                                + "  •  " + fanRgbPage.cpuRpm + " RPM"
                                + (fanRgbPage.musicSync ? "  •  Sync" : "")
                            customSize: 11
                            color: Theme.muted
                            elide: Text.ElideRight
                            Layout.fillWidth: true
                        }
                    }

                    Rectangle {
                        width: 12
                        height: 12
                        radius: 6
                        color: Qt.rgba(fanRgbPage.rgbR / 255, fanRgbPage.rgbG / 255, fanRgbPage.rgbB / 255, 1.0)
                        border.width: 1
                        border.color: Theme.border
                    }

                    SvgIcon {
                        flat: true
                        icon: "chevron-right"
                        iconSize: 14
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

            // Compact Utility Capsule Chips (Night Light, Game Mode, 80% Limit, Screenshot)
            RowLayout {
                Layout.fillWidth: true
                spacing: 6

                NightLightControl {
                    id: nightLightBtn

                    compactChip: true
                    label: "Night"
                    Layout.fillWidth: true
                }

                GameModeControl {
                    id: gamepadBtn

                    compactChip: true
                    label: "Game"
                    Layout.fillWidth: true
                }

                BatteryLimitControl {
                    id: batteryLimitBtn

                    compactChip: true
                    label: "80% Cap"
                    Layout.fillWidth: true
                    isVisible: root.quickSettingsOpen
                }

                QuickSettingsTile {
                    id: screenshotChip

                    compactChip: true
                    icon: "screenshot-area"
                    label: "Shot"
                    Layout.fillWidth: true
                    onClicked: {
                        AppState.closeWidget("controlCenter");
                        AppState.openWidget("screenshot");
                    }
                }
            }

            // Reference Capsule Sliders (Volume, Brightness, Mic)
            VolumeSlider {
                Layout.fillWidth: true
            }

            BrightnessSlider {
                Layout.fillWidth: true
                isVisible: root.quickSettingsOpen
            }

            ControlSlider {
                id: micSlider

                Layout.fillWidth: true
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

            // Compact Audio Routing Pill Card
            Rectangle {
                Layout.fillWidth: true
                implicitHeight: devicesCol.implicitHeight + 14
                radius: 16
                color: Theme.bgSecondary
                border.width: 1
                border.color: Theme.border

                ColumnLayout {
                    id: devicesCol

                    anchors.fill: parent
                    anchors.leftMargin: 12
                    anchors.rightMargin: 12
                    anchors.topMargin: 7
                    anchors.bottomMargin: 7
                    spacing: 4

                    ThemedSelect {
                        id: audioOutputSelect

                        Layout.fillWidth: true
                        label: "Output"
                        customSize: Constants.sizeXs
                        model: root.audioOutputLabels
                        currentIndex: root.audioOutputIndex
                        comboWidth: 220
                        comboRadius: 12
                        fallbackText: "Select output"
                        onActivated: (index) => root.selectAudioOutput(index)
                    }

                    ThemedSelect {
                        id: micInputSelect

                        Layout.fillWidth: true
                        label: "Input"
                        customSize: Constants.sizeXs
                        model: root.micInputLabels
                        currentIndex: root.micInputIndex
                        comboWidth: 220
                        comboRadius: 12
                        fallbackText: "Select microphone"
                        onActivated: (index) => root.selectMicInput(index)
                    }
                }
            }

            // Reference 3-Column System Telemetry Card (CPU | RAM | Disk)
            Rectangle {
                Layout.fillWidth: true
                implicitHeight: 58
                radius: 16
                color: Theme.bgSecondary
                border.width: 1
                border.color: Theme.border

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 8
                    anchors.rightMargin: 8
                    spacing: 0

                    // CPU Column
                    Item {
                        Layout.fillWidth: true
                        Layout.fillHeight: true

                        ColumnLayout {
                            anchors.centerIn: parent
                            spacing: 3

                            RowLayout {
                                Layout.alignment: Qt.AlignHCenter
                                spacing: 4

                                SvgIcon {
                                    flat: true
                                    icon: "cpu"
                                    iconSize: 13
                                    iconColor: Theme.muted
                                }

                                ThemedText {
                                    text: Math.round(SystemStats.cpuUsage) + "%"
                                    customSize: 13
                                    font.bold: true
                                    color: Theme.fg
                                }
                            }

                            Rectangle {
                                width: 48
                                height: 3
                                radius: 1.5
                                color: Theme.bgTertiary
                                Layout.alignment: Qt.AlignHCenter

                                Rectangle {
                                    anchors.left: parent.left
                                    anchors.top: parent.top
                                    anchors.bottom: parent.bottom
                                    width: Math.max(3, Math.round(parent.width * Math.min(1, SystemStats.cpuUsage / 100)))
                                    radius: 1.5
                                    color: Theme.accent
                                }
                            }

                            ThemedText {
                                text: "CPU"
                                customSize: 10
                                color: Theme.muted
                                Layout.alignment: Qt.AlignHCenter
                            }
                        }
                    }

                    Rectangle {
                        width: 1
                        height: 30
                        color: Theme.border
                        Layout.alignment: Qt.AlignVCenter
                    }

                    // RAM Column
                    Item {
                        Layout.fillWidth: true
                        Layout.fillHeight: true

                        ColumnLayout {
                            anchors.centerIn: parent
                            spacing: 3

                            RowLayout {
                                Layout.alignment: Qt.AlignHCenter
                                spacing: 4

                                SvgIcon {
                                    flat: true
                                    icon: "memory"
                                    iconSize: 13
                                    iconColor: Theme.muted
                                }

                                ThemedText {
                                    text: Math.round(SystemStats.memUsage) + "%"
                                    customSize: 13
                                    font.bold: true
                                    color: Theme.fg
                                }
                            }

                            Rectangle {
                                width: 48
                                height: 3
                                radius: 1.5
                                color: Theme.bgTertiary
                                Layout.alignment: Qt.AlignHCenter

                                Rectangle {
                                    anchors.left: parent.left
                                    anchors.top: parent.top
                                    anchors.bottom: parent.bottom
                                    width: Math.max(3, Math.round(parent.width * Math.min(1, SystemStats.memUsage / 100)))
                                    radius: 1.5
                                    color: Theme.accent
                                }
                            }

                            ThemedText {
                                text: "RAM"
                                customSize: 10
                                color: Theme.muted
                                Layout.alignment: Qt.AlignHCenter
                            }
                        }
                    }

                    Rectangle {
                        width: 1
                        height: 30
                        color: Theme.border
                        Layout.alignment: Qt.AlignVCenter
                    }

                    // Disk Column
                    Item {
                        Layout.fillWidth: true
                        Layout.fillHeight: true

                        ColumnLayout {
                            anchors.centerIn: parent
                            spacing: 3

                            RowLayout {
                                Layout.alignment: Qt.AlignHCenter
                                spacing: 4

                                SvgIcon {
                                    flat: true
                                    icon: "disk"
                                    iconSize: 13
                                    iconColor: Theme.muted
                                }

                                ThemedText {
                                    text: Math.round(root.primaryDiskUsage) + "%"
                                    customSize: 13
                                    font.bold: true
                                    color: Theme.fg
                                }
                            }

                            Rectangle {
                                width: 48
                                height: 3
                                radius: 1.5
                                color: Theme.bgTertiary
                                Layout.alignment: Qt.AlignHCenter

                                Rectangle {
                                    anchors.left: parent.left
                                    anchors.top: parent.top
                                    anchors.bottom: parent.bottom
                                    width: Math.max(3, Math.round(parent.width * Math.min(1, root.primaryDiskUsage / 100)))
                                    radius: 1.5
                                    color: Theme.accent
                                }
                            }

                            ThemedText {
                                text: "Disk"
                                customSize: 10
                                color: Theme.muted
                                Layout.alignment: Qt.AlignHCenter
                            }
                        }
                    }
                }
            }

            // Reference Now Playing Media Card
            Rectangle {
                visible: root.hasActiveMedia
                Layout.fillWidth: true
                implicitHeight: 68
                radius: 16
                color: Theme.bgSecondary
                border.width: 1
                border.color: Theme.border

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 10
                    anchors.rightMargin: 12
                    spacing: 10

                    Item {
                        width: 48
                        height: 48
                        Layout.alignment: Qt.AlignVCenter

                        Rectangle {
                            anchors.fill: parent
                            radius: 10
                            color: Theme.bgTertiary
                            visible: ccArtImage.status !== Image.Ready

                            SvgIcon {
                                anchors.centerIn: parent
                                flat: true
                                icon: "music"
                                iconSize: 20
                                iconColor: Theme.muted
                            }
                        }

                        Image {
                            id: ccArtImage

                            anchors.fill: parent
                            source: MprisService.activePlayer ? (MprisService.activePlayer.trackArtUrl || "") : ""
                            fillMode: Image.PreserveAspectCrop
                            mipmap: true
                            asynchronous: true
                            visible: false
                        }

                        Rectangle {
                            id: ccArtMask

                            anchors.fill: parent
                            radius: 10
                            visible: false
                        }

                        MultiEffect {
                            anchors.fill: parent
                            source: ccArtImage
                            maskEnabled: true
                            maskThresholdMin: 0.5
                            maskSpreadAtMin: 1
                            visible: ccArtImage.status === Image.Ready

                            maskSource: ShaderEffectSource {
                                visible: false
                                hideSource: true
                                smooth: true
                                sourceItem: ccArtMask
                            }
                        }
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        Layout.alignment: Qt.AlignVCenter
                        spacing: 1

                        ThemedText {
                            text: MprisService.activePlayer ? (MprisService.activePlayer.trackTitle || "Unknown Track") : ""
                            customSize: Constants.sizeSm
                            font.bold: true
                            color: Theme.fg
                            elide: Text.ElideRight
                            Layout.fillWidth: true
                        }

                        ThemedText {
                            text: MprisService.activePlayer ? (MprisService.activePlayer.trackArtist || MprisService.activePlayerName || "") : ""
                            customSize: 11
                            color: Theme.muted
                            elide: Text.ElideRight
                            Layout.fillWidth: true
                        }
                    }

                    // Prev Button
                    Rectangle {
                        width: 28
                        height: 28
                        radius: 14
                        color: prevBtnMouse.containsMouse ? Theme.bgTertiary : "transparent"

                        SvgIcon {
                            anchors.centerIn: parent
                            flat: true
                            icon: "player-previous"
                            iconSize: 14
                            iconColor: Theme.fg
                        }

                        MouseArea {
                            id: prevBtnMouse

                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                if (MprisService.activePlayer)
                                    MprisService.activePlayer.previous();
                            }
                        }
                    }

                    // Prominent Play/Pause Circle Button
                    Rectangle {
                        width: 36
                        height: 36
                        radius: 18
                        color: playBtnMouse.containsMouse ? Qt.lighter(Theme.fg, 1.05) : Theme.fg

                        SvgIcon {
                            anchors.centerIn: parent
                            flat: true
                            icon: MprisService.isPlaying ? "player-pause" : "player-play"
                            iconSize: 16
                            iconColor: Theme.bg
                        }

                        MouseArea {
                            id: playBtnMouse

                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                if (MprisService.activePlayer)
                                    MprisService.activePlayer.togglePlaying();
                            }
                        }
                    }

                    // Next Button
                    Rectangle {
                        width: 28
                        height: 28
                        radius: 14
                        color: nextBtnMouse.containsMouse ? Theme.bgTertiary : "transparent"

                        SvgIcon {
                            anchors.centerIn: parent
                            flat: true
                            icon: "player-next"
                            iconSize: 14
                            iconColor: Theme.fg
                        }

                        MouseArea {
                            id: nextBtnMouse

                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                if (MprisService.activePlayer)
                                    MprisService.activePlayer.next();
                            }
                        }
                    }
                }
            }

            // Reference Notifications Preview Card
            Rectangle {
                visible: root.notificationService !== null
                Layout.fillWidth: true
                implicitHeight: notifCardCol.implicitHeight + 18
                radius: 16
                color: Theme.bgSecondary
                border.width: 1
                border.color: Theme.border

                ColumnLayout {
                    id: notifCardCol

                    anchors.fill: parent
                    anchors.margins: 9
                    spacing: 6

                    RowLayout {
                        Layout.fillWidth: true
                        Layout.leftMargin: 4
                        Layout.rightMargin: 2

                        ThemedText {
                            text: root.notifCount > 0 ? ("Notifications (" + root.notifCount + ")") : "Notifications"
                            customSize: Constants.sizeXs
                            font.bold: true
                            color: Theme.fg
                            Layout.fillWidth: true
                        }

                        Rectangle {
                            visible: root.notifCount > 0
                            implicitWidth: clearLabel.implicitWidth + 16
                            implicitHeight: 22
                            radius: 11
                            color: clearMouse.containsMouse ? Theme.bgTertiary : Theme.bg
                            border.width: 1
                            border.color: Theme.border

                            ThemedText {
                                id: clearLabel

                                anchors.centerIn: parent
                                text: "Clear All"
                                customSize: 10
                                font.weight: Font.Medium
                                color: Theme.fg
                            }

                            MouseArea {
                                id: clearMouse

                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    if (root.notificationService)
                                        root.notificationService.clearHistory();
                                }
                            }
                        }
                    }

                    ThemedText {
                        visible: root.notifCount === 0
                        text: "No new notifications"
                        customSize: 11
                        color: Theme.muted
                        Layout.leftMargin: 4
                        Layout.bottomMargin: 2
                    }

                    Repeater {
                        model: root.notifCount > 0 ? Math.min(2, root.notifCount) : 0

                        delegate: Rectangle {
                            readonly property var itemRow: (root.notificationService && root.notificationService.historyList) ? root.notificationService.historyList.get(index) : null
                            readonly property var nd: itemRow ? itemRow.notifData : null

                            Layout.fillWidth: true
                            implicitHeight: 44
                            radius: 12
                            color: Theme.bg
                            border.width: 1
                            border.color: Theme.border
                            visible: nd !== null

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 8
                                anchors.rightMargin: 8
                                spacing: 8

                                Rectangle {
                                    width: 28
                                    height: 28
                                    radius: 9
                                    color: Theme.bgSecondary
                                    Layout.alignment: Qt.AlignVCenter

                                    SvgIcon {
                                        anchors.centerIn: parent
                                        flat: true
                                        icon: "bell"
                                        iconSize: 13
                                        iconColor: Theme.muted
                                    }
                                }

                                ColumnLayout {
                                    Layout.fillWidth: true
                                    Layout.alignment: Qt.AlignVCenter
                                    spacing: 0

                                    ThemedText {
                                        text: nd ? (nd.summary || nd.appName || "Notification") : ""
                                        customSize: 11
                                        font.weight: Font.DemiBold
                                        color: Theme.fg
                                        elide: Text.ElideRight
                                        Layout.fillWidth: true
                                    }

                                    ThemedText {
                                        text: nd ? ((nd.body && nd.body !== "") ? nd.body : (nd.appName || "")) : ""
                                        customSize: 10
                                        color: Theme.muted
                                        elide: Text.ElideRight
                                        Layout.fillWidth: true
                                    }
                                }

                                Rectangle {
                                    width: 20
                                    height: 20
                                    radius: 10
                                    color: dismissMouse.containsMouse ? Theme.bgSecondary : "transparent"

                                    SvgIcon {
                                        anchors.centerIn: parent
                                        flat: true
                                        icon: "x"
                                        iconSize: 11
                                        iconColor: Theme.muted
                                    }

                                    MouseArea {
                                        id: dismissMouse

                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            if (root.notificationService && itemRow)
                                                root.notificationService.removeNotification(itemRow.id);
                                        }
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
                Layout.fillWidth: true
                Layout.fillHeight: true
                isVisible: root.quickSettingsOpen
                expanded: root.activePageIndex === 1
                isActive: wifiControl.isActive
                wifiList: wifiControl.wifiList
                isScanning: wifiControl.isScanning
                onConnect: (ssid) => {
                    return wifiControl.connect(ssid);
                }
                onRefreshRequested: {
                    wifiControl.scan(true);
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

            spacing: Constants.sizeSm
            width: parent.width
            height: parent.height
            x: root.activePageIndex === 3 ? 0 : parent.width

            RowLayout {
                Layout.fillWidth: true

                SvgIconButton {
                    icon: "chevron-left"
                    iconSize: Constants.sizeLg
                    flat: true
                    onClicked: root.activePageIndex = 0
                }

                ThemedText {
                    text: "Fan & RGB Keyboard"
                    customSize: Constants.sizeMd
                    font.bold: true
                    Layout.fillWidth: true
                }

                SvgIconButton {
                    icon: "reload"
                    iconSize: Constants.sizeMd
                    flat: true
                    onClicked: fanRgbPage.refresh()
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
