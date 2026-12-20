import QtQuick
import QtQuick.Layouts
import qs.Core
import qs.Core.Components
import qs.Core.Services
import qs.Modules.Bar
import qs.Modules.Bar.Components

Rectangle {
    id: root

    property var mainPanelWidget: null
    property var controlCenterWidget: null
    property var notificationsCenterWidget: null
    property var notificationService: null
    property QtObject mainBar: null
    property real sidePadding: Constants.size3Xl
    property real contentMargin: Constants.sizeLg
    readonly property bool rightPanelOpen: AppState.isWidgetOpen("controlCenter") || AppState.isWidgetOpen("notificationsCenter")
    readonly property real baseTargetWidth: contentRow.implicitWidth + Constants.size3Xl + root.contentMargin + Constants.sizeLg
    readonly property real targetWidth: rightPanelOpen ? Math.max(Constants.controlCenterWidth, baseTargetWidth) : baseTargetWidth

    height: parent ? parent.height : implicitHeight
    width: targetWidth
    color: "transparent"

    Behavior on width {
        NumberAnimation {
            duration: Constants.animNormal
            easing.type: Easing.OutCubic
        }
    }

    RowLayout {
        id: contentRow

        anchors.left: parent.left
        anchors.leftMargin: Constants.size3Xl
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        // Keep a comfortable gap between the power button and the screen edge.
        anchors.rightMargin: root.contentMargin + Constants.sizeLg
        spacing: Constants.sizeSm

        RecordingIndicator {
            id: recIndicator

            Layout.alignment: Qt.AlignVCenter
            visible: RecorderService.running
        }

        SystemStatsPill {
            id: statsPill

            visible: SettingsService.showBarStats
            Layout.alignment: Qt.AlignVCenter
        }

        Rectangle {
            id: statusCapsule

            readonly property real sidePadding: Constants.size3Xs + Constants.size2Xs

            implicitHeight: SettingsService.barWidgetHeight
            implicitWidth: capsuleRow.implicitWidth + sidePadding * 2
            width: implicitWidth
            height: implicitHeight
            Layout.preferredHeight: implicitHeight
            Layout.preferredWidth: implicitWidth
            Layout.alignment: Qt.AlignVCenter
            color: Theme.bgSecondary
            radius: DisplayProfileService.gameModeActive ? 0 : height / 2

            RowLayout {
                id: capsuleRow

                anchors.centerIn: parent
                spacing: Constants.size2Xs

                ControlCenterButton {
                    id: ccBtn

                    notificationService: root.notificationService
                    controlCenterWidget: root.controlCenterWidget
                    Layout.alignment: Qt.AlignVCenter
                }

                NotificationsButton {
                    id: notifBtn

                    notificationService: root.notificationService
                    notificationsCenterWidget: root.notificationsCenterWidget
                    Layout.alignment: Qt.AlignVCenter
                }

                SystemTrayGroup {
                    id: trayGroup

                    forceHide: false
                    hasBackground: false
                    Layout.alignment: Qt.AlignVCenter
                    visible: shouldShow
                }

            }

            Behavior on Layout.preferredWidth {
                NumberAnimation {
                    duration: Constants.animNormal
                    easing.type: Easing.OutCubic
                }

            }

        }

        PowerButton {
            id: powerBtn

            widgetId: "powerMenu"
            Layout.alignment: Qt.AlignVCenter
        }

    }

}
