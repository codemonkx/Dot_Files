import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import qs.Core
import qs.Core.Components
import qs.Core.Services
import qs.Modules.Settings.Components

AppContainer {
    id: root

    property bool typingSoundEnabled: false
    property int typingVolume: 100
    property string activeTypingPack: "audio_pack_1"
    property var typingPacks: []
    property string typingStatusMsg: ""

    readonly property string _typingDir: Quickshell.env("HOME") + "/.config/hypr/scripts/typing_sound"

    function refreshTypingPacks() {
        packCmdProc.running = false;
        packCmdProc.command = ["python3", root._typingDir + "/manage_packs.py", "list"];
        packCmdProc.running = true;
    }

    function runPackAction(args) {
        packCmdProc.running = false;
        packCmdProc.command = ["python3", root._typingDir + "/manage_packs.py"].concat(args);
        packCmdProc.running = true;
    }

    Component.onCompleted: {
        typingCheckProc.running = true;
        refreshTypingPacks();
    }

    Process {
        id: typingCheckProc

        command: ["sh", "-c", "pgrep -f typing_sound.py >/dev/null 2>&1"]
        onExited: (code) => {
            root.typingSoundEnabled = (code === 0);
        }
    }

    Process {
        id: packCmdProc

        onExited: function(exitCode) {
            if (exitCode === 0) {
                try {
                    let parsed = JSON.parse(packCmdOut.text.trim());
                    root.activeTypingPack = parsed.active || "audio_pack_1";
                    if (parsed.volume !== undefined)
                        root.typingVolume = parsed.volume;
                    root.typingPacks = parsed.packs || [];
                    root.typingStatusMsg = "";
                } catch (e) {
                }
            } else {
                let err = packCmdErr.text.trim();
                if (err !== "")
                    root.typingStatusMsg = err;
            }
        }

        stdout: StdioCollector {
            id: packCmdOut
        }

        stderr: StdioCollector {
            id: packCmdErr
        }
    }

    Process {
        id: pickSoundProc

        property bool folderMode: false

        command: folderMode
            ? ["zenity", "--file-selection", "--directory", "--title=Select Typing Sound Pack Folder"]
            : ["zenity", "--file-selection", "--title=Select Keystroke Audio File", "--file-filter=Audio files | *.wav *.ogg *.mp3 *.flac *.m4a"]

        onExited: function(exitCode) {
            if (exitCode === 0) {
                let chosen = pickSoundOut.text.trim();
                if (chosen !== "") {
                    let customName = packNameField.text.trim();
                    let args = folderMode ? ["import-folder", chosen] : ["import-file", chosen];
                    if (customName !== "")
                        args.push(customName);
                    packNameField.text = "";
                    root.runPackAction(args);
                }
            }
        }

        stdout: StdioCollector {
            id: pickSoundOut
        }
    }

    AppGroup {
        title: "Typing Sound"
        icon: "volume"

        SettingToggle {
            label: "Enable Typing Sound"
            description: "Play mechanical keystroke audio (or press SUPER + U)"
            bindTarget: root
            bindProperty: "typingSoundEnabled"
            onCheckedChanged: {
                if (checked === root.typingSoundEnabled) {
                    let action = checked ? "start" : "stop";
                    Quickshell.execDetached(["sh", "-c", "\"" + root._typingDir + "/toggle.sh\" " + action]);
                }
            }
        }

        // Interactive Volume Progress Bar Slider
        ColumnLayout {
            Layout.fillWidth: true
            spacing: Constants.sizeXs

            RowLayout {
                Layout.fillWidth: true

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2

                    ThemedText {
                        text: "Sound Level"
                        customSize: Constants.sizeMd
                        font.weight: Font.Medium
                        color: Theme.fg
                    }

                    ThemedText {
                        text: "Adjust typing sound playback volume"
                        customSize: Constants.sizeXs
                        color: Theme.muted
                    }
                }

                ThemedText {
                    text: root.typingVolume + "%"
                    customSize: Constants.sizeSm
                    font.bold: true
                    color: Theme.accent
                }
            }

            Item {
                id: volSlider

                Layout.fillWidth: true
                Layout.preferredHeight: 26

                function updateFromX(mouseX) {
                    let ratio = Math.max(0, Math.min(1, mouseX / Math.max(1, width)));
                    let pct = Math.round(ratio * 100);
                    if (pct !== root.typingVolume) {
                        root.typingVolume = pct;
                        Quickshell.execDetached(["python3", root._typingDir + "/manage_packs.py", "volume", String(pct)]);
                    }
                }

                // Progress bar track
                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.left: parent.left
                    anchors.right: parent.right
                    height: 8
                    radius: 4
                    color: Theme.bgSecondary

                    Rectangle {
                        width: Math.max(8, parent.width * (root.typingVolume / 100))
                        height: parent.height
                        radius: 4
                        color: Theme.accent
                    }
                }

                // Draggable thumb
                Rectangle {
                    x: Math.max(0, Math.min(parent.width - width, (parent.width - width) * (root.typingVolume / 100)))
                    anchors.verticalCenter: parent.verticalCenter
                    width: 18
                    height: 18
                    radius: 9
                    color: Theme.fg
                    border.width: 2
                    border.color: Theme.accent
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onPressed: (mouse) => volSlider.updateFromX(mouse.x)
                    onPositionChanged: (mouse) => {
                        if (pressed)
                            volSlider.updateFromX(mouse.x);
                    }
                }
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: Constants.sizeSm

            RowLayout {
                Layout.fillWidth: true

                ThemedText {
                    text: "Sound Packs"
                    customSize: Constants.sizeMd
                    font.weight: Font.Medium
                    color: Theme.fg
                    Layout.fillWidth: true
                }

                ThemedButton {
                    text: "Open Folder"
                    onClicked: Quickshell.execDetached(["xdg-open", Quickshell.env("HOME") + "/.config/typing-sound"])
                }

                ThemedButton {
                    text: "Refresh"
                    onClicked: root.refreshTypingPacks()
                }
            }

            Repeater {
                model: root.typingPacks

                delegate: Rectangle {
                    readonly property bool isActive: modelData.name === root.activeTypingPack

                    Layout.fillWidth: true
                    Layout.preferredHeight: 52
                    radius: Constants.sizeSm
                    color: isActive ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.12) : Theme.bgTertiary
                    border.width: 1
                    border.color: isActive ? Theme.accent : Theme.border

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: Constants.sizeMd
                        anchors.rightMargin: Constants.sizeSm
                        spacing: Constants.sizeSm

                        Rectangle {
                            width: 8
                            height: 8
                            radius: 4
                            color: isActive ? Theme.accent : Theme.muted
                            opacity: isActive ? 1.0 : 0.45
                            Layout.alignment: Qt.AlignVCenter
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            Layout.alignment: Qt.AlignVCenter
                            spacing: 2

                            ThemedText {
                                text: modelData.name
                                customSize: Constants.sizeMd
                                font.weight: isActive ? Font.DemiBold : Font.Medium
                                color: isActive ? Theme.accent : Theme.fg
                                elide: Text.ElideRight
                                Layout.fillWidth: true
                            }

                            ThemedText {
                                text: modelData.wavCount + (modelData.wavCount === 1 ? " sound" : " sounds") + (isActive ? "  •  Active" : "")
                                customSize: Constants.sizeXs
                                color: Theme.muted
                            }
                        }

                        ThemedButton {
                            text: "Test"
                            visible: modelData.sample !== ""
                            onClicked: Quickshell.execDetached(["paplay", "--volume=" + Math.round(root.typingVolume * 65536 / 100), modelData.sample])
                        }

                        ThemedButton {
                            text: isActive ? "Active" : "Use"
                            enabled: !isActive
                            onClicked: root.runPackAction(["select", modelData.name])
                        }

                        ThemedButton {
                            text: "Delete"
                            visible: !modelData.builtin
                            onClicked: root.runPackAction(["delete", modelData.name])
                        }
                    }
                }
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: Constants.sizeSm

            ThemedText {
                text: "Add New Sound or Pack"
                customSize: Constants.sizeMd
                font.weight: Font.Medium
                color: Theme.fg
            }

            ThemedText {
                text: "Import a .wav/.mp3/.ogg keystroke sound or a WayClick-style folder of .wav files"
                customSize: Constants.sizeXs
                color: Theme.muted
                wrapMode: Text.WordWrap
                Layout.fillWidth: true
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: Constants.sizeSm

                ThemedTextField {
                    id: packNameField

                    Layout.fillWidth: true
                    placeholderText: "Pack name (optional, e.g. cherry_mx)"
                }

                ThemedButton {
                    text: "Add Audio File..."
                    onClicked: {
                        pickSoundProc.folderMode = false;
                        pickSoundProc.running = false;
                        pickSoundProc.running = true;
                    }
                }

                ThemedButton {
                    text: "Import Folder..."
                    onClicked: {
                        pickSoundProc.folderMode = true;
                        pickSoundProc.running = false;
                        pickSoundProc.running = true;
                    }
                }
            }

            ThemedText {
                visible: root.typingStatusMsg !== ""
                text: root.typingStatusMsg
                customSize: Constants.sizeXs
                color: "#EF4444"
                wrapMode: Text.WordWrap
                Layout.fillWidth: true
            }
        }
    }

    AppGroup {
        title: "Default Applications"
        icon: "star"

        ThemedSelect {
            id: browserSelect

            label: "Default Browser"
            description: "Used by launcher web search"
            model: {
                let browsers = ["system"];
                for (let i = 0; i < SettingsService.availableBrowsers.length; i++) browsers.push(SettingsService.availableBrowsers[i].id)
                return browsers;
            }
            currentIndex: {
                if (!SettingsService.launcherBrowser)
                    return 0;

                let idx = model.indexOf(SettingsService.launcherBrowser);
                return idx !== -1 ? idx : 0;
            }
            textMap: {
                let map = {
                    "system": "System default"
                };
                for (let i = 0; i < SettingsService.availableBrowsers.length; i++) {
                    let browser = SettingsService.availableBrowsers[i];
                    map[browser.id] = browser.name;
                }
                return map;
            }
            onActivated: (index) => {
                let id = model[index];
                SettingsService.launcherBrowser = id === "system" ? "" : id;
            }
        }

    }

    AppGroup {
        title: "Quotes"
        icon: "quote"

        ThemedSelect {
            label: "Quote Category"
            description: "Used by quote widget"
            model: QuoteService.categories
            currentIndex: {
                let idx = model.indexOf(SettingsService.quoteCategory);
                return idx !== -1 ? idx : 0;
            }
            onActivated: (index) => {
                SettingsService.quoteCategory = model[index];
            }
        }

    }

    AppGroup {
        title: "GitHub Integration"
        icon: "github"
        showDividers: false

        ColumnLayout {
            Layout.fillWidth: true

            ThemedText {
                text: "GitHub Username"
            }

            ThemedTextField {
                Layout.fillWidth: true
                placeholderText: "octocat"
                text: SettingsService.githubUsername
                onEditingFinished: {
                    SettingsService.githubUsername = text;
                }
            }

        }

        ColumnLayout {
            Layout.fillWidth: true

            ThemedText {
                text: "GitHub Personal Access Token"
            }

            ThemedTextField {
                Layout.fillWidth: true
                placeholderText: "ghp_xxxxxxxxxxxxxxxxxxxx"
                isPassword: true
                text: SettingsService.githubToken
                onEditingFinished: {
                    SettingsService.githubToken = text;
                }
            }

        }

    }

}
