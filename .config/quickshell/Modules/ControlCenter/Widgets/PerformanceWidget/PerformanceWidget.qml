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
            { "id": "power-saver", "label": "Power Saver" },
            { "id": "balanced",    "label": "Balanced" }
        ];
        if (SystemInfoService.hasPerformanceProfile)
            list.push({ "id": "performance", "label": "Performance" });
        return list;
    }

    implicitHeight: 44
    radius: 14
    color: Theme.bgSecondary
    border.width: 1
    border.color: Theme.border

    RowLayout {
        anchors.fill: parent
        anchors.margins: 4
        spacing: 4

        Repeater {
            model: root.profilesList

            delegate: Rectangle {
                readonly property bool isCurrent: root.powerProfile === modelData.id

                Layout.fillWidth: true
                Layout.fillHeight: true
                radius: 10
                color: isCurrent
                    ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.20)
                    : (segMouse.containsMouse ? Theme.bgTertiary : "transparent")
                border.width: isCurrent ? 1 : 0
                border.color: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.55)

                ThemedText {
                    anchors.centerIn: parent
                    text: modelData.label
                    customSize: Constants.sizeXs
                    font.weight: isCurrent ? Font.Bold : Font.Medium
                    color: isCurrent ? Theme.accent : (segMouse.containsMouse ? Theme.fg : Theme.muted)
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
