import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import qs.Core
import qs.Core.Components

Item {
    id: root

    default property alias content: contentLayout.data
    property int contentPadding: Constants.size2Xl
    property int maxContentWidth: 880

    Layout.fillWidth: true
    Layout.fillHeight: true

    Flickable {
        id: flickable

        anchors.fill: parent
        anchors.topMargin: root.contentPadding
        anchors.bottomMargin: root.contentPadding
        anchors.leftMargin: root.contentPadding
        anchors.rightMargin: root.contentPadding
        clip: true
        interactive: true
        contentWidth: width
        contentHeight: mainCard.implicitHeight

        Item {
            id: mainCard

            width: flickable.width
            implicitHeight: contentLayout.implicitHeight

            ColumnLayout {
                id: contentLayout

                width: root.maxContentWidth > 0 ? Math.min(parent.width, root.maxContentWidth) : parent.width
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: Constants.sizeXl
            }

        }

        ScrollIndicator.vertical: ScrollIndicator {
            parent: flickable.parent
            anchors.top: flickable.top
            anchors.bottom: flickable.bottom
            anchors.right: flickable.right
        }

    }

}
