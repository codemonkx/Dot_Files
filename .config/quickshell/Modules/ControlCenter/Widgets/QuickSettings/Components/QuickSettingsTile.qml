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

    signal clicked()
    signal menuClicked()

    implicitHeight: root.compact ? 48 : 58
    implicitWidth: 180
    radius: height / 2
    color: root.isActive ? Theme.accent : Theme.bgSecondary
    border.width: root.isActive ? 0 : 1
    border.color: Theme.border
    scale: (fullTileMouseArea.pressed || iconMouseArea.pressed || textMouseArea.pressed) ? 0.98 : 1

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: root.compact ? 10 : 12
        anchors.rightMargin: root.compact ? 12 : 14
        spacing: root.compact ? 10 : 12

        // Circular icon hit target
        Rectangle {
            id: iconBg

            width: root.compact ? 30 : 36
            height: root.compact ? 30 : 36
            radius: width / 2
            color: root.isActive
                ? Qt.rgba(Theme.bg.r, Theme.bg.g, Theme.bg.b, 0.16)
                : Theme.bgTertiary
            Layout.alignment: Qt.AlignVCenter

            SvgIcon {
                id: tileIcon

                icon: root.icon
                iconSize: root.compact ? 15 : 17
                flat: true
                iconColor: root.isActive
                    ? Theme.bg
                    : ((iconMouseArea.containsMouse || fullTileMouseArea.containsMouse) ? Theme.fg : Theme.accent)
                anchors.centerIn: parent
            }

            MouseArea {
                id: iconMouseArea

                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                hoverEnabled: true
                onClicked: root.clicked()
            }
        }

        // Label + Subtitle
        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true

            ColumnLayout {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                spacing: 1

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
                    color: root.isActive
                        ? Qt.rgba(Theme.bg.r, Theme.bg.g, Theme.bg.b, 0.78)
                        : Theme.muted
                    customSize: Constants.sizeXs
                    elide: Text.ElideRight
                    Layout.fillWidth: true
                    visible: text !== ""
                }
            }

            MouseArea {
                id: textMouseArea

                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                hoverEnabled: true
                onClicked: {
                    if (root.hasMenu && root.isActive)
                        root.menuClicked();
                    else
                        root.clicked();
                }
            }
        }

        SvgIcon {
            icon: "chevron-right"
            iconSize: 15
            iconColor: root.isActive ? Theme.bg : Theme.muted
            flat: true
            visible: root.hasMenu && root.isActive && !root.compact
            Layout.alignment: Qt.AlignVCenter
        }
    }

    MouseArea {
        id: fullTileMouseArea

        anchors.fill: parent
        visible: !root.isActive
        enabled: !root.isActive
        cursorShape: Qt.PointingHandCursor
        hoverEnabled: true
        onClicked: root.clicked()
    }

    Behavior on color {
        ColorAnimation {
            duration: Constants.animFast
        }
    }

    Behavior on scale {
        NumberAnimation {
            duration: Constants.animFast
            easing.type: Easing.OutQuad
        }
    }
}
