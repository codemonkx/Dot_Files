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
        let m = 0;
        for (let i = 0; i < weekDays.length; i++) {
            if (weekDays[i].totalSeconds > m)
                m = weekDays[i].totalSeconds;
        }
        return m;
    }

    // Nice Digital Wellbeing Y-axis ceiling (multiple of 4 steps: 20m, 40m, 1h, 2h, 4h, 8h, 12h)
    readonly property int scaleMaxSeconds: {
        let m = root.maxWeekSeconds;
        if (m <= 1200) return 1200;       // 20m (0, 5, 10, 15, 20m)
        if (m <= 2400) return 2400;       // 40m (0, 10, 20, 30, 40m)
        if (m <= 3600) return 3600;       // 1h  (0, 15, 30, 45, 60m)
        if (m <= 7200) return 7200;       // 2h  (0, 30m, 1h, 1.5h, 2h)
        if (m <= 14400) return 14400;     // 4h  (0h, 1h, 2h, 3h, 4h)
        if (m <= 28800) return 28800;     // 8h  (0h, 2h, 4h, 6h, 8h)
        return 43200;                     // 12h (0h, 3h, 6h, 9h, 12h)
    }

    readonly property int selectedIndex: {
        for (let i = 0; i < weekDays.length; i++) {
            if (weekDays[i].date === root.selectedDate)
                return i;
        }
        return 0;
    }

    readonly property var selectedDayInfo: {
        for (let i = 0; i < weekDays.length; i++) {
            if (weekDays[i].date === root.selectedDate)
                return weekDays[i];
        }
        let stats = ScreenTimeService.getDayStats(root.selectedDate);
        return {
            "date": root.selectedDate,
            "shortLabel": "",
            "shortDayName": "",
            "dayLabel": root.selectedDate,
            "isToday": root.selectedDate === ScreenTimeService.currentDate,
            "isFuture": false,
            "totalSeconds": stats.totalSeconds,
            "apps": ScreenTimeService.getTopAppsForDate(root.selectedDate)
        };
    }

    readonly property var selectedDayApps: selectedDayInfo.apps || []

    function formatAxisTick(sec) {
        if (root.scaleMaxSeconds <= 3600) {
            return Math.round(sec / 60) + "m";
        }
        let hrs = sec / 3600;
        if (Math.abs(hrs - Math.round(hrs)) < 0.01)
            return Math.round(hrs) + "h";
        return hrs.toFixed(1) + "h";
    }

    function appInitial(name) {
        if (!name || name.length === 0)
            return "?";
        return name.charAt(0).toUpperCase();
    }

    function selectDayOffset(delta) {
        let nextIdx = root.selectedIndex + delta;
        if (nextIdx >= 0 && nextIdx < root.weekDays.length)
            root.selectedDate = root.weekDays[nextIdx].date;
    }

    // Centered Hero Summary (Digital Wellbeing style)
    Item {
        Layout.fillWidth: true
        implicitHeight: heroColumn.implicitHeight + 12

        ColumnLayout {
            id: heroColumn

            anchors.horizontalCenter: parent.horizontalCenter
            anchors.top: parent.top
            anchors.topMargin: 4
            spacing: 12

            // Centered "Screen time" tonal pill
            Rectangle {
                Layout.alignment: Qt.AlignHCenter
                implicitWidth: pillRow.implicitWidth + 28
                implicitHeight: 34
                radius: 17
                color: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.18)

                RowLayout {
                    id: pillRow

                    anchors.centerIn: parent
                    spacing: 6

                    ThemedText {
                        text: "Screen time"
                        customSize: Constants.sizeSm
                        font.weight: Font.Medium
                        color: Theme.fg
                    }
                }
            }

            ColumnLayout {
                Layout.alignment: Qt.AlignHCenter
                spacing: 4

                ThemedText {
                    Layout.alignment: Qt.AlignHCenter
                    text: ScreenTimeService.formatDurationLong(root.selectedDayInfo.totalSeconds)
                    customSize: 32
                    font.weight: Font.Normal
                    color: Theme.fg
                }

                ThemedText {
                    Layout.alignment: Qt.AlignHCenter
                    text: root.selectedDayInfo.isToday ? "Today" : root.selectedDayInfo.dayLabel
                    customSize: Constants.sizeSm
                    color: Theme.muted
                }
            }
        }
    }

    // Horizontal-grid Weekly Bar Chart (Sun .. Sat)
    Item {
        Layout.fillWidth: true
        Layout.preferredHeight: 190
        Layout.topMargin: 4

        readonly property real axisLabelWidth: 36
        readonly property real bottomLabelsHeight: 28
        readonly property real plotHeight: height - bottomLabelsHeight - 10

        // 5 horizontal grid lines + right-side Y-axis labels (4/4, 3/4, 2/4, 1/4, 0)
        Repeater {
            model: [1.0, 0.75, 0.5, 0.25, 0.0]

            delegate: Item {
                readonly property real lineY: 8 + (1.0 - modelData) * parent.plotHeight

                x: 0
                y: lineY
                width: parent.width
                height: 1

                Rectangle {
                    anchors.left: parent.left
                    anchors.right: tickLbl.left
                    anchors.rightMargin: 8
                    height: 1
                    color: modelData === 0.0
                        ? Qt.rgba(Theme.fg.r, Theme.fg.g, Theme.fg.b, 0.35)
                        : Qt.rgba(Theme.fg.r, Theme.fg.g, Theme.fg.b, 0.16)
                }

                ThemedText {
                    id: tickLbl

                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.parent.axisLabelWidth
                    horizontalAlignment: Text.AlignLeft
                    text: root.formatAxisTick(Math.round(root.scaleMaxSeconds * modelData))
                    customSize: Constants.sizeXs
                    color: Theme.muted
                }
            }
        }

        // 7 clickable day columns (Sun Mon Tue Wed Thu Fri Sat)
        RowLayout {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.rightMargin: parent.axisLabelWidth + 8
            anchors.top: parent.top
            anchors.topMargin: 8
            anchors.bottom: parent.bottom
            spacing: 0

            Repeater {
                model: root.weekDays

                delegate: Item {
                    id: dayCol

                    readonly property bool isSelected: modelData.date === root.selectedDate
                    readonly property real plotH: parent.parent.plotHeight
                    readonly property real barHeight: modelData.totalSeconds > 0
                        ? Math.max(6, (modelData.totalSeconds / Math.max(1, root.scaleMaxSeconds)) * plotH)
                        : 0

                    Layout.fillWidth: true
                    Layout.fillHeight: true

                    // Bar rising from baseline
                    Rectangle {
                        anchors.bottom: dayLblArea.top
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: Math.min(42, Math.max(22, parent.width * 0.48))
                        height: dayCol.barHeight
                        topLeftRadius: 6
                        topRightRadius: 6
                        bottomLeftRadius: 0
                        bottomRightRadius: 0
                        color: dayCol.isSelected
                            ? Theme.accent
                            : (dayMouse.containsMouse
                                ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.55)
                                : Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.32))

                        Behavior on height {
                            NumberAnimation {
                                duration: Constants.animNormal
                                easing.type: Easing.OutCubic
                            }
                        }
                    }

                    // Baseline tick + Day name (Sun, Mon, Tue, ...)
                    Item {
                        id: dayLblArea

                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.bottom: parent.bottom
                        height: 28

                        Rectangle {
                            anchors.top: parent.top
                            anchors.horizontalCenter: parent.horizontalCenter
                            width: 1
                            height: 4
                            color: Qt.rgba(Theme.fg.r, Theme.fg.g, Theme.fg.b, 0.35)
                        }

                        ThemedText {
                            anchors.centerIn: parent
                            anchors.verticalCenterOffset: 2
                            text: modelData.shortDayName
                            customSize: Constants.sizeXs
                            font.bold: dayCol.isSelected
                            color: dayCol.isSelected ? Theme.accent : (modelData.isFuture ? Theme.muted : Theme.fg)
                            opacity: modelData.isFuture ? 0.5 : 1.0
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

    // Centered Day Navigation Row (<  Wed, Dec 16  >) + subtle Reset button
    Item {
        Layout.fillWidth: true
        implicitHeight: 40
        Layout.topMargin: 4

        RowLayout {
            anchors.centerIn: parent
            spacing: 28

            Item {
                width: 32
                height: 32
                opacity: root.selectedIndex > 0 ? 1.0 : 0.3

                ThemedText {
                    anchors.centerIn: parent
                    text: "‹"
                    customSize: 22
                    color: prevMouse.containsMouse ? Theme.accent : Theme.fg
                }

                MouseArea {
                    id: prevMouse

                    anchors.fill: parent
                    hoverEnabled: true
                    enabled: root.selectedIndex > 0
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.selectDayOffset(-1)
                }
            }

            ThemedText {
                text: root.selectedDayInfo.dayLabel
                customSize: Constants.sizeMd
                font.weight: Font.Medium
                color: Theme.fg
            }

            Item {
                width: 32
                height: 32
                opacity: root.selectedIndex < root.weekDays.length - 1 ? 1.0 : 0.3

                ThemedText {
                    anchors.centerIn: parent
                    text: "›"
                    customSize: 22
                    color: nextMouse.containsMouse ? Theme.accent : Theme.fg
                }

                MouseArea {
                    id: nextMouse

                    anchors.fill: parent
                    hoverEnabled: true
                    enabled: root.selectedIndex < root.weekDays.length - 1
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.selectDayOffset(1)
                }
            }
        }

        // Subtle Reset action on the right
        Rectangle {
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            implicitWidth: resetTxt.implicitWidth + 18
            implicitHeight: 28
            radius: 14
            color: resetMouse.containsMouse ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.14) : "transparent"
            border.width: 1
            border.color: resetMouse.containsMouse ? Theme.accent : Theme.border

            ThemedText {
                id: resetTxt

                anchors.centerIn: parent
                text: root.selectedDayInfo.isToday ? "Reset Today" : "Reset Day"
                customSize: Constants.sizeXs
                color: resetMouse.containsMouse ? Theme.accent : Theme.muted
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

    // Flat Digital Wellbeing App Activity List
    ColumnLayout {
        Layout.fillWidth: true
        Layout.topMargin: 4
        spacing: 2

        ThemedText {
            visible: root.selectedDayApps.length === 0
            text: root.selectedDayInfo.isFuture
                ? "No data yet for this upcoming day."
                : (root.selectedDayInfo.isToday
                    ? "Tracking active applications... usage will appear here shortly."
                    : "No app usage recorded on " + root.selectedDayInfo.dayLabel + ".")
            customSize: Constants.sizeSm
            color: Theme.muted
            horizontalAlignment: Text.AlignHCenter
            Layout.fillWidth: true
            Layout.topMargin: 16
        }

        Repeater {
            model: root.selectedDayApps

            delegate: Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 62
                radius: 12
                color: appRowMouse.containsMouse ? Qt.rgba(Theme.fg.r, Theme.fg.g, Theme.fg.b, 0.05) : "transparent"

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: Constants.sizeSm
                    anchors.rightMargin: Constants.sizeSm
                    spacing: Constants.sizeMd

                    // App Icon (real system icon if found, rounded-square monogram fallback)
                    Item {
                        Layout.preferredWidth: 38
                        Layout.preferredHeight: 38
                        Layout.alignment: Qt.AlignVCenter

                        Image {
                            id: appIcon

                            anchors.fill: parent
                            sourceSize: Qt.size(48, 48)
                            fillMode: Image.PreserveAspectFit
                            source: {
                                let p1 = Quickshell.iconPath(modelData.name, true);
                                if (p1 && p1 !== "")
                                    return p1;
                                return Quickshell.iconPath(modelData.name.toLowerCase(), true) || "";
                            }
                            visible: status === Image.Ready
                        }

                        Rectangle {
                            anchors.fill: parent
                            radius: 10
                            visible: appIcon.status !== Image.Ready
                            color: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.16)

                            ThemedText {
                                anchors.centerIn: parent
                                text: root.appInitial(modelData.name)
                                customSize: Constants.sizeMd
                                font.bold: true
                                color: Theme.accent
                            }
                        }
                    }

                    // App Name + Duration
                    ColumnLayout {
                        Layout.fillWidth: true
                        Layout.alignment: Qt.AlignVCenter
                        spacing: 2

                        ThemedText {
                            text: modelData.name
                            customSize: Constants.sizeMd
                            font.weight: Font.Medium
                            color: Theme.fg
                            elide: Text.ElideRight
                            Layout.fillWidth: true
                        }

                        ThemedText {
                            text: ScreenTimeService.formatDurationLong(modelData.seconds)
                            customSize: Constants.sizeSm
                            color: Theme.muted
                        }
                    }

                    // Subtle vertical divider + share percentage on the right
                    Rectangle {
                        width: 1
                        height: 26
                        color: Theme.border
                        Layout.alignment: Qt.AlignVCenter
                    }

                    ThemedText {
                        Layout.preferredWidth: 44
                        horizontalAlignment: Text.AlignRight
                        text: Math.round(modelData.share * 100) + "%"
                        customSize: Constants.sizeSm
                        font.weight: Font.Medium
                        color: Theme.muted
                        Layout.alignment: Qt.AlignVCenter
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
