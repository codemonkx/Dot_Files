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
    radius: root.compact ? 10 : 12
    color: root.isActive
        ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.14)
        : Theme.bgTertiary
    border.width: 1
    border.color: root.isActive
        ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.55)
        : Theme.border
    scale: (fullTileMouseArea.pressed || iconMouseArea.pressed || textMouseArea.pressed) ? 0.98 : 1

    // Top-right corner status LED dot (Nothing aesthetic)
    Rectangle {
        visible: !root.hasMenu
        anchors.top: parent.top
        anchors.right: parent.right
        anchors.topMargin: 8
        anchors.rightMargin: 8
        width: 6
        height: 6
        radius: 3
        color: root.isActive ? Theme.accent : Theme.muted
        opacity: root.isActive ? 1.0 : 0.35
    }

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: root.compact ? 8 : 10
        anchors.rightMargin: root.compact ? 10 : 10
        spacing: root.compact ? 8 : 10

        // Square-rounded modular icon badge
        Rectangle {
            id: iconBg

            width: root.compact ? 30 : 34
            height: root.compact ? 30 : 34
            radius: 8
            color: root.isActive ? Theme.accent : Theme.bgSecondary
            border.width: root.isActive ? 0 : 1
            border.color: Theme.border
            Layout.alignment: Qt.AlignVCenter

            SvgIcon {
                id: tileIcon

                icon: root.icon
                iconSize: root.compact ? 16 : 18
                flat: true
                iconColor: root.isActive ? Theme.bg : ((iconMouseArea.containsMouse || fullTileMouseArea.containsMouse) ? Theme.fg : Theme.muted)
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

        // Label + Status Subtitle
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
