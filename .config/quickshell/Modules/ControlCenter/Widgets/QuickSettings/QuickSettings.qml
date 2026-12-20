import "Components"
import QtQuick
import QtQuick.Controls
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
            spacing: Constants.sizeMd
            x: root.activePageIndex === 0 ? 0 : -parent.width

            // Clean Header Action Strip
            RowLayout {
                Layout.fillWidth: true
                spacing: Constants.sizeXs

                ThemedText {
                    text: "Quick Settings"
                    customSize: Constants.sizeMd
                    font.bold: true
                    color: Theme.fg
                    Layout.leftMargin: 4
                    Layout.fillWidth: true
                }

                // Settings Square-Rounded Button
                Rectangle {
                    width: 32
                    height: 32
                    radius: 9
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
                        onClicked: AppState.openWidget("minflair_settings")
                    }
                }

                // Lock Screen Square-Rounded Button
                Rectangle {
                    width: 32
                    height: 32
                    radius: 9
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
                        onClicked: Quickshell.execDetached(["qs", "ipc", "call", "lockScreen", "lock"])
                    }
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 10

                // Asymmetric macOS Bento Top Cluster (Left Connectivity Card + Right 2x2 Squares)
                RowLayout {
                    id: bentoTopRow

                    Layout.fillWidth: true
                    spacing: 10

                    // Left Connectivity Stack Card (exact 50% width, 138px tall)
                    Rectangle {
                        Layout.preferredWidth: Math.floor((bentoTopRow.width - bentoTopRow.spacing) / 2)
                        Layout.fillWidth: true
                        implicitHeight: 138
                        radius: 16
                        color: Theme.bgSecondary
                        border.width: 1
                        border.color: Theme.border
                        clip: true

                        ColumnLayout {
                            anchors.fill: parent
                            anchors.margins: 4
                            spacing: 2

                            WifiControl {
                                id: wifiControl

                                flatRow: true
                                Layout.fillWidth: true
                                Layout.fillHeight: true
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

                            Divider {
                                Layout.fillWidth: true
                                Layout.leftMargin: 8
                                Layout.rightMargin: 8
                            }

                            BluetoothControl {
                                id: btControl

                                flatRow: true
                                Layout.fillWidth: true
                                Layout.fillHeight: true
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

                    // Right 2x2 Square Bento Grid (exact 50% width, 65 + 8 + 65 = 138px tall)
                    GridLayout {
                        id: middleControlsGrid

                        Layout.preferredWidth: Math.ceil((bentoTopRow.width - bentoTopRow.spacing) / 2)
                        Layout.fillWidth: true
                        columns: 2
                        rowSpacing: 8
                        columnSpacing: 8

                        NightLightControl {
                            id: nightLightBtn

                            bentoSquare: true
                            Layout.fillWidth: true
                        }

                        CaffeineControl {
                            id: caffeineBtn

                            bentoSquare: true
                            Layout.fillWidth: true
                        }

                        GameModeControl {
                            id: gamepadBtn

                            bentoSquare: true
                            Layout.fillWidth: true
                        }

                        BatteryLimitControl {
                            id: batteryLimitBtn

                            bentoSquare: true
                            Layout.fillWidth: true
                            isVisible: root.quickSettingsOpen
                        }
                    }
                }

                // Fan & RGB Keyboard Bento Card
                Rectangle {
                    id: fanRgbTile

                    Layout.fillWidth: true
                    implicitHeight: 58
                    radius: 16
                    color: fanTileMouse.containsMouse ? Theme.bgTertiary : Theme.bgSecondary
                    border.width: 1
                    border.color: fanTileMouse.containsMouse ? Theme.accent : Theme.border

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 12
                        anchors.rightMargin: 14
                        spacing: 10

                        Rectangle {
                            width: 36
                            height: 36
                            radius: 10
                            color: Theme.bgTertiary
                            border.width: 1
                            border.color: Theme.border
                            Layout.alignment: Qt.AlignVCenter

                            SvgIcon {
                                anchors.centerIn: parent
                                flat: true
                                icon: "tune"
                                iconSize: 16
                                iconColor: Theme.accent
                            }
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            Layout.alignment: Qt.AlignVCenter
                            spacing: 1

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
                                    + (fanRgbPage.musicSync ? "  •  Music Sync" : "")
                                customSize: Constants.sizeXs
                                color: Theme.muted
                                elide: Text.ElideRight
                                Layout.fillWidth: true
                            }
                        }

                        Rectangle {
                            width: 14
                            height: 14
                            radius: 5
                            color: Qt.rgba(fanRgbPage.rgbR / 255, fanRgbPage.rgbG / 255, fanRgbPage.rgbB / 255, 1.0)
                            border.width: 1
                            border.color: Theme.border
                        }

                        SvgIcon {
                            flat: true
                            icon: "chevron-right"
                            iconSize: 15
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

                // Display & Audio Sliders + Devices Bento Card
                Rectangle {
                    Layout.fillWidth: true
                    implicitHeight: sliderCol.implicitHeight + 28
                    radius: 16
                    color: Theme.bgSecondary
                    border.width: 1
                    border.color: Theme.border

                    ColumnLayout {
                        id: sliderCol

                        anchors.fill: parent
                        anchors.margins: 14
                        spacing: Constants.sizeSm

                        BrightnessSlider {
                            Layout.fillWidth: true
                            isVisible: root.quickSettingsOpen
                        }

                        VolumeSlider {
                            Layout.fillWidth: true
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

                        Divider {
                            Layout.fillWidth: true
                            Layout.topMargin: 2
                            Layout.bottomMargin: 2
                        }

                        ThemedSelect {
                            id: audioOutputSelect

                            Layout.fillWidth: true
                            label: "Output"
                            customSize: Constants.sizeSm
                            model: root.audioOutputLabels
                            currentIndex: root.audioOutputIndex
                            comboWidth: 220
                            comboRadius: 10
                            fallbackText: "Select output"
                            onActivated: (index) => root.selectAudioOutput(index)
                        }

                        ThemedSelect {
                            id: micInputSelect

                            Layout.fillWidth: true
                            label: "Input"
                            customSize: Constants.sizeSm
                            model: root.micInputLabels
                            currentIndex: root.micInputIndex
                            comboWidth: 220
                            comboRadius: 10
                            fallbackText: "Select microphone"
                            onActivated: (index) => root.selectMicInput(index)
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
