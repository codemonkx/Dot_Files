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
    property bool showAudioDetails: false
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
        root.showAudioDetails = false;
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
            spacing: 10
            x: root.activePageIndex === 0 ? 0 : -parent.width

            // Clean Header: Battery + Date pill on left, Screenshot / Settings / Lock / Power circles on right
            RowLayout {
                Layout.fillWidth: true
                spacing: 6

                Rectangle {
                    implicitHeight: 34
                    implicitWidth: batteryHeaderRow.implicitWidth + 20
                    radius: 17
                    color: Theme.bgSecondary
                    border.width: 1
                    border.color: Qt.rgba(Theme.fg.r, Theme.fg.g, Theme.fg.b, 0.06)

                    RowLayout {
                        id: batteryHeaderRow

                        anchors.centerIn: parent
                        spacing: 7

                        SvgIcon {
                            flat: true
                            icon: SystemInfoService.isPluggedIn ? "battery-charging" : "battery"
                            iconSize: 15
                            iconColor: Theme.accent
                        }

                        ThemedText {
                            text: SystemInfoService.hasBattery
                                ? (SystemInfoService.batteryPercentage + "  •  " + Qt.formatDateTime(SystemInfoService.currentTime, "ddd, MMM d"))
                                : Qt.formatDateTime(SystemInfoService.currentTime, "ddd, MMM d  •  HH:mm")
                            customSize: Constants.sizeSm
                            font.weight: Font.DemiBold
                            color: Theme.fg
                        }
                    }
                }

                Item {
                    Layout.fillWidth: true
                }

                // Quick Screenshot Circle Button
                Rectangle {
                    width: 34
                    height: 34
                    radius: 17
                    color: shotBtnMouse.containsMouse ? Theme.bgTertiary : Theme.bgSecondary
                    border.width: 1
                    border.color: Qt.rgba(Theme.fg.r, Theme.fg.g, Theme.fg.b, 0.06)

                    SvgIcon {
                        anchors.centerIn: parent
                        flat: true
                        icon: "screenshot-area"
                        iconSize: 15
                        iconColor: shotBtnMouse.containsMouse ? Theme.accent : Theme.fg
                    }

                    ToolTip.visible: shotBtnMouse.containsMouse
                    ToolTip.delay: 500
                    ToolTip.text: "Screenshot"

                    MouseArea {
                        id: shotBtnMouse

                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            AppState.closeWidget("controlCenter");
                            AppState.openWidget("screenshot");
                        }
                    }
                }

                // Settings Circle Button
                Rectangle {
                    width: 34
                    height: 34
                    radius: 17
                    color: settingsBtnMouse.containsMouse ? Theme.bgTertiary : Theme.bgSecondary
                    border.width: 1
                    border.color: Qt.rgba(Theme.fg.r, Theme.fg.g, Theme.fg.b, 0.06)

                    SvgIcon {
                        anchors.centerIn: parent
                        flat: true
                        icon: "tune"
                        iconSize: 15
                        iconColor: settingsBtnMouse.containsMouse ? Theme.accent : Theme.fg
                    }

                    ToolTip.visible: settingsBtnMouse.containsMouse
                    ToolTip.delay: 500
                    ToolTip.text: "Settings"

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

                // Lock Circle Button
                Rectangle {
                    width: 34
                    height: 34
                    radius: 17
                    color: lockBtnMouse.containsMouse ? Theme.bgTertiary : Theme.bgSecondary
                    border.width: 1
                    border.color: Qt.rgba(Theme.fg.r, Theme.fg.g, Theme.fg.b, 0.06)

                    SvgIcon {
                        anchors.centerIn: parent
                        flat: true
                        icon: "lock"
                        iconSize: 15
                        iconColor: lockBtnMouse.containsMouse ? Theme.accent : Theme.fg
                    }

                    ToolTip.visible: lockBtnMouse.containsMouse
                    ToolTip.delay: 500
                    ToolTip.text: "Lock Screen"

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

                // Power Menu Tonal Accent Circle Button
                Rectangle {
                    width: 34
                    height: 34
                    radius: 17
                    color: powerBtnMouse.containsMouse
                        ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.28)
                        : Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.16)

                    SvgIcon {
                        anchors.centerIn: parent
                        flat: true
                        icon: "power"
                        iconSize: 15
                        iconColor: Theme.accent
                    }

                    ToolTip.visible: powerBtnMouse.containsMouse
                    ToolTip.delay: 500
                    ToolTip.text: "Power Menu"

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

            // Hero Row: 2x2 Icon-Only Box (Game Mode, Night Light, Caffeine, DND) + Stacked Wi-Fi / Bluetooth
            RowLayout {
                id: topSplitRow

                Layout.fillWidth: true
                spacing: 10

                // 2x2 Icon-Only Bento Box (zero visible text)
                Rectangle {
                    id: quickModesBox

                    Layout.preferredWidth: Math.floor((topSplitRow.width - topSplitRow.spacing) / 2)
                    Layout.fillWidth: true
                    implicitHeight: 124
                    radius: 24
                    color: Theme.bgSecondary
                    border.width: 1
                    border.color: Qt.rgba(Theme.fg.r, Theme.fg.g, Theme.fg.b, 0.06)

                    GridLayout {
                        anchors.centerIn: parent
                        columns: 2
                        rowSpacing: 12
                        columnSpacing: 18

                        // Game Mode
                        Rectangle {
                            readonly property bool active: DisplayProfileService.gameModeActive

                            width: 46
                            height: 46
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

                            width: 46
                            height: 46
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

                            width: 46
                            height: 46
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

                            width: 46
                            height: 46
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
                    Layout.preferredWidth: Math.ceil((topSplitRow.width - topSplitRow.spacing) / 2)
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

                    Layout.preferredWidth: Math.floor((hwCaptureRow.width - hwCaptureRow.spacing) / 2)
                    Layout.fillWidth: true
                    implicitHeight: 54
                    radius: 20
                    color: fanTileMouse.containsMouse ? Theme.bgTertiary : Theme.bgSecondary
                    border.width: 1
                    border.color: fanTileMouse.containsMouse
                        ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.45)
                        : Qt.rgba(Theme.fg.r, Theme.fg.g, Theme.fg.b, 0.05)

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 11
                        anchors.rightMargin: 10
                        spacing: 6

                        Rectangle {
                            width: 32
                            height: 32
                            radius: 16
                            color: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.18)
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
                                text: "Fan & RGB"
                                customSize: Constants.sizeSm
                                font.weight: Font.DemiBold
                                color: Theme.fg
                                elide: Text.ElideRight
                                Layout.fillWidth: true
                            }

                            ThemedText {
                                text: (fanRgbPage.fanMode.charAt(0).toUpperCase() + fanRgbPage.fanMode.slice(1))
                                    + " · " + fanRgbPage.cpuRpm + " RPM"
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

                    Layout.preferredWidth: Math.ceil((hwCaptureRow.width - hwCaptureRow.spacing) / 2)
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
                    Layout.fillWidth: true
                    implicitHeight: 36
                }
            }

            // Clean Audio Bar: Mic Mute toggle + Output Selector + Expandable Mic/Input Details
            Rectangle {
                Layout.fillWidth: true
                implicitHeight: audioCardCol.implicitHeight + 14
                radius: 20
                color: Theme.bgSecondary
                border.width: 1
                border.color: Qt.rgba(Theme.fg.r, Theme.fg.g, Theme.fg.b, 0.05)

                ColumnLayout {
                    id: audioCardCol

                    anchors.fill: parent
                    anchors.leftMargin: 10
                    anchors.rightMargin: 10
                    anchors.topMargin: 7
                    anchors.bottomMargin: 7
                    spacing: 8

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8

                        // Quick Mic Mute Circle
                        Rectangle {
                            width: 32
                            height: 32
                            radius: 16
                            color: AudioService.micMuted
                                ? Theme.accent
                                : (micQuickMouse.containsMouse ? Theme.bgTertiary : Qt.rgba(Theme.fg.r, Theme.fg.g, Theme.fg.b, 0.07))

                            SvgIcon {
                                anchors.centerIn: parent
                                flat: true
                                icon: AudioService.micMuted ? "microphone-off" : "microphone"
                                iconSize: 15
                                iconColor: AudioService.micMuted ? Theme.bg : Theme.fg
                            }

                            ToolTip.visible: micQuickMouse.containsMouse
                            ToolTip.delay: 500
                            ToolTip.text: AudioService.micMuted ? "Unmute Mic" : ("Mute Mic (" + Math.round(AudioService.micVolume) + "%)")

                            MouseArea {
                                id: micQuickMouse

                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: AudioService.setMicMuted(!AudioService.micMuted)
                            }
                        }

                        ThemedSelect {
                            id: audioOutputSelect

                            Layout.fillWidth: true
                            label: "Output"
                            customSize: Constants.sizeXs
                            model: root.audioOutputLabels
                            currentIndex: root.audioOutputIndex
                            comboWidth: 190
                            comboRadius: 12
                            fallbackText: "Select output"
                            onActivated: (index) => root.selectAudioOutput(index)
                        }

                        // Expand Mic Slider & Input Dropdown
                        Rectangle {
                            width: 28
                            height: 28
                            radius: 14
                            color: audioMoreMouse.containsMouse ? Theme.bgTertiary : "transparent"

                            SvgIcon {
                                anchors.centerIn: parent
                                flat: true
                                icon: "chevron-down"
                                iconSize: 14
                                iconColor: root.showAudioDetails ? Theme.accent : Theme.muted
                                rotation: root.showAudioDetails ? 180 : 0

                                Behavior on rotation {
                                    NumberAnimation { duration: Constants.animFast }
                                }
                            }

                            ToolTip.visible: audioMoreMouse.containsMouse
                            ToolTip.delay: 500
                            ToolTip.text: root.showAudioDetails ? "Hide mic controls" : "Mic level & input"

                            MouseArea {
                                id: audioMoreMouse

                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.showAudioDetails = !root.showAudioDetails
                            }
                        }
                    }

                    ControlSlider {
                        id: micSlider

                        visible: root.showAudioDetails
                        Layout.fillWidth: true
                        implicitHeight: 34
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

                    ThemedSelect {
                        id: micInputSelect

                        visible: root.showAudioDetails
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

            // Tonal Compact Now Playing Media Pill (shown when media player active)
            Rectangle {
                visible: root.hasActiveMedia
                Layout.fillWidth: true
                implicitHeight: 62
                radius: 20
                color: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.12)
                border.width: 1
                border.color: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.25)

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 10
                    anchors.rightMargin: 10
                    spacing: 10

                    Item {
                        width: 44
                        height: 44
                        Layout.alignment: Qt.AlignVCenter

                        Rectangle {
                            anchors.fill: parent
                            radius: 12
                            color: Theme.bgSecondary
                            visible: ccArtImage.status !== Image.Ready

                            SvgIcon {
                                anchors.centerIn: parent
                                flat: true
                                icon: "music"
                                iconSize: 18
                                iconColor: Theme.accent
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
                            radius: 12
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
                        spacing: 0

                        ThemedText {
                            text: MprisService.activePlayer ? (MprisService.activePlayer.trackTitle || "Unknown Track") : ""
                            customSize: Constants.sizeSm
                            font.weight: Font.DemiBold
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

                    Rectangle {
                        width: 28
                        height: 28
                        radius: 14
                        color: prevBtnMouse.containsMouse ? Qt.rgba(Theme.fg.r, Theme.fg.g, Theme.fg.b, 0.1) : "transparent"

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

                    // M3 Squircle / Expressive Play-Pause Button
                    Rectangle {
                        width: 38
                        height: 38
                        radius: MprisService.isPlaying ? 12 : 19
                        color: playBtnMouse.containsMouse ? Qt.lighter(Theme.accent, 1.06) : Theme.accent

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

                        Behavior on radius {
                            NumberAnimation {
                                duration: Constants.animFast
                            }
                        }
                    }

                    Rectangle {
                        width: 28
                        height: 28
                        radius: 14
                        color: nextBtnMouse.containsMouse ? Qt.rgba(Theme.fg.r, Theme.fg.g, Theme.fg.b, 0.1) : "transparent"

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
