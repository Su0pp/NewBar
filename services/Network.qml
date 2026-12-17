pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// Networking through NetworkManager's nmcli: what the machine is connected to
// (for the lock screen's chips and the hub's Wi-Fi tile), and for the hub's
// Network page the Wi-Fi switch, the list of networks in range, scanning, and
// connecting (with a password when the network needs one).
Singleton {
    id: root

    // ---- what we are connected to ---------------------------------------
    property bool connected: false
    property bool wifi: false
    // the connection's name (usually the network name)
    property string name: ""
    property bool ethernet: false
    property string wifiDevice: ""

    // ---- Wi-Fi ----------------------------------------------------------
    property bool wifiEnabled: true
    // networks in range, strongest first, one per name:
    // { ssid, signal (0..100), secure, inUse, saved }
    property var networks: []
    // names of networks that already have a saved connection
    property var savedNames: ({})
    readonly property var active: root.networks.find(n => n.inUse) || null
    property bool scanning: false

    // connecting: which network, and what went wrong last time (for that network)
    property string connectingTo: ""
    property string errorFor: ""
    property string error: ""

    // the page sets this while a password is being typed, so a refresh does not
    // rebuild the list under the cursor
    property bool holdUpdates: false
    property bool _createdNew: false

    // ---- helpers ----------------------------------------------------------
    // splits one line of `nmcli -t` output at the colons that are not escaped
    function splitTerse(line) {
        const out = [];
        let cur = "";
        for (let i = 0; i < line.length; i++) {
            const c = line[i];
            if (c === "\\" && i + 1 < line.length) {
                cur += line[i + 1];
                i++;
            } else if (c === ":") {
                out.push(cur);
                cur = "";
            } else {
                cur += c;
            }
        }
        out.push(cur);
        return out;
    }

    function signalGlyph(signal) {
        // mdi wifi-strength-1 ... -4
        const cp = signal >= 75 ? 0xF0928 : signal >= 50 ? 0xF0925 : signal >= 25 ? 0xF0922 : 0xF091F;
        return String.fromCodePoint(cp);
    }

    // ---- actions ----------------------------------------------------------
    function refresh() {
        statusQuery.running = true;
        radioQuery.running = true;
    }

    // everything the Network page shows, without a new radio scan
    function refreshList() {
        savedQuery.running = true;
        root.runList(false);
    }

    // ask the radio to look again, then list what it found
    function scan() {
        if (!root.wifiEnabled || listQuery.running)
            return;
        root.scanning = true;
        savedQuery.running = true;
        root.runList(true);
    }

    function runList(rescan) {
        if (listQuery.running)
            return;
        listQuery.command = ["nmcli", "-t", "-f", "IN-USE,SSID,SIGNAL,SECURITY", "dev", "wifi", "list", "--rescan", rescan ? "yes" : "no"];
        listQuery.running = true;
    }

    function setWifi(on) {
        radioSet.command = ["nmcli", "radio", "wifi", on ? "on" : "off"];
        radioSet.running = true;
        root.wifiEnabled = on;
        if (!on) {
            root.networks = [];
            root.connected = root.ethernet;
            root.wifi = false;
        }
    }

    // connect to a network; the password is needed only for one that is secured
    // and not saved yet. (It travels as a command argument, visible to other
    // programs of this user for the second or two nmcli runs.)
    function connectTo(ssid, password) {
        if (connector.running)
            return;
        root.connectingTo = ssid;
        // a failed first try with a password leaves a half-made saved profile; remove it then
        root._createdNew = password !== undefined && password !== "" && root.savedNames[ssid] !== true;
        root.errorFor = "";
        root.error = "";
        const cmd = ["nmcli", "-w", "30", "dev", "wifi", "connect", ssid];
        if (password && password !== "")
            cmd.push("password", password);
        connector.command = cmd;
        connector.running = true;
    }

    function disconnectWifi() {
        if (root.wifiDevice === "")
            return;
        disconnector.command = ["nmcli", "device", "disconnect", root.wifiDevice];
        disconnector.running = true;
    }

    // ---- queries -----------------------------------------------------------
    Process {
        id: statusQuery
        // "wlan0:wifi:connected:Home", "enp3s0:ethernet:connected:Wired connection 1", ...
        command: ["nmcli", "-t", "-f", "DEVICE,TYPE,STATE,CONNECTION", "device", "status"]
        stdout: StdioCollector {
            onStreamFinished: {
                let wifiConn = null;
                let wired = null;
                let wdev = "";
                for (const line of text.split("\n")) {
                    const p = root.splitTerse(line);
                    if (p.length < 4)
                        continue;
                    if (p[1] === "wifi" && wdev === "")
                        wdev = p[0];
                    if (p[2] !== "connected")
                        continue;
                    if (p[1] === "wifi" && wifiConn === null)
                        wifiConn = p[3];
                    else if (p[1] === "ethernet" && wired === null)
                        wired = p[3];
                }
                root.wifiDevice = wdev;
                root.ethernet = wired !== null;
                root.connected = wifiConn !== null || wired !== null;
                root.wifi = wifiConn !== null;
                // Wi-Fi wins over a cable when both are up
                root.name = wifiConn !== null ? wifiConn : (wired !== null ? wired : "");
            }
        }
    }

    Process {
        id: radioQuery
        command: ["nmcli", "radio", "wifi"]
        stdout: StdioCollector {
            onStreamFinished: root.wifiEnabled = text.trim() === "enabled"
        }
    }

    Process {
        id: savedQuery
        command: ["nmcli", "-t", "-f", "NAME,TYPE", "connection", "show"]
        stdout: StdioCollector {
            onStreamFinished: {
                const names = {};
                for (const line of text.split("\n")) {
                    const p = root.splitTerse(line);
                    if (p.length >= 2 && p[1] === "802-11-wireless")
                        names[p[0]] = true;
                }
                root.savedNames = names;
            }
        }
    }

    Process {
        id: listQuery
        stdout: StdioCollector {
            onStreamFinished: {
                root.scanning = false;
                if (root.holdUpdates)
                    return;
                const best = {};
                for (const line of text.split("\n")) {
                    const p = root.splitTerse(line);
                    if (p.length < 4 || p[1] === "")
                        continue;
                    const n = {
                        ssid: p[1],
                        signal: parseInt(p[2]) || 0,
                        secure: p[3] !== "" && p[3] !== "--",
                        inUse: p[0] === "*"
                    };
                    const old = best[n.ssid];
                    // one entry per name: the one in use, else the strongest
                    if (!old || (n.inUse && !old.inUse) || (n.inUse === old.inUse && n.signal > old.signal))
                        best[n.ssid] = n;
                }
                const list = Object.values(best);
                for (const n of list)
                    n.saved = root.savedNames[n.ssid] === true;
                list.sort((a, b) => (b.inUse ? 1 : 0) - (a.inUse ? 1 : 0) || b.signal - a.signal);
                root.networks = list;
            }
        }
        onExited: root.scanning = false
    }

    Process {
        id: radioSet
        onExited: root.refresh()
    }

    Process {
        id: connector
        stderr: StdioCollector {
            id: connectErr
        }
        onExited: (code, status) => {
            if (code !== 0) {
                const msg = connectErr.text.toLowerCase();
                root.errorFor = root.connectingTo;
                if (root._createdNew) {
                    cleanup.command = ["nmcli", "connection", "delete", "id", root.connectingTo];
                    cleanup.running = true;
                }
                root.error = msg.indexOf("secret") !== -1 || msg.indexOf("password") !== -1 ? "Wrong password" : msg.indexOf("timeout") !== -1 ? "Timed out" : "Could not connect";
            }
            root.connectingTo = "";
            root.refresh();
            root.refreshList();
        }
    }

    Process {
        id: cleanup
    }

    Process {
        id: disconnector
        onExited: {
            root.refresh();
            root.refreshList();
        }
    }

    // NetworkManager says when something changes; look again right after
    Process {
        running: true
        command: ["nmcli", "monitor"]
        stdout: SplitParser {
            onRead: line => monitorSettle.restart()
        }
    }

    Timer {
        id: monitorSettle
        interval: 400
        onTriggered: root.refresh()
    }

    Timer {
        interval: 15000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: root.refresh()
    }
}
