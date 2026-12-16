import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.Core
import qs.Core.Components
import qs.Core.Services
import qs.Modules.Settings.Components

AppContainer {
    id: root

    property string selectedDate: ScreenTimeService.currentDate

    readonly property var weekDays: {
        let _tick = ScreenTimeService.totalSeconds;
        let _hist = ScreenTimeService.historyDays;
        let _cur = ScreenTimeService.currentDate;
        return ScreenTimeService.getCurrentWeekDays();
    }

    readonly property int maxWeekSeconds: {
        let m = 60;
        for (let i = 0; i < weekDays.length; i++) {
            if (weekDays[i].totalSeconds > m)
                m = weekDays[i].totalSeconds;
        }
        return m;
    }

    readonly property int weekAvgSeconds: ScreenTimeService.getWeekAverageSeconds(weekDays)

    readonly property var selectedDayInfo: {
        for (let i = 0; i < weekDays.length; i++) {
            if (weekDays[i].date === root.selectedDate)
                return weekDays[i];
        }
        let stats = ScreenTimeService.getDayStats(root.selectedDate);
        return {
            "date": root.selectedDate,
            "shortLabel": "",
            "dayLabel": root.selectedDate,
            "isToday": root.selectedDate === ScreenTimeService.currentDate,
            "isFuture": false,
            "totalSeconds": stats.totalSeconds,
            "apps": ScreenTimeService.getTopAppsForDate(root.selectedDate)
        };
    }

    readonly property var selectedDayApps: selectedDayInfo.apps || []

    function appInitial(name) {
        if (!name || name.length === 0)
            return "?";
        return name.charAt(0).toUpperCase();
    }

    AppGroup {
        title: "Digital Wellbeing"
        icon: "clock"
        showDividers: false

        // Material 3 Hero Summary Row
        Item {
            Layout.fillWidth: true
            implicitHeight: heroRow.implicitHeight

            RowLayout {
                id: heroRow

                anchors.fill: parent
                spacing: Constants.sizeMd

                ColumnLayout {
                    spacing: 6

                    RowLayout {
                        spacing: Constants.sizeSm

                        ThemedText {
                            text: ScreenTimeService.formatDuration(root.selectedDayInfo.totalSeconds)
                            customSize: 34
                            font.bold: true
                            color: Theme.fg
                        }

                        // M3 Tonal Date Chip
                        Rectangle {
                            implicitWidth: dateChipText.implicitWidth + 18
                            implicitHeight: 26
                            radius: 13
                            color: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.16)
                            Layout.alignment: Qt.AlignVCenter

                            ThemedText {
                                id: dateChipText

                                anchors.centerIn: parent
                                text: root.selectedDayInfo.isToday ? ("Today • " + root.selectedDayInfo.dayLabel) : root.selectedDayInfo.dayLabel
                                customSize: Constants.sizeXs
                                font.weight: Font.DemiBold
                                color: Theme.accent
                            }
                        }
                    }

                    ThemedText {
                        text: "Daily avg " + ScreenTimeService.formatDuration(root.weekAvgSeconds)
                            + (root.selectedDayInfo.isToday
                                ? ("  •  Active: " + (ScreenTimeService.currentApp !== "" ? ScreenTimeService.currentApp : "Desktop"))
                                : "")
                        customSize: Constants.sizeSm
                        color: Theme.muted
                    }
                }

                Item {
                    Layout.fillWidth: true
                }

                // M3 Outlined / Tonal Reset Pill Button
                Rectangle {
                    implicitWidth: resetBtnText.implicitWidth + 24
                    implicitHeight: 34
                    radius: 17
                    color: resetMouse.containsMouse
                        ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.14)
                        : Theme.bgTertiary
                    border.width: 1
                    border.color: resetMouse.containsMouse ? Theme.accent : Theme.border
                    Layout.alignment: Qt.AlignVCenter

                    ThemedText {
                        id: resetBtnText

                        anchors.centerIn: parent
                        text: root.selectedDayInfo.isToday ? "Reset Today" : "Reset Day"
                        customSize: Constants.sizeSm
                        font.weight: Font.Medium
                        color: resetMouse.containsMouse ? Theme.accent : Theme.fg
                    }

                    MouseArea {
                        id: resetMouse

                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: ScreenTimeService.resetDay(root.selectedDate)
                    }
                }
            }
        }

        // Material 3 Weekly Bar Chart Surface
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 204
            radius: 20
            color: Theme.bgTertiary
            border.width: 1
            border.color: Theme.border

            Item {
                id: chartArea

                anchors.fill: parent
                anchors.leftMargin: Constants.sizeLg
                anchors.rightMargin: Constants.sizeLg
                anchors.topMargin: Constants.sizeLg
                anchors.bottomMargin: Constants.sizeMd

                readonly property real topLabelSpace: 22
                readonly property real bottomChipSpace: 36
                readonly property real plotHeight: Math.max(40, height - topLabelSpace - bottomChipSpace)

                // Dashed daily average line across the chart
                Canvas {
                    id: avgLineCanvas

                    visible: root.weekAvgSeconds > 0
                    anchors.left: parent.left
                    anchors.right: avgLabel.left
                    anchors.rightMargin: 8
                    y: chartArea.topLabelSpace + Math.max(2, chartArea.plotHeight - (root.weekAvgSeconds / Math.max(1, root.maxWeekSeconds)) * chartArea.plotHeight)
                    height: 2

                    Connections {
                        target: root
                        function onWeekAvgSecondsChanged() { avgLineCanvas.requestPaint(); }
                        function onMaxWeekSecondsChanged() { avgLineCanvas.requestPaint(); }
                    }

                    onWidthChanged: requestPaint()
                    onPaint: {
                        let ctx = getContext("2d");
                        ctx.clearRect(0, 0, width, height);
                        ctx.strokeStyle = Theme.muted;
                        ctx.lineWidth = 1.5;
                        ctx.setLineDash([5, 5]);
                        ctx.beginPath();
                        ctx.moveTo(0, 1);
                        ctx.lineTo(width, 1);
                        ctx.stroke();
                    }
                }

                ThemedText {
                    id: avgLabel

                    visible: root.weekAvgSeconds > 0
                    anchors.right: parent.right
                    y: avgLineCanvas.y - height / 2
                    text: "avg " + ScreenTimeService.formatDuration(root.weekAvgSeconds)
                    customSize: Constants.size2Xs
                    font.weight: Font.Medium
                    color: Theme.muted
                }

                RowLayout {
                    anchors.fill: parent
                    anchors.rightMargin: root.weekAvgSeconds > 0 ? (avgLabel.implicitWidth + 14) : 0
                    spacing: Constants.sizeSm

                    Repeater {
                        model: root.weekDays

                        delegate: Item {
                            id: dayCol

                            readonly property bool isSelected: modelData.date === root.selectedDate
                            readonly property real barHeight: modelData.totalSeconds > 0
                                ? Math.max(12, (modelData.totalSeconds / Math.max(1, root.maxWeekSeconds)) * chartArea.plotHeight)
                                : 0

                            Layout.fillWidth: true
                            Layout.fillHeight: true

                            ColumnLayout {
                                anchors.fill: parent
                                spacing: 6

                                // Selected/Hovered duration badge above bar
                                Item {
                                    Layout.fillWidth: true
                                    Layout.preferredHeight: 18

                                    ThemedText {
                                        anchors.centerIn: parent
                                        visible: (dayCol.isSelected || dayMouse.containsMouse) && modelData.totalSeconds > 0
                                        text: ScreenTimeService.formatDuration(modelData.totalSeconds)
                                        customSize: Constants.size2Xs
                                        font.weight: Font.DemiBold
                                        color: dayCol.isSelected ? Theme.accent : Theme.muted
                                    }
                                }

                                // M3 Vertical Pill Track + Filled Bar
                                Item {
                                    Layout.fillWidth: true
                                    Layout.fillHeight: true

                                    Rectangle {
                                        id: barTrack

                                        anchors.top: parent.top
                                        anchors.bottom: parent.bottom
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        width: 24
                                        radius: 12
                                        color: dayMouse.containsMouse && !dayCol.isSelected
                                            ? Qt.rgba(Theme.fg.r, Theme.fg.g, Theme.fg.b, 0.08)
                                            : Qt.rgba(Theme.bgSecondary.r, Theme.bgSecondary.g, Theme.bgSecondary.b, 0.65)

                                        Rectangle {
                                            anchors.left: parent.left
                                            anchors.right: parent.right
                                            anchors.bottom: parent.bottom
                                            height: dayCol.barHeight
                                            radius: 12
                                            color: dayCol.isSelected
                                                ? Theme.accent
                                                : Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.45)

                                            Behavior on height {
                                                NumberAnimation {
                                                    duration: Constants.animNormal
                                                    easing.type: Easing.OutCubic
                                                }
                                            }
                                        }
                                    }
                                }

                                // M3 Circular Day Indicator Chip (S M T W T F S)
                                Item {
                                    Layout.fillWidth: true
                                    Layout.preferredHeight: 28

                                    Rectangle {
                                        anchors.centerIn: parent
                                        width: 28
                                        height: 28
                                        radius: 14
                                        color: dayCol.isSelected
                                            ? Theme.accent
                                            : (dayMouse.containsMouse ? Qt.rgba(Theme.fg.r, Theme.fg.g, Theme.fg.b, 0.08) : "transparent")

                                        ThemedText {
                                            anchors.centerIn: parent
                                            text: modelData.shortLabel
                                            customSize: Constants.sizeSm
                                            font.bold: dayCol.isSelected || modelData.isToday
                                            color: dayCol.isSelected
                                                ? Theme.bg
                                                : (modelData.isToday ? Theme.accent : (modelData.isFuture ? Theme.muted : Theme.fg))
                                            opacity: modelData.isFuture ? 0.45 : 1.0
                                        }
                                    }
                                }
                            }

                            MouseArea {
                                id: dayMouse

                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.selectedDate = modelData.date
                            }
                        }
                    }
                }
            }
        }
    }

    AppGroup {
        title: "App Activity  •  " + (root.selectedDayInfo.isToday ? "Today" : root.selectedDayInfo.dayLabel)
        icon: "apps"
        showDividers: false

        ThemedText {
            visible: root.selectedDayApps.length === 0
            text: root.selectedDayInfo.isFuture
                ? "No data yet for this upcoming day."
                : (root.selectedDayInfo.isToday
                    ? "Tracking active applications... usage will appear here shortly."
                    : "No app usage recorded on " + root.selectedDayInfo.dayLabel + ".")
            customSize: Constants.sizeSm
            color: Theme.muted
            Layout.fillWidth: true
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 6
            visible: root.selectedDayApps.length > 0

            Repeater {
                model: root.selectedDayApps

                delegate: Rectangle {
                    readonly property bool isFirst: index === 0
                    readonly property bool isLast: index === root.selectedDayApps.length - 1

                    Layout.fillWidth: true
                    Layout.preferredHeight: 64
                    // M3 Expressive grouped card radii
                    radius: 16
                    color: appRowMouse.containsMouse ? Theme.bgSecondary : Theme.bgTertiary
                    border.width: 1
                    border.color: Theme.border

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: Constants.sizeMd
                        anchors.rightMargin: Constants.sizeMd
                        spacing: Constants.sizeMd

                        // M3 Tonal App Monogram Avatar
                        Rectangle {
                            width: 38
                            height: 38
                            radius: 19
                            color: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.15)
                            Layout.alignment: Qt.AlignVCenter

                            ThemedText {
                                anchors.centerIn: parent
                                text: root.appInitial(modelData.name)
                                customSize: Constants.sizeMd
                                font.bold: true
                                color: Theme.accent
                            }
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            Layout.alignment: Qt.AlignVCenter
                            spacing: 6

                            RowLayout {
                                Layout.fillWidth: true

                                ThemedText {
                                    text: modelData.name
                                    customSize: Constants.sizeMd
                                    font.weight: Font.Medium
                                    color: Theme.fg
                                    elide: Text.ElideRight
                                    Layout.fillWidth: true
                                }

                                ThemedText {
                                    text: ScreenTimeService.formatDuration(modelData.seconds)
                                    customSize: Constants.sizeSm
                                    font.bold: true
                                    color: Theme.fg
                                }

                                ThemedText {
                                    text: "· " + Math.round(modelData.share * 100) + "%"
                                    customSize: Constants.sizeXs
                                    color: Theme.muted
                                }
                            }

                            // M3 Linear Progress Indicator
                            Rectangle {
                                Layout.fillWidth: true
                                height: 7
                                radius: 3.5
                                color: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.14)

                                Rectangle {
                                    width: Math.max(7, parent.width * Math.min(1, modelData.share))
                                    height: parent.height
                                    radius: 3.5
                                    color: Theme.accent

                                    Behavior on width {
                                        NumberAnimation {
                                            duration: Constants.animNormal
                                            easing.type: Easing.OutCubic
                                        }
                                    }
                                }
                            }
                        }
                    }

                    MouseArea {
                        id: appRowMouse

                        anchors.fill: parent
                        hoverEnabled: true
                        acceptedButtons: Qt.NoButton
                    }
                }
            }
        }
    }
}
