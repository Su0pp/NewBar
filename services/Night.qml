pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// Night mode: a warm screen tint. It runs as long as night mode is on and ends
// when switched off. On Hyprland that is hyprsunset. hyprsunset needs Hyprland's own
// colour protocol, so elsewhere (niri) gammastep or wlsunset is used, whichever is
// installed, with hyprsunset as the last try.
Singleton {
    id: root

    property bool on: false
    // colour temperature in kelvin; lower is warmer
    property int temperature: 4000
    readonly property var command: Compositor.isNiri ? ["sh", "-c", "t=\"$1\"; if command -v gammastep >/dev/null 2>&1; then exec gammastep -O \"$t\"; elif command -v wlsunset >/dev/null 2>&1; then exec wlsunset -t \"$t\" -T \"$t\" -S 06:00 -s 18:00; else exec hyprsunset -t \"$t\"; fi", "sh", String(root.temperature)] : ["hyprsunset", "-t", String(root.temperature)]

    function toggle() {
        root.on = !root.on;
    }

    // nothing to do: asking for Night is what starts the sunrise/sunset following
    function start() {
    }

    // At sunset night mode turns on, at sunrise off (Config: Night mode at sunset,
    // and the latitude and longitude it works from). Only the moment of change acts,
    // so toggling by hand holds until the next sunrise or sunset.
    function follow() {
        if (Config.loaded && Config.nightAuto > 0)
            root.on = Sun.isNight;
    }

    Connections {
        target: Sun

        function onIsNightChanged() {
            root.follow();
        }
    }

    Connections {
        target: Config

        // once the settings are read, and when the feature is switched on
        function onLoadedChanged() {
            root.follow();
        }
        function onNightAutoChanged() {
            root.follow();
        }
    }

    Process {
        command: root.command
        running: root.on
        // however it ended (a crash, a missing binary, something else stopping it),
        // the tint is gone, so the tile has to show off
        onExited: code => {
            console.log("NewBar night: hyprsunset ended with code " + code + (root.on ? ", tile switched off" : ""));
            if (root.on)
                root.on = false;
        }
    }
}
