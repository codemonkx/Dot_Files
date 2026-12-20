import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.Core
import qs.Core.Services

PanelWindow {
    id: root

    property bool isOpen: false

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
        if (isOpen && contentItem)
            contentItem.refreshOverview();
    }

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

    Rectangle {
        anchors.centerIn: parent
        width: contentItem.implicitWidth + 24
        height: contentItem.implicitHeight + 24
        radius: 20
        color: Theme.bg
        border.width: 1
        border.color: Theme.border

        WindowSwitcherContent {
            id: contentItem

            anchors.centerIn: parent
            widget: root
        }
    }
}
