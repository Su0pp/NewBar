pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// Is the screen being recorded? Looks every couple of seconds for one of the usual
// Wayland recorders. OBS is not on the list: it is often open without recording.
// When a recording ends a notification says how long it was.
Singleton {
    id: root

    // process names to look for. The system keeps only the first 15 characters of a
    // process name, so longer ones are cut the same way before looking for them.
    readonly property var recorders: ["wf-recorder", "wl-screenrec", "gpu-screen-recorder", "kooha"]
    readonly property string recorderList: root.recorders.map(n => n.slice(0, 15)).join(",")

    property bool active: false
    // the recorder that is running, and since when
    property string name: ""
    property double startedAt: 0
    // bumped every second while recording so the timer text updates
    property int tick: 0

    readonly property int seconds: {
        const _t = root.tick;
        return root.active ? Math.max(0, Math.floor((Date.now() - root.startedAt) / 1000)) : 0
    }

    function format(s) {
        const h = Math.floor(s / 3600);
        const m = Math.floor(s % 3600 / 60);
        const sec = s % 60;
        const p = n => (n < 10 ? "0" : "") + n;
        return (h > 0 ? h + ":" + p(m) : p(m)) + ":" + p(sec);
    }

    // nothing to do: asking for Recording is what starts the watching
    function start() {
    }

    // a clean stop (SIGINT lets the recorder finish its file)
    function stop() {
        if (root.active)
            Quickshell.execDetached(["pkill", "-INT", "-x", root.name]);
    }

    // a recording was just started from the capture overlay: show it without waiting for the
    // next look (which may come before the recorder is up, so that look is not believed yet)
    property double graceUntil: 0

    function began(proc) {
        root.graceUntil = Date.now() + 3000;
        root._seen(proc.slice(0, 15), 0);
    }

    function _seen(name, elapsed) {
        if (!root.active) {
            root.active = true;
            root.startedAt = Date.now() - elapsed * 1000;
        }
        root.name = name;
    }

    function _gone() {
        if (!root.active || Date.now() < root.graceUntil)
            return;
        const length = root.format(root.seconds);
        const file = Capture.recPath;
        root.active = false;
        root.name = "";
        // one started from the capture overlay: Capture checks the file and says how it went
        if (file !== "")
            Capture.recordingEnded(length);
        else
            Quickshell.execDetached(["notify-send", "-a", "Screen recording", "Recording stopped", "Length " + length]);
    }

    Process {
        id: look
        // one line per recorder process: name, seconds running, command line
        command: ["ps", "-C", root.recorderList, "-o", "comm=,etimes=,args="]
        stdout: StdioCollector {
            onStreamFinished: {
                let found = null;
                for (const raw of text.split("\n")) {
                    const m = raw.trim().match(/^(\S+)\s+(\d+)\s*(.*)$/);
                    if (!m)
                        continue;
                    // a replay buffer (gpu-screen-recorder -r <seconds>) is always running in
                    // the background and is not a recording
                    if (/(^|\s)-r(\s|$)/.test(m[3]) && m[1].indexOf("gpu-screen-r") === 0)
                        continue;
                    found = m;
                    break;
                }
                if (found)
                    root._seen(found[1], parseInt(found[2]) || 0);
                else
                    root._gone();
            }
        }
    }

    Timer {
        interval: 2000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: {
            if (!look.running)
                look.running = true;
        }
    }

    Timer {
        interval: 1000
        running: root.active
        repeat: true
        onTriggered: root.tick++
    }
}
