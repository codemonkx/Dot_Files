import QtQuick
import QtQuick.Layouts
import qs.Core
import qs.Core.Components
import qs.Core.Services

Rectangle {
    id: root

    property string icon: ""
    property string suffix: "%"
    property real from: 0
    property real to: 100
    property real value: 0
    property bool enabled: true
    property bool isMuted: false

    readonly property bool pressed: dragArea.pressed
    readonly property real norm: Math.max(0, Math.min(1, (value - from) / Math.max(1, to - from)))
    readonly property real fillW: root.isMuted ? height : Math.max(height, Math.round(width * norm))

    signal moved(real val)
    signal iconClicked()

    // Material 3 / Android QS Thick Expressive Pill Slider
    Layout.fillWidth: true
    implicitHeight: 38
    radius: 19
    color: Theme.bgSecondary
    border.width: 1
    border.color: (dragArea.pressed || dragArea.containsMouse)
        ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.55)
        : Qt.rgba(Theme.fg.r, Theme.fg.g, Theme.fg.b, 0.06)
    clip: true

    // Active filled capsule bar
    Rectangle {
        id: fillBar

        anchors.left: parent.left
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        width: root.fillW
        radius: 19
        color: (!root.enabled || root.isMuted)
            ? Theme.muted
            : ((dragArea.pressed || dragArea.containsMouse) ? Qt.lighter(Theme.accent, 1.06) : Theme.accent)
        opacity: (!root.enabled || root.isMuted) ? 0.45 : 1.0
    }

    // Track drag & scroll area (leaves left 36px for icon click toggle)
    MouseArea {
        id: dragArea

        anchors.left: parent.left
        anchors.leftMargin: 36
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        hoverEnabled: true
        enabled: root.enabled
        cursorShape: root.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor

        function emitAt(mx) {
            let span = Math.max(1, dragArea.width);
            let r = Math.max(0, Math.min(1, mx / span));
            root.moved(Math.round(root.from + r * (root.to - root.from)));
        }

        onPressed: (mouse) => emitAt(mouse.x)
        onPositionChanged: (mouse) => {
            if (pressed)
                emitAt(mouse.x);
        }
        onWheel: (event) => {
            let step = Math.max(1, Math.round((root.to - root.from) / 20));
            let delta = event.angleDelta.y > 0 ? step : -step;
            let nextVal = Math.max(root.from, Math.min(root.to, root.value + delta));
            if (nextVal !== root.value)
                root.moved(nextVal);
        }
    }

    // Clickable left icon inside capsule head
    Item {
        width: 38
        height: parent.height
        anchors.left: parent.left
        anchors.top: parent.top
        anchors.bottom: parent.bottom

        SvgIcon {
            anchors.centerIn: parent
            flat: true
            icon: root.icon
            iconSize: 16
            iconColor: Theme.bg
        }

        MouseArea {
            id: iconHover

            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: root.iconClicked()
        }
    }

    // Clean percentage badge pinned on right
    ThemedText {
        anchors.right: parent.right
        anchors.rightMargin: 14
        anchors.verticalCenter: parent.verticalCenter
        text: root.isMuted ? "Muted" : (Math.round(root.value) + root.suffix)
        customSize: 11
        font.weight: Font.Bold
        color: (!root.enabled || root.isMuted)
            ? Theme.muted
            : (root.fillW >= (root.width - 44) ? Theme.bg : Theme.fg)
    }
}
