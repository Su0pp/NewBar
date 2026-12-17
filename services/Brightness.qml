pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// Screen brightness through brightnessctl (laptop panels). If there is no
// backlight device, `available` stays false and the hub hides the slider.
Singleton {
    id: root

    // 0..1
    property real value: 0
    property bool available: false

    // never go fully black: at 0% the screen would be unreadable
    readonly property real minimum: 0.01

    // read the real value (the hub does this when it opens)
    function refresh() {
        if (!reader.running)
            reader.running = true;
    }

    // set it; calls during a drag are collapsed so brightnessctl is not spawned 60 times a second
    function set(v) {
        root.value = Math.max(root.minimum, Math.min(1, v));
        if (!throttle.running)
            throttle.start();
    }

    function change(delta) {
        root.set(root.value + delta);
    }

    // "intel_backlight,backlight,12345,73%,19393"
    Process {
        id: reader
        command: ["brightnessctl", "-m", "-c", "backlight", "info"]
        stdout: StdioCollector {
            onStreamFinished: {
                const parts = text.trim().split(",");
                const pct = parts.length >= 4 ? parseInt(parts[3]) : NaN;
                if (!isNaN(pct)) {
                    root.available = true;
                    root.value = pct / 100;
                } else {
                    root.available = false;
                }
            }
        }
        onExited: code => {
            if (code !== 0)
                root.available = false;
        }
    }

    Process {
        id: setter
    }

    Timer {
        id: throttle
        interval: 60
        onTriggered: {
            if (setter.running) {
                // still busy with the previous value; try again shortly
                throttle.start();
                return;
            }
            setter.command = ["brightnessctl", "-c", "backlight", "set", Math.round(root.value * 100) + "%"];
            setter.running = true;
        }
    }

    Component.onCompleted: root.refresh()
}
