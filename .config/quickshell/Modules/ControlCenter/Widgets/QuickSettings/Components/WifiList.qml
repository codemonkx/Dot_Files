import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import qs.Core
import qs.Core.Components

Rectangle {
    id: root

    property bool expanded: false
    property bool isActive: false
    property var wifiList: []
    property bool isScanning: false
    property bool timedOut: false
    property bool isVisible: true
    property bool isConnecting: false
    property string connectError: ""
    property string pendingSsid: ""
    readonly property var savedList: {
        let res = [];
        for (let i = 0; i < root.wifiList.length; i++) {
            if (root.wifiList[i].saved || root.wifiList[i].active)
                res.push(root.wifiList[i]);

        }
        return res;
    }
    readonly property var availableList: {
        let res = [];
        for (let i = 0; i < root.wifiList.length; i++) {
            if (!root.wifiList[i].saved && !root.wifiList[i].active)
                res.push(root.wifiList[i]);

        }
        return res;
    }

    signal connect(string ssid, string password)
    signal refreshRequested()

    onExpandedChanged: {
        if (!expanded) {
            pendingSsid = "";
            passwordField.text = "";
        }
    }

    function submitPending() {
        if (root.pendingSsid === "" || passwordField.text === "")
            return ;

        root.connect(root.pendingSsid, passwordField.text);
    }

    function getWifiIcon(signal) {
        let sig = parseInt(signal) || 0;
        if (sig <= 25)
            return "wifi-0";

        if (sig <= 50)
            return "wifi-1";

        if (sig <= 75)
            return "wifi-2";

        return "wifi";
    }

    Layout.fillWidth: true
    Layout.fillHeight: expanded
    implicitHeight: expanded ? Math.max(wifiListCol.implicitHeight, 80) : 0
    opacity: expanded ? 1 : 0
    visible: opacity > 0
    clip: true
    radius: 0
    color: "transparent"
    border.width: 0

    ColumnLayout {
        anchors.centerIn: parent
        spacing: Constants.sizeSm
        visible: root.expanded && root.wifiList.length === 0

        Item {
            Layout.alignment: Qt.AlignHCenter
            width: Constants.size2Xl
            height: Constants.size2Xl
            visible: root.isScanning

            SvgIcon {
                anchors.centerIn: parent
                icon: "reload"
                iconColor: Theme.accent
                iconSize: Constants.sizeLg
                flat: true
            }

            RotationAnimation on rotation {
                from: 0
                to: 360
                duration: Constants.animExpressive * 2
                loops: Animation.Infinite
                running: root.expanded && root.isScanning && root.wifiList.length === 0 && Constants.durationFactor > 0
            }

        }

        SvgIcon {
            Layout.alignment: Qt.AlignHCenter
            icon: "wifi-off"
            iconColor: Theme.muted
            iconSize: Constants.size2Xl
            flat: true
            visible: !root.isScanning
        }

        ThemedText {
            Layout.alignment: Qt.AlignHCenter
            text: root.isScanning ? "Searching for networks..." : "No networks found"
            color: root.isScanning ? Theme.fg : Theme.muted
            font.bold: root.isScanning
        }

        ThemedText {
            Layout.alignment: Qt.AlignHCenter
            text: "Make sure Wi-Fi is turned on or tap reload"
            color: Theme.muted
            customSize: Constants.sizeXs + 2
            visible: !root.isScanning
        }

    }

    ColumnLayout {
        id: wifiListCol

        anchors.fill: parent
        visible: root.wifiList.length > 0
        spacing: Constants.sizeSm

        Rectangle {
            id: passwordPromptBox

            Layout.fillWidth: true
            implicitHeight: promptCol.implicitHeight + Constants.sizeMd * 2
            radius: Constants.sizeLg
            color: Theme.bgSecondary
            border.width: 1
            border.color: root.connectError !== "" ? Theme.accentComplementary : Theme.border
            visible: root.expanded && root.pendingSsid !== ""

            ColumnLayout {
                id: promptCol

                anchors.fill: parent
                anchors.margins: Constants.sizeMd
                spacing: Constants.sizeXs

                RowLayout {
                    Layout.fillWidth: true
                    spacing: Constants.sizeXs

                    ThemedText {
                        text: "Connect to " + root.pendingSsid
                        customSize: Constants.sizeSm
                        font.bold: true
                        color: Theme.fg
                        elide: Text.ElideRight
                        Layout.fillWidth: true
                    }

                    SvgIconButton {
                        icon: "x"
                        iconSize: Constants.sizeSm
                        flat: true
                        onClicked: {
                            root.pendingSsid = "";
                            passwordField.text = "";
                        }
                    }
                }

                ThemedTextField {
                    id: passwordField

                    isPassword: true
                    placeholderText: "Enter Wi-Fi password..."
                    onEditingFinished: root.submitPending()
                }

                ThemedText {
                    visible: root.connectError !== ""
                    text: root.connectError
                    customSize: Constants.sizeXs + 1
                    color: Theme.accentComplementary
                    wrapMode: Text.WordWrap
                    Layout.fillWidth: true
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: Constants.sizeSm

                    Item {
                        Layout.fillWidth: true
                    }

                    ThemedButton {
                        text: "Cancel"
                        textColor: Theme.muted
                        onClicked: {
                            root.pendingSsid = "";
                            passwordField.text = "";
                        }
                    }

                    ThemedButton {
                        text: root.isConnecting ? "Connecting..." : "Connect"
                        disabled: root.isConnecting || passwordField.text === ""
                        onClicked: root.submitPending()
                    }
                }
            }
        }

        ScrollView {
            Layout.fillWidth: true
            Layout.fillHeight: true
            contentWidth: availableWidth
            clip: true
            ScrollBar.vertical.policy: ScrollBar.AsNeeded

            ColumnLayout {
                width: parent.width
                spacing: Constants.sizeMd

                // Saved / Known Networks
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: Constants.sizeSm
                    visible: root.savedList.length > 0

                    ThemedText {
                        text: "SAVED NETWORKS"
                        customSize: Constants.sizeXs + 2
                        font.weight: Font.Bold
                        font.letterSpacing: 0.8
                        color: Theme.muted
                        Layout.fillWidth: true
                        Layout.leftMargin: Constants.size2Xs
                    }

                    Repeater {
                        model: root.savedList

                        ControlCenterListDelegate {
                            Layout.fillWidth: true
                            width: parent.width
                            titleText: modelData.ssid
                            subtitleText: modelData.active ? ("Connected • " + (modelData.signal > 75 ? "Excellent signal" : (modelData.signal > 50 ? "Good signal" : "Weak signal"))) : (modelData.signal > 75 ? "Excellent signal" : (modelData.signal > 50 ? "Good signal" : "Weak signal"))
                            iconName: root.getWifiIcon(modelData.signal)
                            isActive: modelData.active
                            canForget: true
                            onClicked: {
                                root.pendingSsid = "";
                                root.connect(modelData.ssid, "");
                            }
                            onActionClicked: {
                                settingsProc.running = true;
                            }
                            onDisconnectClicked: {
                                disconnectProc.command = ["python3", Quickshell.shellDir + "/Modules/ControlCenter/scripts/wifi.py", "disconnect", modelData.ssid];
                                disconnectProc.running = true;
                            }
                            onForgetClicked: {
                                forgetProc.command = ["python3", Quickshell.shellDir + "/Modules/ControlCenter/scripts/wifi.py", "forget", modelData.ssid];
                                forgetProc.running = true;
                            }
                        }

                    }

                }

                // Available Networks (Never connected)
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: Constants.sizeSm
                    visible: root.availableList.length > 0

                    ThemedText {
                        text: "AVAILABLE NETWORKS"
                        customSize: Constants.sizeXs + 2
                        font.weight: Font.Bold
                        font.letterSpacing: 0.8
                        color: Theme.muted
                        Layout.fillWidth: true
                        Layout.leftMargin: Constants.size2Xs
                    }

                    Repeater {
                        model: root.availableList

                        ControlCenterListDelegate {
                            Layout.fillWidth: true
                            width: parent.width
                            titleText: modelData.ssid
                            subtitleText: (modelData.security && modelData.security !== "--" ? (modelData.security + " • ") : "") + (modelData.signal > 75 ? "Excellent signal" : (modelData.signal > 50 ? "Good signal" : "Weak signal"))
                            iconName: root.getWifiIcon(modelData.signal)
                            isActive: false
                            onClicked: {
                                if (!modelData.security || modelData.security === "--") {
                                    root.pendingSsid = "";
                                    root.connect(modelData.ssid, "");
                                } else if (root.pendingSsid === modelData.ssid) {
                                    root.pendingSsid = "";
                                    passwordField.text = "";
                                } else {
                                    root.pendingSsid = modelData.ssid;
                                    passwordField.text = "";
                                    passwordField.textField.forceActiveFocus();
                                }
                            }
                        }

                    }

                }

            }

        }

    }

    Process {
        id: settingsProc

        command: ["nm-connection-editor"]
    }

    Process {
        id: disconnectProc

        onRunningChanged: {
            if (!running)
                root.refreshRequested();

        }
    }

    Process {
        id: forgetProc

        onRunningChanged: {
            if (!running)
                root.refreshRequested();

        }
    }

    transform: Translate {
        y: root.expanded ? 0 : -Constants.sizeSm

        Behavior on y {
            NumberAnimation {
                duration: Constants.animNormal
                easing.type: Easing.OutCubic
            }

        }

    }

    Behavior on Layout.preferredHeight {
        NumberAnimation {
            duration: Constants.animNormal
            easing.type: root.expanded ? Easing.OutExpo : Easing.OutCubic
        }

    }

    Behavior on opacity {
        NumberAnimation {
            duration: Constants.animNormal
            easing.type: root.expanded ? Easing.Linear : Easing.OutCubic
        }

    }

}
