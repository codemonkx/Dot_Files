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

    readonly property var segmentPalette: ["#2589FF", "#52D1FF", "#FF9F1C", "#8B93A7"]

    readonly property var weekDays: {
        // Touch reactive properties so the chart updates live every tick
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

    function appSegmentColor(index) {
        if (index < 3)
            return root.segmentPalette[index];
        return root.segmentPalette[3];
    }

    function buildDaySegments(day) {
        let total = day.totalSeconds || 0;
        if (total <= 0)
            return [];
        let apps = day.apps || [];
        let segs = [];
        let used = 0;
        let topCount = Math.min(3, apps.length);
        for (let i = 0; i < topCount; i++) {
            segs.push({
                "color": root.segmentPalette[i],
                "share": apps[i].seconds / total
            });
            used += apps[i].seconds;
        }
        if (total > used) {
            segs.push({
                "color": root.segmentPalette[3],
                "share": (total - used) / total
            });
        }
        // Reverse so largest (blue) is at the bottom of the stacked Column
        segs.reverse();
        return segs;
    }

    AppGroup {
        title: "Daily Screen Time"
        icon: "clock"
        showDividers: false

        RowLayout {
            Layout.fillWidth: true
            spacing: Constants.sizeLg

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 4

                ThemedText {
                    text: ScreenTimeService.formatDuration(root.selectedDayInfo.totalSeconds)
                    customSize: 28
                    font.bold: true
                    color: Theme.accent
                }

                ThemedText {
                    text: (root.selectedDayInfo.isToday ? "Today  •  " : "") + root.selectedDayInfo.dayLabel + "  •  Daily avg: " + ScreenTimeService.formatDuration(root.weekAvgSeconds)
                    customSize: Constants.sizeSm
                    color: Theme.muted
                }

                ThemedText {
                    visible: root.selectedDayInfo.isToday
                    text: "Active now: " + (ScreenTimeService.currentApp !== "" ? ScreenTimeService.currentApp : "Desktop")
                    customSize: Constants.sizeXs
                    color: Theme.muted
                }
            }

            ThemedButton {
                text: root.selectedDayInfo.isToday ? "Reset Today" : "Reset Day"
                onClicked: ScreenTimeService.resetDay(root.selectedDate)
            }
        }

        // 7-day stacked bar chart (S M T W T F S) with dashed daily average line
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 176
            radius: Constants.sizeSm
            color: Theme.bgTertiary
            border.width: 1
            border.color: Theme.border

            Item {
                id: chartArea

                anchors.fill: parent
                anchors.leftMargin: Constants.sizeMd
                anchors.rightMargin: Constants.sizeMd
                anchors.topMargin: Constants.sizeMd
                anchors.bottomMargin: Constants.sizeSm

                readonly property real plotHeight: height - 34

                // Dashed daily average line across the 7 bars
                Canvas {
                    id: avgLineCanvas

                    visible: root.weekAvgSeconds > 0
                    anchors.left: parent.left
                    anchors.right: avgLabel.left
                    anchors.rightMargin: 6
                    y: Math.max(4, chartArea.plotHeight - (root.weekAvgSeconds / Math.max(1, root.maxWeekSeconds)) * chartArea.plotHeight)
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
                        ctx.strokeStyle = "#34D399";
                        ctx.lineWidth = 1.5;
                        ctx.setLineDash([4, 4]);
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
                    y: Math.max(0, avgLineCanvas.y - height / 2)
                    text: "avg"
                    customSize: Constants.size2Xs
                    font.bold: true
                    color: "#34D399"
                }

                RowLayout {
                    anchors.fill: parent
                    anchors.rightMargin: root.weekAvgSeconds > 0 ? 28 : 0
                    spacing: Constants.sizeSm

                    Repeater {
                        model: root.weekDays

                        delegate: Item {
                            id: dayCol

                            readonly property bool isSelected: modelData.date === root.selectedDate
                            readonly property real barHeight: modelData.totalSeconds > 0
                                ? Math.max(8, (modelData.totalSeconds / Math.max(1, root.maxWeekSeconds)) * chartArea.plotHeight)
                                : 0
                            readonly property var segments: root.buildDaySegments(modelData)

                            Layout.fillWidth: true
                            Layout.fillHeight: true

                            Rectangle {
                                anchors.fill: parent
                                anchors.margins: -2
                                radius: Constants.sizeXs
                                color: dayCol.isSelected ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.12) : (dayMouse.containsMouse ? Qt.rgba(Theme.fg.r, Theme.fg.g, Theme.fg.b, 0.05) : "transparent")
                                border.width: dayCol.isSelected ? 1 : 0
                                border.color: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.45)
                            }

                            ColumnLayout {
                                anchors.fill: parent
                                anchors.topMargin: 2
                                anchors.bottomMargin: 2
                                spacing: 4

                                // Bar track
                                Item {
                                    Layout.fillWidth: true
                                    Layout.fillHeight: true

                                    Item {
                                        anchors.bottom: parent.bottom
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        width: Math.min(28, Math.max(14, parent.width * 0.45))
                                        height: dayCol.barHeight
                                        clip: true

                                        Column {
                                            anchors.fill: parent
                                            spacing: 1

                                            Repeater {
                                                model: dayCol.segments

                                                delegate: Rectangle {
                                                    width: parent.width
                                                    height: Math.max(2, (dayCol.barHeight - Math.max(0, dayCol.segments.length - 1)) * modelData.share)
                                                    color: modelData.color
                                                    radius: 2
                                                }
                                            }
                                        }
                                    }
                                }

                                ThemedText {
                                    Layout.alignment: Qt.AlignHCenter
                                    text: modelData.shortLabel
                                    customSize: Constants.sizeSm
                                    font.bold: dayCol.isSelected || modelData.isToday
                                    color: dayCol.isSelected ? Theme.accent : (modelData.isFuture ? Theme.muted : Theme.fg)
                                    opacity: modelData.isFuture ? 0.45 : 1.0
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
        title: "Apps Used  •  " + (root.selectedDayInfo.isToday ? "Today" : root.selectedDayInfo.dayLabel)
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
            spacing: Constants.sizeSm
            visible: root.selectedDayApps.length > 0

            Repeater {
                model: root.selectedDayApps

                delegate: Rectangle {
                    readonly property color segColor: root.appSegmentColor(index)

                    Layout.fillWidth: true
                    Layout.preferredHeight: 54
                    radius: Constants.sizeSm
                    color: Theme.bgTertiary
                    border.width: 1
                    border.color: Theme.border

                    ColumnLayout {
                        anchors.fill: parent
                        anchors.leftMargin: Constants.sizeMd
                        anchors.rightMargin: Constants.sizeMd
                        anchors.topMargin: Constants.sizeXs
                        anchors.bottomMargin: Constants.sizeXs
                        spacing: 6

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: Constants.sizeSm

                            Rectangle {
                                width: 8
                                height: 8
                                radius: 4
                                color: segColor
                                Layout.alignment: Qt.AlignVCenter
                            }

                            ThemedText {
                                text: modelData.name
                                customSize: Constants.sizeMd
                                font.weight: Font.Medium
                                color: Theme.fg
                                elide: Text.ElideRight
                                Layout.fillWidth: true
                            }

                            ThemedText {
                                text: ScreenTimeService.formatDuration(modelData.seconds) + "  (" + Math.round(modelData.share * 100) + "%)"
                                customSize: Constants.sizeSm
                                font.bold: true
                                color: segColor
                            }
                        }

                        Rectangle {
                            Layout.fillWidth: true
                            height: 6
                            radius: 3
                            color: Theme.bgSecondary

                            Rectangle {
                                width: Math.max(6, parent.width * Math.min(1, modelData.share))
                                height: parent.height
                                radius: 3
                                color: segColor
                            }
                        }
                    }
                }
            }
        }
    }
}
