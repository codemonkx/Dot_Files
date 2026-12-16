import QtQuick
import QtQuick.Layouts
import qs.Core
import qs.Core.Components

Rectangle {
    id: rowRoot

    property string iconName: ""
    property string labelText: ""
    property string statusText: ""
    property bool isActive: false

    signal rowClicked()

    Layout.fillWidth: true
    Layout.preferredHeight: 40
    radius: height / 2
    scale: tapHandler.pressed ? 0.98 : 1
    color: rowRoot.isActive ? Theme.bgAccent : (hoverHandler.hovered ? Theme.bgSecondary : "transparent")
    border.color: "transparent"
    border.width: 0

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: Constants.sizeLg
        anchors.rightMargin: Constants.sizeMd
        spacing: Constants.sizeSm

        SvgIcon {
            icon: rowRoot.iconName
            iconSize: 16
            flat: true
            iconColor: rowRoot.isActive ? Theme.accent : (hoverHandler.hovered ? Theme.fg : Theme.muted)

            Behavior on iconColor {
                ColorAnimation {
                    duration: Constants.animFast
                }

            }

        }

        ThemedText {
            text: rowRoot.labelText
            customSize: 13
            font.weight: rowRoot.isActive ? Font.DemiBold : Font.Medium
            color: rowRoot.isActive ? Theme.fg : (hoverHandler.hovered ? Theme.fg : Theme.muted)
            elide: Text.ElideRight
            Layout.fillWidth: true

            Behavior on color {
                ColorAnimation {
                    duration: Constants.animFast
                }

            }

        }

        Rectangle {
            visible: rowRoot.statusText !== ""
            implicitHeight: Constants.sizeLg + 2
            implicitWidth: Math.max(statusLabel.implicitWidth + 10, 18)
            radius: height / 2
            color: rowRoot.isActive ? Theme.bgAccent : Theme.bgSecondary
            Layout.alignment: Qt.AlignVCenter

            ThemedText {
                id: statusLabel

                anchors.centerIn: parent
                text: rowRoot.statusText
                customSize: Constants.sizeXs + 2
                font.weight: rowRoot.isActive ? Font.Bold : Font.Normal
                color: rowRoot.isActive ? Theme.accent : Theme.muted
            }

        }

    }

    HoverHandler {
        id: hoverHandler

        cursorShape: Qt.PointingHandCursor
    }

    TapHandler {
        id: tapHandler

        onTapped: rowRoot.rowClicked()
    }

    Behavior on color {
        ColorAnimation {
            duration: Constants.animFast
        }

    }

    Behavior on scale {
        NumberAnimation {
            duration: Constants.animFast
            easing.type: Easing.OutQuart
        }

    }

}
