import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.Core
import qs.Core.Components
import qs.Core.Services

Rectangle {
    id: root

    readonly property string powerProfile: SystemInfoService.powerProfile
    readonly property var profilesList: {
        let list = [
            { "id": "power-saver", "label": "ECO",      "desc": "Battery priority" },
            { "id": "balanced",    "label": "BALANCED", "desc": "Adaptive clock" }
        ];
        if (SystemInfoService.hasPerformanceProfile)
            list.push({ "id": "performance", "label": "PERF", "desc": "Max clock" });
        return list;
    }

    implicitHeight: mainCol.implicitHeight + Constants.sizeMd * 2
    radius: 12
    color: Theme.bgSecondary
    border.width: 1
    border.color: Theme.border

    ColumnLayout {
        id: mainCol

        anchors.fill: parent
        anchors.margins: Constants.sizeMd
        spacing: Constants.sizeXs

        RowLayout {
            Layout.fillWidth: true

            ThemedText {
                text: "POWER // PROFILE"
                customSize: Constants.size2Xs
                font.bold: true
                font.letterSpacing: 1.1
                color: Theme.muted
                Layout.fillWidth: true
            }

            ThemedText {
                text: {
                    if (root.powerProfile === "power-saver") return "LOW POWER";
                    if (root.powerProfile === "performance") return "MAX BOOST";
                    return "STANDARD";
                }
                customSize: Constants.size2Xs
                font.bold: true
                font.letterSpacing: 0.8
                color: Theme.accent
            }
        }

        // 1-Click Segmented Bento Bar
        RowLayout {
            Layout.fillWidth: true
            spacing: 6

            Repeater {
                model: root.profilesList

                delegate: Rectangle {
                    readonly property bool isCurrent: root.powerProfile === modelData.id

                    Layout.fillWidth: true
                    implicitHeight: 38
                    radius: 8
                    color: isCurrent
                        ? Theme.accent
                        : (segMouse.containsMouse ? Theme.bgTertiary : Theme.bg)
                    border.width: 1
                    border.color: isCurrent ? Theme.accent : Theme.border

                    RowLayout {
                        anchors.centerIn: parent
                        spacing: 6

                        Rectangle {
                            width: 6
                            height: 6
                            radius: 3
                            color: isCurrent ? Theme.bg : Theme.muted
                            opacity: isCurrent ? 1.0 : 0.45
                        }

                        ThemedText {
                            text: modelData.label
                            customSize: Constants.sizeXs
                            font.bold: true
                            font.letterSpacing: 0.6
                            color: isCurrent ? Theme.bg : Theme.fg
                        }
                    }

                    MouseArea {
                        id: segMouse

                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: SystemInfoService.applyProfile(modelData.id)
                    }
                }
            }
        }
    }
}
