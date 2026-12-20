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
    readonly property real norm: Math.max(0, Math.min(1, (value - from) / Math.max(1, to - from)))

    signal moved(real val)
    signal iconClicked()

    Layout.fillWidth: true
    implicitHeight: 30

    RowLayout {
        anchors.fill: parent
        spacing: 10

        // Rounded-square mute / toggle icon button
        Rectangle {
            width: 28
            height: 28
            radius: 8
            color: iconHover.containsMouse ? Theme.bgTertiary : Theme.bg
            border.width: 1
            border.color: Theme.border
            Layout.alignment: Qt.AlignVCenter

            SvgIcon {
                anchors.centerIn: parent
                flat: true
                icon: root.icon
                iconSize: 15
                iconColor: (root.enabled && !root.isMuted) ? Theme.fg : Theme.muted
            }

            MouseArea {
                id: iconHover

                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.iconClicked()
            }
        }

        // Sleek macOS-style slim track + circular thumb
        Item {
            id: sliderTrackWrap

            Layout.fillWidth: true
            Layout.fillHeight: true

            Rectangle {
                id: trackBg

                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                height: 8
                radius: 4
                color: Theme.bg

                Rectangle {
                    anchors.left: parent.left
                    anchors.top: parent.top
                    anchors.bottom: parent.bottom
                    width: Math.max(0, parent.width * root.norm)
                    radius: 4
                    color: (root.enabled && !root.isMuted) ? Theme.accent : Theme.muted
                }
            }

            Rectangle {
                id: thumb

                readonly property real travel: Math.max(1, sliderTrackWrap.width - width)

                x: root.norm * travel
                anchors.verticalCenter: parent.verticalCenter
                width: 16
                height: 16
                radius: 8
                color: (root.enabled && !root.isMuted) ? Theme.fg : Theme.muted
                border.width: 2
                border.color: (root.enabled && !root.isMuted) ? Theme.accent : Theme.border
                scale: dragArea.pressed ? 1.15 : (dragArea.containsMouse ? 1.08 : 1.0)
            }

            MouseArea {
                id: dragArea

                anchors.fill: parent
                hoverEnabled: true
                enabled: root.enabled
                cursorShape: root.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor

                function emitAt(mx) {
                    let r = Math.max(0, Math.min(1, (mx - 8) / Math.max(1, sliderTrackWrap.width - 16)));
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

        // Clean right readout
        ThemedText {
            Layout.preferredWidth: 38
            horizontalAlignment: Text.AlignRight
            Layout.alignment: Qt.AlignVCenter
            text: root.isMuted ? "Mute" : (Math.round(root.value) + root.suffix)
            customSize: Constants.sizeXs
            font.weight: Font.DemiBold
            color: (root.enabled && !root.isMuted) ? Theme.fg : Theme.muted
        }
    }
}
