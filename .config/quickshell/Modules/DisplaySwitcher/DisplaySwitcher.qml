import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import qs.Core
import qs.Core.Components
import qs.Core.Services

PanelWindow {
    id: root

    readonly property bool isOpen: AppState.isWidgetOpen("displaySwitcher")
    property int selectedIndex: 0

    readonly property var modesModel: [
        {
            "id": "extend",
            "title": "Extend",
            "desc": "Use both laptop and external display side-by-side",
            "icon": "monitor"
        },
        {
            "id": "mirror",
            "title": "Mirror",
            "desc": "Show the same screen on both displays",
            "icon": "copy"
        },
        {
            "id": "external",
            "title": "External Only",
            "desc": "Use only the HDMI / external monitor",
            "icon": "monitor"
        },
        {
            "id": "laptop",
            "title": "Laptop Only",
            "desc": "Use only the built-in laptop display",
            "icon": "laptop"
        }
    ]

    function syncSelectedIndex() {
        let cur = DisplayHotplugService.currentMode;
        for (let i = 0; i < modesModel.length; i++) {
            if (modesModel[i].id === cur) {
                selectedIndex = i;
                return;
            }
        }
        selectedIndex = 0;
    }

    function chooseMode(modeId) {
        DisplayHotplugService.applyMode(modeId);
        AppState.closeWidget("displaySwitcher");
    }

    visible: isOpen
    color: "transparent"
    focusable: true
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "display-switcher"
    WlrLayershell.keyboardFocus: isOpen ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }

    onIsOpenChanged: {
        if (isOpen) {
            DisplayHotplugService.refreshStatus();
            syncSelectedIndex();
            panelFocusItem.forceActiveFocus();
        }
    }

    // Dim backdrop; click outside to dismiss
    Rectangle {
        anchors.fill: parent
        color: Qt.rgba(0, 0, 0, 0.45)

        MouseArea {
            anchors.fill: parent
            onClicked: AppState.closeWidget("displaySwitcher")
        }
    }

    // Centered Modal Card
    Rectangle {
        id: panelCard

        anchors.centerIn: parent
        width: Math.min(parent.width - 48, 440)
        implicitHeight: cardCol.implicitHeight + Constants.size2Xl * 2
        radius: 20
        color: Theme.bg
        border.width: 1
        border.color: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.35)

        // Swallow clicks inside the card
        MouseArea {
            anchors.fill: parent
            onClicked: {}
        }

        Item {
            id: panelFocusItem

            focus: root.isOpen
            Keys.onPressed: (event) => {
                if (event.key === Qt.Key_Escape) {
                    AppState.closeWidget("displaySwitcher");
                    event.accepted = true;
                } else if (event.key === Qt.Key_Up || event.key === Qt.Key_K) {
                    root.selectedIndex = (root.selectedIndex - 1 + root.modesModel.length) % root.modesModel.length;
                    event.accepted = true;
                } else if (event.key === Qt.Key_Down || event.key === Qt.Key_J) {
                    root.selectedIndex = (root.selectedIndex + 1) % root.modesModel.length;
                    event.accepted = true;
                } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                    let chosen = root.modesModel[root.selectedIndex];
                    if (DisplayHotplugService.hasExternal || chosen.id === "laptop")
                        root.chooseMode(chosen.id);
                    event.accepted = true;
                } else if (event.key >= Qt.Key_1 && event.key <= Qt.Key_4) {
                    let idx = event.key - Qt.Key_1;
                    let chosen = root.modesModel[idx];
                    if (DisplayHotplugService.hasExternal || chosen.id === "laptop")
                        root.chooseMode(chosen.id);
                    event.accepted = true;
                }
            }
        }

        ColumnLayout {
            id: cardCol

            anchors.fill: parent
            anchors.margins: Constants.size2Xl
            spacing: Constants.sizeLg

            // Header
            RowLayout {
                Layout.fillWidth: true
                spacing: Constants.sizeMd

                Rectangle {
                    width: 40
                    height: 40
                    radius: 12
                    color: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.16)

                    SvgIcon {
                        anchors.centerIn: parent
                        flat: true
                        icon: "monitor"
                        iconSize: Constants.sizeLg
                        iconColor: Theme.accent
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2

                    ThemedText {
                        text: DisplayHotplugService.hasExternal ? "Display Connected" : "Display Mode"
                        customSize: Constants.sizeLg
                        font.bold: true
                        color: Theme.fg
                    }

                    ThemedText {
                        text: DisplayHotplugService.hasExternal
                            ? (DisplayHotplugService.internalName + "  +  " + DisplayHotplugService.externalName)
                            : "No external HDMI/DP display detected (" + DisplayHotplugService.internalName + ")"
                        customSize: Constants.sizeXs
                        color: Theme.muted
                        elide: Text.ElideRight
                        Layout.fillWidth: true
                    }
                }

                SvgIconButton {
                    icon: "x"
                    iconSize: Constants.sizeMd
                    flat: true
                    onClicked: AppState.closeWidget("displaySwitcher")
                }
            }

            // 4 Mode Options
            ColumnLayout {
                Layout.fillWidth: true
                spacing: Constants.sizeSm

                Repeater {
                    model: root.modesModel

                    delegate: Rectangle {
                        readonly property bool isActive: DisplayHotplugService.currentMode === modelData.id
                        readonly property bool isFocused: root.selectedIndex === index
                        readonly property bool canSelect: DisplayHotplugService.hasExternal || modelData.id === "laptop"

                        Layout.fillWidth: true
                        implicitHeight: 64
                        radius: 14
                        opacity: canSelect ? 1.0 : 0.45
                        color: isActive
                            ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.18)
                            : (rowMouse.containsMouse || isFocused ? Theme.bgSecondary : Theme.bgTertiary)
                        border.width: 1
                        border.color: isActive || isFocused
                            ? Theme.accent
                            : Theme.border

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: Constants.sizeMd
                            anchors.rightMargin: Constants.sizeMd
                            spacing: Constants.sizeMd

                            Rectangle {
                                width: 36
                                height: 36
                                radius: 10
                                color: isActive
                                    ? Theme.accent
                                    : Qt.rgba(Theme.fg.r, Theme.fg.g, Theme.fg.b, 0.08)

                                ThemedText {
                                    anchors.centerIn: parent
                                    text: String(index + 1)
                                    customSize: Constants.sizeSm
                                    font.bold: true
                                    color: isActive ? Theme.bg : Theme.fg
                                }
                            }

                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 2

                                ThemedText {
                                    text: modelData.title
                                    customSize: Constants.sizeMd
                                    font.weight: isActive ? Font.Bold : Font.DemiBold
                                    color: isActive ? Theme.accent : Theme.fg
                                }

                                ThemedText {
                                    text: modelData.desc
                                    customSize: Constants.sizeXs
                                    color: Theme.muted
                                    elide: Text.ElideRight
                                    Layout.fillWidth: true
                                }
                            }

                            ThemedText {
                                visible: isActive
                                text: "Active"
                                customSize: Constants.sizeXs
                                font.bold: true
                                color: Theme.accent
                            }
                        }

                        MouseArea {
                            id: rowMouse

                            anchors.fill: parent
                            hoverEnabled: true
                            enabled: canSelect
                            cursorShape: canSelect ? Qt.PointingHandCursor : Qt.ArrowCursor
                            onEntered: root.selectedIndex = index
                            onClicked: root.chooseMode(modelData.id)
                        }
                    }
                }
            }

            ThemedText {
                Layout.alignment: Qt.AlignHCenter
                text: "Press 1–4 or Enter to apply  •  Esc to close"
                customSize: Constants.sizeXs
                color: Theme.muted
            }
        }
    }
}
