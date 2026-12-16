import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import Quickshell
import Quickshell.Wayland
import Quickshell.Io
import qs.Core
import qs.Core.Components

PanelWindow {
    id: sharePickerWindow

    property bool isOpen: false
    property bool isSubmitting: false
    property string fifoPath: ""
    property string rawWindowsString: ""
    property bool allowToken: true
    property string activeTab: "screens" // "screens", "windows", "region"

    property var screensList: []
    property var windowsList: []

    // Dynamic Theme Colors
    property color bgColor: Theme.bg
    property color bgColor2: Theme.bgSecondary
    property color bgColor3: Theme.bgTertiary
    property color fgColor: Theme.fg
    property color fgMuted: Theme.muted
    property color accentColor: Theme.accent
    property color accentColorHover: Theme.accent
    property color borderColor: Theme.border

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }

    color: "transparent"
    exclusiveZone: 0
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: isOpen ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    visible: isOpen

    // ─── Finish Process (Writes result to FIFO & unblocks bash) ───
    Process {
        id: finishProc
        running: false
    }

    // ─── Region Selection Process (runs slurp) ───
    Process {
        id: regionProc
        running: false
        stdout: StdioCollector {
            onStreamFinished: {
                let geom = text.trim()
                if (geom && geom.length > 0) {
                    sharePickerWindow.submitSelection("region", geom)
                } else {
                    sharePickerWindow.cancelSelection()
                }
            }
        }
    }

    // ─── Query Monitors Process ───
    Process {
        id: monitorsProc
        running: false
        command: ["hyprctl", "monitors", "-j"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    let data = JSON.parse(text.trim())
                    let screens = []
                    for (let i = 0; i < data.length; i++) {
                        let m = data[i]
                        screens.push({
                            name: m.name || `Screen ${i+1}`,
                            description: m.description || "",
                            width: m.width || 1920,
                            height: m.height || 1080,
                            refreshRate: Math.round(m.refreshRate || 60),
                            isPrimary: (m.focused === true || i === 0)
                        })
                    }
                    sharePickerWindow.screensList = screens
                } catch(e) {
                    sharePickerWindow.screensList = [{
                        name: "eDP-1",
                        description: "Primary Display",
                        width: 1920,
                        height: 1080,
                        refreshRate: 144,
                        isPrimary: true
                    }]
                }
            }
        }
    }

    // ─── Query Hyprland Clients Fallback ───
    Process {
        id: clientsProc
        running: false
        command: ["hyprctl", "clients", "-j"]
        stdout: StdioCollector {
            onStreamFinished: {
                if (sharePickerWindow.windowsList.length > 0) return
                try {
                    let clients = JSON.parse(text.trim())
                    let wins = []
                    for (let i = 0; i < clients.length; i++) {
                        let c = clients[i]
                        if (c.mapped && c.visible) {
                            wins.push({
                                id: c.address || String(c.pid || i),
                                appClass: c.class || "App",
                                title: c.title || c.initialTitle || "Untitled Window",
                                workspace: c.workspace ? c.workspace.name : "1"
                            })
                        }
                    }
                    sharePickerWindow.windowsList = wins
                } catch(e) {}
            }
        }
    }

    function openPicker(fifo, rawWindows) {
        isSubmitting = false
        fifoPath = fifo
        rawWindowsString = rawWindows || ""
        allowToken = true
        activeTab = "screens"

        // Parse XDPH_WINDOW_SHARING_LIST
        let wins = []
        if (rawWindows && rawWindows.indexOf("[HC>]") !== -1) {
            let entries = rawWindows.split("[HE>]")
            for (let i = 0; i < entries.length; i++) {
                let entry = entries[i].trim()
                if (!entry) continue
                let hcParts = entry.split("[HC>]")
                if (hcParts.length < 2) continue
                let winId = hcParts[0].trim()
                let htParts = hcParts[1].split("[HT>]")
                let appClass = htParts[0].trim()
                let title = htParts.length > 1 ? htParts[1].trim() : appClass

                wins.push({
                    id: winId,
                    appClass: appClass,
                    title: title,
                    workspace: ""
                })
            }
        }
        windowsList = wins

        // Refresh hardware monitors
        monitorsProc.running = false
        monitorsProc.running = true

        // If no windows from XDPH, query clients
        if (windowsList.length === 0) {
            clientsProc.running = false
            clientsProc.running = true
        }

        isOpen = true
    }

    function submitSelection(type, val) {
        if (!fifoPath || isSubmitting) {
            isOpen = false
            return
        }
        isSubmitting = true
        let prefix = allowToken ? "[SELECTION]r/" : "[SELECTION]/"
        let out = prefix + type + ":" + val
        finishProc.command = ["sh", "-c", 'printf "%s\\n" "$1" > "$2"', "--", out, fifoPath]
        finishProc.running = false
        finishProc.running = true
        isOpen = false
    }

    function cancelSelection() {
        if (!fifoPath || isSubmitting) {
            isOpen = false
            return
        }
        isSubmitting = true
        finishProc.command = ["sh", "-c", 'printf "%s\\n" "$1" > "$2"', "--", "CANCEL", fifoPath]
        finishProc.running = false
        finishProc.running = true
        isOpen = false
    }

    function startRegionSelect() {
        isOpen = false
        regionProc.command = ["sh", "-c", "slurp -f '%o %x %y %w %h'"]
        regionProc.running = false
        regionProc.running = true
    }

    function getAppIcon(appClass) {
        let cls = (appClass || "").toLowerCase()
        if (cls.indexOf("vesktop") !== -1 || cls.indexOf("discord") !== -1) return "\uf392"
        if (cls.indexOf("brave") !== -1 || cls.indexOf("chrome") !== -1 || cls.indexOf("firefox") !== -1) return "\uf268"
        if (cls.indexOf("ghostty") !== -1 || cls.indexOf("kitty") !== -1 || cls.indexOf("alacritty") !== -1 || cls.indexOf("term") !== -1) return "\uf120"
        if (cls.indexOf("code") !== -1 || cls.indexOf("vim") !== -1 || cls.indexOf("nvim") !== -1 || cls.indexOf("micro") !== -1) return "\uf121"
        if (cls.indexOf("steam") !== -1) return "\uf1b6"
        if (cls.indexOf("spotify") !== -1 || cls.indexOf("music") !== -1) return "\uf001"
        if (cls.indexOf("nautilus") !== -1 || cls.indexOf("thunar") !== -1 || cls.indexOf("file") !== -1) return "\uf07b"
        if (cls.indexOf("obs") !== -1 || cls.indexOf("video") !== -1) return "\uf03d"
        return "\uf2d0" // window-maximize
    }

    // ─── IPC Target ───
    IpcHandler {
        target: "screenshare"
        function open(fifo: string, rawWindows: string) {
            sharePickerWindow.openPicker(fifo, rawWindows)
        }
        function setTab(tab: string) {
            sharePickerWindow.activeTab = tab
        }
        function select(type: string, val: string) {
            sharePickerWindow.submitSelection(type, val)
        }
        function close() {
            sharePickerWindow.cancelSelection()
        }
    }

    // ─── Backdrop (Clicking outside cancels) ───
    Rectangle {
        anchors.fill: parent
        color: Qt.rgba(0, 0, 0, 0.55)

        MouseArea {
            anchors.fill: parent
            onClicked: sharePickerWindow.cancelSelection()
        }
    }

    // ─── Modal Dialog Card ───
    Rectangle {
        id: pickerCard

        readonly property real contentHeightTarget: {
            if (sharePickerWindow.activeTab === "screens")
                return Math.max(82, sharePickerWindow.screensList.length * 76 - 8);
            if (sharePickerWindow.activeTab === "windows")
                return sharePickerWindow.windowsList.length === 0 ? 110 : Math.min(300, sharePickerWindow.windowsList.length * 64 - 6);
            return 170;
        }

        anchors.centerIn: parent
        width: 520
        height: Math.min(540, contentCol.implicitHeight + 40)
        radius: Constants.sizeLg
        color: Theme.bg
        border.width: 1
        border.color: Theme.border
        clip: true

        Behavior on height {
            NumberAnimation {
                duration: Constants.animFast
                easing.type: Easing.OutCubic
            }
        }

        // Trap clicks inside card so they don't hit the backdrop
        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.AllButtons
            onClicked: (mouse) => { mouse.accepted = true }
        }

        // Keyboard handler
        Item {
            focus: sharePickerWindow.isOpen
            Keys.onEscapePressed: sharePickerWindow.cancelSelection()
            Keys.onLeftPressed: {
                if (sharePickerWindow.activeTab === "region") sharePickerWindow.activeTab = "windows"
                else if (sharePickerWindow.activeTab === "windows") sharePickerWindow.activeTab = "screens"
            }
            Keys.onRightPressed: {
                if (sharePickerWindow.activeTab === "screens") sharePickerWindow.activeTab = "windows"
                else if (sharePickerWindow.activeTab === "windows") sharePickerWindow.activeTab = "region"
            }
        }

        ColumnLayout {
            id: contentCol

            anchors {
                top: parent.top
                left: parent.left
                right: parent.right
                margins: 20
            }
            spacing: Constants.sizeMd

            // ── 1. Header ──
            RowLayout {
                Layout.fillWidth: true
                spacing: Constants.sizeSm

                Rectangle {
                    width: 36
                    height: 36
                    radius: 10
                    color: Theme.bgAccent
                    border.width: 1
                    border.color: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.35)

                    SvgIcon {
                        anchors.centerIn: parent
                        icon: "capture"
                        iconSize: 18
                        iconColor: Theme.accent
                        flat: true
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2

                    ThemedText {
                        text: "Share Your Screen"
                        customSize: Constants.sizeLg
                        font.bold: true
                        color: Theme.fg
                        Layout.fillWidth: true
                    }

                    ThemedText {
                        text: "Select a display, window, or custom region"
                        customSize: 11
                        color: Theme.muted
                        Layout.fillWidth: true
                    }
                }

                SvgIconButton {
                    icon: "x"
                    iconSize: Constants.sizeSm
                    iconColor: Theme.muted
                    flat: true
                    onClicked: sharePickerWindow.cancelSelection()
                }
            }

            // ── 2. Segmented Tab Selector ──
            Rectangle {
                id: tabPillContainer

                Layout.fillWidth: true
                Layout.preferredHeight: 40
                radius: 12
                color: Theme.bgTertiary
                border.width: 1
                border.color: Theme.border

                Rectangle {
                    id: activeTabPill

                    y: 3
                    height: tabPillContainer.height - 6
                    width: tabScreensItem.width > 0 ? tabScreensItem.width : Math.round((tabPillContainer.width - 6) / 3)
                    x: {
                        if (sharePickerWindow.activeTab === "region") return tabRegionItem.x + 3
                        if (sharePickerWindow.activeTab === "windows") return tabWindowsItem.x + 3
                        return tabScreensItem.x + 3
                    }
                    radius: 9
                    color: Theme.bgAccent
                    border.width: 1
                    border.color: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.45)

                    Behavior on x {
                        NumberAnimation {
                            duration: Constants.animFast
                            easing.type: Easing.OutCubic
                        }
                    }
                }

                RowLayout {
                    anchors.fill: parent
                    anchors.margins: 3
                    spacing: 0

                    // Displays Tab
                    Item {
                        id: tabScreensItem

                        Layout.fillWidth: true
                        Layout.fillHeight: true

                        RowLayout {
                            anchors.centerIn: parent
                            spacing: 6

                            SvgIcon {
                                icon: "monitor"
                                iconSize: 14
                                iconColor: sharePickerWindow.activeTab === "screens" ? Theme.accent : (screensTabMouse.containsMouse ? Theme.fg : Theme.muted)
                                flat: true
                                Layout.alignment: Qt.AlignVCenter
                            }

                            ThemedText {
                                text: "Displays"
                                customSize: 12
                                font.bold: sharePickerWindow.activeTab === "screens"
                                color: sharePickerWindow.activeTab === "screens" ? Theme.accent : (screensTabMouse.containsMouse ? Theme.fg : Theme.muted)
                                Layout.alignment: Qt.AlignVCenter
                            }
                        }

                        MouseArea {
                            id: screensTabMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: sharePickerWindow.activeTab = "screens"
                        }
                    }

                    // Windows Tab
                    Item {
                        id: tabWindowsItem

                        Layout.fillWidth: true
                        Layout.fillHeight: true

                        RowLayout {
                            anchors.centerIn: parent
                            spacing: 6

                            SvgIcon {
                                icon: "window"
                                iconSize: 14
                                iconColor: sharePickerWindow.activeTab === "windows" ? Theme.accent : (windowsTabMouse.containsMouse ? Theme.fg : Theme.muted)
                                flat: true
                                Layout.alignment: Qt.AlignVCenter
                            }

                            ThemedText {
                                text: `Windows (${sharePickerWindow.windowsList.length})`
                                customSize: 12
                                font.bold: sharePickerWindow.activeTab === "windows"
                                color: sharePickerWindow.activeTab === "windows" ? Theme.accent : (windowsTabMouse.containsMouse ? Theme.fg : Theme.muted)
                                Layout.alignment: Qt.AlignVCenter
                            }
                        }

                        MouseArea {
                            id: windowsTabMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: sharePickerWindow.activeTab = "windows"
                        }
                    }

                    // Region Tab
                    Item {
                        id: tabRegionItem

                        Layout.fillWidth: true
                        Layout.fillHeight: true

                        RowLayout {
                            anchors.centerIn: parent
                            spacing: 6

                            SvgIcon {
                                icon: "record-area"
                                iconSize: 14
                                iconColor: sharePickerWindow.activeTab === "region" ? Theme.accent : (regionTabMouse.containsMouse ? Theme.fg : Theme.muted)
                                flat: true
                                Layout.alignment: Qt.AlignVCenter
                            }

                            ThemedText {
                                text: "Region"
                                customSize: 12
                                font.bold: sharePickerWindow.activeTab === "region"
                                color: sharePickerWindow.activeTab === "region" ? Theme.accent : (regionTabMouse.containsMouse ? Theme.fg : Theme.muted)
                                Layout.alignment: Qt.AlignVCenter
                            }
                        }

                        MouseArea {
                            id: regionTabMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: sharePickerWindow.activeTab = "region"
                        }
                    }
                }
            }

            // ── 3. Main Content Views ──
            StackLayout {
                Layout.fillWidth: true
                Layout.preferredHeight: pickerCard.contentHeightTarget
                currentIndex: sharePickerWindow.activeTab === "screens" ? 0 : (sharePickerWindow.activeTab === "windows" ? 1 : 2)

                // View 0: Displays
                Item {
                    ScrollView {
                        anchors.fill: parent
                        clip: true
                        contentWidth: availableWidth

                        ColumnLayout {
                            width: parent.width
                            spacing: 8

                            Repeater {
                                model: sharePickerWindow.screensList

                                delegate: Rectangle {
                                    Layout.fillWidth: true
                                    Layout.preferredHeight: 68
                                    radius: 12
                                    color: screenMouse.containsMouse ? Theme.bgAccent : Theme.bgSecondary
                                    border.width: 1
                                    border.color: screenMouse.containsMouse ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.5) : Theme.border

                                    Behavior on color { ColorAnimation { duration: Constants.animFast } }
                                    Behavior on border.color { ColorAnimation { duration: Constants.animFast } }

                                    RowLayout {
                                        anchors {
                                            fill: parent
                                            leftMargin: 14
                                            rightMargin: 14
                                        }
                                        spacing: 12

                                        Rectangle {
                                            width: 40
                                            height: 40
                                            radius: 10
                                            color: Theme.bgTertiary
                                            border.width: 1
                                            border.color: Theme.border

                                            SvgIcon {
                                                anchors.centerIn: parent
                                                icon: "monitor"
                                                iconSize: 18
                                                iconColor: Theme.accent
                                                flat: true
                                            }
                                        }

                                        ColumnLayout {
                                            Layout.fillWidth: true
                                            spacing: 3

                                            RowLayout {
                                                spacing: 8

                                                ThemedText {
                                                    text: modelData.name
                                                    customSize: 13
                                                    font.bold: true
                                                    color: Theme.fg
                                                }

                                                Rectangle {
                                                    visible: modelData.isPrimary
                                                    implicitWidth: primaryTxt.implicitWidth + 12
                                                    implicitHeight: 18
                                                    radius: 9
                                                    color: Theme.bgAccent

                                                    ThemedText {
                                                        id: primaryTxt
                                                        anchors.centerIn: parent
                                                        text: "Primary"
                                                        customSize: 10
                                                        font.bold: true
                                                        color: Theme.accent
                                                    }
                                                }
                                            }

                                            ThemedText {
                                                text: `${modelData.width} × ${modelData.height} · ${modelData.refreshRate} Hz`
                                                customSize: 11
                                                color: Theme.muted
                                            }
                                        }

                                        Rectangle {
                                            implicitWidth: 68
                                            implicitHeight: 30
                                            radius: 10
                                            color: screenMouse.containsMouse ? Theme.accent : Theme.bgTertiary
                                            border.width: 1
                                            border.color: screenMouse.containsMouse ? Theme.accent : Theme.border

                                            Behavior on color { ColorAnimation { duration: Constants.animFast } }

                                            ThemedText {
                                                anchors.centerIn: parent
                                                text: "Share"
                                                customSize: 11
                                                font.bold: true
                                                color: screenMouse.containsMouse ? Theme.bg : Theme.fg
                                            }
                                        }
                                    }

                                    MouseArea {
                                        id: screenMouse
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: sharePickerWindow.submitSelection("screen", modelData.name)
                                    }
                                }
                            }
                        }
                    }
                }

                // View 1: Windows
                Item {
                    ScrollView {
                        anchors.fill: parent
                        clip: true
                        contentWidth: availableWidth

                        ColumnLayout {
                            width: parent.width
                            spacing: 6

                            ThemedText {
                                visible: sharePickerWindow.windowsList.length === 0
                                text: "No active application windows found"
                                customSize: 12
                                color: Theme.muted
                                Layout.alignment: Qt.AlignHCenter
                                Layout.topMargin: 36
                            }

                            Repeater {
                                model: sharePickerWindow.windowsList

                                delegate: Rectangle {
                                    Layout.fillWidth: true
                                    Layout.preferredHeight: 58
                                    radius: 12
                                    color: winMouse.containsMouse ? Theme.bgAccent : Theme.bgSecondary
                                    border.width: 1
                                    border.color: winMouse.containsMouse ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.5) : Theme.border

                                    Behavior on color { ColorAnimation { duration: Constants.animFast } }
                                    Behavior on border.color { ColorAnimation { duration: Constants.animFast } }

                                    RowLayout {
                                        anchors {
                                            fill: parent
                                            leftMargin: 12
                                            rightMargin: 12
                                        }
                                        spacing: 12

                                        Rectangle {
                                            width: 36
                                            height: 36
                                            radius: 9
                                            color: Theme.bgTertiary
                                            border.width: 1
                                            border.color: Theme.border

                                            SvgIcon {
                                                anchors.centerIn: parent
                                                icon: "window"
                                                iconSize: 16
                                                iconColor: Theme.accent
                                                flat: true
                                            }
                                        }

                                        ColumnLayout {
                                            Layout.fillWidth: true
                                            spacing: 2

                                            RowLayout {
                                                spacing: 6

                                                ThemedText {
                                                    text: (modelData.appClass || "App")
                                                    customSize: 12
                                                    font.bold: true
                                                    color: Theme.fg
                                                }

                                                ThemedText {
                                                    visible: modelData.workspace !== ""
                                                    text: `WS ${modelData.workspace}`
                                                    customSize: 10
                                                    color: Theme.muted
                                                }
                                            }

                                            ThemedText {
                                                Layout.fillWidth: true
                                                text: modelData.title || "Window"
                                                customSize: 11
                                                color: Theme.muted
                                                elide: Text.ElideRight
                                            }
                                        }

                                        Rectangle {
                                            implicitWidth: 62
                                            implicitHeight: 28
                                            radius: 9
                                            color: winMouse.containsMouse ? Theme.accent : Theme.bgTertiary
                                            border.width: 1
                                            border.color: winMouse.containsMouse ? Theme.accent : Theme.border

                                            Behavior on color { ColorAnimation { duration: Constants.animFast } }

                                            ThemedText {
                                                anchors.centerIn: parent
                                                text: "Share"
                                                customSize: 11
                                                font.bold: true
                                                color: winMouse.containsMouse ? Theme.bg : Theme.fg
                                            }
                                        }
                                    }

                                    MouseArea {
                                        id: winMouse
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: sharePickerWindow.submitSelection("window", modelData.id)
                                    }
                                }
                            }
                        }
                    }
                }

                // View 2: Region
                Item {
                    Rectangle {
                        anchors.fill: parent
                        radius: 12
                        color: Theme.bgSecondary
                        border.width: 1
                        border.color: Theme.border

                        RowLayout {
                            anchors {
                                fill: parent
                                margins: 18
                            }
                            spacing: 14

                            Rectangle {
                                width: 44
                                height: 44
                                radius: 12
                                color: Theme.bgAccent
                                border.width: 1
                                border.color: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.35)

                                SvgIcon {
                                    anchors.centerIn: parent
                                    icon: "record-area"
                                    iconSize: 20
                                    iconColor: Theme.accent
                                    flat: true
                                }
                            }

                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 3

                                ThemedText {
                                    text: "Custom Screen Region"
                                    customSize: 13
                                    font.bold: true
                                    color: Theme.fg
                                }

                                ThemedText {
                                    text: "Drag a selection box to share only part of your display"
                                    customSize: 11
                                    color: Theme.muted
                                    wrapMode: Text.WordWrap
                                    Layout.fillWidth: true
                                }
                            }

                            Rectangle {
                                implicitWidth: 112
                                implicitHeight: 34
                                radius: 10
                                color: regionBtnMouse.containsMouse ? Qt.lighter(Theme.accent, 1.08) : Theme.accent

                                Behavior on color { ColorAnimation { duration: Constants.animFast } }

                                ThemedText {
                                    anchors.centerIn: parent
                                    text: "Select Area"
                                    customSize: 12
                                    font.bold: true
                                    color: Theme.bg
                                }

                                MouseArea {
                                    id: regionBtnMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: sharePickerWindow.startRegionSelect()
                                }
                            }
                        }
                    }
                }
            }

            Divider {
                Layout.fillWidth: true
            }

            // ── 4. Footer ──
            RowLayout {
                Layout.fillWidth: true
                spacing: 12

                Item {
                    implicitWidth: rememberRow.implicitWidth
                    implicitHeight: rememberRow.implicitHeight
                    Layout.alignment: Qt.AlignVCenter

                    RowLayout {
                        id: rememberRow
                        spacing: 8

                        SvgIcon {
                            icon: sharePickerWindow.allowToken ? "square-rounded-check-filled" : "square-rounded-check"
                            iconSize: 18
                            iconColor: sharePickerWindow.allowToken ? Theme.accent : Theme.muted
                            flat: true
                        }

                        ThemedText {
                            text: "Remember selection for this app"
                            customSize: 11
                            color: Theme.muted
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: sharePickerWindow.allowToken = !sharePickerWindow.allowToken
                    }
                }

                Item { Layout.fillWidth: true }

                Rectangle {
                    implicitWidth: 76
                    implicitHeight: 32
                    radius: 10
                    color: cancelMouse.containsMouse ? Theme.bgAccent : Theme.bgSecondary
                    border.width: 1
                    border.color: Theme.border

                    Behavior on color { ColorAnimation { duration: Constants.animFast } }

                    ThemedText {
                        anchors.centerIn: parent
                        text: "Cancel"
                        customSize: 11
                        font.bold: true
                        color: Theme.fg
                    }

                    MouseArea {
                        id: cancelMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: sharePickerWindow.cancelSelection()
                    }
                }
            }
        }
    }
}
