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

    implicitHeight: compactChip ? 34 : (bentoSquare ? 65 : (flatRow ? 54 : (compact ? 48 : 54)))
    implicitWidth: compactChip ? 84 : (bentoSquare ? 90 : 180)
    radius: Math.round(height / 2)
    color: {
        if (root.isActive)
            return tileHover.hovered ? Qt.lighter(Theme.accent, 1.06) : Theme.accent;
        return tileHover.hovered ? Theme.bgTertiary : Theme.bgSecondary;
    }
    border.width: root.isActive ? 0 : 1
    border.color: tileHover.hovered ? Qt.rgba(Theme.fg.r, Theme.fg.g, Theme.fg.b, 0.16) : Theme.border
    scale: (fullTileMouseArea.pressed || iconMouseArea.pressed || textMouseArea.pressed) ? 0.97 : 1

    HoverHandler {
        id: tileHover
    }

    // Compact capsule chip mode (e.g. Night Light, Game Mode, 80% Limit)
    RowLayout {
        visible: root.compactChip
        anchors.fill: parent
        anchors.leftMargin: 10
        anchors.rightMargin: 10
        spacing: 5

        SvgIcon {
            icon: root.icon
            iconSize: 13
            flat: true
            iconColor: root.isActive ? Theme.bg : (tileHover.hovered ? Theme.fg : Theme.muted)
            Layout.alignment: Qt.AlignVCenter
        }

        ThemedText {
            text: root.label
            customSize: 11
            font.weight: root.isActive ? Font.Bold : Font.Medium
            color: root.isActive ? Theme.bg : Theme.fg
            elide: Text.ElideRight
            Layout.fillWidth: true
            Layout.alignment: Qt.AlignVCenter
        }
    }

    // Full capsule pill mode (Wi-Fi, Bluetooth, DND, Caffeine)
    RowLayout {
        visible: !root.compactChip
        anchors.fill: parent
        anchors.leftMargin: 9
        anchors.rightMargin: 12
        spacing: 10

        Rectangle {
            id: iconBg

            width: 36
            height: 36
            radius: 18
            color: root.isActive
                ? Qt.rgba(Theme.bg.r, Theme.bg.g, Theme.bg.b, 0.16)
                : Theme.bgTertiary
            Layout.alignment: Qt.AlignVCenter

            SvgIcon {
                id: tileIcon

                icon: root.icon
                iconSize: 16
                flat: true
                iconColor: root.isActive ? Theme.bg : (tileHover.hovered ? Theme.fg : Theme.muted)
                anchors.centerIn: parent
            }

            MouseArea {
                id: iconMouseArea

                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                hoverEnabled: true
                enabled: !root.compactChip
                onClicked: root.clicked()
            }
        }

        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true

            ColumnLayout {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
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
                    color: root.isActive ? Qt.rgba(Theme.bg.r, Theme.bg.g, Theme.bg.b, 0.78) : Theme.muted
                    customSize: 11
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
                enabled: !root.compactChip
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
            iconColor: root.isActive ? Theme.bg : Theme.muted
            flat: true
            visible: root.hasMenu && root.isActive
            Layout.alignment: Qt.AlignVCenter
        }
    }

    MouseArea {
        id: fullTileMouseArea

        anchors.fill: parent
        visible: root.compactChip || !root.isActive
        enabled: root.compactChip || !root.isActive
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
