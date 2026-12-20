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

    implicitHeight: 46
    radius: 23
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
                radius: 19
                color: isCurrent
                    ? Theme.accent
                    : (segMouse.containsMouse ? Theme.bgTertiary : "transparent")

                ThemedText {
                    anchors.centerIn: parent
                    text: modelData.label
                    customSize: Constants.sizeXs
                    font.weight: isCurrent ? Font.Bold : Font.Medium
                    color: isCurrent ? Theme.bg : (segMouse.containsMouse ? Theme.fg : Theme.muted)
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
