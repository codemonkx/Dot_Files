import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.Core
import qs.Core.Components
import qs.Core.Services

// Material 3 Connected Segmented Button Group with sliding pill animation
Rectangle {
    id: root

    readonly property string powerProfile: SystemInfoService.powerProfile
    readonly property var profilesList: {
        let list = [
            { "id": "power-saver", "label": "Power Saver" },
            { "id": "balanced",    "label": "Balanced" }
        ];
        if (SystemInfoService.hasPerformanceProfile)
            list.push({ "id": "performance", "label": "Performance" });
        return list;
    }
    readonly property int activeIndex: {
        for (let i = 0; i < profilesList.length; i++) {
            if (profilesList[i].id === powerProfile)
                return i;
        }
        return 0;
    }

    implicitHeight: 38
    radius: 19
    color: Theme.bgSecondary
    border.width: 1
    border.color: Qt.rgba(Theme.fg.r, Theme.fg.g, Theme.fg.b, 0.08)

    Item {
        id: segTrack

        readonly property int segCount: Math.max(1, root.profilesList.length)
        readonly property real segGap: 3
        readonly property real segW: (width - segGap * (segCount - 1)) / segCount

        anchors.fill: parent
        anchors.margins: 3

        // Sliding active highlight pill
        Rectangle {
            id: activePill

            visible: root.profilesList.length > 0
            x: root.activeIndex * (segTrack.segW + segTrack.segGap)
            y: 0
            width: Math.max(0, segTrack.segW)
            height: segTrack.height
            radius: 16
            color: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.24)
            border.width: 1
            border.color: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.45)

            Behavior on x {
                NumberAnimation {
                    duration: 240
                    easing.type: Easing.OutCubic
                }
            }

            Behavior on width {
                NumberAnimation {
                    duration: 200
                    easing.type: Easing.OutCubic
                }
            }
        }

        RowLayout {
            anchors.fill: parent
            spacing: segTrack.segGap

            Repeater {
                model: root.profilesList

                delegate: Rectangle {
                    readonly property bool isCurrent: root.powerProfile === modelData.id

                    Layout.preferredWidth: 1
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    radius: 16
                    color: (!isCurrent && segMouse.containsMouse) ? Theme.bgTertiary : "transparent"
                    scale: segMouse.pressed ? 0.96 : 1

                    RowLayout {
                        anchors.centerIn: parent
                        spacing: isCurrent ? 4 : 0

                        SvgIcon {
                            flat: true
                            icon: "check"
                            iconSize: 12
                            iconColor: Theme.accent
                            Layout.preferredWidth: isCurrent ? 12 : 0
                            Layout.preferredHeight: 12
                            opacity: isCurrent ? 1 : 0
                            scale: isCurrent ? 1 : 0.4
                            clip: true

                            Behavior on Layout.preferredWidth {
                                NumberAnimation {
                                    duration: 200
                                    easing.type: Easing.OutCubic
                                }
                            }

                            Behavior on opacity {
                                NumberAnimation {
                                    duration: 180
                                }
                            }

                            Behavior on scale {
                                NumberAnimation {
                                    duration: 200
                                    easing.type: Easing.OutBack
                                }
                            }
                        }

                        ThemedText {
                            text: modelData.label
                            customSize: 11
                            font.weight: isCurrent ? Font.Bold : Font.Medium
                            color: isCurrent ? Theme.accent : (segMouse.containsMouse ? Theme.fg : Theme.muted)

                            Behavior on color {
                                ColorAnimation {
                                    duration: 180
                                }
                            }
                        }

                        Behavior on spacing {
                            NumberAnimation {
                                duration: 200
                                easing.type: Easing.OutCubic
                            }
                        }
                    }

                    MouseArea {
                        id: segMouse

                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: SystemInfoService.applyProfile(modelData.id)
                    }

                    Behavior on color {
                        ColorAnimation {
                            duration: 150
                        }
                    }

                    Behavior on scale {
                        NumberAnimation {
                            duration: 140
                            easing.type: Easing.OutQuad
                        }
                    }
                }
            }
        }
    }
}
