pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Notifications

// The notification daemon. Every notification is kept (tracked) until it is
// dismissed, so the hub can list them; the toasts are the ones that just
// arrived and have not been put away yet. Do-not-disturb keeps them out of the
// toasts (critical ones still show) but they land in the hub all the same.
Singleton {
    id: root

    property bool dnd: false

    // apps whose notifications never pop up as toasts (they still land in the hub),
    // kept in a small file so the choice survives restarts
    property var muted: []
    readonly property string stateFile: (Quickshell.env("XDG_STATE_HOME") || ((Quickshell.env("HOME") || "") + "/.local/state")) + "/newbar/notifications.json"

    function isMuted(app) {
        return root.muted.indexOf(app) !== -1;
    }

    function mute(app) {
        if (app !== "" && !root.isMuted(app)) {
            root.muted = root.muted.concat([app]);
            root.saveMuted();
        }
        // what is on screen from that app goes away now
        root.toasts = root.toasts.filter(x => x.appName !== app);
    }

    function unmute(app) {
        root.muted = root.muted.filter(x => x !== app);
        root.saveMuted();
    }

    function saveMuted() {
        writer.command = ["sh", "-c", "mkdir -p \"$(dirname \"$1\")\" && printf '%s' \"$2\" > \"$1\"", "sh", root.stateFile, JSON.stringify({
            muted: root.muted
        })];
        writer.running = true;
    }

    // the hub's list, one entry per app: { app, items } with the newest first
    // inside each, and the apps ordered by their newest notification
    readonly property var groups: {
        const order = [];
        const byApp = {};
        for (const n of root.list) {
            const app = String(n.appName || "") || "Unknown";
            if (!byApp[app]) {
                byApp[app] = {
                    app: app,
                    items: []
                };
                order.push(byApp[app]);
            }
            byApp[app].items.push(n);
        }
        return order;
    }

    // apps whose group is shown in full (others show only the newest one)
    property var expanded: ({})

    function toggleExpanded(app) {
        const e = Object.assign({}, root.expanded);
        e[app] = !e[app];
        root.expanded = e;
    }

    function dismissApp(app) {
        for (const n of server.trackedNotifications.values.slice())
            if ((String(n.appName || "") || "Unknown") === app)
                n.dismiss();
    }

    // every notification that has arrived, newest first, kept after it is dismissed or has
    // timed out: [{ app, summary, body, icon, time }] (the last 200, in a file of their own)
    property var history: []
    readonly property string historyFile: (Quickshell.env("XDG_STATE_HOME") || ((Quickshell.env("HOME") || "") + "/.local/state")) + "/newbar/notification-history.json"

    function record(n) {
        const entry = {
            app: String(n.appName || ""),
            summary: String(n.summary || ""),
            // the body can carry markup (<b>, <a>), which has no place in a plain list
            body: String(n.body || "").replace(/<[^>]*>/g, "").slice(0, 400),
            icon: String(n.appIcon || ""),
            time: Date.now()
        };
        root.history = [entry].concat(root.history).slice(0, 200);
        saveHistory.restart();
    }

    function clearHistory() {
        root.history = [];
        saveHistory.restart();
    }

    // "14:05", "Yesterday 14:05" or "3 Nov 14:05"
    function when(t) {
        const d = new Date(t);
        const now = new Date();
        const days = Math.round((new Date(now.getFullYear(), now.getMonth(), now.getDate()) - new Date(d.getFullYear(), d.getMonth(), d.getDate())) / 86400000);
        const hm = Qt.formatDateTime(d, "HH:mm");
        if (days <= 0)
            return hm;
        if (days === 1)
            return "Yesterday " + hm;
        return Qt.formatDateTime(d, "d MMM") + " " + hm;
    }

    // everything not dismissed yet, newest first
    readonly property var list: server.trackedNotifications.values.slice().reverse()
    readonly property int count: server.trackedNotifications.values.length

    // notifications currently shown as toasts, newest first
    property var toasts: []

    // when each one arrived (ids are unique per daemon run)
    property var times: ({})
    // bumps every 30 s so "5m ago" labels refresh
    property int tick: 0

    function showToast(n) {
        root.toasts = [n].concat(root.toasts.filter(x => x !== n)).slice(0, 4);
    }

    function dropToast(n) {
        root.toasts = root.toasts.filter(x => x !== n);
    }

    function clearAll() {
        root.toasts = [];
        for (const n of server.trackedNotifications.values.slice())
            n.dismiss();
    }

    function ago(n, _tick) {
        const t = n ? root.times[n.id] : undefined;
        if (!t)
            return "";
        const s = Math.floor((Date.now() - t) / 1000);
        if (s < 60)
            return "now";
        if (s < 3600)
            return Math.floor(s / 60) + "m";
        if (s < 86400)
            return Math.floor(s / 3600) + "h";
        return Math.floor(s / 86400) + "d";
    }

    NotificationServer {
        id: server

        keepOnReload: false
        actionsSupported: true
        bodySupported: true
        bodyMarkupSupported: true
        imageSupported: true

        onNotification: n => {
            // rishot's "Copied to clipboard" for a screenshot gets its own toast with the picture
            if (n.appName === "rishot" && n.body === "") {
                Screenshot.notified();
                return;
            }
            n.tracked = true;
            root.record(n);
            root.times[n.id] = Date.now();
            n.closed.connect(() => root.dropToast(n));
            // muted apps stay quiet, unless the notification is critical
            const quiet = root.isMuted(String(n.appName || "")) || root.dnd;
            if (!quiet || n.urgency === NotificationUrgency.Critical)
                root.showToast(n);
        }
    }

    Process {
        id: writer
    }

    // saved a moment after the last change, so a burst of notifications is one write
    Timer {
        id: saveHistory
        interval: 1500
        onTriggered: {
            historyWriter.command = ["sh", "-c", "mkdir -p \"$(dirname \"$1\")\" && printf '%s' \"$2\" > \"$1\"", "sh", root.historyFile, JSON.stringify(root.history)];
            historyWriter.running = true;
        }
    }

    Process {
        id: historyWriter
    }

    Process {
        running: true
        command: ["sh", "-c", "cat \"$1\" 2>/dev/null", "sh", root.historyFile]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const d = JSON.parse(text);
                    if (Array.isArray(d))
                        root.history = d.slice(0, 200);
                } catch (e) {
                    // nothing saved yet
                }
            }
        }
    }

    Process {
        running: true
        command: ["sh", "-c", "cat \"$1\" 2>/dev/null", "sh", root.stateFile]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const d = JSON.parse(text);
                    if (Array.isArray(d.muted))
                        root.muted = d.muted;
                } catch (e) {
                    // nothing saved yet
                }
            }
        }
    }

    Timer {
        interval: 30000
        running: root.count > 0
        repeat: true
        onTriggered: root.tick++
    }
}
