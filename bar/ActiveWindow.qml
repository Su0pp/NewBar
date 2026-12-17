import QtQuick
import Quickshell
import Quickshell.Hyprland
import qs
import qs.services

// The window in focus on this monitor: app icon, app name and window title,
// like "Zen Browser - Claude". Fades away when the workspace in view is empty.
//
// How the app id, desktop entry and icon are looked up (wayland toplevel ->
// DesktopEntries.heuristicLookup -> Quickshell.iconPath) follows what Lucid's
// ActiveWindow.qml does (MIT, Sn3akyy1/lucid); the rest is written fresh.
BarPill {
    id: root

    // the screen of the bar this pill sits on
    property var hostScreen: null
    // the title is cut off with an ellipsis past this
    property int maxTitleWidth: 240

    readonly property var monitor: root.hostScreen ? (Hyprland.monitors.values.find(m => m.name === root.hostScreen.name) || null) : null

    // the regular workspace showing on this monitor right now
    readonly property var viewWs: {
        const mon = root.monitor;
        if (!mon)
            return null;
        for (const ws of Hyprland.workspaces.values) {
            if (ws.id > 0 && ws.active && ws.monitor && ws.monitor.name === mon.name)
                return ws;
        }
        return null;
    }

    // Hyprland's focused window, when it is on this monitor's workspace in view.
    // (On an empty workspace Hyprland keeps reporting the last window, hence the check.)
    readonly property var focused: {
        const t = Hyprland.activeToplevel;
        return t && root.viewWs && t.workspace === root.viewWs ? t : null;
    }

    // With two monitors the focus lives on one of them, so each bar remembers
    // the last window that was focused on its own monitor.
    property var last: null
    onFocusedChanged: {
        if (root.focused)
            root.last = root.focused;
    }

    // best guess for a workspace nothing has focused yet (shell just started, or
    // you switched to a workspace on the other monitor): the most recently focused window there
    readonly property var fallback: {
        const ws = root.viewWs;
        if (!ws || !ws.toplevels)
            return null;
        let best = null;
        let bestRank = 1e9;
        for (const t of ws.toplevels.values) {
            if (!t)
                continue;
            const rank = t.lastIpcObject && t.lastIpcObject.focusHistoryID !== undefined ? t.lastIpcObject.focusHistoryID : 1e8;
            if (rank < bestRank) {
                best = t;
                bestRank = rank;
            }
        }
        return best;
    }

    // niri: the window in view on this monitor, from the compositor layer
    readonly property var niriActive: Compositor.isNiri && root.hostScreen ? Compositor.niriWindowFor(root.hostScreen.name) : null

    readonly property var active: {
        if (Compositor.isNiri)
            return root.niriActive;
        if (root.focused)
            return root.focused;
        if (root.last && root.viewWs && root.last.workspace === root.viewWs)
            return root.last;
        return root.fallback;
    }

    readonly property string appClass: root.active ? String(root.active.appId || (root.active.wayland && root.active.wayland.appId) || (root.active.lastIpcObject && root.active.lastIpcObject.class) || "") : ""
    readonly property var entry: root.appClass !== "" ? DesktopEntries.heuristicLookup(root.appClass) : null
    readonly property string appName: root.entry && root.entry.name ? root.entry.name : root.prettify(root.appClass)
    readonly property string rawTitle: root.active ? String(root.active.title || "") : ""
    // the title as shown: without the app's name stuck on the end
    readonly property string title: root.stripApp(root.rawTitle)
    readonly property string iconSource: Quickshell.iconPath(root.entry && root.entry.icon ? root.entry.icon : (root.appClass !== "" ? root.appClass.toLowerCase() : "application-x-executable"), "application-x-executable")

    // "org.gnome.Nautilus" -> "Nautilus", "some-app" -> "Some App"
    function prettify(c) {
        if (c === "")
            return "";
        const seg = c.split(".").pop().replace(/[-_]+/g, " ");
        return seg === seg.toLowerCase() ? seg.replace(/\b\w/g, ch => ch.toUpperCase()) : seg;
    }

    function escapeRe(s) {
        return s.replace(/[.*+?^${}()|[\]\\]/g, "\\$&");
    }

    // Browsers and many apps add their own name to every title ("Page - Claude -
    // Zen Browser"). The name is already shown beside the icon, so cut it off the
    // end. Only a name set off by a dash, bar or dot is cut, so a title that merely
    // ends in the same word is left alone.
    function stripApp(t) {
        if (t === "")
            return t;
        const names = [root.appName, root.prettify(root.appClass)];
        for (const n of names) {
            if (n === "")
                continue;
            const cut = t.replace(new RegExp("\\s+[-\u2013\u2014|\u00b7\u2022]\\s+" + root.escapeRe(n) + "\\s*$", "i"), "");
            if (cut !== t && cut !== "")
                return cut;
        }
        return t;
    }

    // the pill follows the box below, which animates without overshoot
    animateWidth: false
    padding: 14

    opacity: root.active ? 1 : 0
    visible: opacity > 0.01

    Behavior on opacity {
        NumberAnimation {
            duration: Theme.durMedium
            easing.type: Theme.easeEffects
        }
    }

    Item {
        id: box
        anchors.verticalCenter: parent.verticalCenter
        height: 28
        clip: true
        width: row.implicitWidth

        // window titles change all the time (browser tabs), so this is a plain
        // ease, not the springy one
        Behavior on width {
            NumberAnimation {
                duration: Theme.durMedium
                easing.type: Theme.easeEffects
            }
        }

        Row {
            id: row
            anchors.verticalCenter: parent.verticalCenter
            spacing: 8

            Image {
                anchors.verticalCenter: parent.verticalCenter
                width: 20
                height: 20
                source: root.iconSource
                sourceSize: Qt.size(40, 40)
                fillMode: Image.PreserveAspectFit
                smooth: true
            }

            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: root.appName
                color: Theme.cOnSurface
                font.family: Theme.fontText
                font.weight: Theme.weightText
                font.pixelSize: Theme.textMd
            }

            // no separator or title when the window has none, or when it only repeats the app name
            Text {
                anchors.verticalCenter: parent.verticalCenter
                visible: root.title !== "" && root.title !== root.appName
                text: "-"
                color: Theme.outline
                font.family: Theme.fontText
                font.weight: Theme.weightText
                font.pixelSize: Theme.textMd
            }

            Text {
                anchors.verticalCenter: parent.verticalCenter
                visible: root.title !== "" && root.title !== root.appName
                width: Math.min(implicitWidth, root.maxTitleWidth)
                text: root.title
                color: Theme.cOnSurfaceVariant
                font.family: Theme.fontText
                font.weight: Theme.weightText
                font.pixelSize: Theme.textMd
                elide: Text.ElideRight
            }
        }
    }
}
