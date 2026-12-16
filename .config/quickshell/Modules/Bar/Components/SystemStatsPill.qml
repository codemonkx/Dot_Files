import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import qs.Core
import qs.Core.Components
import qs.Core.Services

Item {
    id: root

    readonly property int gpuUsage: {
        let maxUsage = SystemStats.gpuUsage;
        for (let i = 0; i < SystemStats.gpus.length; i++)
            maxUsage = Math.max(maxUsage, SystemStats.gpus[i].usage || 0);
        return Math.round(maxUsage);
    }
    readonly property string gpuTempText: {
        let temp = SystemStats.gpuTemp;
        for (let i = 0; i < SystemStats.gpus.length; i++) {
            let current = SystemStats.gpus[i].temp || "";
            if (current !== "" && current !== "0°C")
                temp = current;
        }
        return temp;
    }

    implicitHeight: SettingsService.barWidgetHeight
    implicitWidth: statsRow.implicitWidth
    Layout.preferredHeight: implicitHeight
    Layout.preferredWidth: implicitWidth
    Layout.minimumWidth: implicitWidth
    Layout.fillWidth: false
    Layout.alignment: Qt.AlignVCenter

    RowLayout {
        id: statsRow

        anchors.left: parent.left
        anchors.verticalCenter: parent.verticalCenter
        spacing: Constants.sizeSm

        Row {
            spacing: 5
            Layout.alignment: Qt.AlignVCenter

            Text {
                text: "\uf4bc"
                font.family: "JetBrainsMono NF"
                font.pixelSize: 13
                color: SystemStats.cpuUsage >= 80 ? Theme.accentComplementary : Theme.muted
                anchors.verticalCenter: parent.verticalCenter
            }
            ThemedText {
                text: Math.round(SystemStats.cpuUsage) + "%"
                customSize: 11
                font.bold: true
                anchors.verticalCenter: parent.verticalCenter
            }
        }

        Row {
            spacing: 5
            Layout.alignment: Qt.AlignVCenter

            Text {
                text: "\uefc5"
                font.family: "JetBrainsMono NF"
                font.pixelSize: 13
                color: SystemStats.memUsage >= 85 ? Theme.accentComplementary : Theme.muted
                anchors.verticalCenter: parent.verticalCenter
            }
            ThemedText {
                text: Math.round(SystemStats.memUsage) + "%"
                customSize: 11
                font.bold: true
                anchors.verticalCenter: parent.verticalCenter
            }
        }

        Row {
            spacing: 5
            Layout.alignment: Qt.AlignVCenter

            Text {
                text: "\udb82\udcae"
                font.family: "JetBrainsMono NF"
                font.pixelSize: 14
                color: root.gpuUsage >= 85 ? Theme.accentComplementary : Theme.muted
                anchors.verticalCenter: parent.verticalCenter
            }
            ThemedText {
                text: root.gpuUsage + "%"
                customSize: 11
                font.bold: true
                anchors.verticalCenter: parent.verticalCenter
            }
        }

        Row {
            spacing: 5
            Layout.alignment: Qt.AlignVCenter

            Text {
                text: SystemInfoService.isPluggedIn ? "\udb80\udc84" : "\udb80\udc79"
                font.family: "JetBrainsMono NF"
                font.pixelSize: 14
                color: SystemInfoService.isPluggedIn ? Theme.accent : Theme.fg
                anchors.verticalCenter: parent.verticalCenter
            }
            ThemedText {
                text: SystemInfoService.batteryLevel + "%"
                customSize: 11
                font.bold: true
                anchors.verticalCenter: parent.verticalCenter
            }
        }

    }

    MouseArea {
        id: mouseArea

        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: AppState.toggleWidget("systemUsage")
    }

    ToolTip {
        parent: root
        visible: mouseArea.containsMouse
        text: "CPU " + Math.round(SystemStats.cpuUsage) + "% (" + SystemStats.cpuTemp + ")   •   RAM " + Math.round(SystemStats.memUsage) + "%   •   GPU " + root.gpuUsage + "% (" + root.gpuTempText + ")\nClick for full system usage"
        delay: 300
    }

}
