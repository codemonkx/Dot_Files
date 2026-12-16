import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.Core
import qs.Core.Components
import qs.Core.Services
import qs.Modules.Settings.Components

AppContainer {
    id: root

    AppGroup {
        title: "Screen Time Today"
        icon: "clock"

        RowLayout {
            Layout.fillWidth: true
            spacing: Constants.sizeLg

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 4

                ThemedText {
                    text: ScreenTimeService.formatDuration(ScreenTimeService.totalSeconds)
                    customSize: 28
                    font.bold: true
                    color: Theme.accent
                }

                ThemedText {
                    text: "Active window: " + (ScreenTimeService.currentApp !== "" ? ScreenTimeService.currentApp : "Desktop") + "  •  Date: " + ScreenTimeService.currentDate
                    customSize: Constants.sizeSm
                    color: Theme.muted
                }
            }

            ThemedButton {
                text: "Reset Today"
                onClicked: ScreenTimeService.resetToday()
            }
        }
    }

    AppGroup {
        title: "App Usage Breakdown"
        icon: "apps"
        showDividers: false

        ThemedText {
            visible: ScreenTimeService.topApps.length === 0
            text: "Tracking active applications... usage will appear here shortly."
            customSize: Constants.sizeSm
            color: Theme.muted
            Layout.fillWidth: true
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: Constants.sizeSm
            visible: ScreenTimeService.topApps.length > 0

            Repeater {
                model: ScreenTimeService.topApps

                delegate: Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 54
                    radius: Constants.sizeSm
                    color: Theme.bgTertiary
                    border.width: 1
                    border.color: Theme.border

                    ColumnLayout {
                        anchors.fill: parent
                        anchors.leftMargin: Constants.sizeMd
                        anchors.rightMargin: Constants.sizeMd
                        anchors.topMargin: Constants.sizeXs
                        anchors.bottomMargin: Constants.sizeXs
                        spacing: 6

                        RowLayout {
                            Layout.fillWidth: true

                            ThemedText {
                                text: modelData.name
                                customSize: Constants.sizeMd
                                font.weight: Font.Medium
                                color: Theme.fg
                                elide: Text.ElideRight
                                Layout.fillWidth: true
                            }

                            ThemedText {
                                text: ScreenTimeService.formatDuration(modelData.seconds) + "  (" + Math.round(modelData.share * 100) + "%)"
                                customSize: Constants.sizeSm
                                font.bold: true
                                color: Theme.accent
                            }
                        }

                        Rectangle {
                            Layout.fillWidth: true
                            height: 6
                            radius: 3
                            color: Theme.bgSecondary

                            Rectangle {
                                width: Math.max(6, parent.width * Math.min(1, modelData.share))
                                height: parent.height
                                radius: 3
                                color: Theme.accent
                            }
                        }
                    }
                }
            }
        }
    }
}
