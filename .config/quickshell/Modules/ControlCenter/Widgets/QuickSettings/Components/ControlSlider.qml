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

    signal moved(real val)
    signal iconClicked()

    Layout.fillWidth: true
    implicitHeight: 40
    radius: 20
    color: Theme.bgSecondary
    border.width: 1
    border.color: (dragArea.pressed || dragArea.containsMouse)
        ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.45)
        : Theme.border

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: 14
        anchors.rightMargin: 14
        spacing: 12

        // Clickable left icon (toggles mute for audio sliders)
        Item {
            width: 20
            height: 20
            Layout.alignment: Qt.AlignVCenter

            SvgIcon {
                anchors.centerIn: parent
                flat: true
                icon: root.icon
                iconSize: 16
                iconColor: (root.enabled && !root.isMuted)
                    ? (iconHover.containsMouse ? Theme.accent : Theme.fg)
                    : Theme.muted
            }

            MouseArea {
                id: iconHover

                anchors.fill: parent
                anchors.margins: -4
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.iconClicked()
            }
        }

        // Reference thick capsule fill track
        Item {
            id: sliderTrackWrap

            Layout.fillWidth: true
            height: 26
            Layout.alignment: Qt.AlignVCenter

            Rectangle {
                id: fillCapsule

                readonly property real minCap: 26

                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                height: 26
                radius: 13
                width: root.isMuted ? minCap : Math.max(minCap, Math.round(parent.width * root.norm))
                color: {
                    if (!root.enabled || root.isMuted)
                        return Theme.bgTertiary;
                    if (dragArea.pressed || dragArea.containsMouse)
                        return Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.44);
                    return Qt.rgba(Theme.fg.r, Theme.fg.g, Theme.fg.b, 0.18);
                }
                border.width: 1
                border.color: (dragArea.pressed || dragArea.containsMouse) && !root.isMuted
                    ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.65)
                    : Qt.rgba(Theme.fg.r, Theme.fg.g, Theme.fg.b, 0.10)

                Behavior on color {
                    ColorAnimation {
                        duration: Constants.animFast
                    }
                }
            }

            MouseArea {
                id: dragArea

                anchors.fill: parent
                hoverEnabled: true
                enabled: root.enabled
                cursorShape: root.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor

                function emitAt(mx) {
                    let r = Math.max(0, Math.min(1, mx / Math.max(1, sliderTrackWrap.width)));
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
        }

        // Right percentage label
        ThemedText {
            Layout.preferredWidth: 36
            horizontalAlignment: Text.AlignRight
            Layout.alignment: Qt.AlignVCenter
            text: root.isMuted ? "Mute" : (Math.round(root.value) + root.suffix)
            font.weight: Font.DemiBold
            customSize: Constants.sizeXs
            color: (root.enabled && !root.isMuted) ? Theme.fg : Theme.muted
        }
    }
}
