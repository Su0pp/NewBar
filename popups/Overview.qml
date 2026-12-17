import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import Quickshell.Wayland
import qs
import qs.services

// Window overview, in place of a separate window switcher. A strip of workspaces along
// the top ("All workspaces" first), and the windows of the chosen one in a row below
// with live previews, the selected one in the middle with its title under it.
//   arrows / Tab     move through the windows (a grid)
//   Ctrl+↑ ↓, PgUp/Dn  pick the workspace (or all of them)
//   type             search the windows by title or app
//   Enter / click    bring the window to the front
//   Delete, Ctrl+W, the × on the window, or middle click: close it
//   drag a window onto a workspace in the strip to move it there
//   Esc              clears the search, then closes; so does a click outside
// Open it with `qs -c NewBar ipc call overview toggle`; `cycle` opens it, or steps to
// the next window when it is already open (for an Alt+Tab keybind).
PanelWindow {
    id: win

    readonly property bool shown: Popups.active === "overview"
    property var target: Quickshell.screens[0]

    // read when it opens
    property var windows: []
    property var allSpaces: []
    // only this monitor's windows and workspaces (Ctrl+M, or the chip beside the search bar)
    property bool monitorOnly: false
    readonly property string monitorName: win.target ? win.target.name : ""
    readonly property var pool: win.monitorOnly ? win.windows.filter(w => w.monitor === win.monitorName) : win.windows
    readonly property var spaces: win.monitorOnly ? win.allSpaces.filter(s => s.monitor === win.monitorName) : win.allSpaces
    // 0: all workspaces, n: spaces[n - 1]
    property int spaceIndex: 0
    property int index: 0

    readonly property var space: win.spaceIndex > 0 ? win.spaces[win.spaceIndex - 1] : null
    readonly property string query: search.text.trim().toLowerCase()
    readonly property var visibleWindows: win.pool.filter(w => (!win.space || win.onSpace(w, win.space)) && (win.query === "" || (w.title + " " + w.appId).toLowerCase().indexOf(win.query) !== -1))

    // dragging a window to move it: which one, where the pointer is, which workspace tile it is over
    property var dragWin: null
    property real dragX: 0
    property real dragY: 0
    property int dropSpace: -1
    readonly property var current: win.index >= 0 && win.index < win.visibleWindows.length ? win.visibleWindows[win.index] : null

    // the windows as a grid that fills the room between the workspace strip and the search
    // bar: as many columns as give the largest windows, never larger than the setting
    readonly property real gridGap: 24
    readonly property real titleH: 44
    readonly property real areaW: (win.target ? win.target.width : 1920) - 160
    readonly property real areaH: (win.target ? win.target.height : 1080) - (Theme.barHeight + Theme.barMargin * 2 + 16 + 126 + 24) - 56 - 52 - 24 - 24
    readonly property var layout: {
        const n = Math.max(1, win.visibleWindows.length);
        const maxW = (win.target ? win.target.width : 1920) * Config.overviewCardWidth / 100;
        let best = {
            cols: 1,
            cw: 0
        };
        for (let c = 1; c <= n; c++) {
            const rows = Math.ceil(n / c);
            const byW = (win.areaW - (c - 1) * win.gridGap) / c;
            const byH = ((win.areaH - (rows - 1) * win.gridGap) / rows - win.titleH) / 0.64;
            const cw = Math.min(byW, byH, maxW);
            if (cw > best.cw + 0.5)
                best = {
                    cols: c,
                    cw: cw
                };
        }
        // too many for the room: windows stay readable and the grid scrolls
        if (best.cw < 220) {
            best = {
                cols: Math.max(1, Math.floor((win.areaW + win.gridGap) / (220 + win.gridGap))),
                cw: 220
            };
        }
        return best;
    }
    readonly property int cols: Math.max(1, Math.min(win.layout.cols, win.visibleWindows.length))
    readonly property real cardW: Math.round(win.layout.cw)
    readonly property real cardH: Math.round(win.cardW * 0.64)

    function onSpace(w, sp) {
        return w.workspace === sp.id && (!Compositor.isNiri || w.monitor === sp.monitor);
    }

    function spaceLabel(sp) {
        let t = "Workspace " + sp.id;
        if (Compositor.isNiri && sp.monitor !== "")
            t += " · " + sp.monitor;
        return t;
    }

    function load() {
        win.windows = Compositor.windowList();
        const sp = Compositor.workspaces.filter(w => w.active || win.windows.some(x => x.workspace === w.id && (!Compositor.isNiri || x.monitor === w.monitor)));
        sp.sort((a, b) => a.id - b.id || (a.monitor < b.monitor ? -1 : 1));
        win.allSpaces = sp;
        win.monitorOnly = Config.overviewMonitorOnly === 1;
        win.spaceIndex = 0;
        // like Alt+Tab: start on the window used before this one
        win.index = win.windows.length > 1 ? 1 : 0;
    }

    function toggleMonitorOnly() {
        win.monitorOnly = !win.monitorOnly;
        win.spaceIndex = 0;
        win.index = 0;
    }

    property int refreshes: 0

    Timer {
        id: refreshTimer
        interval: 150
        repeat: true
        onTriggered: {
            win.refreshes++;
            const fresh = Compositor.windowList();
            const sig = l => JSON.stringify(l.map(w => [w.key, w.workspace, w.monitor, w.rel]));
            // only when something moved, so the previews do not redraw for nothing
            if (win.dragWin === null && sig(fresh) !== sig(win.windows))
                win.windows = fresh;
            if (win.refreshes >= 3 || !win.shown)
                refreshTimer.stop();
        }
    }

    function move(by) {
        const n = win.visibleWindows.length;
        if (n === 0)
            return;
        win.index = (win.index + by + n) % n;
    }

    // one row up or down in the grid
    function moveRow(dir) {
        const n = win.visibleWindows.length;
        if (n === 0)
            return;
        win.index = Math.max(0, Math.min(n - 1, win.index + dir * win.cols));
    }

    function pickSpace(i) {
        win.spaceIndex = Math.max(0, Math.min(win.spaces.length, i));
        win.index = win.spaceIndex === 0 && win.visibleWindows.length > 1 ? 1 : 0;
    }

    // typing searches every workspace; a new search starts from the first match
    onQueryChanged: {
        win.spaceIndex = 0;
        win.index = 0;
    }

    function closeWin(w) {
        if (!w)
            return;
        Compositor.closeWindow(w);
        // gone from the list at once, the compositor catches up a moment later
        win.windows = win.windows.filter(x => x.key !== w.key);
        win.index = Math.max(0, Math.min(win.index, win.visibleWindows.length - 1));
    }

    // the workspace tile (1 and up) under a point of the overview, or -1
    function tileAt(px, py) {
        for (let i = 1; i <= win.spaces.length; i++) {
            const it = stripRepeater.itemAt(i);
            if (!it)
                continue;
            const p = it.mapToItem(content, 0, 0);
            if (px >= p.x && px <= p.x + it.width && py >= p.y && py <= p.y + it.height)
                return i;
        }
        return -1;
    }

    function moveWin(w, spaceIdx) {
        const sp = win.spaces[spaceIdx - 1];
        if (!w || !sp)
            return;
        Compositor.moveWindow(w, sp);
        win.windows = win.windows.map(x => x.key === w.key ? Object.assign({}, x, {
                workspace: sp.id,
                monitor: sp.monitor
            }) : x);
        win.index = Math.max(0, Math.min(win.index, win.visibleWindows.length - 1));
    }

    function activate(w) {
        if (!w)
            return;
        // focus it only once the overview is gone: while its window still exists the
        // compositor gives the focus back to the window you came from when it closes
        win.pendingFocus = w;
        Popups.close("overview");
    }

    property var pendingFocus: null

    onVisibleChanged: {
        if (!win.visible && win.pendingFocus)
            focusLater.restart();
    }

    Timer {
        id: focusLater
        interval: 60
        onTriggered: {
            const w = win.pendingFocus;
            win.pendingFocus = null;
            Compositor.focusWindow(w);
        }
    }

    onShownChanged: {
        if (win.shown) {
            const mon = Compositor.focusedMonitor;
            const s = mon ? Quickshell.screens.find(x => x.name === mon.name) : null;
            win.target = s ? s : Quickshell.screens[0];
            search.text = "";
            win.dragWin = null;
            win.load();
            // Hyprland's window sizes are only as fresh as its last update, which a window
            // that was resized since may not have had: ask again and take what comes back
            if (!Compositor.isNiri) {
                Hyprland.refreshToplevels();
                win.refreshes = 0;
                refreshTimer.restart();
            }
            search.forceActiveFocus();
        }
    }

    IpcHandler {
        target: "overview"

        function toggle(): void {
            Popups.toggle("overview");
        }

        // opens it, or goes to the next window when it is open already
        function cycle(): void {
            if (win.shown)
                win.move(1);
            else
                Popups.open("overview");
        }
    }

    screen: win.target
    visible: win.shown || content.opacity > 0.01
    color: "transparent"

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }
    exclusionMode: ExclusionMode.Ignore

    WlrLayershell.namespace: "overview"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: win.shown ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    Item {
        id: content
        anchors.fill: parent
        opacity: win.shown ? 1 : 0

        Behavior on opacity {
            NumberAnimation {
                duration: Theme.durMedium
                easing.type: Theme.easeEffects
            }
        }

        // the desktop as it was when the overview opened, blurred
        ScreencopyView {
            id: backdrop
            anchors.fill: parent
            captureSource: win.visible ? win.screen : null
            live: false
            paintCursor: false
            visible: false
        }
        MultiEffect {
            anchors.fill: parent
            source: backdrop
            visible: backdrop.hasContent
            blurEnabled: true
            blur: 1.0
            blurMax: 64
            autoPaddingEnabled: false
        }

        // dims the desktop; a click on it closes the overview
        Rectangle {
            anchors.fill: parent
            color: Qt.alpha(Theme.surface, 0.72)
        }

        MouseArea {
            anchors.fill: parent
            onClicked: Popups.close("overview")
        }

        // ---- search: typing anywhere ends up here --------------------------------------
        Rectangle {
            id: searchBar
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 56
            width: 440
            height: 52
            radius: Theme.shapeFull
            color: Theme.surfaceContainerHigh
            border.width: 1
            border.color: search.text !== "" ? Theme.primary : Theme.outlineVariant

            Text {
                anchors.verticalCenter: parent.verticalCenter
                x: 22
                text: "Search windows"
                visible: search.text === ""
                color: Theme.cOnSurfaceVariant
                opacity: 0.7
                font.family: Theme.fontText
                font.pixelSize: 16
            }

            TextInput {
                id: search
                anchors.fill: parent
                anchors.leftMargin: 22
                anchors.rightMargin: 22
                verticalAlignment: TextInput.AlignVCenter
                clip: true
                color: Theme.cOnSurface
                selectionColor: Theme.primary
                selectedTextColor: Theme.cOnPrimary
                font.family: Theme.fontText
                font.pixelSize: 16

                onAccepted: win.activate(win.current)

                Keys.onPressed: event => {
                    const k = event.key;
                    if (k === Qt.Key_Escape) {
                        if (search.text !== "")
                            search.text = "";
                        else
                            Popups.close("overview");
                    } else if (k === Qt.Key_Right || k === Qt.Key_Tab) {
                        win.move(1);
                    } else if (k === Qt.Key_Left || k === Qt.Key_Backtab) {
                        win.move(-1);
                    } else if (k === Qt.Key_Down && (event.modifiers & Qt.ControlModifier) || k === Qt.Key_PageDown) {
                        win.pickSpace(win.spaceIndex + 1);
                    } else if (k === Qt.Key_Up && (event.modifiers & Qt.ControlModifier) || k === Qt.Key_PageUp) {
                        win.pickSpace(win.spaceIndex - 1);
                    } else if (k === Qt.Key_Down) {
                        win.moveRow(1);
                    } else if (k === Qt.Key_Up) {
                        win.moveRow(-1);
                    } else if (k === Qt.Key_M && (event.modifiers & Qt.ControlModifier)) {
                        win.toggleMonitorOnly();
                    } else if ((k === Qt.Key_Delete && search.text === "") || (k === Qt.Key_W && (event.modifiers & Qt.ControlModifier))) {
                        win.closeWin(win.current);
                    } else {
                        return;
                    }
                    event.accepted = true;
                }
            }
        }

        // monitor filter, only when there is more than one monitor
        Rectangle {
            visible: Quickshell.screens.length > 1
            anchors.left: searchBar.right
            anchors.leftMargin: 12
            anchors.verticalCenter: searchBar.verticalCenter
            height: 40
            width: chipText.implicitWidth + 32
            radius: Theme.shapeFull
            color: win.monitorOnly ? Theme.primaryContainer : Theme.surfaceContainerHigh

            Text {
                id: chipText
                anchors.centerIn: parent
                text: win.monitorOnly ? "This monitor" : "All monitors"
                color: win.monitorOnly ? Theme.cOnPrimaryContainer : Theme.cOnSurfaceVariant
                font.family: Theme.fontText
                font.pixelSize: 14
                font.weight: Theme.weightBold
            }

            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    win.toggleMonitorOnly();
                    search.forceActiveFocus();
                }
            }
        }

        // ---- workspace strip ------------------------------------------------------
        Row {
            id: strip
            anchors.horizontalCenter: parent.horizontalCenter
            // below the bar
            y: Theme.barHeight + Theme.barMargin - 10
            spacing: 16

            Repeater {
                id: stripRepeater
                model: [null].concat(win.spaces)

                delegate: Item {
                    id: tile

                    required property var modelData
                    required property int index
                    readonly property bool selected: tile.index === win.spaceIndex
                    readonly property var wins: tile.modelData ? win.pool.filter(w => win.onSpace(w, tile.modelData)) : []
                    // a picture of the workspace needs every window's place on the monitor
                    readonly property bool picture: Config.overviewThumbnails === 1 && tile.modelData !== null && tile.wins.length > 0 && tile.wins.every(w => !!w.rel && !!w.toplevel)

                    width: Math.max(140, label.implicitWidth + 28)
                    height: 30 + 96

                    Rectangle {
                        id: labelPill
                        anchors.horizontalCenter: parent.horizontalCenter
                        height: 26
                        width: label.implicitWidth + 24
                        radius: Theme.shapeFull
                        color: tile.selected ? Theme.surfaceContainerHigh : Qt.alpha(Theme.surface, 0.55)

                        Text {
                            id: label
                            anchors.centerIn: parent
                            text: tile.modelData ? win.spaceLabel(tile.modelData) : "All workspaces"
                            color: tile.selected ? Theme.cOnSurface : Theme.cOnSurfaceVariant
                            font.family: Theme.fontText
                            font.pixelSize: 13
                            font.weight: Theme.weightBold
                        }
                    }

                    Rectangle {
                        y: 30
                        width: parent.width
                        height: 96
                        radius: Theme.shapeLg
                        // a faint dark glass behind every workspace
                        color: Qt.alpha(Theme.surfaceContainer, 0.4)
                        border.width: win.dropSpace === tile.index ? 3 : 1
                        border.color: win.dropSpace === tile.index ? Theme.cOnSurface : Theme.outlineVariant
                        scale: win.dropSpace === tile.index ? 1.06 : 1

                        Behavior on scale {
                            NumberAnimation {
                                duration: 120
                            }
                        }

                        // a picture of the workspace: its windows where they sit on the monitor
                        Item {
                            id: shotBox
                            visible: tile.picture
                            anchors.centerIn: parent
                            readonly property real aspect: tile.picture ? tile.wins[0].rel.aspect : 1.6
                            readonly property real bw: parent.width - 12
                            readonly property real bh: parent.height - 12
                            width: shotBox.aspect > shotBox.bw / shotBox.bh ? shotBox.bw : shotBox.bh * shotBox.aspect
                            height: shotBox.aspect > shotBox.bw / shotBox.bh ? shotBox.bw / shotBox.aspect : shotBox.bh
                            clip: true

                            Repeater {
                                model: tile.picture ? tile.wins.slice().reverse() : []

                                delegate: Rectangle {
                                    required property var modelData
                                    x: modelData.rel.x * shotBox.width
                                    y: modelData.rel.y * shotBox.height
                                    width: modelData.rel.w * shotBox.width
                                    height: modelData.rel.h * shotBox.height
                                    color: Theme.surfaceContainerHigh
                                    border.width: 1
                                    border.color: Theme.outlineVariant

                                    ScreencopyView {
                                        anchors.fill: parent
                                        captureSource: parent.modelData.toplevel
                                        // one picture when the overview opens, not a stream per window
                                        live: false
                                        Component.onCompleted: captureFrame()
                                    }
                                }
                            }
                        }

                        // a miniature of what is on it: one block per window
                        Grid {
                            visible: !tile.picture
                            anchors.centerIn: parent
                            columns: tile.modelData ? Math.max(1, Math.ceil(Math.sqrt(Math.min(6, tile.wins.length)))) : 2
                            spacing: 6

                            Repeater {
                                model: tile.modelData ? Math.min(6, tile.wins.length) : 4

                                delegate: Rectangle {
                                    width: tile.modelData ? (tile.wins.length > 2 ? 30 : 44) : 44
                                    height: tile.modelData ? (tile.wins.length > 2 ? 22 : 30) : 22
                                    radius: 5
                                    color: tile.selected ? Theme.cOnSurface : Theme.cOnSurfaceVariant
                                    opacity: tile.selected ? 0.9 : 0.6
                                }
                            }
                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: win.pickSpace(tile.index)
                        }
                    }
                }
            }
        }

        // ---- windows ----------------------------------------------------------------
        Item {
            id: gridArea
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: strip.bottom
            anchors.topMargin: 24
            anchors.bottom: searchBar.top
            anchors.bottomMargin: 24
        }

        GridView {
            id: list

            // a cell has the gap on its right and below. The grid is as wide as whole cells, or it
            // would fit one column fewer than worked out, and is shifted by half the gap so the
            // windows themselves are centred.
            anchors.horizontalCenter: gridArea.horizontalCenter
            anchors.horizontalCenterOffset: win.gridGap / 2
            anchors.verticalCenter: gridArea.verticalCenter
            width: win.cols * cellWidth
            height: Math.min(gridArea.height, Math.ceil(Math.max(1, win.visibleWindows.length) / win.cols) * cellHeight - win.gridGap)
            cellWidth: win.cardW + win.gridGap
            cellHeight: win.cardH + win.titleH + win.gridGap
            clip: true
            interactive: contentHeight > height
            boundsBehavior: Flickable.StopAtBounds
            model: win.visibleWindows
            currentIndex: win.index
            highlightFollowsCurrentItem: false
            onCurrentIndexChanged: list.positionViewAtIndex(list.currentIndex, GridView.Contain)

            delegate: Item {
                id: card

                required property var modelData
                required property int index
                readonly property bool selected: card.index === win.index

                width: win.cardW
                height: win.cardH + win.titleH

                Rectangle {
                    id: frame
                    width: parent.width
                    height: win.cardH
                    radius: Theme.shapeLg
                    color: "transparent"
                    clip: true
                    scale: card.selected ? 1 : 0.92

                    Behavior on scale {
                        NumberAnimation {
                            duration: 220
                            easing.type: Easing.OutCubic
                        }
                    }

                    // the app's icon sits behind the preview and shows while there is none
                    Item {
                        anchors.fill: parent

                        Image {
                            id: icon
                            anchors.centerIn: parent
                            width: 72
                            height: 72
                            sourceSize: Qt.size(72, 72)
                            source: Quickshell.iconPath(card.modelData.appId.toLowerCase(), true)
                            visible: status === Image.Ready
                        }

                        Text {
                            anchors.centerIn: parent
                            visible: !icon.visible
                            text: (card.modelData.appId || card.modelData.title || "?").charAt(0).toUpperCase()
                            color: Theme.cOnSurfaceVariant
                            font.family: Theme.fontText
                            font.pixelSize: 56
                            font.weight: Theme.weightBold
                        }
                    }

                    ScreencopyView {
                        id: shot
                        anchors.centerIn: parent
                        captureSource: card.modelData.toplevel
                        live: true
                        paintCursor: false
                        // sized from the window's own shape, kept inside the card
                        readonly property real box: frame.width - 8
                        readonly property real boxH: frame.height - 8
                        width: card.modelData.aspect > box / boxH ? box : boxH * card.modelData.aspect
                        height: card.modelData.aspect > box / boxH ? box / card.modelData.aspect : boxH
                    }
                }

                // (after the icon so it is drawn over it, but still inside the frame)
                // the title, under each window; the selected one stands out
                Rectangle {
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: win.cardH + 8
                    width: Math.min(win.cardW, titleText.implicitWidth + 28)
                    height: 30
                    radius: Theme.shapeFull
                    color: card.selected ? Theme.surfaceContainerHigh : "transparent"
                    opacity: card.selected ? 1 : 0.75

                    Behavior on opacity {
                        NumberAnimation {
                            duration: 180
                        }
                    }

                    Text {
                        id: titleText
                        anchors.centerIn: parent
                        width: Math.min(implicitWidth, parent.width - 28)
                        text: card.modelData.title !== "" ? card.modelData.title : card.modelData.appId
                        elide: Text.ElideRight
                        color: card.selected ? Theme.cOnSurface : Theme.cOnSurfaceVariant
                        font.family: Theme.fontText
                        font.pixelSize: 14
                        font.weight: Theme.weightBold
                    }
                }

                MouseArea {
                    id: cardMouse
                    anchors.left: parent.left
                    anchors.right: parent.right
                    height: win.cardH
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    acceptedButtons: Qt.LeftButton | Qt.MiddleButton

                    property bool dragging: false
                    property bool wasDrag: false
                    property real startX: 0
                    property real startY: 0

                    onPressed: m => {
                        cardMouse.wasDrag = false;
                        cardMouse.startX = m.x;
                        cardMouse.startY = m.y;
                    }
                    onPositionChanged: m => {
                        if (cardMouse.pressed && (m.buttons & Qt.LeftButton)) {
                            if (!cardMouse.dragging && Math.hypot(m.x - cardMouse.startX, m.y - cardMouse.startY) > 12) {
                                cardMouse.dragging = true;
                                win.dragWin = card.modelData;
                            }
                            if (cardMouse.dragging) {
                                const p = cardMouse.mapToItem(content, m.x, m.y);
                                win.dragX = p.x;
                                win.dragY = p.y;
                                win.dropSpace = win.tileAt(p.x, p.y);
                            }
                        } else {
                            // selects on movement only, so a list that scrolls under a still cursor does not
                            win.index = card.index;
                        }
                    }
                    onReleased: {
                        if (cardMouse.dragging) {
                            // let go of the drag first: moving the window rebuilds the list, which
                            // destroys this very card
                            const w = win.dragWin;
                            const target = win.dropSpace;
                            cardMouse.dragging = false;
                            cardMouse.wasDrag = true;
                            win.dragWin = null;
                            win.dropSpace = -1;
                            if (target > 0)
                                Qt.callLater(() => win.moveWin(w, target));
                        }
                    }
                    onClicked: m => {
                        if (m.button === Qt.MiddleButton)
                            win.closeWin(card.modelData);
                        else if (!cardMouse.wasDrag)
                            win.activate(card.modelData);
                    }
                }

                // close button on the selected window
                Rectangle {
                    x: win.cardW - width - 10
                    y: 10
                    width: 32
                    height: 32
                    radius: Theme.shapeFull
                    color: closeMouse.containsMouse ? Theme.error : Qt.alpha(Theme.surface, 0.85)
                    opacity: card.selected && !win.dragWin ? 1 : 0
                    visible: opacity > 0.01

                    Behavior on opacity {
                        NumberAnimation {
                            duration: 150
                        }
                    }

                    Text {
                        anchors.centerIn: parent
                        text: "×"
                        color: closeMouse.containsMouse ? Theme.cOnPrimary : Theme.cOnSurface
                        font.family: Theme.fontText
                        font.pixelSize: 22
                        font.weight: Theme.weightBold
                    }

                    MouseArea {
                        id: closeMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: win.closeWin(card.modelData)
                    }
                }
            }
        }

        // the window being dragged to a workspace
        Rectangle {
            visible: win.dragWin !== null
            z: 10
            width: 220
            height: 60
            x: win.dragX - width / 2
            y: win.dragY - height / 2
            radius: Theme.shapeLg
            color: Theme.primaryContainer
            border.width: 2
            border.color: Theme.primary
            opacity: 0.92

            Text {
                anchors.centerIn: parent
                width: parent.width - 24
                elide: Text.ElideRight
                horizontalAlignment: Text.AlignHCenter
                text: win.dragWin ? (win.dragWin.title !== "" ? win.dragWin.title : win.dragWin.appId) : ""
                color: Theme.cOnPrimaryContainer
                font.family: Theme.fontText
                font.pixelSize: 14
                font.weight: Theme.weightBold
            }
        }

        Text {
            anchors.centerIn: parent
            visible: win.visibleWindows.length === 0
            text: win.query !== "" ? "No matching windows" : "No windows"
            color: Theme.cOnSurfaceVariant
            font.family: Theme.fontText
            font.pixelSize: 20
            font.weight: Theme.weightBold
        }
    }
}
