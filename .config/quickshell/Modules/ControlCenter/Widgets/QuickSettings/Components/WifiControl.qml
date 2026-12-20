import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import qs.Core
import qs.Core.Components
import qs.Core.Services

QuickSettingsTile {
    id: root

    property bool expanded: false
    property bool isScanning: wifiScanProc.running
    property var wifiList: []
    property string connectedSsid: "Disconnected"
    property string currentSsid: {
        if (!isActive)
            return "Off";

        return connectedSsid;
    }
    property bool isVisible: true
    property string connectError: ""
    property bool isConnecting: wifiConnectProc.running
    property string _lastAttemptSsid: ""

    signal connectSucceeded(string ssid)

    function toggle() {
        wifiSetProc.command = ["python3", Quickshell.shellDir + "/Modules/ControlCenter/scripts/wifi.py", "toggle-radio"];
        wifiSetProc.running = true;
        root.isActive = !root.isActive;
    }

    function scan(forceRescan) {
        if (!root.isActive)
            return ;

        let rescan = (forceRescan === undefined) ? true : forceRescan;
        wifiScanProc.command = ["python3", Quickshell.shellDir + "/Modules/ControlCenter/scripts/wifi.py", "scan", rescan ? "yes" : "no"];
        wifiScanProc.running = false;
        wifiScanProc.running = true;
    }

    function connect(ssid, password) {
        let cmd = ["python3", Quickshell.shellDir + "/Modules/ControlCenter/scripts/wifi.py", "connect", ssid];
        if (password && password !== "")
            cmd.push(password);

        root.connectError = "";
        root._lastAttemptSsid = ssid;
        wifiConnectProc.command = cmd;
        wifiConnectProc.running = false;
        wifiConnectProc.running = true;
    }

    hasMenu: true
    icon: root.isActive ? "wifi" : "wifi-off"
    label: "Wi-Fi"
    subtitle: root.currentSsid
    onClicked: root.toggle()
    onExpandedChanged: {
        if (expanded)
            scan(true);

    }
    onIsActiveChanged: {
        if (isActive) {
            scan(false);
            if (expanded)
                scan(true);

        } else {
            wifiList = [];
            connectedSsid = "Disconnected";
        }
    }
    onIsVisibleChanged: {
        if (isVisible && isActive && root.wifiList.length === 0)
            scan(false);

    }
    Component.onCompleted: {
        if (isActive && root.wifiList.length === 0)
            scan(false);

    }

    Timer {
        interval: 2000
        running: root.isVisible
        repeat: true
        triggeredOnStart: true
        onTriggered: {
            wifiGetProc.running = true;
        }
    }

    Process {
        id: wifiGetProc

        command: ["python3", Quickshell.shellDir + "/Modules/ControlCenter/scripts/wifi.py", "status"]

        stdout: SplitParser {
            onRead: (data) => {
                if (!data)
                    return ;

                try {
                    let st = JSON.parse(data.trim());
                    root.isActive = st.radio;
                    root.connectedSsid = st.connected_ssid || "Disconnected";
                } catch (e) {
                }
            }
        }

    }

    Process {
        id: wifiSetProc

        onRunningChanged: {
            if (!running)
                wifiGetProc.running = true;

        }
    }

    Process {
        id: wifiScanProc

        command: ["python3", Quickshell.shellDir + "/Modules/ControlCenter/scripts/wifi.py", "scan"]

        stdout: SplitParser {
            onRead: (data) => {
                if (!data)
                    return ;

                try {
                    let list = JSON.parse(data.trim());
                    if (Array.isArray(list))
                        root.wifiList = list;

                } catch (e) {
                }
            }
        }

    }

    Process {
        id: wifiConnectProc

        onExited: (code) => {
            let ok = (code === 0);
            let msg = "";
            try {
                let res = JSON.parse(wifiConnectOut.text.trim());
                ok = Boolean(res.success);
                msg = res.output || "";
            } catch (e) {
            }
            if (ok) {
                root.connectError = "";
                root.connectSucceeded(root._lastAttemptSsid);
            } else {
                root.connectError = msg !== "" ? msg : "Authentication failed";
                OsdService.displayMessage("Wi-Fi Failed", root._lastAttemptSsid, "wifi-off", false);
            }
            wifiGetProc.running = true;
            root.scan(true);
        }

        stdout: StdioCollector {
            id: wifiConnectOut
        }
    }

}
