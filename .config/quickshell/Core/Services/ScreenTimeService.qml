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
    property string currentApp: ""
    property bool loaded: false
    property int _saveCounter: 0

    readonly property var topApps: {
        let list = [];
        let total = Math.max(1, totalSeconds);
        let map = appSeconds || {};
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
        return list.slice(0, 12);
    }

    function formatDuration(sec) {
        let s = Math.max(0, Math.floor(sec || 0));
        if (s < 60)
            return "< 1m";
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

    function saveStats() {
        let payload = JSON.stringify({
            "date": root.currentDate,
            "totalSeconds": root.totalSeconds,
            "appSeconds": root.appSeconds
        });
        saveProc.running = false;
        saveProc.command = ["sh", "-c", "mkdir -p \"$HOME/.cache/quickshell\" && cat << 'EOF' > \"$HOME/.cache/quickshell/screen_time.json.tmp\"\n" + payload + "\nEOF\nmv -f \"$HOME/.cache/quickshell/screen_time.json.tmp\" \"$HOME/.cache/quickshell/screen_time.json\""];
        saveProc.running = true;
    }

    function resetToday() {
        root.currentDate = Qt.formatDate(new Date(), "yyyy-MM-dd");
        root.totalSeconds = 0;
        root.appSeconds = ({});
        saveStats();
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
                    if (data && data.date === today) {
                        root.currentDate = today;
                        root.totalSeconds = data.totalSeconds || 0;
                        root.appSeconds = data.appSeconds || ({});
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
