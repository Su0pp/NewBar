pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// The numbers worth changing, in one place. `defs` lists them with their default;
// whatever is changed (from the launcher's :settings, or by editing the file by
// hand) is kept in settings.json next to the other state files and wins over the
// default. Deleting that file, or a row's reset button, goes back to the default.
// Colours, shapes and animation times are not here; they live in Theme.
Singleton {
    id: root

    readonly property var defs: [
        {
            key: "launcherScrollSpeed",
            label: "Scroll speed",
            desc: "How far one mouse-wheel notch scrolls the launcher",
            def: 1,
            min: 0.25,
            max: 4,
            step: 0.25,
            unit: "×"
        },
        {
            key: "launcherScrollGlide",
            label: "Scroll smoothing",
            desc: "How long the list glides to where it is scrolling (0 = jump)",
            def: 220,
            min: 0,
            max: 600,
            step: 20,
            unit: "ms"
        },
        {
            key: "autoLockMinutes",
            label: "Auto-lock",
            desc: "Lock the screen after this long without input (0 = never). Video playback keeps it awake",
            def: 10,
            min: 0,
            max: 120,
            step: 1,
            unit: "min"
        },
        {
            key: "autoLockRespectsVideo",
            label: "Video prevents auto-lock",
            desc: "1: a video that holds the screen awake stops the lock. 0: lock regardless",
            def: 1,
            min: 0,
            max: 1,
            step: 1,
            unit: ""
        },
        {
            key: "nightAuto",
            label: "Night mode at sunset",
            desc: "1: night mode turns on at sunset and off at sunrise. Toggling it by hand lasts until the next change",
            def: 1,
            min: 0,
            max: 1,
            step: 1,
            unit: ""
        },
        {
            key: "latitude",
            label: "Latitude",
            desc: "Where you are, for sunrise and sunset (north is positive). Default: Helsinki",
            def: 60.17,
            min: -90,
            max: 90,
            step: 0.5,
            unit: "°"
        },
        {
            key: "longitude",
            label: "Longitude",
            desc: "East is positive (west is negative)",
            def: 24.94,
            min: -180,
            max: 180,
            step: 0.5,
            unit: "°"
        },
        {
            key: "clipboardMaxEntries",
            label: "Clipboard history size",
            desc: "Copies kept, pictures included. Lowering it trims the history on the next copy",
            def: 1000,
            min: 50,
            max: 5000,
            step: 50,
            unit: ""
        },
        {
            key: "clipboardMaxImages",
            label: "Clipboard pictures kept",
            desc: "How many of those can be pictures; they take the most disk space",
            def: 250,
            min: 0,
            max: 1000,
            step: 25,
            unit: ""
        },
        {
            key: "clipboardMaxLength",
            label: "Longest text recorded",
            desc: "Longer copies are not added to the history",
            def: 20000,
            min: 1000,
            max: 200000,
            step: 1000,
            unit: "chars"
        },
        {
            key: "notificationSeconds",
            label: "Notification time",
            desc: "How long a toast stays unless the app names its own time",
            def: 6,
            min: 2,
            max: 30,
            step: 1,
            unit: "s"
        },
        {
            key: "lyricsInBar",
            label: "Lyrics in the bar",
            desc: "1: the bar's player shows the lyric line being sung (Kaiku, timed lyrics) instead of the song name. 0: always the song name",
            def: 1,
            min: 0,
            max: 1,
            step: 1,
            unit: ""
        },
        {
            key: "lyricsInPlayers",
            label: "Lyrics in the player cards",
            desc: "1: the control center player shows the lyric line being sung under the song name (the lock screen player has its own lyrics area)",
            def: 1,
            min: 0,
            max: 1,
            step: 1,
            unit: ""
        },
        {
            key: "lockLyrics",
            label: "Lyrics on the lock screen",
            desc: "1: the player on the lock screen shows the lyrics, the line being sung large with the lines around it (Kaiku, timed lyrics). 0: no lyrics",
            def: 1,
            min: 0,
            max: 1,
            step: 1,
            unit: ""
        },
        {
            key: "playerTint",
            label: "Players: cover colours",
            desc: "1: the control center player and the media panel take their colours (highlight, buttons, background) from the cover of the song. 0: the theme colours",
            def: 1,
            min: 0,
            max: 1,
            step: 1,
            unit: ""
        },
        {
            key: "lockPlayerTint",
            label: "Lock screen player: cover colours",
            desc: "1: the player on the lock screen takes its colours (highlight, buttons, background) from the cover of the song. 0: the theme colours",
            def: 1,
            min: 0,
            max: 1,
            step: 1,
            unit: ""
        },
        {
            key: "overviewMonitorOnly",
            label: "Overview: current monitor only",
            desc: "1: the overview opens showing only the windows and workspaces of the monitor it opens on (M switches while it is open). 0: everything",
            def: 0,
            min: 0,
            max: 1,
            step: 1,
            unit: ""
        },
        {
            key: "overviewThumbnails",
            label: "Overview: workspace thumbnails",
            desc: "1: the workspace strip shows a picture of each workspace. 0: simple blocks, one per window",
            def: 1,
            min: 0,
            max: 1,
            step: 1,
            unit: ""
        },
        {
            key: "overviewCardWidth",
            label: "Overview: window size",
            desc: "Width of a window in the overview, as a percentage of the screen width",
            def: 22,
            min: 12,
            max: 40,
            step: 2,
            unit: "%"
        },
        {
            key: "captureDelay",
            label: "Capture: delay",
            desc: "Seconds to wait before a screenshot or recording starts, after picking what to capture (0 = at once)",
            def: 0,
            min: 0,
            max: 30,
            step: 1,
            unit: "s"
        },
        {
            key: "captureCopy",
            label: "Capture: copy screenshots",
            desc: "1: a screenshot is also copied to the clipboard",
            def: 1,
            min: 0,
            max: 1,
            step: 1,
            unit: ""
        },
        {
            key: "captureSave",
            label: "Capture: save screenshots",
            desc: "1: a screenshot is saved in Pictures/Screenshots (if both this and copying are off it is only copied)",
            def: 1,
            min: 0,
            max: 1,
            step: 1,
            unit: ""
        },
        {
            key: "captureRecorder",
            label: "Capture: recorder",
            desc: "Which program records the screen: 0 the first installed one, 1 wf-recorder, 2 wl-screenrec, 3 gpu-screen-recorder (the Flatpak one if it is installed)",
            def: 0,
            min: 0,
            max: 3,
            step: 1,
            unit: ""
        },
        {
            key: "captureAudioDesktop",
            label: "Capture: record desktop audio",
            desc: "1: recordings include the sound the computer plays",
            def: 0,
            min: 0,
            max: 1,
            step: 1,
            unit: ""
        },
        {
            key: "captureAudioMic",
            label: "Capture: record the microphone",
            desc: "1: recordings include the microphone",
            def: 0,
            min: 0,
            max: 1,
            step: 1,
            unit: ""
        },
        {
            key: "captureGsrPortal",
            label: "Capture: gpu-screen-recorder uses the screen-share portal",
            desc: "Flatpak build only. 0: it records the monitor picked in the capture overlay directly. 1: it asks the screen-share portal what to record (its dialog; use this if 0 fails)",
            def: 0,
            min: 0,
            max: 1,
            step: 1,
            unit: ""
        },
        {
            key: "captureCursor",
            label: "Capture: include the mouse pointer",
            desc: "1: screenshots show the mouse pointer",
            def: 0,
            min: 0,
            max: 1,
            step: 1,
            unit: ""
        },
        {
            key: "screenshotSeconds",
            label: "Screenshot card time",
            desc: "How long the \"Screenshot copied\" card stays",
            def: 5,
            min: 1,
            max: 15,
            step: 1,
            unit: "s"
        }
    ]

    // what has been changed from the defaults: key -> value
    property var overrides: ({})
    // true once the settings file has been read (or turned out not to exist)
    property bool loaded: false

    function find(key) {
        return root.defs.find(d => d.key === key);
    }

    function get(key) {
        if (key in root.overrides)
            return root.overrides[key];
        const d = root.find(key);
        return d ? d.def : 0;
    }

    // keeps the value inside its limits; a value equal to the default is not stored
    function set(key, value) {
        const d = root.find(key);
        const n = Number(value);
        if (!d || !isFinite(n))
            return;
        const v = Number(Math.max(d.min, Math.min(d.max, n)).toFixed(3));
        const o = Object.assign({}, root.overrides);
        if (v === d.def)
            delete o[key];
        else
            o[key] = v;
        root.overrides = o;
        root.save();
    }

    function nudge(key, direction) {
        const d = root.find(key);
        if (d)
            root.set(key, root.get(key) + direction * d.step);
    }

    function reset(key) {
        const o = Object.assign({}, root.overrides);
        delete o[key];
        root.overrides = o;
        root.save();
    }

    function isChanged(key) {
        return key in root.overrides;
    }

    // a value as shown: no needless decimals
    function show(key) {
        return String(Number(Number(root.get(key)).toFixed(2)));
    }

    // ---- the values everything else reads ---------------------------------------
    readonly property real launcherScrollSpeed: root.get("launcherScrollSpeed")
    readonly property int launcherScrollGlide: root.get("launcherScrollGlide")
    readonly property int autoLockMinutes: root.get("autoLockMinutes")
    readonly property int autoLockRespectsVideo: root.get("autoLockRespectsVideo")
    readonly property int nightAuto: root.get("nightAuto")
    readonly property real latitude: root.get("latitude")
    readonly property real longitude: root.get("longitude")
    readonly property int clipboardMaxEntries: root.get("clipboardMaxEntries")
    readonly property int clipboardMaxImages: root.get("clipboardMaxImages")
    readonly property int clipboardMaxLength: root.get("clipboardMaxLength")
    readonly property int notificationSeconds: root.get("notificationSeconds")
    readonly property int screenshotSeconds: root.get("screenshotSeconds")
    readonly property int captureDelay: root.get("captureDelay")
    readonly property int captureCopy: root.get("captureCopy")
    readonly property int captureSave: root.get("captureSave")
    readonly property int captureCursor: root.get("captureCursor")
    readonly property int captureAudioDesktop: root.get("captureAudioDesktop")
    readonly property int captureAudioMic: root.get("captureAudioMic")
    readonly property int captureGsrPortal: root.get("captureGsrPortal")
    readonly property int captureRecorder: root.get("captureRecorder")
    readonly property int lyricsInBar: root.get("lyricsInBar")
    readonly property int lyricsInPlayers: root.get("lyricsInPlayers")
    readonly property int lockLyrics: root.get("lockLyrics")
    readonly property int lockPlayerTint: root.get("lockPlayerTint")
    readonly property int playerTint: root.get("playerTint")
    readonly property int overviewMonitorOnly: root.get("overviewMonitorOnly")
    readonly property int overviewThumbnails: root.get("overviewThumbnails")
    readonly property int overviewCardWidth: root.get("overviewCardWidth")

    // ---- keeping them ---------------------------------------------------------------
    readonly property string file: (Quickshell.env("XDG_STATE_HOME") || ((Quickshell.env("HOME") || "") + "/.local/state")) + "/newbar/settings.json"
    property bool _again: false

    function save() {
        if (writer.running) {
            root._again = true;
            return;
        }
        writer.command = ["sh", "-c", "mkdir -p \"$(dirname \"$1\")\" && printf '%s' \"$2\" > \"$1\"", "sh", root.file, JSON.stringify(root.overrides)];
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
                    const o = {};
                    // only known settings, inside their limits
                    for (const def of root.defs)
                        if (typeof d[def.key] === "number" && isFinite(d[def.key]))
                            o[def.key] = Math.max(def.min, Math.min(def.max, d[def.key]));
                    root.overrides = o;
                } catch (e) {
                    // nothing saved yet
                }
                root.loaded = true;
            }
        }
    }
}
