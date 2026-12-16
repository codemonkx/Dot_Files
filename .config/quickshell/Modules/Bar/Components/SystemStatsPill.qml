import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import qs.Core
import qs.Core.Components
import qs.Core.Services

Item {
    id: root

    function findGpuByKind(kind) {
        for (let i = 0; i < SystemStats.gpus.length; i++) {
            let g = SystemStats.gpus[i];
            let n = (g && g.name ? g.name : "").toLowerCase();
            let isIgpu = n.indexOf("intel") !== -1 || n.indexOf("uhd") !== -1 || n.indexOf("iris") !== -1;
            if (kind === "igpu" && isIgpu)
                return g;
            if (kind === "dgpu" && !isIgpu)
                return g;
        }
        return null;
    }

    readonly property int gpuUsage: {
        let mode = SettingsService.barGpuMode;
        if (mode === "dgpu" || mode === "igpu") {
            let match = findGpuByKind(mode);
            if (match)
                return Math.round(match.usage || 0);
        }
        let maxUsage = SystemStats.gpuUsage;
        for (let i = 0; i < SystemStats.gpus.length; i++)
            maxUsage = Math.max(maxUsage, SystemStats.gpus[i].usage || 0);
        return Math.round(maxUsage);
    }
    readonly property string gpuTempText: {
        let mode = SettingsService.barGpuMode;
        if (mode === "dgpu" || mode === "igpu") {
            let match = findGpuByKind(mode);
            if (match && match.temp)
                return match.temp;
        }
        let temp = SystemStats.gpuTemp;
        for (let i = 0; i < SystemStats.gpus.length; i++) {
            let current = SystemStats.gpus[i].temp || "";
            if (current !== "" && current !== "0°C")
                temp = current;
        }
        return temp;
    }
    readonly property string gpuModeLabel: SettingsService.barGpuMode === "dgpu" ? "dGPU" : (SettingsService.barGpuMode === "igpu" ? "iGPU" : "Auto")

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
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        cursorShape: Qt.PointingHandCursor
        onClicked: (mouse) => {
            if (mouse.button === Qt.RightButton) {
                let order = ["auto", "dgpu", "igpu"];
                let idx = order.indexOf(SettingsService.barGpuMode);
                SettingsService.barGpuMode = order[(idx + 1) % order.length];
            } else {
                AppState.toggleWidget("systemUsage");
            }
        }
    }

    ToolTip {
        parent: root
        visible: mouseArea.containsMouse
        text: "CPU " + Math.round(SystemStats.cpuUsage) + "% (" + SystemStats.cpuTemp + ")   •   RAM " + Math.round(SystemStats.memUsage) + "%   •   GPU [" + root.gpuModeLabel + "] " + root.gpuUsage + "% (" + root.gpuTempText + ")\nLeft-click: System Usage   •   Right-click: Switch GPU"
        delay: 300
    }

}
