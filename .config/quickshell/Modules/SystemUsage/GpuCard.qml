import QtQuick
import QtQuick.Layouts
import qs.Core
import qs.Core.Components
import qs.Core.Services

SystemUsageCard {
    id: root

    property int selectedIndex: 0
    readonly property var gpus: SystemStats.gpus.length > 0 ? SystemStats.gpus : (SystemStats.hasGpu ? [{
        "name": SystemStats.gpuName,
        "temp": SystemStats.gpuTemp,
        "usage": SystemStats.gpuUsage,
        "vram": SystemStats.gpuVram
    }] : [])
    readonly property var currentGpu: gpus.length > 0 ? gpus[Math.min(selectedIndex, gpus.length - 1)] : null
    readonly property var gpuLabels: root.gpus.map((gpu) => {
        return root.gpuLabel(gpu);
    })
    readonly property var gpuTextMap: {
        let map = {
        };
        for (let i = 0; i < root.gpuLabels.length; i++) map[root.gpuLabels[i]] = root.gpuLabels[i]
        return map;
    }

    function cleanName(name) {
        if (!name)
            return "GPU";

        return name.replace(/\(R\)|\(TM\)/g, "").replace(/\s*(?:Corporation|Graphics\s*Controller|Graphics|Laptop\s*GPU|Mobile|PCIe|DirectX)\s*/gi, " ").replace(/\s+/g, " ").trim();
    }

    function gpuLabel(gpu) {
        return gpu ? cleanName(gpu.name) : "";
    }

    function gpuShortTag(gpu, idx) {
        let n = (gpu && gpu.name ? gpu.name : "").toLowerCase();
        if (n.indexOf("intel") !== -1 || n.indexOf("uhd") !== -1 || n.indexOf("iris") !== -1)
            return "iGPU";
        if (n.indexOf("nvidia") !== -1 || n.indexOf("geforce") !== -1 || n.indexOf("rtx") !== -1 || n.indexOf("gtx") !== -1 || n.indexOf("radeon") !== -1)
            return "dGPU";
        return "GPU " + (idx + 1);
    }

    visible: root.gpus.length > 0
    icon: "gpu"
    usage: root.currentGpu ? Math.round(root.currentGpu.usage || 0) : 0

    ColumnLayout {
        spacing: Constants.size3Xs
        Layout.fillWidth: true

        ThemedText {
            visible: root.gpus.length > 1 && root.currentGpu !== null
            text: root.gpuLabel(root.currentGpu)
            customSize: 10
            color: Theme.muted
            elide: Text.ElideRight
            Layout.fillWidth: true
        }

        SystemUsageMetric {
            label: "temp"
            value: root.currentGpu ? (root.currentGpu.temp || "0°C") : "0°C"
        }

        SystemUsageMetric {
            label: "vram"
            value: root.currentGpu ? (root.currentGpu.vram || "GPU Active") : "GPU Active"
            visible: root.currentGpu && root.currentGpu.vram !== "None"
        }

    }

    // Title: plain label with a single GPU, clickable dGPU / iGPU pill switcher when there are several
    titleSlot: Item {
        width: parent.width
        implicitHeight: root.gpus.length > 1 ? 26 : titleLabel.implicitHeight

        ThemedText {
            id: titleLabel

            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width
            visible: root.gpus.length <= 1
            text: root.currentGpu ? root.gpuLabel(root.currentGpu) : ""
            customSize: Constants.sizeSm
            font.weight: Font.DemiBold
            elide: Text.ElideRight
            color: Theme.fg
        }

        Rectangle {
            visible: root.gpus.length > 1
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            implicitWidth: gpuSwitchRow.implicitWidth + 6
            height: 26
            radius: 13
            color: Theme.bgSecondary
            border.width: 1
            border.color: Theme.border

            Row {
                id: gpuSwitchRow

                anchors.centerIn: parent
                spacing: 3

                Repeater {
                    model: root.gpus

                    delegate: Rectangle {
                        readonly property bool isSelected: index === root.selectedIndex

                        implicitWidth: tagTxt.implicitWidth + 16
                        height: 20
                        radius: 10
                        color: isSelected ? Theme.bgAccent : (pillHover.hovered ? Theme.bgTertiary : "transparent")
                        border.width: isSelected ? 1 : 0
                        border.color: isSelected ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.45) : "transparent"

                        ThemedText {
                            id: tagTxt

                            anchors.centerIn: parent
                            text: root.gpuShortTag(modelData, index)
                            customSize: 10
                            font.weight: isSelected ? Font.Bold : Font.Medium
                            color: isSelected ? Theme.accent : Theme.muted
                        }

                        HoverHandler {
                            id: pillHover
                            cursorShape: Qt.PointingHandCursor
                        }

                        TapHandler {
                            onTapped: root.selectedIndex = index
                        }
                    }
                }
            }
        }

        // Keep the index valid when the GPU list changes externally
        Connections {
            function onGpusChanged() {
                if (root.selectedIndex >= root.gpus.length)
                    root.selectedIndex = 0;
            }

            target: root
        }

    }

}
