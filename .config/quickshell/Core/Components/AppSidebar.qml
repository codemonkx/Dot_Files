import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import qs.Core
import qs.Core.Components

Rectangle {
    id: root

    property string title: ""
    property string subtitle: ""
    property string headerIcon: ""
    property int sidebarWidth: 236
    property alias contentSpacing: contentCol.spacing
    default property alias content: contentCol.data

    Layout.preferredWidth: root.sidebarWidth
    Layout.minimumWidth: root.sidebarWidth
    Layout.maximumWidth: root.sidebarWidth
    Layout.fillHeight: true
    color: Theme.bgTertiary

    // Separator line on the right edge
    Divider {
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        vertical: true
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 0

        // Top Header
        RowLayout {
            Layout.fillWidth: true
            Layout.margins: Constants.sizeLg
            spacing: Constants.sizeSm
            visible: root.title !== "" || root.subtitle !== ""

            Rectangle {
                visible: root.headerIcon !== ""
                width: 34
                height: 34
                radius: 10
                color: Theme.bgAccent
                border.width: 1
                border.color: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.35)
                Layout.alignment: Qt.AlignVCenter

                SvgIcon {
                    anchors.centerIn: parent
                    icon: root.headerIcon
                    iconSize: 17
                    iconColor: Theme.accent
                    flat: true
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: Constants.size3Xs

                ThemedText {
                    visible: root.title !== ""
                    text: root.title
                    customSize: Constants.sizeMd + 1
                    font.weight: Font.Bold
                    color: Theme.fg
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                }

                ThemedText {
                    visible: root.subtitle !== ""
                    text: root.subtitle
                    customSize: Constants.sizeXs + 2
                    font.weight: Font.Medium
                    color: Theme.muted
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                }
            }

        }

        // Scrollable Navigation Area
        Flickable {
            id: navFlickable

            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            contentWidth: width
            contentHeight: contentCol.implicitHeight + Constants.sizeLg

            ColumnLayout {
                id: contentCol

                width: navFlickable.width
                spacing: Constants.size3Xs

                Item {
                    Layout.preferredHeight: Constants.size3Xs
                }

            }

            ScrollBar.vertical: ScrollBar {
                parent: navFlickable
                anchors.right: navFlickable.right
                anchors.top: navFlickable.top
                anchors.bottom: navFlickable.bottom
                policy: ScrollBar.AsNeeded
                width: Constants.size2Xs
            }

        }

    }

}
