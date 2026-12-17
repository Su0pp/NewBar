pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import Quickshell.Wayland

// Which compositor the shell runs under, and the few things it needs from one:
// workspaces, the focused monitor, the window in view, switching workspace.
// Hyprland is read through Quickshell's own module; niri, which Quickshell has no
// module for, through `niri msg --json` (a event stream says when something
// changed, then the state is asked for again).
Singleton {
    id: root

    readonly property bool isNiri: (Quickshell.env("NIRI_SOCKET") || "") !== ""
    readonly property bool isHyprland: !root.isNiri

    // ---- niri's state, as niri reports it -------------------------------------
    property var niriWorkspaces: []
    property var niriWindows: []
    property string niriOutput: ""

    // the monitor that has the focus, as an object with a `name`, or null
    readonly property var focusedMonitor: root.isNiri ? (root.niriOutput !== "" ? {
            name: root.niriOutput
        } : null) : Hyprland.focusedMonitor

    // Every regular workspace as { id, monitor, active, occupied }. `id` is the
    // number shown and used for switching (niri numbers its workspaces per monitor);
    // `active` means in view on its monitor; `occupied` that it has windows.
    readonly property var workspaces: {
        const out = [];
        if (root.isNiri) {
            for (const ws of root.niriWorkspaces) {
                out.push({
                    id: ws.idx,
                    monitor: ws.output || "",
                    active: !!ws.is_active,
                    occupied: root.niriWindows.some(w => w.workspace_id === ws.id)
                });
            }
        } else {
            for (const ws of Hyprland.workspaces.values) {
                // special workspaces have negative ids
                if (ws.id <= 0)
                    continue;
                out.push({
                    id: ws.id,
                    monitor: ws.monitor ? ws.monitor.name : "",
                    active: ws.active,
                    occupied: ws.toplevels ? ws.toplevels.values.length > 0 : false
                });
            }
        }
        return out;
    }

    // niri only: the window in view on a monitor, as { title, appId }, or null.
    // (Hyprland's is worked out in ActiveWindow, which has more to go on there.)
    function niriWindowFor(monitorName) {
        const ws = root.niriWorkspaces.find(w => w.output === monitorName && w.is_active);
        if (!ws)
            return null;
        const here = root.niriWindows.filter(w => w.workspace_id === ws.id);
        const win = here.find(w => w.id === ws.active_window_id) || here.find(w => w.is_focused) || here[0];
        return win ? {
            title: win.title || "",
            appId: win.app_id || ""
        } : null;
    }

    // Every open window as { key, title, appId, workspace, monitor, focused, id, toplevel }, the
    // most recently used first. `toplevel` is the Wayland handle the window preview is captured
    // from (null when it can't be matched). Read when the overview opens, not kept live.
    function windowList() {
        const out = [];
        if (root.isNiri) {
            const tops = ToplevelManager.toplevels.values;
            for (const w of root.niriWindows) {
                const ws = root.niriWorkspaces.find(x => x.id === w.workspace_id);
                const ts = w.focus_timestamp ? Number(w.focus_timestamp.secs || 0) * 1e9 + Number(w.focus_timestamp.nanos || 0) : 0;
                out.push({
                    key: "n" + w.id,
                    id: w.id,
                    title: w.title || "",
                    appId: w.app_id || "",
                    workspace: ws ? ws.idx : 0,
                    monitor: ws ? (ws.output || "") : "",
                    focused: !!w.is_focused,
                    order: w.is_focused ? Infinity : ts,
                    aspect: w.layout && w.layout.window_size && w.layout.window_size[1] > 0 ? w.layout.window_size[0] / w.layout.window_size[1] : 1.6,
                    toplevel: tops.find(t => t.title === (w.title || "") && t.appId === (w.app_id || "")) || null
                });
            }
            out.sort((a, b) => b.order - a.order);
        } else {
            for (const t of Hyprland.toplevels.values) {
                const o = t.lastIpcObject || {};
                // where it sits on its monitor, as fractions of the monitor (for workspace pictures)
                const m = t.monitor && t.monitor.lastIpcObject ? t.monitor.lastIpcObject : null;
                let rel = null;
                if (m && o.at && o.size && m.width > 0 && m.height > 0) {
                    const mw = m.width / (m.scale || 1);
                    const mh = m.height / (m.scale || 1);
                    rel = {
                        x: (o.at[0] - m.x) / mw,
                        y: (o.at[1] - m.y) / mh,
                        w: o.size[0] / mw,
                        h: o.size[1] / mh,
                        aspect: mw / mh
                    };
                }
                const wl = t.wayland || null;
                const wsId = t.workspace ? t.workspace.id : (o.workspace ? o.workspace.id : 0);
                // special workspaces (scratchpads) have negative ids
                if (wsId <= 0)
                    continue;
                out.push({
                    key: String(t.address),
                    id: t.address,
                    title: t.title || (wl ? wl.title : "") || "",
                    appId: o.class || (wl ? wl.appId : "") || "",
                    workspace: wsId,
                    monitor: t.monitor ? t.monitor.name : "",
                    focused: !!t.activated,
                    order: o.focusHistoryID !== undefined ? o.focusHistoryID : 999,
                    aspect: o.size && o.size[1] > 0 ? o.size[0] / o.size[1] : 1.6,
                    rel: rel,
                    // where it is in the compositor's coordinates, and whether it is on screen now
                    // (the capture overlay's window mode)
                    geo: o.at && o.size ? {
                        x: o.at[0],
                        y: o.at[1],
                        w: o.size[0],
                        h: o.size[1]
                    } : null,
                    // the monitor's live active workspace (its cached JSON is only as old as the last refresh)
                    onScreen: !!(t.monitor && t.monitor.activeWorkspace && t.monitor.activeWorkspace.id === wsId) && !o.hidden && o.mapped !== false,
                    fullscreen: !!o.fullscreen,
                    floating: !!o.floating,
                    toplevel: wl
                });
            }
            out.sort((a, b) => a.order - b.order);
        }
        return out;
    }

    // bring a window from windowList() to the front, switching workspace if needed
    function focusWindow(w) {
        if (!w)
            return;
        if (root.isNiri) {
            Quickshell.execDetached(["niri", "msg", "action", "focus-window", "--id", String(w.id)]);
            return;
        }
        // go to its workspace first, then give it the focus
        Hyprland.dispatch("hl.dsp.focus({workspace=" + w.workspace + "})");
        if (w.toplevel)
            w.toplevel.activate();
    }

    // close a window from windowList()
    function closeWindow(w) {
        if (!w)
            return;
        if (root.isNiri)
            Quickshell.execDetached(["niri", "msg", "action", "close-window", "--id", String(w.id)]);
        else if (w.toplevel)
            w.toplevel.close();
    }

    // move a window from windowList() to a workspace { id, monitor } without following it
    function moveWindow(w, sp) {
        if (!w || !sp)
            return;
        if (root.isNiri)
            Quickshell.execDetached(["niri", "msg", "action", "move-window-to-workspace", "--window-id", String(w.id), "--focus", "false", String(sp.id)]);
        else
            Hyprland.dispatch("hl.dsp.window.move({ window = \"address:0x" + w.id + "\", workspace = " + sp.id + ", follow = false })");
    }

    // switch to workspace `id` of a monitor
    function focusWorkspace(monitorName, id) {
        if (root.isNiri) {
            const sameMonitor = root.niriOutput === monitorName;
            const script = (sameMonitor ? "" : "niri msg action focus-monitor \"$1\"; ") + "niri msg action focus-workspace \"$2\"";
            Quickshell.execDetached(["sh", "-c", script, "sh", monitorName, String(id)]);
        } else {
            Hyprland.dispatch("hl.dsp.focus({workspace=" + id + "})");
        }
    }

    // previous (-1) or next (+1) workspace
    function stepWorkspace(direction) {
        if (root.isNiri)
            Quickshell.execDetached(["niri", "msg", "action", direction < 0 ? "focus-workspace-up" : "focus-workspace-down"]);
        else
            // Hyprland evaluates dispatch strings as Lua; "e-1" / "e+1" is the
            // relative selector (previous / next existing workspace)
            Hyprland.dispatch("hl.dsp.focus({workspace=\"" + (direction < 0 ? "e-1" : "e+1") + "\"})");
    }

    // ---- niri: events, then ask again --------------------------------------------
    Process {
        running: root.isNiri
        command: ["niri", "msg", "--json", "event-stream"]
        stdout: SplitParser {
            onRead: line => root._changed()
        }
    }

    property bool _again: false

    function _changed() {
        // many events arrive together (a window opening is several): ask once
        debounce.restart();
    }

    Timer {
        id: debounce
        interval: 60
        onTriggered: {
            if (query.running)
                root._again = true;
            else
                query.running = true;
        }
    }

    Process {
        id: query
        running: root.isNiri
        command: ["sh", "-c", "printf 'W%s\\n' \"$(niri msg --json workspaces)\"; printf 'O%s\\n' \"$(niri msg --json windows)\"; printf 'F%s\\n' \"$(niri msg --json focused-output)\""]
        stdout: StdioCollector {
            onStreamFinished: {
                for (const line of text.split("\n")) {
                    const tag = line.charAt(0);
                    let data;
                    try {
                        data = JSON.parse(line.slice(1));
                    } catch (e) {
                        continue;
                    }
                    if (tag === "W" && Array.isArray(data))
                        root.niriWorkspaces = data;
                    else if (tag === "O" && Array.isArray(data))
                        root.niriWindows = data;
                    else if (tag === "F")
                        root.niriOutput = data && data.name ? data.name : "";
                }
            }
        }
        onExited: {
            if (root._again) {
                root._again = false;
                query.running = true;
            }
        }
    }
}
