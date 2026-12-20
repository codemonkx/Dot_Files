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
    property int workspaceCount: SettingsService.numberOfWorkspaces > 0 ? SettingsService.numberOfWorkspaces : 10
    property int activeWorkspaceId: 1
    property int selectedWorkspaceId: 1
    property real screenWidth: 1920
    property real screenHeight: 1080
    property var windowsByWorkspace: ({})
    property string activeWindowAddr: ""

    function refreshOverview() {
        fetchProc.running = false;
        fetchProc.running = true;
    }

    function jumpToWorkspace(wsId) {
        AppState.closeWidget("windowSwitcher");
        root.isOpen = false;
        dispatchProc.command = ["hyprctl", "dispatch", "workspace", String(wsId)];
        dispatchProc.startDetached();
    }

    function jumpToWindow(addr) {
        if (!addr)
            return ;

        AppState.closeWidget("windowSwitcher");
        root.isOpen = false;
        dispatchProc.command = ["hyprctl", "dispatch", "focuswindow", "address:" + addr];
        dispatchProc.startDetached();
    }

    function stepWorkspace(delta) {
        let total = root.workspaceCount;
        let cur = root.selectedWorkspaceId - 1;
        let next = ((cur + delta) % total + total) % total;
        root.selectedWorkspaceId = next + 1;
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
            refreshOverview();
            panelFocusItem.forceActiveFocus();
        }
    }

    Process {
        id: dispatchProc
    }

    Process {
        id: fetchProc

        command: ["sh", "-c", "hyprctl monitors -j; echo '---WS---'; hyprctl activeworkspace -j; echo '---CLIENTS---'; hyprctl clients -j; echo '---ACTIVE---'; hyprctl activewindow -j"]
        onExited: (code) => {
            if (code !== 0)
                return ;

            let raw = fetchOut.text;
            let s1 = raw.split("---WS---");
            let s2 = (s1[1] || "").split("---CLIENTS---");
            let s3 = (s2[1] || "").split("---ACTIVE---");

            let monW = 1920;
            let monH = 1080;
            let monX = 0;
            let monY = 0;
            try {
                let mons = JSON.parse((s1[0] || "[]").trim() || "[]");
                if (mons.length > 0) {
                    let m = mons.find((x) => x.focused) || mons[0];
                    monW = m.width || 1920;
                    monH = m.height || 1080;
                    monX = m.x || 0;
                    monY = m.y || 0;
                }
            } catch (e) {
            }

            let curWs = 1;
            try {
                let aw = JSON.parse((s2[0] || "{}").trim() || "{}");
                if (aw.id && aw.id > 0)
                    curWs = aw.id;
            } catch (e) {
            }

            let actAddr = "";
            try {
                let ac = JSON.parse((s3[1] || "{}").trim() || "{}");
                actAddr = ac.address || "";
            } catch (e) {
            }

            let grouped = {};
            try {
                let clients = JSON.parse((s3[0] || "[]").trim() || "[]");
                for (let i = 0; i < clients.length; i++) {
                    let c = clients[i];
                    if (!c.mapped || !c.workspace || c.workspace.id <= 0)
                        continue;

                    let wsId = c.workspace.id;
                    if (!grouped[wsId])
                        grouped[wsId] = [];

                    let cx = (c.at && c.at.length >= 2) ? (c.at[0] - monX) : 0;
                    let cy = (c.at && c.at.length >= 2) ? (c.at[1] - monY) : 0;
                    let cw = (c.size && c.size.length >= 2) ? c.size[0] : (monW * 0.5);
                    let ch = (c.size && c.size.length >= 2) ? c.size[1] : (monH * 0.5);

                    grouped[wsId].push({
                        "address": c.address,
                        "title": c.title || c.class || "Window",
                        "className": c.class || c.initialClass || "application-x-executable",
                        "nx": Math.max(0, Math.min(1, cx / monW)),
                        "ny": Math.max(0, Math.min(1, cy / monH)),
                        "nw": Math.max(0.08, Math.min(1, cw / monW)),
                        "nh": Math.max(0.08, Math.min(1, ch / monH)),
                        "isActive": c.address === actAddr
                    });
                }
            } catch (e) {
            }

            root.screenWidth = monW;
            root.screenHeight = monH;
            root.activeWorkspaceId = curWs;
            root.selectedWorkspaceId = curWs;
            root.activeWindowAddr = actAddr;
            root.windowsByWorkspace = grouped;
        }

        stdout: StdioCollector {
            id: fetchOut
        }
    }

    // Subtle dim backdrop; click outside to close
    Rectangle {
        anchors.fill: parent
        color: Qt.rgba(0, 0, 0, 0.35)

        MouseArea {
            anchors.fill: parent
            onClicked: {
                AppState.closeWidget("windowSwitcher");
                root.isOpen = false;
            }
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
            } else if (event.key === Qt.Key_Tab || event.key === Qt.Key_Right) {
                root.stepWorkspace(1);
                event.accepted = true;
            } else if (event.key === Qt.Key_Backtab || event.key === Qt.Key_Left) {
                root.stepWorkspace(-1);
                event.accepted = true;
            } else if (event.key === Qt.Key_Down) {
                root.stepWorkspace(5);
                event.accepted = true;
            } else if (event.key === Qt.Key_Up) {
                root.stepWorkspace(-5);
                event.accepted = true;
            } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                root.jumpToWorkspace(root.selectedWorkspaceId);
                event.accepted = true;
            }
        }

        // Top-center container anchored cleanly below the clock bar
        Rectangle {
            id: overviewContainer

            readonly property int cols: 5
            readonly property int cellW: 184
            readonly property int cellH: 104
            readonly property int gap: 8
            readonly property int pad: 12

            anchors.top: parent.top
            anchors.topMargin: 46
            anchors.horizontalCenter: parent.horizontalCenter
            width: cols * cellW + (cols - 1) * gap + pad * 2
            height: gridLayout.implicitHeight + pad * 2
            radius: 20
            color: Theme.bg
            border.width: 1
            border.color: Theme.border

            MouseArea {
                anchors.fill: parent
                onClicked: {}
            }

            GridLayout {
                id: gridLayout

                anchors.fill: parent
                anchors.margins: overviewContainer.pad
                columns: overviewContainer.cols
                columnSpacing: overviewContainer.gap
                rowSpacing: overviewContainer.gap

                Repeater {
                    model: root.workspaceCount

                    delegate: Rectangle {
                        id: wsTile

                        readonly property int wsId: index + 1
                        readonly property bool isCurrent: wsId === root.activeWorkspaceId
                        readonly property bool isSelected: wsId === root.selectedWorkspaceId
                        readonly property var wins: root.windowsByWorkspace[wsId] || []

                        Layout.preferredWidth: overviewContainer.cellW
                        Layout.preferredHeight: overviewContainer.cellH
                        radius: 12
                        color: wsHover.hovered ? Theme.bgTertiary : Theme.bgSecondary
                        border.width: isSelected ? 1.5 : 1
                        border.color: isSelected ? Theme.accent : (isCurrent ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.45) : Theme.border)
                        clip: true

                        // Subtle workspace number watermark
                        ThemedText {
                            anchors.centerIn: parent
                            text: String(wsTile.wsId)
                            customSize: 22
                            font.bold: true
                            font.italic: true
                            color: wsTile.isSelected ? Theme.accent : Theme.muted
                            opacity: wsTile.wins.length === 0 ? 0.55 : 0.14
                        }

                        // Click empty workspace tile to jump there
                        HoverHandler {
                            id: wsHover
                            cursorShape: Qt.PointingHandCursor
                        }

                        TapHandler {
                            onTapped: root.jumpToWorkspace(wsTile.wsId)
                        }

                        // Miniature proportional window cards inside this workspace
                        Repeater {
                            model: wsTile.wins

                            delegate: Rectangle {
                                id: miniWin

                                readonly property real innerPad: 3

                                x: Math.round(modelData.nx * wsTile.width) + innerPad
                                y: Math.round(modelData.ny * wsTile.height) + innerPad
                                width: Math.max(24, Math.round(modelData.nw * wsTile.width) - innerPad * 2)
                                height: Math.max(22, Math.round(modelData.nh * wsTile.height) - innerPad * 2)
                                radius: 8
                                color: miniHover.hovered ? Theme.bgAccent : Qt.rgba(Theme.bg.r, Theme.bg.g, Theme.bg.b, 0.85)
                                border.width: 1
                                border.color: modelData.isActive ? Theme.accent : (miniHover.hovered ? Theme.accent : Theme.border)

                                Image {
                                    id: miniIcon

                                    anchors.centerIn: parent
                                    width: Math.min(26, Math.max(14, Math.min(parent.width, parent.height) * 0.45))
                                    height: width
                                    sourceSize: Qt.size(36, 36)
                                    source: Quickshell.iconPath(modelData.className.toLowerCase(), true)
                                    fillMode: Image.PreserveAspectFit
                                    visible: status === Image.Ready
                                }

                                SvgIcon {
                                    anchors.centerIn: parent
                                    icon: "window"
                                    iconSize: 16
                                    iconColor: Theme.muted
                                    flat: true
                                    visible: !miniIcon.visible
                                }

                                ToolTip.visible: miniHover.hovered
                                ToolTip.delay: 250
                                ToolTip.text: modelData.className + " — " + modelData.title

                                HoverHandler {
                                    id: miniHover
                                    cursorShape: Qt.PointingHandCursor
                                }

                                TapHandler {
                                    onTapped: root.jumpToWindow(modelData.address)
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
