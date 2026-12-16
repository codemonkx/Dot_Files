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

    Component.onCompleted: typingCheckProc.running = true

    Process {
        id: typingCheckProc

        command: ["sh", "-c", "pgrep -f typing_sound.py >/dev/null 2>&1"]
        onExited: (code) => {
            root.typingSoundEnabled = (code === 0);
        }
    }

    AppGroup {
        title: "Default Applications & Sound"
        icon: "star"

        SettingToggle {
            label: "Typing Sound"
            description: "Play mechanical keystroke audio (or press SUPER + U)"
            bindTarget: root
            bindProperty: "typingSoundEnabled"
            onCheckedChanged: {
                if (checked === root.typingSoundEnabled) {
                    let action = checked ? "start" : "stop";
                    Quickshell.execDetached(["sh", "-c", "\"$HOME/.config/hypr/scripts/typing_sound/toggle.sh\" " + action]);
                }
            }
        }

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
