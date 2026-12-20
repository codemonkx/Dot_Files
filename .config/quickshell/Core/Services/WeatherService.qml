import QtQuick
import Quickshell
import Quickshell.Io
import qs.Core
pragma Singleton

Item {
    id: weatherService

    property bool loading: false
    property bool hasData: false
    property string location: "Local Weather"
    property string tempC: "--"
    property string feelsLikeC: "--"
    property string condition: "Tap reload to fetch"
    property string humidity: "--"
    property string windKmph: "--"
    property string iconName: "sun"
    readonly property string cachePath: Quickshell.env("HOME") + "/.cache/quickshell/weather.json"

    function resolveIcon(desc) {
        let s = String(desc || "").toLowerCase();
        if (s.indexOf("clear") !== -1 || s.indexOf("night") !== -1) {
            let hr = (new Date()).getHours();
            return (hr >= 6 && hr < 19) ? "sun" : "moon";
        }
        if (s.indexOf("sun") !== -1)
            return "sun";

        if (s.indexOf("snow") !== -1 || s.indexOf("storm") !== -1 || s.indexOf("thunder") !== -1)
            return "sparkles";

        return "moon";
    }

    function applyJson(raw) {
        if (!raw || raw.trim() === "")
            return false;

        try {
            let d = JSON.parse(raw);
            let cur = (d.current_condition && d.current_condition.length > 0) ? d.current_condition[0] : null;
            if (!cur)
                return false;

            let area = (d.nearest_area && d.nearest_area.length > 0) ? d.nearest_area[0] : null;
            let city = (area && area.areaName && area.areaName.length > 0) ? area.areaName[0].value : "";
            let region = (area && area.country && area.country.length > 0) ? area.country[0].value : "";
            let loc = city || region || "Local Weather";

            let desc = (cur.weatherDesc && cur.weatherDesc.length > 0) ? cur.weatherDesc[0].value : "Clear";
            weatherService.location = loc;
            weatherService.tempC = (cur.temp_C !== undefined ? cur.temp_C : "--") + "°C";
            weatherService.feelsLikeC = (cur.FeelsLikeC !== undefined ? cur.FeelsLikeC : "--") + "°C";
            weatherService.condition = desc;
            weatherService.humidity = (cur.humidity !== undefined ? cur.humidity : "--") + "%";
            weatherService.windKmph = (cur.windspeedKmph !== undefined ? cur.windspeedKmph : "--") + " km/h";
            weatherService.iconName = resolveIcon(desc);
            weatherService.hasData = true;
            return true;
        } catch (e) {
            return false;
        }
    }

    function refresh() {
        if (fetchProc.running)
            return ;

        weatherService.loading = true;
        fetchProc.running = true;
    }

    Component.onCompleted: {
        cacheReadProc.running = true;
    }

    Process {
        id: cacheReadProc

        command: ["cat", weatherService.cachePath]
        onExited: (code) => {
            if (code === 0)
                weatherService.applyJson(cacheOut.text);

            weatherService.refresh();
        }

        stdout: StdioCollector {
            id: cacheOut
        }

    }

    Process {
        id: fetchProc

        command: ["sh", "-c", "mkdir -p \"$(dirname \"$1\")\" && curl -fsSL --max-time 6 \"https://wttr.in/?format=j1\" -o \"$1.tmp\" && mv -f \"$1.tmp\" \"$1\" && cat \"$1\"", "weather-fetch", weatherService.cachePath]
        onExited: (code) => {
            weatherService.loading = false;
            if (code === 0)
                weatherService.applyJson(fetchOut.text);

        }

        stdout: StdioCollector {
            id: fetchOut
        }

    }

    Timer {
        interval: 1800000
        running: true
        repeat: true
        onTriggered: weatherService.refresh()
    }

}
