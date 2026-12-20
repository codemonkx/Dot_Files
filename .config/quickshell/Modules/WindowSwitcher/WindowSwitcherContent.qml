import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import qs.Core
import qs.Core.Components
import qs.Core.Services

Item {
    id: root

    property var widget: null
    property int workspaceCount: SettingsService.numberOfWorkspaces > 0 ? SettingsService.numberOfWorkspaces : 10
    property int activeWorkspaceId: 1
    property int selectedWorkspaceId: 1
    property var windowsByWorkspace: ({})
    property string activeWindowAddr: ""

    // Drag-and-drop state
    property string draggingAddr: ""
    property string draggingClass: ""
    property string draggingTitle: ""
    property int draggingFromWs: 0
    property int dropTargetWs: 0
    property real dragX: 0
    property real dragY: 0

    readonly property int cols: 5
    readonly property int cellW: 164
    readonly property int cellH: 92
    readonly property int gap: 8

    implicitWidth: cols * cellW + (cols - 1) * gap
    implicitHeight: gridLayout.implicitHeight

    function closeSwitcher() {
        AppState.closeWidget("windowSwitcher");
        if (root.widget && typeof root.widget.close === "function")
            root.widget.close();
        else if (root.widget && root.widget.isOpen !== undefined)
            root.widget.isOpen = false;
    }

    function refreshOverview() {
        fetchProc.running = false;
        fetchProc.running = true;
    }

    function jumpToWorkspace(wsId) {
        closeSwitcher();
        dispatchProc.command = [
            "sh", "-c",
            "hyprctl eval \"hl.dsp.focus({ workspace = $1 })\" >/dev/null 2>&1 || hyprctl dispatch workspace \"$1\"",
            "ws-jump",
            String(wsId)
        ];
        dispatchProc.startDetached();
    }

    function jumpToWindow(addr) {
        if (!addr)
            return ;

        closeSwitcher();
        dispatchProc.command = [
            "sh", "-c",
            "hyprctl eval \"hl.dsp.focus({ window = '$1' })\" >/dev/null 2>&1 || hyprctl dispatch focuswindow \"address:$1\"",
            "win-jump",
            addr
        ];
        dispatchProc.startDetached();
    }

    function moveWindowToWorkspace(addr, targetWs) {
        if (!addr || targetWs <= 0)
            return ;

        moveProc.command = [
            "sh", "-c",
            "hyprctl eval \"hl.dsp.window.move({ workspace = $1, silent = true, window = '$2' })\" >/dev/null 2>&1 || hyprctl dispatch movetoworkspacesilent \"$1,address:$2\"",
            "win-move",
            String(targetWs),
            addr
        ];
        moveProc.running = false;
        moveProc.running = true;
    }

    function wsIdAtGridPoint(gx, gy) {
        let stepX = root.cellW + root.gap;
        let stepY = root.cellH + root.gap;
        let col = Math.floor(gx / stepX);
        let row = Math.floor(gy / stepY);
        if (col < 0 || col >= root.cols || row < 0)
            return 0;

        let idx = row * root.cols + col;
        if (idx < 0 || idx >= root.workspaceCount)
            return 0;

        return idx + 1;
    }

    function stepWorkspace(delta) {
        let total = root.workspaceCount;
        let cur = root.selectedWorkspaceId - 1;
        let next = ((cur + delta) % total + total) % total;
        root.selectedWorkspaceId = next + 1;
    }

    Component.onCompleted: {
        refreshOverview();
        Qt.callLater(() => keyFocusScope.forceActiveFocus());
    }
    onVisibleChanged: {
        if (visible) {
            refreshOverview();
            Qt.callLater(() => keyFocusScope.forceActiveFocus());
        }
    }

    Process {
        id: dispatchProc
    }

    Process {
        id: moveProc

        onExited: () => {
            refreshAfterMoveTimer.restart();
        }
    }

    Timer {
        id: refreshAfterMoveTimer

        interval: 80
        repeat: false
        onTriggered: root.refreshOverview()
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

            root.activeWorkspaceId = curWs;
            root.selectedWorkspaceId = curWs;
            root.activeWindowAddr = actAddr;
            root.windowsByWorkspace = grouped;
        }

        stdout: StdioCollector {
            id: fetchOut
        }
    }

    FocusScope {
        id: keyFocusScope

        anchors.fill: parent
        focus: true
        Keys.onPressed: (event) => {
            if (event.key === Qt.Key_Escape) {
                root.closeSwitcher();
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

        GridLayout {
            id: gridLayout

            anchors.fill: parent
            columns: root.cols
            columnSpacing: root.gap
            rowSpacing: root.gap

            Repeater {
                model: root.workspaceCount

                delegate: Rectangle {
                    id: wsTile

                    readonly property int wsId: index + 1
                    readonly property bool isCurrent: wsId === root.activeWorkspaceId
                    readonly property bool isSelected: wsId === root.selectedWorkspaceId
                    readonly property bool isDropTarget: root.draggingAddr !== "" && root.dropTargetWs === wsId && root.draggingFromWs !== wsId
                    readonly property var wins: root.windowsByWorkspace[wsId] || []

                    Layout.preferredWidth: root.cellW
                    Layout.preferredHeight: root.cellH
                    radius: 12
                    color: isDropTarget ? Theme.bgAccent : (wsBgMouse.containsMouse ? Theme.bgTertiary : Theme.bgSecondary)
                    border.width: (isDropTarget || isSelected) ? 1.5 : 1
                    border.color: isDropTarget ? Theme.accent : (isSelected ? Theme.accent : (isCurrent ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.45) : Theme.border))
                    clip: true

                    // Workspace number watermark
                    ThemedText {
                        anchors.centerIn: parent
                        text: String(wsTile.wsId)
                        customSize: 22
                        font.bold: true
                        font.italic: true
                        color: (wsTile.isDropTarget || wsTile.isSelected) ? Theme.accent : Theme.muted
                        opacity: wsTile.wins.length === 0 ? 0.55 : 0.14
                    }

                    // Background click area to switch workspace (sits BELOW mini windows)
                    MouseArea {
                        id: wsBgMouse

                        anchors.fill: parent
                        z: 1
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.jumpToWorkspace(wsTile.wsId)
                    }

                    // Draggable miniature window cards
                    Repeater {
                        model: wsTile.wins

                        delegate: Rectangle {
                            id: miniWin

                            readonly property real innerPad: 3
                            readonly property bool isBeingDragged: root.draggingAddr === modelData.address

                            z: 10
                            x: Math.round(modelData.nx * wsTile.width) + innerPad
                            y: Math.round(modelData.ny * wsTile.height) + innerPad
                            width: Math.max(24, Math.round(modelData.nw * wsTile.width) - innerPad * 2)
                            height: Math.max(22, Math.round(modelData.nh * wsTile.height) - innerPad * 2)
                            radius: 8
                            opacity: isBeingDragged ? 0.25 : 1.0
                            color: miniMouse.containsMouse ? Theme.bgAccent : Qt.rgba(Theme.bg.r, Theme.bg.g, Theme.bg.b, 0.88)
                            border.width: 1
                            border.color: modelData.isActive ? Theme.accent : (miniMouse.containsMouse ? Theme.accent : Theme.border)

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

                            MouseArea {
                                id: miniMouse

                                property real pressStartX: 0
                                property real pressStartY: 0
                                property bool dragActive: false

                                anchors.fill: parent
                                hoverEnabled: true
                                preventStealing: true
                                acceptedButtons: Qt.LeftButton
                                cursorShape: dragActive ? Qt.ClosedHandCursor : Qt.PointingHandCursor
                                onPressed: (mouse) => {
                                    let p = miniMouse.mapToItem(gridLayout, mouse.x, mouse.y);
                                    pressStartX = p.x;
                                    pressStartY = p.y;
                                    dragActive = false;
                                }
                                onPositionChanged: (mouse) => {
                                    if (!pressed)
                                        return ;

                                    let p = miniMouse.mapToItem(gridLayout, mouse.x, mouse.y);
                                    let dx = p.x - pressStartX;
                                    let dy = p.y - pressStartY;
                                    if (!dragActive && (dx * dx + dy * dy) > 25) {
                                        dragActive = true;
                                        root.draggingAddr = modelData.address;
                                        root.draggingClass = modelData.className;
                                        root.draggingTitle = modelData.title;
                                        root.draggingFromWs = wsTile.wsId;
                                    }
                                    if (dragActive) {
                                        let rp = miniMouse.mapToItem(root, mouse.x, mouse.y);
                                        root.dragX = rp.x;
                                        root.dragY = rp.y;
                                        root.dropTargetWs = root.wsIdAtGridPoint(p.x, p.y);
                                    }
                                }
                                onReleased: () => {
                                    if (dragActive) {
                                        let target = root.dropTargetWs;
                                        let from = root.draggingFromWs;
                                        let addr = root.draggingAddr;
                                        dragActive = false;
                                        root.draggingAddr = "";
                                        root.dropTargetWs = 0;
                                        if (target > 0 && target !== from)
                                            root.moveWindowToWorkspace(addr, target);
                                    } else {
                                        root.jumpToWindow(modelData.address);
                                    }
                                }
                                onCanceled: () => {
                                    dragActive = false;
                                    root.draggingAddr = "";
                                    root.dropTargetWs = 0;
                                }
                            }
                        }
                    }
                }
            }
        }

        // Floating drag ghost preview following cursor
        Rectangle {
            visible: root.draggingAddr !== ""
            x: root.dragX - width / 2
            y: root.dragY - height / 2
            width: 76
            height: 46
            radius: 10
            z: 99
            color: Theme.bgAccent
            border.width: 1.5
            border.color: Theme.accent
            opacity: 0.95

            Image {
                id: ghostIcon

                anchors.centerIn: parent
                width: 24
                height: 24
                sourceSize: Qt.size(32, 32)
                source: Quickshell.iconPath(root.draggingClass.toLowerCase(), true)
                fillMode: Image.PreserveAspectFit
                visible: status === Image.Ready
            }

            SvgIcon {
                anchors.centerIn: parent
                icon: "window"
                iconSize: 18
                iconColor: Theme.accent
                flat: true
                visible: !ghostIcon.visible
            }
        }
    }
}
