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

    signal clicked()
    signal menuClicked()

    implicitHeight: bentoSquare ? 65 : (flatRow ? 64 : (compact ? 52 : 60))
    implicitWidth: bentoSquare ? 90 : 180
    radius: bentoSquare ? 14 : (flatRow ? 10 : 14)
    color: {
        if (root.flatRow)
            return tileHover.hovered ? Qt.rgba(Theme.fg.r, Theme.fg.g, Theme.fg.b, 0.05) : "transparent";
        if (root.isActive)
            return Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.16);
        return tileHover.hovered ? Theme.bgTertiary : Theme.bgSecondary;
    }
    border.width: root.flatRow ? 0 : 1
    border.color: root.isActive
        ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.55)
        : Theme.border
    scale: (fullTileMouseArea.pressed || iconMouseArea.pressed || textMouseArea.pressed) ? 0.98 : 1

    HoverHandler {
        id: tileHover
    }

    // ── Vertical macOS Bento Square layout (2x2 grid) ─────────────────────────
    ColumnLayout {
        visible: root.bentoSquare
        anchors.fill: parent
        anchors.margins: 8
        spacing: 4

        RowLayout {
            Layout.fillWidth: true

            Rectangle {
                width: 28
                height: 28
                radius: 8
                color: root.isActive ? Theme.accent : Theme.bgTertiary
                border.width: root.isActive ? 0 : 1
                border.color: Theme.border

                SvgIcon {
                    anchors.centerIn: parent
                    flat: true
                    icon: root.icon
                    iconSize: 14
                    iconColor: root.isActive ? Theme.bg : Theme.fg
                }
            }

            Item {
                Layout.fillWidth: true
            }

            ThemedText {
                text: root.isActive ? "On" : "Off"
                customSize: 10
                font.weight: Font.DemiBold
                color: root.isActive ? Theme.accent : Theme.muted
            }
        }

        Item {
            Layout.fillHeight: true
        }

        ThemedText {
            text: root.label
            customSize: Constants.sizeXs
            font.weight: Font.DemiBold
            color: root.isActive ? Theme.fg : Theme.fg
            elide: Text.ElideRight
            Layout.fillWidth: true
        }
    }

    // ── Horizontal Bento Row layout (Wi-Fi / Bluetooth inside Connectivity card)
    RowLayout {
        visible: !root.bentoSquare
        anchors.fill: parent
        anchors.leftMargin: root.flatRow ? 10 : 12
        anchors.rightMargin: root.flatRow ? 10 : 12
        spacing: 10

        Rectangle {
            id: iconBg

            width: 34
            height: 34
            radius: 10
            color: root.isActive ? Theme.accent : Theme.bgTertiary
            border.width: root.isActive ? 0 : 1
            border.color: Theme.border
            Layout.alignment: Qt.AlignVCenter

            SvgIcon {
                id: tileIcon

                icon: root.icon
                iconSize: 16
                flat: true
                iconColor: root.isActive ? Theme.bg : ((iconMouseArea.containsMouse || fullTileMouseArea.containsMouse) ? Theme.fg : Theme.muted)
                anchors.centerIn: parent
            }

            MouseArea {
                id: iconMouseArea

                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                hoverEnabled: true
                enabled: !root.bentoSquare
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
                spacing: 1

                ThemedText {
                    text: root.label
                    font.weight: Font.DemiBold
                    customSize: Constants.sizeSm
                    color: Theme.fg
                    elide: Text.ElideRight
                    Layout.fillWidth: true
                }

                ThemedText {
                    text: root.subtitle
                    color: root.isActive ? Theme.accent : Theme.muted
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
                enabled: !root.bentoSquare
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
            iconColor: root.isActive ? Theme.accent : Theme.muted
            flat: true
            visible: root.hasMenu && root.isActive
            Layout.alignment: Qt.AlignVCenter
        }
    }

    MouseArea {
        id: fullTileMouseArea

        anchors.fill: parent
        visible: root.bentoSquare || !root.isActive
        enabled: root.bentoSquare || !root.isActive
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
