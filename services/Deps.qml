pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// Checks once at start-up which of the programs the shell leans on are installed,
// so a missing one is a clear message instead of something that silently does
// nothing. Missing ones are listed in the shell's log (and in `missing`).
Singleton {
    id: root

    // program -> what stops working without it
    readonly property var wanted: Object.assign({
        "wl-copy": "copying results and clipboard entries",
        "wl-paste": "clipboard history (install wl-clipboard)",
        "hyprpaper": "wallpapers",
        "nmcli": "network tile and Wi-Fi page",
        "brightnessctl": "brightness slider and OSD",
        "cava": "audio visualiser in the media player",
        "kaiku": "lyrics next to the media panel (only if you use Kaiku)",
        "notify-send": "nothing here; only needed by programs that send notifications"
    }, Compositor.isNiri ? {
        "niri": "workspaces, active window, log out",
        "gammastep": "night mode (or install wlsunset instead)"
    } : {
        "hyprctl": "workspaces, wallpapers, monitors",
        "hyprsunset": "night mode tile"
    })

    property var missing: []
    property bool checked: false

    // nothing to do: asking for Deps is what starts the check
    function check() {
    }

    function has(program) {
        return !root.checked || root.missing.indexOf(program) === -1;
    }

    Process {
        running: true
        command: ["sh", "-c", "for t in \"$@\"; do command -v \"$t\" >/dev/null 2>&1 || echo \"$t\"; done", "sh"].concat(Object.keys(root.wanted))
        stdout: StdioCollector {
            onStreamFinished: {
                root.missing = text.split("\n").filter(l => l !== "");
                root.checked = true;
                for (const m of root.missing)
                    console.warn("NewBar: '" + m + "' is not installed, so these will not work: " + root.wanted[m]);
            }
        }
    }
}
