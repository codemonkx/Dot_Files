import QtQuick
import Quickshell
import Quickshell.Io
import qs.Core
pragma Singleton

Item {
    id: root

    property string currentDate: Qt.formatDate(new Date(), "yyyy-MM-dd")
    property int totalSeconds: 0
    property var appSeconds: ({})
    property var historyDays: ({})
    property string currentApp: ""
    property bool loaded: false
    property int _saveCounter: 0

    readonly property var topApps: getTopAppsForDate(currentDate)

    function formatDuration(sec) {
        let s = Math.max(0, Math.floor(sec || 0));
        if (s === 0)
            return "0m";
        if (s < 60)
            return s + "s";
        let mins = Math.floor(s / 60);
        let hrs = Math.floor(mins / 60);
        let remMins = mins % 60;
        if (hrs > 0)
            return hrs + "h " + remMins + "m";
        return mins + "m";
    }

    function normalizeAppName(cls) {
        if (!cls)
            return "";
        let s = cls.trim();
        if (s.indexOf(".") !== -1 && s.split(".").length >= 3) {
            let parts = s.split(".");
            s = parts[parts.length - 1];
        }
        return s;
    }

    function _syncTodayIntoHistory() {
        let next = Object.assign({}, root.historyDays || {});
        next[root.currentDate] = {
            "totalSeconds": root.totalSeconds,
            "appSeconds": Object.assign({}, root.appSeconds || {})
        };
        // Keep last 30 days to prevent unbounded growth
        let keys = Object.keys(next).sort();
        while (keys.length > 30) {
            delete next[keys.shift()];
        }
        root.historyDays = next;
    }

    function getDayStats(dateStr) {
        if (dateStr === root.currentDate) {
            return {
                "date": root.currentDate,
                "totalSeconds": root.totalSeconds,
                "appSeconds": root.appSeconds || ({})
            };
        }
        let entry = (root.historyDays && root.historyDays[dateStr]) ? root.historyDays[dateStr] : null;
        return {
            "date": dateStr,
            "totalSeconds": entry ? (entry.totalSeconds || 0) : 0,
            "appSeconds": entry ? (entry.appSeconds || ({})) : ({})
        };
    }

    function getTopAppsForDate(dateStr) {
        let stats = getDayStats(dateStr);
        let list = [];
        let total = Math.max(1, stats.totalSeconds);
        let map = stats.appSeconds || {};
        for (let key of Object.keys(map)) {
            let sec = map[key] || 0;
            if (sec > 0) {
                list.push({
                    "name": key,
                    "seconds": sec,
                    "share": sec / total
                });
            }
        }
        list.sort((a, b) => b.seconds - a.seconds);
        return list.slice(0, 15);
    }

    function formatDurationLong(sec) {
        let s = Math.max(0, Math.floor(sec || 0));
        if (s === 0)
            return "0 minutes";
        if (s < 60)
            return s + (s === 1 ? " second" : " seconds");
        let mins = Math.floor(s / 60);
        let hrs = Math.floor(mins / 60);
        let remMins = mins % 60;
        if (hrs > 0)
            return hrs + " hr, " + remMins + " min";
        return mins + (mins === 1 ? " minute" : " minutes");
    }

    function getCurrentWeekDays() {
        let now = new Date();
        let dayOfWeek = now.getDay(); // 0 = Sun .. 6 = Sat
        let sunday = new Date(now.getFullYear(), now.getMonth(), now.getDate() - dayOfWeek);
        let labels = ["S", "M", "T", "W", "T", "F", "S"];
        let shortNames = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"];
        let out = [];
        let todayStr = root.currentDate;

        for (let i = 0; i < 7; i++) {
            let d = new Date(sunday.getFullYear(), sunday.getMonth(), sunday.getDate() + i);
            let dateStr = Qt.formatDate(d, "yyyy-MM-dd");
            let stats = getDayStats(dateStr);
            let apps = getTopAppsForDate(dateStr);
            out.push({
                "date": dateStr,
                "shortLabel": labels[i],
                "shortDayName": shortNames[i],
                "dayLabel": Qt.formatDate(d, "ddd, MMM d"),
                "isToday": dateStr === todayStr,
                "isFuture": dateStr > todayStr,
                "totalSeconds": stats.totalSeconds,
                "apps": apps
            });
        }
        return out;
    }

    function getWeekAverageSeconds(weekDays) {
        let sum = 0;
        let count = 0;
        for (let i = 0; i < weekDays.length; i++) {
            if (!weekDays[i].isFuture && weekDays[i].totalSeconds > 0) {
                sum += weekDays[i].totalSeconds;
                count += 1;
            }
        }
        return count > 0 ? Math.round(sum / count) : 0;
    }

    function saveStats() {
        _syncTodayIntoHistory();
        let payload = JSON.stringify({
            "date": root.currentDate,
            "totalSeconds": root.totalSeconds,
            "appSeconds": root.appSeconds,
            "days": root.historyDays
        });
        saveProc.running = false;
        saveProc.command = ["sh", "-c", "mkdir -p \"$HOME/.cache/quickshell\" && cat << 'EOF' > \"$HOME/.cache/quickshell/screen_time.json.tmp\"\n" + payload + "\nEOF\nmv -f \"$HOME/.cache/quickshell/screen_time.json.tmp\" \"$HOME/.cache/quickshell/screen_time.json\""];
        saveProc.running = true;
    }

    function resetDay(dateStr) {
        let target = dateStr || root.currentDate;
        if (target === root.currentDate) {
            root.totalSeconds = 0;
            root.appSeconds = ({});
        }
        let next = Object.assign({}, root.historyDays || {});
        next[target] = {
            "totalSeconds": 0,
            "appSeconds": ({})
        };
        root.historyDays = next;
        saveStats();
    }

    function resetToday() {
        resetDay(root.currentDate);
    }

    Component.onCompleted: {
        loadProc.running = true;
    }

    Process {
        id: loadProc

        command: ["cat", Quickshell.env("HOME") + "/.cache/quickshell/screen_time.json"]
        onExited: function(exitCode) {
            if (exitCode === 0) {
                try {
                    let data = JSON.parse(loadOut.text.trim());
                    let today = Qt.formatDate(new Date(), "yyyy-MM-dd");
                    let days = (data && data.days) ? Object.assign({}, data.days) : ({});

                    // Migrate legacy single-day format if present
                    if (data && data.date && !days[data.date]) {
                        days[data.date] = {
                            "totalSeconds": data.totalSeconds || 0,
                            "appSeconds": data.appSeconds || ({})
                        };
                    }

                    root.historyDays = days;
                    root.currentDate = today;
                    if (days[today]) {
                        root.totalSeconds = days[today].totalSeconds || 0;
                        root.appSeconds = days[today].appSeconds || ({});
                    }
                } catch (e) {
                }
            }
            root.loaded = true;
        }

        stdout: StdioCollector {
            id: loadOut
        }
    }

    Process {
        id: saveProc
    }

    Process {
        id: activeWinProc

        command: ["sh", "-c", "hyprctl activewindow -j 2>/dev/null | jq -r '(.class // .initialClass // \"\")' 2>/dev/null"]
        stdout: SplitParser {
            onRead: (data) => {
                if (!root.loaded)
                    return;

                let today = Qt.formatDate(new Date(), "yyyy-MM-dd");
                if (today !== root.currentDate) {
                    root._syncTodayIntoHistory();
                    root.currentDate = today;
                    root.totalSeconds = 0;
                    root.appSeconds = ({});
                }

                let app = root.normalizeAppName(data || "");
                root.currentApp = app;
                root.totalSeconds += 5;

                if (app !== "" && app !== "null") {
                    let next = Object.assign({}, root.appSeconds);
                    next[app] = (next[app] || 0) + 5;
                    root.appSeconds = next;
                }

                root._syncTodayIntoHistory();
                root._saveCounter += 1;
                if (root._saveCounter >= 3) {
                    root._saveCounter = 0;
                    root.saveStats();
                }
            }
        }
    }

    Timer {
        id: tickTimer

        interval: 5000
        repeat: true
        running: true
        onTriggered: {
            if (!activeWinProc.running)
                activeWinProc.running = true;
        }
    }
}
