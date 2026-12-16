import "Components"
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import qs.Core
import qs.Core.Components
import qs.Core.Services
import qs.Modules.Settings.Components

AppContainer {
    id: wallpaperRoot

    property var wallpaperFolders: []
    property string folderStatusMsg: ""
    property bool folderStatusError: false
    readonly property string folderScript: Quickshell.env("HOME") + "/.config/hypr/manage_wallpaper_folders.py"

    function refreshFolders() {
        listFoldersProc.running = false;
        listFoldersProc.running = true;
    }

    function addFolderPath(path) {
        let p = (path || "").trim();
        if (p === "") {
            folderStatusMsg = "Enter a folder path or click Browse";
            folderStatusError = true;
            return ;
        }
        addFolderProc.command = ["python3", wallpaperRoot.folderScript, "add", p];
        addFolderProc.running = false;
        addFolderProc.running = true;
    }

    function removeFolderPath(path) {
        removeFolderProc.command = ["python3", wallpaperRoot.folderScript, "remove", path];
        removeFolderProc.running = false;
        removeFolderProc.running = true;
    }

    function browseFolder() {
        browseFolderProc.running = false;
        browseFolderProc.running = true;
    }

    Component.onCompleted: refreshFolders()

    Process {
        id: listFoldersProc

        command: ["python3", wallpaperRoot.folderScript, "list"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    let res = JSON.parse(text.trim());
                    if (res && res.success && Array.isArray(res.sources))
                        wallpaperRoot.wallpaperFolders = res.sources;
                } catch (e) {
                    console.error("Failed to parse wallpaper folders:", e);
                }
            }
        }
    }

    Process {
        id: addFolderProc

        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    let res = JSON.parse(text.trim());
                    if (res.success) {
                        wallpaperRoot.folderStatusMsg = res.message || "Folder added";
                        wallpaperRoot.folderStatusError = false;
                        folderInput.text = "";
                        wallpaperRoot.refreshFolders();
                    } else {
                        wallpaperRoot.folderStatusMsg = res.error || "Could not add folder";
                        wallpaperRoot.folderStatusError = true;
                    }
                } catch (e) {
                    wallpaperRoot.folderStatusMsg = "Failed to add folder";
                    wallpaperRoot.folderStatusError = true;
                }
            }
        }
    }

    Process {
        id: removeFolderProc

        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    let res = JSON.parse(text.trim());
                    if (res.success) {
                        wallpaperRoot.folderStatusMsg = res.message || "Folder removed";
                        wallpaperRoot.folderStatusError = false;
                        wallpaperRoot.refreshFolders();
                    } else {
                        wallpaperRoot.folderStatusMsg = res.error || "Could not remove folder";
                        wallpaperRoot.folderStatusError = true;
                    }
                } catch (e) {
                }
            }
        }
    }

    Process {
        id: browseFolderProc

        command: ["python3", wallpaperRoot.folderScript, "browse"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    let res = JSON.parse(text.trim());
                    if (res && res.success && res.path)
                        wallpaperRoot.addFolderPath(res.path);
                } catch (e) {
                }
            }
        }
    }

    AppGroup {
        title: "Wallpaper Locations"
        icon: "picture"
        showDividers: false

        ThemedText {
            text: "Folders scanned for your wallpaper selector and auto-shuffle"
            customSize: Constants.sizeXs + 2
            color: Theme.muted
            Layout.fillWidth: true
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: Constants.sizeXs

            Repeater {
                model: wallpaperRoot.wallpaperFolders

                delegate: Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 52
                    radius: Constants.sizeSm
                    color: Theme.bgTertiary
                    border.width: 1
                    border.color: Theme.border

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: Constants.sizeMd
                        anchors.rightMargin: Constants.sizeSm
                        spacing: Constants.sizeSm

                        SvgIcon {
                            icon: "picture"
                            iconSize: Constants.sizeMd
                            iconColor: Theme.accent
                            flat: true
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 2

                            ThemedText {
                                text: modelData.name || modelData.path
                                customSize: Constants.sizeSm
                                font.bold: true
                                color: Theme.fg
                                elide: Text.ElideRight
                                Layout.fillWidth: true
                            }

                            ThemedText {
                                text: modelData.path
                                customSize: 10
                                color: Theme.muted
                                elide: Text.ElideMiddle
                                Layout.fillWidth: true
                            }
                        }

                        Rectangle {
                            implicitWidth: countTxt.implicitWidth + 14
                            implicitHeight: 22
                            radius: 11
                            color: Theme.bgAccent

                            ThemedText {
                                id: countTxt

                                anchors.centerIn: parent
                                text: (modelData.count || 0) + " wallpapers"
                                customSize: 10
                                font.bold: true
                                color: Theme.accent
                            }
                        }

                        SvgIconButton {
                            icon: "trash"
                            iconSize: Constants.sizeSm
                            iconColor: Theme.muted
                            flat: true
                            onClicked: wallpaperRoot.removeFolderPath(modelData.path)
                        }
                    }
                }
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: Constants.sizeSm

            ThemedTextField {
                id: folderInput

                Layout.fillWidth: true
                placeholderText: "Add folder path (e.g. ~/Pictures/Wallpapers)"
                Keys.onReturnPressed: wallpaperRoot.addFolderPath(text)
            }

            ThemedButton {
                text: "Add"
                primary: true
                onClicked: wallpaperRoot.addFolderPath(folderInput.text)
            }

            ThemedButton {
                text: "Browse..."
                onClicked: wallpaperRoot.browseFolder()
            }
        }

        ThemedText {
            visible: wallpaperRoot.folderStatusMsg !== ""
            text: wallpaperRoot.folderStatusMsg
            customSize: Constants.sizeXs + 2
            color: wallpaperRoot.folderStatusError ? "#f38ba8" : Theme.accent
            Layout.fillWidth: true
        }
    }

    AppGroup {
        title: "Screen Framing & Cropping"
        icon: "picture-spark"
        showDividers: false

        WallpaperCropPreview {
            Layout.fillWidth: true
        }

        SettingSegmented {
            label: "Scaling Mode"
            description: "How wallpapers adapt across different aspect ratios"
            model: [{
                "text": "Crop (Fill)",
                "value": "crop"
            }, {
                "text": "Fit",
                "value": "fit"
            }, {
                "text": "Stretch",
                "value": "stretch"
            }]
            currentValue: HyprlandService.wpResizeMode
            onActivated: (val) => {
                HyprlandService.wpResizeMode = val;
            }
        }

    }

    AppGroup {
        title: "Automation & Transitions"
        icon: "sparkles"

        SettingToggle {
            label: "Auto-shuffle Wallpapers"
            bindTarget: HyprlandService
            bindProperty: "wpAutoShuffle"
        }

        SettingSpinBox {
            enabled: HyprlandService.wpAutoShuffle
            opacity: enabled ? 1 : 0.5
            label: "Shuffle Interval"
            from: 1
            to: 60
            stepSize: 1
            value: HyprlandService.wpShuffleInterval
            suffix: " min"
            decimals: 0
            onMoved: (val) => {
                HyprlandService.wpShuffleInterval = Math.round(val);
            }
        }

        ThemedSelect {
            label: "Transition Type"
            model: ["none", "grow", "fade", "wipe", "wave", "random"]
            currentIndex: {
                if (!HyprlandService.wpEnableTransitions)
                    return 0;

                let idx = model.indexOf(HyprlandService.wpTransitionType);
                return idx !== -1 ? idx : 1;
            }
            onActivated: (index) => {
                let val = model[index];
                if (val === "none") {
                    HyprlandService.wpEnableTransitions = false;
                } else {
                    HyprlandService.wpEnableTransitions = true;
                    HyprlandService.wpTransitionType = val;
                }
            }
        }

        ThemedSelect {
            label: "Transition Position"
            model: ["top-left", "top", "top-right", "left", "center", "right", "bottom-left", "bottom", "bottom-right"]
            currentIndex: {
                let idx = model.indexOf(HyprlandService.wpTransitionPos);
                return idx !== -1 ? idx : 4;
            }
            onActivated: (index) => {
                HyprlandService.wpTransitionPos = model[index];
            }
            enabled: HyprlandService.wpEnableTransitions && HyprlandService.wpTransitionType !== "random"
            opacity: enabled ? 1 : 0.5

            Behavior on opacity {
                NumberAnimation {
                    duration: Constants.animFast
                }

            }

        }

        ColumnLayout {
            spacing: Constants.sizeLg
            Layout.fillWidth: true
            enabled: HyprlandService.wpEnableTransitions
            opacity: enabled ? 1 : 0.5

            SettingSegmented {
                label: "Transition Speed"
                model: [{
                    "text": "Slow",
                    "value": 60
                }, {
                    "text": "Normal",
                    "value": 120
                }, {
                    "text": "Fast",
                    "value": 180
                }, {
                    "text": "Ultra",
                    "value": 240
                }]
                currentValue: HyprlandService.wpTransitionStep
                onActivated: (val) => {
                    HyprlandService.wpTransitionStep = val;
                }
            }

            Divider {
            }

            SettingSegmented {
                label: "Transition Frame Rate"
                model: [{
                    "text": "30",
                    "value": 30
                }, {
                    "text": "60",
                    "value": 60
                }, {
                    "text": "120",
                    "value": 120
                }, {
                    "text": "144",
                    "value": 144
                }]
                currentValue: HyprlandService.wpTransitionFps
                onActivated: (val) => {
                    HyprlandService.wpTransitionFps = val;
                }
            }

            Divider {
                visible: HyprlandService.wpTransitionType === "wipe" || HyprlandService.wpTransitionType === "wave"
            }

            ThemedSlider {
                label: "Transition Angle"
                from: 0
                to: 360
                stepSize: 10
                value: HyprlandService.wpTransitionAngle
                suffix: "°"
                decimals: 0
                visible: HyprlandService.wpTransitionType === "wipe" || HyprlandService.wpTransitionType === "wave"
                onMoved: (val) => {
                    HyprlandService.wpTransitionAngle = Math.round(val);
                }
            }

            Behavior on opacity {
                NumberAnimation {
                    duration: Constants.animFast
                }

            }

        }

    }

}
