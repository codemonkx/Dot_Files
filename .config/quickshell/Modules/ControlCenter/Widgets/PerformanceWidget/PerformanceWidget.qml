import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.Core
import qs.Core.Components
import qs.Core.Services

// Material 3 Connected Segmented Button Group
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

    implicitHeight: 38
    radius: 19
    color: Theme.bgSecondary
    border.width: 1
    border.color: Qt.rgba(Theme.fg.r, Theme.fg.g, Theme.fg.b, 0.08)

    RowLayout {
        anchors.fill: parent
        anchors.margins: 3
        spacing: 3

        Repeater {
            model: root.profilesList

            delegate: Rectangle {
                readonly property bool isCurrent: root.powerProfile === modelData.id

                Layout.fillWidth: true
                Layout.fillHeight: true
                radius: 16
                color: isCurrent
                    ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.24)
                    : (segMouse.containsMouse ? Theme.bgTertiary : "transparent")
                border.width: isCurrent ? 1 : 0
                border.color: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.45)

                RowLayout {
                    anchors.centerIn: parent
                    spacing: 4

                    SvgIcon {
                        visible: isCurrent
                        flat: true
                        icon: "check"
                        iconSize: 12
                        iconColor: Theme.accent
                    }

                    ThemedText {
                        text: modelData.label
                        customSize: 11
                        font.weight: isCurrent ? Font.Bold : Font.Medium
                        color: isCurrent ? Theme.accent : (segMouse.containsMouse ? Theme.fg : Theme.muted)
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
