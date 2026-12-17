pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// Who is logged in and for how long the machine has been up (for the hub banner).
Singleton {
    id: root

    readonly property string user: Quickshell.env("USER") || "user"
    // "up 8 hours, 29 minutes"
    property string uptime: ""

    function plural(n, word) {
        return n + " " + word + (n === 1 ? "" : "s");
    }

    function format(totalSeconds) {
        const mins = Math.floor(totalSeconds / 60);
        const d = Math.floor(mins / 1440);
        const h = Math.floor((mins % 1440) / 60);
        const m = mins % 60;
        const parts = [];
        if (d > 0)
            parts.push(root.plural(d, "day"));
        if (h > 0)
            parts.push(root.plural(h, "hour"));
        if (m > 0 || parts.length === 0)
            parts.push(root.plural(m, "minute"));
        return "up " + parts.join(", ");
    }

    // the kernel's own counter: "12345.67 54321.00"
    Process {
        id: reader
        command: ["cat", "/proc/uptime"]
        stdout: StdioCollector {
            onStreamFinished: {
                const secs = parseFloat(text.split(" ")[0]);
                if (!isNaN(secs))
                    root.uptime = root.format(secs);
            }
        }
    }

    Timer {
        interval: 60000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: reader.running = true
    }
}
