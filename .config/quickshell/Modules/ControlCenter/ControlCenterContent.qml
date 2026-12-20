import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import qs.Core
import qs.Core.Components
import qs.Core.Services
import qs.Modules.ControlCenter.Widgets.PerformanceWidget
import qs.Modules.ControlCenter.Widgets.QuickSettings

Item {
    id: root

    property var widget: null
    property var notificationService: null
    readonly property bool isWidgetOpen: widget ? (widget.isOpen !== undefined ? widget.isOpen : true) : true

    function resetViews() {
        if (quickSettings && typeof quickSettings.resetView === "function")
            quickSettings.resetView();

    }

    implicitWidth: Math.max(380, contentLayout.implicitWidth)
    implicitHeight: contentLayout.implicitHeight
    Layout.fillWidth: true
    Layout.fillHeight: true

    Connections {
        function onFullyClosed() {
            root.resetViews();
        }

        target: root.widget
        ignoreUnknownSignals: true
    }

    ColumnLayout {
        id: contentLayout

        anchors.fill: parent
        spacing: Constants.sizeSm

        QuickSettings {
            id: quickSettings

            Layout.fillWidth: true
            Layout.fillHeight: true
            quickSettingsOpen: root.isWidgetOpen
            notificationService: root.notificationService
            extraExpandedHeight: performanceWidget.implicitHeight + contentLayout.spacing
        }

        PerformanceWidget {
            id: performanceWidget

            Layout.fillWidth: true
            visible: quickSettings.activePageIndex === 0
        }
    }

}
