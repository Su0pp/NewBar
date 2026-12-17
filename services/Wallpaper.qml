pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// The wallpaper hyprpaper is showing on each monitor, for the lock screen's
// background. Asked from hyprpaper itself (`hyprctl hyprpaper listactive`);
// when that gives nothing (older hyprpaper, not running), the paths in
// ~/.config/hypr/hyprpaper.conf are used instead. A wallpaper switcher later
// only has to call refresh() after changing the wallpaper.
Singleton {
    id: root

    // where the wallpapers live; the switcher lists the pictures in here
    property string dir: (Quickshell.env("HOME") || "") + "/Pictures/Wallpapers"
    // every picture found there, sorted by name
    property var files: []

    // a wallpaper just applied, until hyprpaper reports it back
    property string pinned: ""

    // monitor name -> file path
    property var byMonitor: ({})
    // first path found, for monitors that have no entry of their own
    property string fallback: ""

    function expand(p) {
        const home = Quickshell.env("HOME") || "";
        let s = String(p).trim();
        if (s.startsWith("~"))
            s = home + s.slice(1);
        return s.replace(/\$HOME|\$\{HOME\}/g, home);
    }

    // "file:///..." for an Image source, or "" when there is no wallpaper
    function sourceFor(screenName) {
        const p = root.byMonitor[screenName] || root.fallback;
        return p ? "file://" + p : "";
    }

    function refresh() {
        // niri: hyprpaper cannot be asked through hyprctl there, the saved choice is what we know
        if (Compositor.isNiri)
            return;
        listActive.running = true;
    }

    // niri: hyprctl cannot reach hyprpaper without Hyprland, so the saved choice is
    // written to a config of ours and hyprpaper is started again with it
    // (the newer `wallpaper { monitor, path }` layout; an empty monitor means all).
    function restartPaper() {
        const dir = (Quickshell.env("XDG_STATE_HOME") || ((Quickshell.env("HOME") || "") + "/.local/state")) + "/newbar";
        let cfg = "";
        for (const k of Object.keys(root.saved))
            cfg += "wallpaper {\n    monitor = " + k + "\n    path = " + root.saved[k] + "\n    fit_mode = cover\n}\n";
        cfg += "splash = false\n";
        Quickshell.execDetached(["sh", "-c", "mkdir -p \"$1\" && printf '%s' \"$2\" > \"$1/hyprpaper.conf\"; pkill -x hyprpaper; sleep 0.4; exec setsid hyprpaper -c \"$1/hyprpaper.conf\" >/dev/null 2>&1", "sh", dir, cfg]);
    }

    // the file name without folder and extension, for display and search
    function nameOf(path) {
        const base = String(path).split("/").pop();
        const dot = base.lastIndexOf(".");
        return dot > 0 ? base.slice(0, dot) : base;
    }

    // look in the folder again
    function reload() {
        if (!finder.running)
            finder.running = true;
    }

    // show a picture on one monitor through hyprpaper. Newer hyprpaper takes the
    // path directly; older ones must preload it first, which is the fallback.
    function apply(path, monitor) {
        // remembered until hyprpaper reports it back (a config file would show the old one)
        root.pinned = path;
        if (monitor === "") {
            // every monitor
            root.byMonitor = {};
            root.fallback = path;
        } else {
            const m = Object.assign({}, root.byMonitor);
            m[monitor] = path;
            root.byMonitor = m;
        }
        if (Compositor.isNiri) {
            root.remember(path, monitor);
            root.restartPaper();
            return;
        }
        const script = 'mon="$1"; img="$2"; out=$(hyprctl hyprpaper wallpaper "$mon,$img" 2>&1); ' + 'case "$out" in ok*|"") ;; *) hyprctl hyprpaper preload "$img" >/dev/null 2>&1; hyprctl hyprpaper wallpaper "$mon,$img" >/dev/null 2>&1 ;; esac';
        setter.command = ["sh", "-c", script, "sh", monitor, path];
        setter.running = true;
        root.remember(path, monitor);
    }

    // ---- remembering the choice ------------------------------------------
    // hyprpaper forgets what was set through hyprctl when it restarts, and its
    // config file is the user's own, so the choice is kept in a small file of
    // ours ("monitor|path" per line, an empty monitor meaning all of them) and
    // put back each time the shell starts.
    readonly property string stateFile: (Quickshell.env("XDG_STATE_HOME") || ((Quickshell.env("HOME") || "") + "/.local/state")) + "/newbar/wallpapers"
    // monitor name ("" = all) -> path
    property var saved: ({})

    function remember(path, monitor) {
        // choosing for every monitor replaces everything; for one monitor, only its entry
        const next = monitor === "" ? {} : Object.assign({}, root.saved);
        next[monitor] = path;
        root.saved = next;
        const lines = Object.keys(next).map(k => k + "|" + next[k]);
        writer.command = ["sh", "-c", "mkdir -p \"$(dirname \"$1\")\" && printf '%s\\n' \"$2\" > \"$1\"", "sh", root.stateFile, lines.join("\n")];
        writer.running = true;
    }

    // adds what one line says; returns whether it held a path
    function parseLine(line, into) {
        // listactive: "DP-1 = /path/to/image.png"; config: "wallpaper = DP-1,/path" or "path = /path"
        let m = line.match(/^\s*([A-Za-z0-9_.:-]*)\s*=\s*(?:([A-Za-z0-9_.:-]*)\s*,\s*)?(.*\/.+?)\s*$/);
        if (!m) {
            // another layout (newer hyprpaper): any image path in the line, and a
            // monitor name like DP-2 or HDMI-A-1 if one is there too
            const p = line.match(/((?:\/|~\/)[^\s,"']+\.(?:png|jpe?g|webp|bmp|gif|avif|jxl))/i);
            if (!p)
                return false;
            const mo = line.match(/\b([A-Za-z]+-[A-Za-z]?-?\d+)\b/);
            const path = root.expand(p[1]);
            if (mo)
                into.map[mo[1]] = path;
            if (into.first === "")
                into.first = path;
            return true;
        }
        const path = root.expand(m[3]);
        if (!/\.(png|jpe?g|webp|bmp|gif|avif|jxl)$/i.test(path))
            return false;
        let mon = m[2] || m[1];
        if (mon === "wallpaper" || mon === "path" || mon === "preload" || mon === "monitor")
            mon = m[2] || "";
        if (mon !== "")
            into.map[mon] = path;
        if (into.first === "")
            into.first = path;
        return true;
    }

    function parse(text, fromConf) {
        // a config file would show the old wallpaper right after a change
        if (fromConf && root.pinned !== "")
            return false;
        const into = {
            map: {},
            first: ""
        };
        let found = false;
        for (const line of String(text).split("\n"))
            found = root.parseLine(line, into) || found;
        if (!found)
            return false;
        root.byMonitor = into.map;
        root.fallback = into.first;
        return true;
    }

    Process {
        id: listActive
        command: ["hyprctl", "hyprpaper", "listactive"]
        stdout: StdioCollector {
            onStreamFinished: {
                if (root.parse(text, false))
                    root.pinned = "";
                else
                    readConf.running = true;
            }
        }
    }

    Process {
        id: finder
        command: ["find", root.dir, "-maxdepth", "3", "-type", "f", "(", "-iname", "*.png", "-o", "-iname", "*.jpg", "-o", "-iname", "*.jpeg", "-o", "-iname", "*.webp", "-o", "-iname", "*.bmp", "-o", "-iname", "*.avif", "-o", "-iname", "*.jxl", ")"]
        stdout: StdioCollector {
            onStreamFinished: {
                const list = text.split("\n").filter(l => l !== "");
                list.sort((a, b) => root.nameOf(a).localeCompare(root.nameOf(b)));
                root.files = list;
            }
        }
    }

    Process {
        id: setter
        onExited: root.refresh()
    }

    Process {
        id: readConf
        command: ["sh", "-c", "cat \"${XDG_CONFIG_HOME:-$HOME/.config}/hypr/hyprpaper.conf\" 2>/dev/null"]
        stdout: StdioCollector {
            onStreamFinished: root.parse(text, true)
        }
    }

    Process {
        id: writer
    }

    // the saved choice, read once at start-up
    Process {
        id: loader
        command: ["sh", "-c", "cat \"$1\" 2>/dev/null", "sh", root.stateFile]
        stdout: StdioCollector {
            onStreamFinished: {
                const m = {};
                for (const line of text.split("\n")) {
                    const i = line.indexOf("|");
                    if (i >= 0 && line.length > i + 1)
                        m[line.substring(0, i)] = line.substring(i + 1);
                }
                root.saved = m;
                // the lock screen needs a wallpaper from the start, so show the saved
                // choice right away instead of waiting for hyprpaper to say what it has
                const map = {};
                let first = "";
                for (const k of Object.keys(m)) {
                    if (k !== "")
                        map[k] = m[k];
                    if (first === "" || k === "")
                        first = m[k];
                }
                if (first !== "") {
                    root.byMonitor = map;
                    root.fallback = first;
                    if (Compositor.isNiri)
                        root.restartPaper();
                    else
                        restorer.running = true;
                } else {
                    root.refresh();
                }
                retry.running = true;
            }
        }
    }

    // put the saved wallpapers back, waiting a few seconds for hyprpaper to be up
    Process {
        id: restorer
        command: ["sh", "-c", "for i in 1 2 3 4 5 6 7 8 9 10; do hyprctl hyprpaper listactive >/dev/null 2>&1 && break; sleep 1; done; [ -f \"$1\" ] || exit 0; while IFS='|' read -r mon img; do [ -f \"$img\" ] || continue; hyprctl hyprpaper preload \"$img\" >/dev/null 2>&1; hyprctl hyprpaper wallpaper \"$mon,$img\" >/dev/null 2>&1; done < \"$1\"", "sh", root.stateFile]
        onExited: root.refresh()
    }

    // hyprpaper may still be starting when the shell is: ask again a few times
    // until some wallpaper is known
    Timer {
        id: retry
        property int tries: 0
        interval: 2000
        repeat: true
        onTriggered: {
            if (root.fallback !== "" || ++tries > 10) {
                retry.running = false;
                return;
            }
            root.refresh();
        }
    }

    Component.onCompleted: loader.running = true
}
