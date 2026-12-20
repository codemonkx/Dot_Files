import QtQuick
import QtQuick.Layouts
import qs.Core
import qs.Core.Components
import qs.Core.Services

Item {
    id: root

    property string icon: ""
    property string suffix: "%"
    property real from: 0
    property real to: 100
    property real value: 0
    property bool enabled: true
    property bool isMuted: false
    readonly property bool pressed: dragArea.pressed

    signal moved(real val)
    signal iconClicked()

    Layout.fillWidth: true
    implicitHeight: 38

    readonly property real norm: Math.max(0, Math.min(1, (value - from) / Math.max(1, to - from)))

    Rectangle {
        id: track

        anchors.fill: parent
        radius: height / 2
        color: Theme.bgTertiary
        border.width: 1
        border.color: dragArea.containsMouse || dragArea.pressed
            ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.45)
            : Theme.border
        clip: true

        // Active filled pill bar
        Rectangle {
            id: fillBar

            anchors.left: parent.left
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            width: Math.max(parent.height, parent.width * root.norm)
            radius: height / 2
            color: (root.enabled && !root.isMuted)
                ? Theme.accent
                : Qt.rgba(Theme.muted.r, Theme.muted.g, Theme.muted.b, 0.35)
            visible: root.norm > 0.005

            Behavior on width {
                enabled: HyprlandService.enableAnimations && !dragArea.pressed

                NumberAnimation {
                    duration: Constants.animFast
                    easing.type: Easing.OutCubic
                }
            }
        }

        // Left clickable icon inside capsule
        Item {
            id: iconHit

            anchors.left: parent.left
            anchors.leftMargin: 4
            anchors.verticalCenter: parent.verticalCenter
            width: 30
            height: 30
            z: 2

            SvgIcon {
                anchors.centerIn: parent
                flat: true
                icon: root.icon
                iconSize: 16
                iconColor: (fillBar.visible && fillBar.width >= 34 && root.enabled && !root.isMuted)
                    ? Theme.bg
                    : ((root.enabled && !root.isMuted) ? Theme.fg : Theme.muted)
            }

            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: root.iconClicked()
            }
        }

        // Right percentage label inside capsule
        ThemedText {
            anchors.right: parent.right
            anchors.rightMargin: 14
            anchors.verticalCenter: parent.verticalCenter
            z: 2
            text: root.isMuted ? "Muted" : (Math.round(root.value) + root.suffix)
            customSize: Constants.sizeXs
            font.bold: true
            color: (fillBar.visible && fillBar.width >= (parent.width - 48) && root.enabled && !root.isMuted)
                ? Theme.bg
                : ((root.enabled && !root.isMuted) ? Theme.fg : Theme.muted)
        }

        MouseArea {
            id: dragArea

            anchors.fill: parent
            anchors.leftMargin: 36
            hoverEnabled: true
            enabled: root.enabled
            cursorShape: root.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor

            function emitAt(mx) {
                let globalX = mx + 36;
                let ratio = Math.max(0, Math.min(1, (globalX - 18) / Math.max(1, track.width - 36)));
                let nextVal = Math.round(root.from + ratio * (root.to - root.from));
                root.moved(nextVal);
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
    }
}
