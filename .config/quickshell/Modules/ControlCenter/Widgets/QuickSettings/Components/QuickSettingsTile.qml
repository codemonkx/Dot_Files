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

    implicitHeight: root.compact ? 42 : 56
    implicitWidth: 180
    radius: root.compact ? 12 : Constants.sizeLg
    color: root.isActive ? Theme.bgAccent : (root.compact ? Theme.bgTertiary : Theme.bgSecondary)
    border.width: 1
    border.color: root.isActive ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.45) : Theme.border
    scale: (fullTileMouseArea.pressed || iconMouseArea.pressed || textMouseArea.pressed) ? 0.98 : 1

    HoverHandler {
        id: tileHover
    }

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: root.compact ? Constants.sizeXs : Constants.sizeSm
        anchors.rightMargin: root.compact ? Constants.sizeXs : Constants.sizeSm
        spacing: root.compact ? Constants.sizeXs : Constants.sizeSm

        // Icon Circle (Interactive toggle button)
        Rectangle {
            id: iconBg

            width: root.compact ? 28 : (Constants.size3Xl + 4)
            height: root.compact ? 28 : (Constants.size3Xl + 4)
            radius: root.compact ? 8 : (width / 2)
            color: root.isActive ? Theme.accent : Theme.bgSecondary
            Layout.alignment: Qt.AlignVCenter

            SvgIcon {
                id: tileIcon

                icon: root.icon
                iconSize: root.compact ? 15 : 18
                flat: true
                iconColor: root.isActive ? Theme.bg : ((iconMouseArea.containsMouse || fullTileMouseArea.containsMouse) ? Theme.fg : Theme.muted)
                anchors.centerIn: parent
                scale: (iconMouseArea.containsMouse || (!root.isActive && fullTileMouseArea.containsMouse)) ? 1.08 : 1

                Behavior on scale {
                    NumberAnimation {
                        duration: Constants.animFast
                        easing.type: Easing.OutQuint
                    }

                }

                Behavior on iconColor {
                    ColorAnimation {
                        duration: Constants.animFast
                    }

                }

            }

            MouseArea {
                id: iconMouseArea

                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                hoverEnabled: true
                onClicked: root.clicked()
            }

            Behavior on color {
                ColorAnimation {
                    duration: Constants.animFast
                }

            }

        }

        // Text & Menu Area (Clickable to open sub-menu)
        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true

            ColumnLayout {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                spacing: Constants.size3Xs

                ThemedText {
                    text: root.label
                    font.bold: true
                    customSize: Constants.sizeSm
                    color: Theme.fg
                    elide: Text.ElideRight
                    Layout.fillWidth: true
                }

                ThemedText {
                    text: root.subtitle
                    color: Theme.muted
                    customSize: Constants.sizeXs + 2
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
            iconSize: 14
            iconColor: Theme.muted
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

    Behavior on scale {
        NumberAnimation {
            duration: Constants.animFast
            easing.type: Easing.OutQuad
        }

    }

}
