import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import qs.Core
import qs.Core.Components
import qs.Core.Services

PanelWindow {
    id: root

    property bool isOpen: false
    property var allWindows: []
    property var workspaceList: []
    property int selectedWorkspace: 0 // 0 = All
    property int selectedIndex: 0

    readonly property var filteredWindows: {
        if (selectedWorkspace === 0)
            return allWindows;

        let out = [];
        for (let i = 0; i < allWindows.length; i++) {
            if (allWindows[i].wsId === selectedWorkspace)
                out.push(allWindows[i]);
        }
        return out;
    }

    function refreshWindows() {
        fetchWindowsProc.running = false;
        fetchWindowsProc.running = true;
    }

    function focusWindow(addr) {
        if (!addr)
            return ;

        AppState.closeWidget("windowSwitcher");
        root.isOpen = false;
        focusProc.command = ["hyprctl", "dispatch", "focuswindow", "address:" + addr];
        focusProc.startDetached();
    }

    function stepSelection(delta) {
        let len = filteredWindows.length;
        if (len === 0)
            return ;

        selectedIndex = ((selectedIndex + delta) % len + len) % len;
        if (winGrid)
            winGrid.positionViewAtIndex(selectedIndex, GridView.Contain);
    }

    visible: isOpen
    color: "transparent"
    focusable: true
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "window-switcher"
    WlrLayershell.keyboardFocus: isOpen ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }

    onIsOpenChanged: {
        if (isOpen) {
            selectedWorkspace = 0;
            refreshWindows();
            panelFocusItem.forceActiveFocus();
        }
    }

    Process {
        id: focusProc
    }

    Process {
        id: fetchWindowsProc

        command: ["sh", "-c", "hyprctl clients -j; echo '---ACTIVE---'; hyprctl activewindow -j"]
        onExited: (code) => {
            if (code !== 0)
                return ;

            let raw = fetchOut.text;
            let parts = raw.split("---ACTIVE---");
            try {
                let clients = JSON.parse((parts[0] || "[]").trim() || "[]");
                let active = {};
                try {
                    active = JSON.parse((parts[1] || "{}").trim() || "{}");
                } catch (e) {
                    active = {};
                }
                let activeAddr = active.address || "";
                let list = [];
                let wsSet = {};
                for (let i = 0; i < clients.length; i++) {
                    let c = clients[i];
                    if (!c.mapped || !c.workspace || c.workspace.id <= 0)
                        continue;

                    let wsId = c.workspace.id;
                    wsSet[wsId] = true;
                    list.push({
                        "address": c.address,
                        "title": c.title || c.class || "Window",
                        "className": c.class || c.initialClass || "application-x-executable",
                        "wsId": wsId,
                        "isActive": c.address === activeAddr
                    });
                }
                list.sort((a, b) => {
                    if (a.isActive !== b.isActive)
                        return a.isActive ? -1 : 1;
                    if (a.wsId !== b.wsId)
                        return a.wsId - b.wsId;
                    return a.title.localeCompare(b.title);
                });
                let wsArr = Object.keys(wsSet).map((k) => parseInt(k)).sort((a, b) => a - b);
                root.workspaceList = wsArr;
                root.allWindows = list;
                root.selectedIndex = list.length > 1 ? 1 : 0;
            } catch (e) {
            }
        }

        stdout: StdioCollector {
            id: fetchOut
        }
    }

    Rectangle {
        anchors.fill: parent
        color: Qt.rgba(0, 0, 0, 0.48)

        MouseArea {
            anchors.fill: parent
            onClicked: AppState.closeWidget("windowSwitcher")
        }
    }

    FocusScope {
        id: panelFocusItem

        anchors.fill: parent
        focus: true
        Keys.onPressed: (event) => {
            if (event.key === Qt.Key_Escape) {
                AppState.closeWidget("windowSwitcher");
        root.isOpen = false;
                event.accepted = true;
            } else if (event.key === Qt.Key_Tab || event.key === Qt.Key_Right || event.key === Qt.Key_Down) {
                root.stepSelection(1);
                event.accepted = true;
            } else if (event.key === Qt.Key_Backtab || event.key === Qt.Key_Left || event.key === Qt.Key_Up) {
                root.stepSelection(-1);
                event.accepted = true;
            } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                if (root.selectedIndex >= 0 && root.selectedIndex < root.filteredWindows.length)
                    root.focusWindow(root.filteredWindows[root.selectedIndex].address);
                event.accepted = true;
            }
        }

        Rectangle {
            id: card

            anchors.centerIn: parent
            width: Math.min(parent.width - 64, 720)
            height: Math.min(parent.height - 80, contentCol.implicitHeight + 36)
            radius: 24
            color: Theme.bg
            border.width: 1
            border.color: Theme.border

            MouseArea {
                anchors.fill: parent
                onClicked: {}
            }

            ColumnLayout {
                id: contentCol

                anchors.fill: parent
                anchors.margins: 18
                spacing: 12

                // Header + Workspace Filter Pills
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 10

                    SvgIcon {
                        icon: "window"
                        iconSize: 18
                        iconColor: Theme.accent
                        flat: true
                    }

                    ThemedText {
                        text: "Windows & Workspaces"
                        customSize: 15
                        font.bold: true
                        color: Theme.fg
                    }

                    Item {
                        Layout.fillWidth: true
                    }

                    ThemedText {
                        text: root.filteredWindows.length + " open"
                        customSize: 12
                        color: Theme.muted
                    }
                }

                // Workspace Filter Strip
                Flow {
                    Layout.fillWidth: true
                    spacing: 6
                    visible: root.workspaceList.length > 0

                    Rectangle {
                        height: 26
                        width: allLabel.implicitWidth + 20
                        radius: 13
                        color: root.selectedWorkspace === 0 ? Theme.accent : Theme.bgSecondary
                        border.width: 1
                        border.color: root.selectedWorkspace === 0 ? Theme.accent : Theme.border

                        ThemedText {
                            id: allLabel

                            anchors.centerIn: parent
                            text: "All"
                            customSize: 11
                            font.bold: true
                            color: root.selectedWorkspace === 0 ? Theme.bg : Theme.fg
                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                root.selectedWorkspace = 0;
                                root.selectedIndex = 0;
                            }
                        }
                    }

                    Repeater {
                        model: root.workspaceList

                        delegate: Rectangle {
                            readonly property bool activeWs: root.selectedWorkspace === modelData

                            height: 26
                            width: wsLabel.implicitWidth + 20
                            radius: 13
                            color: activeWs ? Theme.accent : Theme.bgSecondary
                            border.width: 1
                            border.color: activeWs ? Theme.accent : Theme.border

                            ThemedText {
                                id: wsLabel

                                anchors.centerIn: parent
                                text: "WS " + modelData
                                customSize: 11
                                font.bold: true
                                color: activeWs ? Theme.bg : Theme.fg
                            }

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    root.selectedWorkspace = modelData;
                                    root.selectedIndex = 0;
                                }
                            }
                        }
                    }
                }

                // Windows Grid
                GridView {
                    id: winGrid

                    Layout.fillWidth: true
                    Layout.preferredHeight: Math.min(380, Math.max(96, Math.ceil(root.filteredWindows.length / 2) * 86))
                    cellWidth: Math.floor(width / 2)
                    cellHeight: 86
                    clip: true
                    model: root.filteredWindows
                    currentIndex: root.selectedIndex

                    delegate: Item {
                        width: winGrid.cellWidth
                        height: winGrid.cellHeight

                        Rectangle {
                            id: winCard

                            readonly property bool isSel: index === root.selectedIndex

                            anchors.fill: parent
                            anchors.margins: 4
                            radius: 16
                            color: isSel ? Theme.bgAccent : (winHover.hovered ? Theme.bgTertiary : Theme.bgSecondary)
                            border.width: isSel ? 1.5 : 1
                            border.color: isSel ? Theme.accent : Theme.border

                            RowLayout {
                                anchors.fill: parent
                                anchors.margins: 12
                                spacing: 10

                                Image {
                                    id: appImg

                                    Layout.preferredWidth: 34
                                    Layout.preferredHeight: 34
                                    sourceSize: Qt.size(48, 48)
                                    source: Quickshell.iconPath(modelData.className.toLowerCase(), true)
                                    fillMode: Image.PreserveAspectFit
                                    visible: status === Image.Ready
                                }

                                SvgIcon {
                                    Layout.preferredWidth: 34
                                    Layout.preferredHeight: 34
                                    icon: "window"
                                    iconSize: 24
                                    iconColor: winCard.isSel ? Theme.accent : Theme.muted
                                    flat: true
                                    visible: !appImg.visible
                                }

                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 3

                                    RowLayout {
                                        Layout.fillWidth: true
                                        spacing: 6

                                        ThemedText {
                                            text: modelData.className
                                            customSize: 13
                                            font.bold: true
                                            color: winCard.isSel ? Theme.accent : Theme.fg
                                            elide: Text.ElideRight
                                            Layout.fillWidth: true
                                        }

                                        Rectangle {
                                            height: 20
                                            width: wsTag.implicitWidth + 12
                                            radius: 10
                                            color: Theme.bg
                                            border.width: 1
                                            border.color: Theme.border

                                            ThemedText {
                                                id: wsTag

                                                anchors.centerIn: parent
                                                text: "WS " + modelData.wsId
                                                customSize: 10
                                                font.bold: true
                                                color: Theme.accent
                                            }
                                        }
                                    }

                                    ThemedText {
                                        text: modelData.title
                                        customSize: 11
                                        color: Theme.muted
                                        elide: Text.ElideRight
                                        Layout.fillWidth: true
                                    }
                                }
                            }

                            HoverHandler {
                                id: winHover
                                cursorShape: Qt.PointingHandCursor
                            }

                            TapHandler {
                                onTapped: root.focusWindow(modelData.address)
                            }
                        }
                    }
                }

                ThemedText {
                    visible: root.filteredWindows.length === 0
                    text: "No open windows in this workspace"
                    customSize: 13
                    color: Theme.muted
                    Layout.alignment: Qt.AlignHCenter
                }

                ThemedText {
                    text: "Tab / Arrows to select  •  Enter or Click to jump  •  Esc to close"
                    customSize: 11
                    color: Theme.muted
                    Layout.alignment: Qt.AlignHCenter
                }
            }
        }
    }
}
