pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// What the launcher remembers: which apps are favourites (in the order they were
// added) and which are hidden. Kept in a small JSON file of our own, by the apps'
// desktop-file ids, and read back when the shell starts.
Singleton {
    id: root

    readonly property string file: (Quickshell.env("XDG_STATE_HOME") || ((Quickshell.env("HOME") || "") + "/.local/state")) + "/newbar/launcher.json"

    property var favorites: []
    property var hidden: []
    // how often and when each app was last started: id -> { count, last }
    property var usage: ({})
    // the calculator's recent answers, newest first: [{ expr, text, t }]
    property var calcHistory: []

    function addCalc(expr, text) {
        const h = root.calcHistory.filter(e => e.expr !== expr);
        h.unshift({
            expr: expr,
            text: text,
            t: Date.now()
        });
        root.calcHistory = h.slice(0, 30);
        root.save();
    }

    function clearCalc() {
        root.calcHistory = [];
        root.save();
    }

    function recordLaunch(id) {
        const u = Object.assign({}, root.usage);
        const old = u[id] || {
            count: 0
        };
        u[id] = {
            count: old.count + 1,
            last: Date.now()
        };
        root.usage = u;
        root.save();
    }

    // how much an app is used, with older use counting for less (halves every ~30 days)
    function frecency(id) {
        const e = root.usage[id];
        if (!e)
            return 0;
        const days = (Date.now() - e.last) / 86400000;
        return e.count * Math.pow(0.5, days / 30);
    }

    // a save that was asked for while the previous one was still being written
    property bool _again: false

    function isFavorite(id) {
        return root.favorites.indexOf(id) !== -1;
    }

    function isHidden(id) {
        return root.hidden.indexOf(id) !== -1;
    }

    function toggleFavorite(id) {
        const f = root.favorites.filter(x => x !== id);
        if (!root.isFavorite(id))
            f.push(id);
        root.favorites = f;
        root.save();
    }

    // hiding an app also takes it out of the favourites
    function setHidden(id, on) {
        const h = root.hidden.filter(x => x !== id);
        if (on) {
            h.push(id);
            root.favorites = root.favorites.filter(x => x !== id);
        }
        root.hidden = h;
        root.save();
    }

    function save() {
        if (writer.running) {
            root._again = true;
            return;
        }
        writer.command = ["sh", "-c", "mkdir -p \"$(dirname \"$1\")\" && printf '%s' \"$2\" > \"$1\"", "sh", root.file, JSON.stringify({
            favorites: root.favorites,
            hidden: root.hidden,
            usage: root.usage,
            calcHistory: root.calcHistory
        })];
        writer.running = true;
    }

    Process {
        id: writer
        onExited: {
            if (root._again) {
                root._again = false;
                root.save();
            }
        }
    }

    Process {
        running: true
        command: ["sh", "-c", "cat \"$1\" 2>/dev/null", "sh", root.file]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const d = JSON.parse(text);
                    root.favorites = Array.isArray(d.favorites) ? d.favorites : [];
                    root.hidden = Array.isArray(d.hidden) ? d.hidden : [];
                    if (d.usage && typeof d.usage === "object" && !Array.isArray(d.usage))
                        root.usage = d.usage;
                    root.calcHistory = Array.isArray(d.calcHistory) ? d.calcHistory : [];
                } catch (e) {
                    // no file yet, or it is unreadable: start empty
                }
            }
        }
    }
}
