import QtQuick
import QtQuick.Layouts
import qs.Core
import qs.Core.Components

Rectangle {
    id: root

    property bool isActive: false
    property string icon: ""
    property string label: ""
    property string subtitle: ""
    property bool hasMenu: false
    property bool compact: false
    property bool flatRow: false
    property bool bentoSquare: false
    property bool compactChip: false

    signal clicked()
    signal menuClicked()

    // Material You (M3 Expressive QS): Extra-large rounded tiles (radius 20-22)
    // morphing slightly tighter when active, tonal off / primary filled on
    implicitHeight: compactChip ? 44 : 56
    implicitWidth: 176
    radius: root.isActive ? 18 : 22
    color: {
        if (root.isActive)
            return tileHover.hovered ? Qt.lighter(Theme.accent, 1.06) : Theme.accent;
        return tileHover.hovered ? Theme.bgTertiary : Theme.bgSecondary;
    }
    border.width: root.isActive ? 0 : 1
    border.color: tileHover.hovered
        ? Qt.rgba(Theme.fg.r, Theme.fg.g, Theme.fg.b, 0.14)
        : Qt.rgba(Theme.fg.r, Theme.fg.g, Theme.fg.b, 0.05)
    scale: (fullTileMouseArea.pressed || mainRowMouse.pressed || menuMouseArea.pressed) ? 0.97 : 1

    HoverHandler {
        id: tileHover
    }

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: 14
        anchors.rightMargin: root.hasMenu && root.isActive ? 6 : 14
        spacing: 11

        SvgIcon {
            id: tileIcon

            icon: root.icon
            iconSize: 18
            flat: true
            iconColor: root.isActive ? Theme.bg : (tileHover.hovered ? Theme.fg : Theme.muted)
            Layout.alignment: Qt.AlignVCenter
        }

        ColumnLayout {
            Layout.fillWidth: true
            Layout.alignment: Qt.AlignVCenter
            spacing: 0

            ThemedText {
                text: root.label
                font.weight: Font.DemiBold
                customSize: Constants.sizeSm
                color: root.isActive ? Theme.bg : Theme.fg
                elide: Text.ElideRight
                Layout.fillWidth: true
            }

            ThemedText {
                text: root.subtitle
                color: root.isActive ? Qt.rgba(Theme.bg.r, Theme.bg.g, Theme.bg.b, 0.80) : Theme.muted
                customSize: 11
                elide: Text.ElideRight
                Layout.fillWidth: true
                visible: text !== ""
            }
        }

        // Material QS Split Submenu Action (subtle vertical divider + chevron)
        RowLayout {
            visible: root.hasMenu && root.isActive
            spacing: 4
            Layout.alignment: Qt.AlignVCenter

            Rectangle {
                width: 1
                height: 22
                color: Qt.rgba(Theme.bg.r, Theme.bg.g, Theme.bg.b, 0.22)
            }

            Item {
                width: 26
                height: 36

                SvgIcon {
                    anchors.centerIn: parent
                    icon: "chevron-right"
                    iconSize: 15
                    iconColor: Theme.bg
                    flat: true
                }

                MouseArea {
                    id: menuMouseArea

                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.menuClicked()
                }
            }
        }
    }

    MouseArea {
        id: mainRowMouse

        anchors.left: parent.left
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        anchors.right: parent.right
        anchors.rightMargin: (root.hasMenu && root.isActive) ? 36 : 0
        cursorShape: Qt.PointingHandCursor
        hoverEnabled: true
        onClicked: root.clicked()
    }

    MouseArea {
        id: fullTileMouseArea

        anchors.fill: parent
        visible: false
        enabled: false
    }

    Behavior on color {
        ColorAnimation {
            duration: Constants.animFast
        }
    }

    Behavior on radius {
        NumberAnimation {
            duration: Constants.animFast
            easing.type: Easing.OutQuad
        }
    }

    Behavior on scale {
        NumberAnimation {
            duration: Constants.animFast
            easing.type: Easing.OutQuad
        }
    }
}
