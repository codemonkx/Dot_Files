import "./Components"
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import qs.Core
import qs.Core.Components
import qs.Core.Services

Item {
    id: root

    property string typedPassword: ""

    LockScreenIpcController {
        id: ipcController

        onLockRequested: {
            if (!lockManager.locked) {
                ipcController.reset();
                lockManager.locked = true;
            }
        }
        onToggleLockRequested: {
            if (!lockManager.locked) {
                ipcController.reset();
                lockManager.locked = true;
            } else {
                lockManager.locked = false;
            }
        }
        onUnlockRequested: lockManager.locked = false
    }

    WlSessionLock {
        id: lockManager

        onLockedChanged: {
            if (locked)
                root.typedPassword = "";

        }

        WlSessionLockSurface {
            id: lockSurface

            Rectangle {
                id: mainOverlay

                property bool ready: false

                Component.onCompleted: ready = true
                anchors.fill: parent
                color: Theme.bg
                opacity: 1
                state: ipcController.unlocking ? "unlocking" : (ready ? "locked" : "hidden")
                states: [
                    State {
                        name: "hidden"

                        PropertyChanges {
                            target: bgRect
                            opacity: 0
                        }

                        PropertyChanges {
                            target: dimOverlay
                            opacity: 1
                        }

                        PropertyChanges {
                            target: mainContent
                            opacity: 0
                        }

                        PropertyChanges {
                            target: mainContentTranslate
                            y: 20
                        }

                        PropertyChanges {
                            target: mainContentScale
                            xScale: 0.98
                            yScale: 0.98
                        }

                        PropertyChanges {
                            target: clockGroup
                            opacity: 0
                        }

                        PropertyChanges {
                            target: clockTranslate
                            y: -20
                        }

                        PropertyChanges {
                            target: authBox
                            opacity: 0
                        }

                        PropertyChanges {
                            target: authTranslate
                            y: 24
                        }

                    },
                    State {
                        name: "locked"

                        PropertyChanges {
                            target: bgRect
                            opacity: 1
                        }

                        PropertyChanges {
                            target: dimOverlay
                            opacity: 0
                        }

                        PropertyChanges {
                            target: mainContent
                            opacity: 1
                        }

                        PropertyChanges {
                            target: mainContentTranslate
                            y: 0
                        }

                        PropertyChanges {
                            target: mainContentScale
                            xScale: 1
                            yScale: 1
                        }

                        PropertyChanges {
                            target: clockGroup
                            opacity: 1
                        }

                        PropertyChanges {
                            target: clockTranslate
                            y: 0
                        }

                        PropertyChanges {
                            target: authBox
                            opacity: 1
                        }

                        PropertyChanges {
                            target: authTranslate
                            y: 0
                        }

                    },
                    State {
                        name: "unlocking"

                        PropertyChanges {
                            target: bgRect
                            opacity: 1
                        }

                        PropertyChanges {
                            target: dimOverlay
                            opacity: 0
                        }

                        PropertyChanges {
                            target: mainContent
                            opacity: 0
                        }

                        PropertyChanges {
                            target: mainContentTranslate
                            y: -40
                        }

                        PropertyChanges {
                            target: mainContentScale
                            xScale: 1.02
                            yScale: 1.02
                        }

                    }
                ]
                transitions: [
                    Transition {
                        to: "locked"

                        SequentialAnimation {
                            ParallelAnimation {
                                NumberAnimation {
                                    target: bgRect
                                    property: "opacity"
                                    duration: Constants.animExpressive
                                    easing.type: Easing.OutCubic
                                }

                                NumberAnimation {
                                    target: dimOverlay
                                    property: "opacity"
                                    duration: Constants.animNormal
                                    easing.type: Easing.OutExpo
                                }

                                NumberAnimation {
                                    target: mainContent
                                    property: "opacity"
                                    duration: Constants.animNormal
                                    easing.type: Easing.OutCubic
                                }

                                NumberAnimation {
                                    target: mainContentTranslate
                                    property: "y"
                                    duration: Constants.animExpressive
                                    easing.type: Easing.OutCubic
                                }

                                NumberAnimation {
                                    targets: [mainContentScale]
                                    properties: "xScale,yScale"
                                    duration: Constants.animExpressive
                                    easing.type: Easing.OutCubic
                                }

                                NumberAnimation {
                                    target: clockGroup
                                    property: "opacity"
                                    duration: Constants.animExpressive
                                    easing.type: Easing.OutCubic
                                }

                                NumberAnimation {
                                    target: clockTranslate
                                    property: "y"
                                    duration: Math.round(Constants.animExpressive * 1.1)
                                    easing.type: Easing.OutBack
                                    easing.overshoot: 1.08
                                }

                                NumberAnimation {
                                    target: authBox
                                    property: "opacity"
                                    duration: Constants.animSlow
                                    easing.type: Easing.OutCubic
                                }

                                NumberAnimation {
                                    target: authTranslate
                                    property: "y"
                                    duration: Math.round(Constants.animExpressive * 1.1)
                                    easing.type: Easing.OutBack
                                    easing.overshoot: 1.15
                                }

                            }

                            ScriptAction {
                                script: authBox.forceFocus()
                            }

                        }

                    },
                    Transition {
                        to: "unlocking"

                        SequentialAnimation {
                            ParallelAnimation {
                                NumberAnimation {
                                    target: mainContent
                                    property: "opacity"
                                    duration: Math.round(Constants.animNormal * 0.9)
                                    easing.type: Easing.OutCubic
                                }

                                NumberAnimation {
                                    target: mainContentTranslate
                                    property: "y"
                                    duration: Constants.animNormal
                                    easing.type: Easing.OutCubic
                                }

                                NumberAnimation {
                                    targets: [mainContentScale]
                                    properties: "xScale,yScale"
                                    duration: Constants.animNormal
                                    easing.type: Easing.OutCubic
                                }

                            }

                            ScriptAction {
                                script: lockManager.locked = false
                            }

                        }

                    }
                ]

                Background {
                    id: bgRect

                    anchors.fill: parent
                }

                Rectangle {
                    id: dimOverlay

                    anchors.fill: parent
                    color: Theme.bg
                    opacity: 0
                }

                Item {
                    id: mainContent

                    anchors.fill: parent
                    transform: [
                        Translate {
                            id: mainContentTranslate
                        },
                        Scale {
                            id: mainContentScale

                            origin.x: mainContent.width / 2
                            origin.y: mainContent.height / 2
                        }
                    ]

                    ColumnLayout {
                        id: centerGroup

                        anchors.centerIn: parent
                        anchors.verticalCenterOffset: -Constants.sizeLg
                        spacing: Constants.size2Xl
                        width: Math.min(parent.width - 48, 520)

                        ClockGroup {
                            id: clockGroup

                            Layout.alignment: Qt.AlignHCenter

                            transform: Translate {
                                id: clockTranslate
                            }

                        }

                        AuthBox {
                            id: authBox

                            Layout.alignment: Qt.AlignHCenter
                            backgroundItem: bgRect
                            typedPassword: root.typedPassword
                            authFailed: ipcController.authFailed
                            authenticating: ipcController.authenticating
                            locked: lockManager.locked
                            onPasswordChanged: (text) => {
                                root.typedPassword = text;
                                if (text.length > 0)
                                    ipcController.authFailed = false;

                            }
                            onSubmitPassword: (pwd) => {
                                ipcController.submitPassword(pwd);
                            }
                            onClearRequested: () => {
                                root.typedPassword = "";
                                ipcController.authFailed = false;
                            }

                            transform: Translate {
                                id: authTranslate
                            }

                        }

                    }

                    // Top-left Greeting + Weather pill
                    Rectangle {
                        anchors.top: parent.top
                        anchors.left: parent.left
                        anchors.margins: 28
                        height: 38
                        width: topLeftRow.implicitWidth + 28
                        radius: height / 2
                        color: Qt.rgba(Theme.bg.r, Theme.bg.g, Theme.bg.b, 0.55)
                        border.width: 1
                        border.color: Theme.border

                        RowLayout {
                            id: topLeftRow

                            anchors.centerIn: parent
                            spacing: 8

                            SvgIcon {
                                icon: WeatherService.hasData ? WeatherService.iconName : "sparkles"
                                iconSize: 15
                                iconColor: Theme.accent
                                flat: true
                            }

                            ThemedText {
                                text: {
                                    let h = SystemInfoService.currentTime.getHours();
                                    let greet = h < 12 ? "GOOD MORNING" : (h < 18 ? "GOOD AFTERNOON" : "GOOD EVENING");
                                    return WeatherService.hasData ? (greet + "  ·  " + WeatherService.tempC + " " + WeatherService.condition.toUpperCase()) : greet;
                                }
                                customSize: 11
                                font.weight: Font.Bold
                                font.letterSpacing: 1.1
                                color: Theme.fg
                            }
                        }
                    }

                    // Top-right Status + Power actions pill
                    Rectangle {
                        anchors.top: parent.top
                        anchors.right: parent.right
                        anchors.margins: 28
                        height: 38
                        width: topRightRow.implicitWidth + 24
                        radius: height / 2
                        color: Qt.rgba(Theme.bg.r, Theme.bg.g, Theme.bg.b, 0.55)
                        border.width: 1
                        border.color: Theme.border

                        RowLayout {
                            id: topRightRow

                            anchors.centerIn: parent
                            spacing: 10

                            RowLayout {
                                spacing: 5
                                visible: SystemInfoService.hasBattery

                                SvgIcon {
                                    icon: SystemInfoService.isPluggedIn ? "battery-charging" : "battery"
                                    iconSize: 15
                                    iconColor: Theme.accent
                                    flat: true
                                }

                                ThemedText {
                                    text: SystemInfoService.batteryPercentage
                                    customSize: 12
                                    font.weight: Font.DemiBold
                                    color: Theme.fg
                                }
                            }

                            Rectangle {
                                width: 1
                                height: 14
                                color: Theme.border
                                visible: SystemInfoService.hasBattery
                            }

                            SvgIconButton {
                                icon: "moon"
                                iconSize: 15
                                flat: true
                                onClicked: lockPowerProc.run("systemctl suspend")
                            }

                            SvgIconButton {
                                icon: "refresh"
                                iconSize: 15
                                flat: true
                                onClicked: lockPowerProc.run("systemctl reboot")
                            }

                            SvgIconButton {
                                icon: "power"
                                iconSize: 15
                                flat: true
                                onClicked: lockPowerProc.run("systemctl poweroff")
                            }
                        }

                        Process {
                            id: lockPowerProc

                            function run(cmd) {
                                command = ["sh", "-c", cmd];
                                startDetached();
                            }
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        z: -1
                        onClicked: {
                            root.typedPassword = "";
                            ipcController.authFailed = false;
                            authBox.forceFocus();
                        }
                    }

                }

            }

        }

    }

}
