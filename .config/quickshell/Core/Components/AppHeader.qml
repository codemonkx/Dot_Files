import QtQuick
import QtQuick.Layouts
import qs.Core
import qs.Core.Components

ColumnLayout {
    id: root

    property string title: ""
    property string category: ""
    property string subtitle: ""
    property bool showDivider: false
    property int maxContentWidth: 880
    default property alias actions: rightSlot.data

    Layout.fillWidth: true
    spacing: 0

    Item {
        Layout.fillWidth: true
        implicitHeight: headerRow.implicitHeight + Constants.sizeLg * 2

        RowLayout {
            id: headerRow

            width: root.maxContentWidth > 0 ? Math.min(parent.width - Constants.size2Xl * 2, root.maxContentWidth) : (parent.width - Constants.size2Xl * 2)
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.verticalCenter: parent.verticalCenter
            spacing: Constants.sizeMd

            ColumnLayout {
                spacing: Constants.size2Xs
                Layout.alignment: Qt.AlignVCenter
                Layout.maximumWidth: parent.width - (rightSlot.width > 0 ? rightSlot.width + Constants.sizeMd : 0)

                RowLayout {
                    spacing: Constants.sizeSm

                    ThemedText {
                        text: root.title
                        customSize: Constants.sizeXl
                        font.weight: Font.Bold
                        color: Theme.fg
                        Layout.alignment: Qt.AlignVCenter
                    }

                    Rectangle {
                        visible: root.category !== ""
                        implicitWidth: catText.implicitWidth + 14
                        implicitHeight: 20
                        radius: 10
                        color: Theme.bgAccent
                        border.width: 1
                        border.color: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.35)
                        Layout.alignment: Qt.AlignVCenter

                        ThemedText {
                            id: catText

                            anchors.centerIn: parent
                            text: root.category
                            customSize: 10
                            font.weight: Font.Bold
                            font.letterSpacing: 0.8
                            color: Theme.accent
                        }
                    }

                }

                ThemedText {
                    visible: root.subtitle !== ""
                    text: root.subtitle
                    customSize: Constants.sizeXs + 2
                    color: Theme.muted
                    elide: Text.ElideRight
                    Layout.fillWidth: true
                }

            }

            Item {
                Layout.fillWidth: true
            }

            RowLayout {
                id: rightSlot

                Layout.alignment: Qt.AlignVCenter
                spacing: Constants.sizeSm
            }

        }

    }

    Divider {
        visible: root.showDivider
    }

}
