import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import Quickshell.Wayland
import qs
import qs.components
import qs.services

// Screenshots and screen recordings. The screen is dimmed and you pick what to capture:
//   Region   drag an area; drag inside it to move it, or its edges and corners to resize it
//   Window   hover a window and click it (Hyprland)
//   Screen   click anywhere to take this whole screen
// The bar at the bottom switches between those, between a screenshot and a recording, sets the
// delay, what happens to a screenshot (copy / save / with the pointer) and lists the recent
// captures. Enter (or the button) captures.
//   1 2 3   Region / Window / Screen        Tab   screenshot / recording
//   Esc     closes the list of recent captures, then the overlay
// It opens on a frozen picture of the screen (taken just before), and a screenshot is cut from that
// picture. Open it with `qs -c NewBar ipc call capture toggle` (`screenshot` and `record` open it set to
// that; `record` stops a recording that is running, and so does `stop`).
// The overlay disappears at once when you capture, but the compositor may fade a closing layer
// out: add `layerrule = noanim, capture` (Hyprland) so it is really gone from the picture.
PanelWindow {
    id: win

    readonly property bool shown: Popups.active === "capture"
    property var target: Quickshell.screens[0]

    readonly property real sx: win.target ? win.target.x : 0
    readonly property real sy: win.target ? win.target.y : 0

    // the area picked in Region mode, in this screen's own coordinates
    property real selX: 0
    property real selY: 0
    property real selW: 0
    property real selH: 0
    readonly property bool hasSel: win.selW >= 4 && win.selH >= 4

    // Window mode: the windows on show on this screen, topmost first, and the one under the pointer
    property var wins: []
    property var hoverWin: null

    property bool showRecent: false
    property bool showAudio: false

    readonly property var modes: Compositor.isNiri ? ["region", "screen"] : ["region", "window", "screen"]

    // the area that stays bright: { x, y, w, h } on this screen, or null
    readonly property var hole: {
        const W = content.width;
        const H = content.height;
        if (Capture.mode === "screen")
            return {
                x: 0,
                y: 0,
                w: W,
                h: H
            };
        if (Capture.mode === "window") {
            const w = win.chosenWin ? win.chosenWin : win.hoverWin;
            const g = w ? w.geo : null;
            if (!g)
                return null;
            const x0 = Math.max(0, g.x - win.sx);
            const y0 = Math.max(0, g.y - win.sy);
            const x1 = Math.min(W, g.x - win.sx + g.w);
            const y1 = Math.min(H, g.y - win.sy + g.h);
            return x1 > x0 && y1 > y0 ? {
                x: x0,
                y: y0,
                w: x1 - x0,
                h: y1 - y0
            } : null;
        }
        return win.hasSel ? {
            x: win.selX,
            y: win.selY,
            w: win.selW,
            h: win.selH
        } : null;
    }

    function ago(t) {
        const m = Math.floor((Date.now() - t) / 60000);
        if (m < 1)
            return "just now";
        if (m < 60)
            return m + (m === 1 ? " minute ago" : " minutes ago");
        const h = Math.floor(m / 60);
        if (h < 24)
            return h + (h === 1 ? " hour ago" : " hours ago");
        const d = Math.floor(h / 24);
        return d + (d === 1 ? " day ago" : " days ago");
    }

    function sizeText(b) {
        return b >= 1048576 ? (b / 1048576).toFixed(1) + " MB" : Math.max(1, Math.round(b / 1024)) + " KB";
    }

    // ---- the windows --------------------------------------------------------------------------
    function loadWins() {
        if (Compositor.isNiri || !win.target)
            return;
        let list = Compositor.windowList().filter(w => w.geo && w.onScreen && w.monitor === win.target.name);
        // behind a fullscreen window the others keep their places but cannot be seen
        const fs = list.find(w => w.fullscreen);
        if (fs)
            list = [fs];
        // floating windows are above tiled ones; otherwise the one used last is on top
        list.sort((a, b) => (a.floating === b.floating ? 0 : a.floating ? -1 : 1) || a.order - b.order);
        win.wins = list;
    }

    // the window under the pointer, again (the list or the mode changed while it stood still)
    function updateHover() {
        win.hoverWin = Capture.mode === "window" && pick.containsMouse ? win.findWin(pick.mouseX, pick.mouseY) : null;
    }

    onWinsChanged: win.updateHover()

    Connections {
        target: Capture

        function onModeChanged() {
            win.chosenWin = null;
            win.updateHover();
        }
    }

    function findWin(mx, my) {
        const gx = mx + win.sx;
        const gy = my + win.sy;
        for (const w of win.wins) {
            const g = w.geo;
            if (gx >= g.x && gx < g.x + g.w && gy >= g.y && gy < g.y + g.h)
                return w;
        }
        return null;
    }

    Timer {
        id: refreshTimer
        interval: 150
        onTriggered: win.loadWins()
    }

    // ---- capturing ----------------------------------------------------------------------------
    // a screenshot is cut out of the frozen picture (unless it is delayed: then it is taken later)
    property bool busy: false
    property var cropPlan: null

    // ---- marking up a screenshot ---------------------------------------------------------------
    // the tool: select (move / resize the area, pick the window), pen, arrow, rect, text
    property string tool: "select"
    property color annColor: "#f7768e"
    property int annWidth: 5
    property int annTextSize: 32
    property var annItems: []
    property var annLive: null
    // marks taken back with Undo, which Redo puts back
    property var annRedo: []
    // the text being typed: { x, y } or null
    property var textEdit: null
    // the window clicked in Window mode (the capture waits for the Capture button)
    property var chosenWin: null

    // marks only go on a screenshot taken from the frozen picture
    readonly property bool canDraw: Capture.kind === "shot" && Config.captureDelay === 0 && frozenImg.status === Image.Ready && !!win.hole
    readonly property bool drawing: win.annLive !== null

    function inHole(x, y) {
        const r = win.hole;
        return !!r && x >= r.x && x <= r.x + r.w && y >= r.y && y <= r.y + r.h;
    }

    function clampX(x) {
        const r = win.hole;
        return r ? Math.max(r.x, Math.min(r.x + r.w, x)) : x;
    }

    function clampY(y) {
        const r = win.hole;
        return r ? Math.max(r.y, Math.min(r.y + r.h, y)) : y;
    }

    function beginDraw(x, y) {
        if (!win.inHole(x, y))
            return;
        if (win.tool === "text") {
            win.commitText();
            win.textEdit = {
                x: x,
                y: y
            };
            textBox.text = "";
            Qt.callLater(() => textBox.forceActiveFocus());
            return;
        }
        win.commitText();
        if (win.tool === "pen" || win.tool === "marker")
            win.annLive = {
                type: win.tool,
                points: [[x, y]],
                color: String(win.annColor),
                width: win.annWidth
            };
        else
            win.annLive = {
                type: win.tool,
                x1: x,
                y1: y,
                x2: x,
                y2: y,
                color: String(win.annColor),
                width: win.annWidth
            };
    }

    function moveDraw(x, y) {
        const l = win.annLive;
        if (!l)
            return;
        const cx = win.clampX(x);
        const cy = win.clampY(y);
        if (l.points)
            win.annLive = Object.assign({}, l, {
                points: l.points.concat([[cx, cy]])
            });
        else
            win.annLive = Object.assign({}, l, {
                x2: cx,
                y2: cy
            });
    }

    function endDraw() {
        let l = win.annLive;
        win.annLive = null;
        if (!l)
            return;
        if (l.points) {
            // a click makes a dot
            if (l.points.length === 1)
                l = Object.assign({}, l, {
                    points: [l.points[0], [l.points[0][0] + 0.1, l.points[0][1]]]
                });
        } else if (Math.hypot(l.x2 - l.x1, l.y2 - l.y1) < 6) {
            return;
        }
        win.annItems = win.annItems.concat([l]);
        win.annRedo = [];
    }

    function commitText() {
        const t = win.textEdit;
        win.textEdit = null;
        if (t && textBox.text.trim() !== "")
            win.annItems = win.annItems.concat([
                {
                    type: "text",
                    x: t.x,
                    y: t.y,
                    text: textBox.text,
                    color: String(win.annColor),
                    size: win.annTextSize
                }
            ]);
        if (t && textBox.text.trim() !== "")
            win.annRedo = [];
        textBox.text = "";
        // the text box must let go of the focus: while it has it, it takes Ctrl+Z for itself
        textBox.focus = false;
        keys.forceActiveFocus();
    }

    function cancelText() {
        win.textEdit = null;
        textBox.text = "";
        textBox.focus = false;
        keys.forceActiveFocus();
    }

    function undo() {
        if (win.textEdit) {
            win.cancelText();
            return;
        }
        if (win.annItems.length === 0)
            return;
        win.annRedo = win.annRedo.concat([win.annItems[win.annItems.length - 1]]);
        win.annItems = win.annItems.slice(0, -1);
    }

    function redo() {
        if (win.annRedo.length === 0 || win.textEdit)
            return;
        win.annItems = win.annItems.concat([win.annRedo[win.annRedo.length - 1]]);
        win.annRedo = win.annRedo.slice(0, -1);
    }

    function clearMarks() {
        win.cancelText();
        win.annItems = [];
        win.annRedo = [];
    }

    // the three sizes of pen / text
    function setSize(i) {
        win.annWidth = [3, 5, 9][i];
        win.annTextSize = [22, 32, 46][i];
    }

    function cropShot(r) {
        win.commitText();
        const k = frozenImg.implicitWidth > 0 && content.width > 0 ? frozenImg.implicitWidth / content.width : 1;
        win.busy = true;
        cropBox.width = r.w;
        cropBox.height = r.h;
        cropImg.x = -r.x;
        cropImg.y = -r.y;
        win.cropPlan = {
            plan: Capture.planShot(),
            size: Qt.size(Math.max(1, Math.round(r.w * k)), Math.max(1, Math.round(r.h * k)))
        };
        cropTimer.restart();
    }

    Timer {
        id: cropTimer
        interval: 40
        onTriggered: {
            const c = win.cropPlan;
            win.cropPlan = null;
            if (!c)
                return;
            cropBox.grabToImage(res => {
                const ok = res.saveToFile(c.plan.file);
                Popups.close("capture");
                if (ok)
                    Capture.finishShot(c.plan);
                else
                    Quickshell.execDetached(["notify-send", "-a", "Screenshot", "Screenshot failed", "The picture could not be saved"]);
            }, c.size);
        }
    }

    function go() {
        if (win.busy)
            return;
        if (Capture.kind === "record" && Recording.active) {
            Capture.stop();
            Popups.close("capture");
            return;
        }
        const frozenOk = Capture.kind === "shot" && Config.captureDelay === 0 && frozenImg.status === Image.Ready;
        let spec = null;
        if (Capture.mode === "screen") {
            if (frozenOk) {
                win.cropShot({
                    x: 0,
                    y: 0,
                    w: content.width,
                    h: content.height
                });
                return;
            }
            spec = {
                geom: Math.round(win.sx) + "," + Math.round(win.sy) + " " + Math.round(content.width) + "x" + Math.round(content.height),
                out: win.target.name,
                mon: win.target.name
            };
        } else {
            const r = win.hole;
            if (!r || r.w < 4 || r.h < 4)
                return;
            if (frozenOk) {
                win.cropShot(r);
                return;
            }
            let w = Math.round(r.w);
            let h = Math.round(r.h);
            // video wants even sizes
            if (Capture.kind === "record") {
                w -= w % 2;
                h -= h % 2;
            }
            spec = {
                geom: Math.round(win.sx + r.x) + "," + Math.round(win.sy + r.y) + " " + w + "x" + h,
                out: "",
                mon: win.target.name
            };
        }
        Capture.begin(spec);
        Popups.close("capture");
    }

    // at least one of copy and save stays on
    function toggleOpt(key) {
        const copy = Config.captureCopy === 1;
        const save = Config.captureSave === 1;
        if (key === "captureCopy" && copy && !save)
            return;
        if (key === "captureSave" && save && !copy)
            return;
        Config.set(key, Config.get(key) === 1 ? 0 : 1);
    }

    function cycleDelay() {
        const steps = [0, 3, 5, 10];
        const i = steps.indexOf(Config.captureDelay);
        Config.set("captureDelay", steps[(i + 1) % steps.length]);
    }

    onShownChanged: {
        if (win.shown) {
            const mon = Compositor.focusedMonitor;
            const s = mon ? Quickshell.screens.find(x => x.name === mon.name) : null;
            win.target = s ? s : Quickshell.screens[0];
            win.selW = 0;
            win.selH = 0;
            win.hoverWin = null;
            win.showRecent = false;
            win.showAudio = false;
            win.busy = false;
            win.tool = "select";
            win.annItems = [];
            win.annRedo = [];
            win.annLive = null;
            win.textEdit = null;
            textBox.focus = false;
            win.chosenWin = null;
            if (Capture.mode === "window" && Compositor.isNiri)
                Capture.mode = "region";
            Capture.refresh();
            if (!Compositor.isNiri) {
                Hyprland.refreshToplevels();
                win.loadWins();
                refreshTimer.restart();
            }
            fadeIn.restart();
            keys.forceActiveFocus();
            Qt.callLater(() => keys.forceActiveFocus());
        } else {
            Capture.dropFrozen();
        }
    }

    IpcHandler {
        target: "capture"

        function toggle(): void {
            Capture.open();
        }

        function screenshot(): void {
            Capture.kind = "shot";
            if (!win.shown)
                Capture.open();
        }

        // opens it set to recording, or stops the recording that is running
        function record(): void {
            if (Recording.active) {
                Capture.stop();
                return;
            }
            Capture.kind = "record";
            if (!win.shown)
                Capture.open();
        }

        function stop(): void {
            Capture.stop();
        }

        // drops a capture that is waiting out its delay
        function cancel(): void {
            Capture.cancel();
        }
    }

    // gone at once when it closes, so it is not in the picture
    screen: win.target
    visible: win.shown
    color: "transparent"

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }
    exclusionMode: ExclusionMode.Ignore

    WlrLayershell.namespace: "capture"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: win.shown ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    // a small pill button
    component Chip: Rectangle {
        id: chip

        property string text: ""
        property bool active: false
        property bool dim: false
        property color activeColor: Theme.primaryContainer
        property color activeText: Theme.cOnPrimaryContainer
        signal clicked

        height: 34
        width: chipLabel.implicitWidth + 26
        radius: Theme.shapeFull
        color: chip.active ? chip.activeColor : chipArea.containsMouse ? Theme.surfaceContainerHighest : "transparent"
        opacity: chip.dim ? 0.5 : 1

        Text {
            id: chipLabel
            anchors.centerIn: parent
            text: chip.text
            color: chip.active ? chip.activeText : Theme.cOnSurfaceVariant
            font.family: Theme.fontText
            font.pixelSize: 14
            font.weight: Theme.weightBold
        }

        MouseArea {
            id: chipArea
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: chip.clicked()
        }
    }

    // The keys are shortcuts of the window, not key events of an item: they work whichever item has
    // the focus (after a capture the focus could be left on nothing, and Esc stopped closing).
    // They are off while text is being typed, which has its own Enter and Esc.
    component Hotkey: Shortcut {
        signal pressed
        enabled: win.shown && !win.textEdit
        onActivated: pressed()
    }

    Hotkey {
        sequence: "Escape"
        onPressed: {
            if (win.showRecent || win.showAudio) {
                win.showRecent = false;
                win.showAudio = false;
            } else {
                Popups.close("capture");
            }
        }
    }
    Hotkey {
        sequence: "Ctrl+Z"
        onPressed: win.undo()
    }
    Hotkey {
        sequence: "Ctrl+Y"
        onPressed: win.redo()
    }
    Hotkey {
        sequence: "Ctrl+Shift+Z"
        onPressed: win.redo()
    }
    Hotkey {
        sequence: "Return"
        onPressed: win.go()
    }
    Hotkey {
        sequence: "Enter"
        onPressed: win.go()
    }
    Hotkey {
        sequence: "1"
        onPressed: Capture.mode = "region"
    }
    Hotkey {
        sequence: "2"
        onPressed: {
            if (win.modes.indexOf("window") !== -1)
                Capture.mode = "window";
        }
    }
    Hotkey {
        sequence: "3"
        onPressed: Capture.mode = "screen"
    }
    Hotkey {
        sequence: "Tab"
        onPressed: Capture.kind = Capture.kind === "shot" ? "record" : "shot"
    }

    FocusScope {
        id: keys
        anchors.fill: parent

        Keys.onPressed: event => {
            const k = event.key;
            if (k === Qt.Key_Escape) {
                if (win.showRecent || win.showAudio) {
                    win.showRecent = false;
                    win.showAudio = false;
                } else
                    Popups.close("capture");
            } else if (k === Qt.Key_Z && (event.modifiers & Qt.ControlModifier)) {
                win.undo();
            } else if (k === Qt.Key_Return || k === Qt.Key_Enter) {
                win.go();
            } else if (k === Qt.Key_1) {
                Capture.mode = "region";
            } else if (k === Qt.Key_2 && win.modes.indexOf("window") !== -1) {
                Capture.mode = "window";
            } else if (k === Qt.Key_3) {
                Capture.mode = "screen";
            } else if (k === Qt.Key_Tab) {
                Capture.kind = Capture.kind === "shot" ? "record" : "shot";
            } else {
                return;
            }
            event.accepted = true;
        }

        Item {
            id: content
            anchors.fill: parent
            opacity: 0

            NumberAnimation {
                id: fadeIn
                target: content
                property: "opacity"
                from: 0
                to: 1
                duration: 120
            }

            // the box a screenshot is cut in: it shows the part of the picture that was picked, and
            // is saved from here at the picture's own resolution. It sits under the picture.
            Item {
                id: cropBox
                z: -5
                clip: true
                width: 1
                height: 1

                Image {
                    id: cropImg
                    width: content.width
                    height: content.height
                    source: frozenImg.source
                    fillMode: Image.Stretch
                    asynchronous: false
                    cache: true
                }

                AnnotationLayer {
                    x: cropImg.x
                    y: cropImg.y
                    width: content.width
                    height: content.height
                    source: frozenImg.source
                    items: win.annItems
                }
            }

            // the screen as it was when the overlay was asked for
            Image {
                id: frozenImg
                anchors.fill: parent
                source: win.shown && Capture.frozen !== "" ? "file://" + Capture.frozen : ""
                fillMode: Image.Stretch
                asynchronous: false
                cache: true
            }

            // ---- the dimmed screen, with the picked area left bright -----------------------
            readonly property color dimColor: Qt.rgba(0, 0, 0, 0.5)
            readonly property real hx: win.hole ? win.hole.x : 0
            readonly property real hy: win.hole ? win.hole.y : 0
            readonly property real hw: win.hole ? win.hole.w : 0
            readonly property real hh: win.hole ? win.hole.h : 0

            Rectangle {
                x: 0
                y: 0
                width: content.width
                height: win.hole ? content.hy : content.height
                color: content.dimColor
            }
            Rectangle {
                visible: !!win.hole
                x: 0
                y: content.hy + content.hh
                width: content.width
                height: content.height - content.hy - content.hh
                color: content.dimColor
            }
            Rectangle {
                visible: !!win.hole
                x: 0
                y: content.hy
                width: content.hx
                height: content.hh
                color: content.dimColor
            }
            Rectangle {
                visible: !!win.hole
                x: content.hx + content.hw
                y: content.hy
                width: content.width - content.hx - content.hw
                height: content.hh
                color: content.dimColor
            }

            // the marks, only inside the area
            Item {
                visible: win.canDraw
                x: content.hx
                y: content.hy
                width: content.hw
                height: content.hh
                clip: true

                AnnotationLayer {
                    x: -parent.x
                    y: -parent.y
                    width: content.width
                    height: content.height
                    source: frozenImg.source
                    items: win.annItems
                    live: win.annLive
                }
            }

            // text being typed
            Rectangle {
                visible: !!win.textEdit
                x: win.textEdit ? win.textEdit.x - 4 : 0
                y: win.textEdit ? win.textEdit.y - 2 : 0
                width: textBox.contentWidth + 16
                height: textBox.contentHeight + 4
                color: "transparent"
                border.width: 1
                border.color: Qt.alpha(win.annColor, 0.7)
                radius: 4

                TextInput {
                    id: textBox
                    enabled: !!win.textEdit
                    x: 4
                    y: 2
                    width: Math.max(60, contentWidth + 8)
                    color: win.annColor
                    selectionColor: Theme.primary
                    font.family: Theme.fontText
                    font.pixelSize: win.annTextSize
                    font.weight: Font.Bold
                    onAccepted: win.commitText()
                    Keys.onEscapePressed: win.cancelText()
                }
            }

            // outline of the area
            Rectangle {
                visible: !!win.hole && Capture.mode !== "screen"
                x: content.hx
                y: content.hy
                width: content.hw
                height: content.hh
                color: "transparent"
                border.width: 2
                border.color: Capture.kind === "record" ? Theme.error : Theme.primary
            }

            // its size
            Rectangle {
                visible: !!win.hole && Capture.mode !== "screen"
                x: content.hx
                y: content.hy >= 34 ? content.hy - 32 : content.hy + 6
                width: sizeLabel.implicitWidth + 20
                height: 26
                radius: 13
                color: Theme.surfaceContainerHigh

                Text {
                    id: sizeLabel
                    anchors.centerIn: parent
                    text: Math.round(content.hw) + " × " + Math.round(content.hh)
                    color: Theme.cOnSurface
                    font.family: Theme.fontText
                    font.pixelSize: 13
                    font.weight: Theme.weightBold
                }
            }

            // handles on the area picked in Region mode
            Repeater {
                model: Capture.mode === "region" && win.hasSel ? [[0, 0], [0.5, 0], [1, 0], [0, 0.5], [1, 0.5], [0, 1], [0.5, 1], [1, 1]] : []

                delegate: Rectangle {
                    required property var modelData
                    width: 10
                    height: 10
                    radius: 5
                    x: win.selX + win.selW * modelData[0] - 5
                    y: win.selY + win.selH * modelData[1] - 5
                    color: Theme.cOnSurface
                    border.width: 2
                    border.color: Capture.kind === "record" ? Theme.error : Theme.primary
                }
            }

            // ---- picking ------------------------------------------------------------------
            MouseArea {
                id: pick
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: pick.curShape

                property int curShape: Qt.CrossCursor
                property string op: ""
                property var edges: null
                property real px: 0
                property real py: 0
                property real ox: 0
                property real oy: 0
                property real ow: 0
                property real oh: 0

                // what is under the pointer, for the picked area: its edges, or inside it, or nothing
                function hit(mx, my) {
                    if (!win.hasSel)
                        return null;
                    const m = 10;
                    const x0 = win.selX;
                    const y0 = win.selY;
                    const x1 = win.selX + win.selW;
                    const y1 = win.selY + win.selH;
                    if (mx < x0 - m || mx > x1 + m || my < y0 - m || my > y1 + m)
                        return null;
                    const l = Math.abs(mx - x0) <= m && Math.abs(mx - x0) <= Math.abs(mx - x1);
                    const r = !l && Math.abs(mx - x1) <= m;
                    const t = Math.abs(my - y0) <= m && Math.abs(my - y0) <= Math.abs(my - y1);
                    const b = !t && Math.abs(my - y1) <= m;
                    if (l || r || t || b)
                        return {
                            l: l,
                            r: r,
                            t: t,
                            b: b
                        };
                    if (mx >= x0 && mx <= x1 && my >= y0 && my <= y1)
                        return {
                            l: false,
                            r: false,
                            t: false,
                            b: false
                        };
                    return null;
                }

                function shapeFor(h) {
                    if (!h)
                        return Qt.CrossCursor;
                    if ((h.l && h.t) || (h.r && h.b))
                        return Qt.SizeFDiagCursor;
                    if ((h.r && h.t) || (h.l && h.b))
                        return Qt.SizeBDiagCursor;
                    if (h.l || h.r)
                        return Qt.SizeHorCursor;
                    if (h.t || h.b)
                        return Qt.SizeVerCursor;
                    return Qt.SizeAllCursor;
                }

                function clamp(v, lo, hi) {
                    return Math.max(lo, Math.min(hi, v));
                }

                onPressed: m => {
                    if (win.tool !== "select" && win.canDraw) {
                        showRecentOff();
                        win.beginDraw(m.x, m.y);
                        return;
                    }
                    if (Capture.mode !== "region")
                        return;
                    showRecentOff();
                    const h = pick.hit(m.x, m.y);
                    pick.px = m.x;
                    pick.py = m.y;
                    pick.ox = win.selX;
                    pick.oy = win.selY;
                    pick.ow = win.selW;
                    pick.oh = win.selH;
                    if (h && (h.l || h.r || h.t || h.b)) {
                        pick.op = "resize";
                        pick.edges = h;
                    } else if (h) {
                        pick.op = "move";
                    } else {
                        pick.op = "new";
                        win.selX = m.x;
                        win.selY = m.y;
                        win.selW = 0;
                        win.selH = 0;
                    }
                }

                function showRecentOff() {
                    win.showRecent = false;
                    win.showAudio = false;
                }

                onPositionChanged: m => {
                    const mx = pick.clamp(m.x, 0, content.width);
                    const my = pick.clamp(m.y, 0, content.height);
                    if (win.tool !== "select" && win.canDraw) {
                        if (pick.pressed && win.drawing)
                            win.moveDraw(mx, my);
                        else
                            pick.curShape = !win.inHole(m.x, m.y) ? Qt.ArrowCursor : win.tool === "text" ? Qt.IBeamCursor : Qt.CrossCursor;
                        return;
                    }
                    if (Capture.mode === "region") {
                        if (pick.pressed && pick.op === "new") {
                            win.selX = Math.min(pick.px, mx);
                            win.selY = Math.min(pick.py, my);
                            win.selW = Math.abs(mx - pick.px);
                            win.selH = Math.abs(my - pick.py);
                        } else if (pick.pressed && pick.op === "move") {
                            win.selX = pick.clamp(pick.ox + mx - pick.px, 0, content.width - pick.ow);
                            win.selY = pick.clamp(pick.oy + my - pick.py, 0, content.height - pick.oh);
                        } else if (pick.pressed && pick.op === "resize") {
                            const e = pick.edges;
                            let x0 = pick.ox;
                            let x1 = pick.ox + pick.ow;
                            let y0 = pick.oy;
                            let y1 = pick.oy + pick.oh;
                            if (e.l)
                                x0 = mx;
                            if (e.r)
                                x1 = mx;
                            if (e.t)
                                y0 = my;
                            if (e.b)
                                y1 = my;
                            win.selX = Math.min(x0, x1);
                            win.selY = Math.min(y0, y1);
                            win.selW = Math.abs(x1 - x0);
                            win.selH = Math.abs(y1 - y0);
                        } else {
                            pick.curShape = pick.shapeFor(pick.hit(m.x, m.y));
                        }
                    } else if (Capture.mode === "window") {
                        win.hoverWin = win.findWin(m.x, m.y);
                        pick.curShape = win.hoverWin ? Qt.PointingHandCursor : Qt.ArrowCursor;
                    } else {
                        pick.curShape = Qt.PointingHandCursor;
                    }
                }

                onReleased: {
                    if (win.drawing)
                        win.endDraw();
                    pick.op = "";
                }

                // a click picks the window; the capture waits for the Capture button (or Enter)
                onClicked: {
                    if (Capture.mode === "window" && win.tool === "select")
                        win.chosenWin = win.hoverWin;
                }

                onDoubleClicked: m => {
                    if (win.tool !== "select")
                        return;
                    if (Capture.mode === "region" ? win.hasSel && pick.hit(m.x, m.y) : !!win.hole)
                        win.go();
                }
            }

            // ---- what to do now ----------------------------------------------------------------
            Rectangle {
                anchors.horizontalCenter: parent.horizontalCenter
                y: Theme.barHeight + Theme.barMargin * 2 + 16
                height: 34
                width: hint.implicitWidth + 32
                radius: 17
                color: Theme.surfaceContainerHigh
                visible: Capture.mode === "region" ? !win.hasSel : Capture.mode === "window" ? !win.chosenWin : true

                Text {
                    id: hint
                    anchors.centerIn: parent
                    text: Capture.mode === "region" ? "Drag to select an area" : Capture.mode === "window" ? "Click a window, then Capture" : "The whole screen: press Capture"
                    color: Theme.cOnSurfaceVariant
                    font.family: Theme.fontText
                    font.pixelSize: 14
                }
            }

            // ---- the recent captures --------------------------------------------------------------
            Rectangle {
                id: recentPanel
                visible: win.showRecent
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.bottom: toolbar.top
                anchors.bottomMargin: 12 + (annBar.visible ? annBar.height + 10 : 0)
                width: 620
                height: Math.min(380, Math.max(110, Capture.recents.length * 68 + 24))
                radius: Theme.shapeXl
                color: Theme.surfaceContainerHigh
                border.width: 1
                border.color: Theme.outlineVariant

                // keeps clicks on the panel away from the picking area behind it
                MouseArea {
                    anchors.fill: parent
                    hoverEnabled: true
                }

                Text {
                    anchors.centerIn: parent
                    visible: Capture.recents.length === 0
                    text: "No captures yet"
                    color: Theme.cOnSurfaceVariant
                    font.family: Theme.fontText
                    font.pixelSize: 15
                }

                ListView {
                    id: recentList
                    anchors.fill: parent
                    anchors.margins: 12
                    clip: true
                    spacing: 4
                    boundsBehavior: Flickable.StopAtBounds
                    model: Capture.recents

                    delegate: Rectangle {
                        id: rrow

                        required property var modelData
                        property bool armed: false

                        width: recentList.width
                        height: 64
                        radius: Theme.shapeLg
                        color: rowArea.containsMouse ? Theme.surfaceContainerHighest : "transparent"

                        Timer {
                            id: armTimer
                            interval: 2500
                            onTriggered: rrow.armed = false
                        }

                        MouseArea {
                            id: rowArea
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                Capture.openFile(rrow.modelData.path);
                                Popups.close("capture");
                            }
                        }

                        Rectangle {
                            id: thumb
                            x: 8
                            anchors.verticalCenter: parent.verticalCenter
                            width: 72
                            height: 46
                            radius: 10
                            color: Theme.primaryContainer
                            clip: true

                            Image {
                                anchors.fill: parent
                                visible: !rrow.modelData.video && status === Image.Ready
                                source: rrow.modelData.video ? "" : "file://" + rrow.modelData.path
                                sourceSize: Qt.size(160, 100)
                                fillMode: Image.PreserveAspectCrop
                                asynchronous: true
                            }
                            Text {
                                anchors.centerIn: parent
                                visible: rrow.modelData.video
                                text: "▶"
                                color: Theme.cOnPrimaryContainer
                                font.pixelSize: 20
                            }
                        }

                        Column {
                            anchors.left: thumb.right
                            anchors.leftMargin: 12
                            anchors.right: actions.left
                            anchors.rightMargin: 8
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 2

                            Text {
                                width: parent.width
                                text: rrow.modelData.name
                                elide: Text.ElideMiddle
                                color: Theme.cOnSurface
                                font.family: Theme.fontText
                                font.pixelSize: 14
                                font.weight: Theme.weightBold
                            }
                            Text {
                                width: parent.width
                                text: (rrow.modelData.video ? "Recording" : "Screenshot") + " · " + win.ago(rrow.modelData.time) + " · " + win.sizeText(rrow.modelData.size)
                                elide: Text.ElideRight
                                color: Theme.cOnSurfaceVariant
                                font.family: Theme.fontText
                                font.pixelSize: 12
                            }
                        }

                        Row {
                            id: actions
                            anchors.right: parent.right
                            anchors.rightMargin: 8
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 2
                            visible: rowArea.containsMouse || copyArea.containsMouse

                            Chip {
                                id: copyChip
                                text: "Copy"
                                height: 30
                                onClicked: Capture.copyFile(rrow.modelData)

                                MouseArea {
                                    id: copyArea
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    acceptedButtons: Qt.NoButton
                                }
                            }
                            Chip {
                                text: "Folder"
                                height: 30
                                onClicked: {
                                    Capture.reveal(rrow.modelData.path);
                                    Popups.close("capture");
                                }
                            }
                            Chip {
                                text: rrow.armed ? "Sure?" : "Delete"
                                height: 30
                                active: rrow.armed
                                activeColor: Theme.errorContainer
                                activeText: Theme.cOnErrorContainer
                                onClicked: {
                                    if (rrow.armed) {
                                        Capture.remove(rrow.modelData);
                                    } else {
                                        rrow.armed = true;
                                        armTimer.restart();
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // ---- what sound to record ------------------------------------------------------------
            Rectangle {
                id: audioPanel
                visible: win.showAudio && Capture.kind === "record"
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.bottom: toolbar.top
                anchors.bottomMargin: 12 + (annBar.visible ? annBar.height + 10 : 0)
                width: 520
                height: audioCol.implicitHeight + 32
                radius: Theme.shapeXl
                color: Theme.surfaceContainerHigh
                border.width: 1
                border.color: Theme.outlineVariant

                MouseArea {
                    anchors.fill: parent
                    hoverEnabled: true
                }

                Column {
                    id: audioCol
                    x: 16
                    y: 16
                    width: parent.width - 32
                    spacing: 10

                    Row {
                        spacing: 6

                        Chip {
                            text: "Desktop audio"
                            active: Config.captureAudioDesktop === 1
                            onClicked: Config.set("captureAudioDesktop", Config.captureAudioDesktop === 1 ? 0 : 1)
                        }
                        Chip {
                            text: "Microphone"
                            active: Config.captureAudioMic === 1
                            onClicked: Config.set("captureAudioMic", Config.captureAudioMic === 1 ? 0 : 1)
                        }
                    }

                    Text {
                        text: "Applications"
                        color: Theme.cOnSurface
                        font.family: Theme.fontText
                        font.pixelSize: 14
                        font.weight: Theme.weightBold
                    }

                    Flow {
                        width: parent.width
                        spacing: 6
                        visible: Capture.gsr && Capture.audioChoices.length > 0

                        Repeater {
                            model: Capture.audioChoices

                            delegate: Chip {
                                required property string modelData
                                text: modelData
                                active: Capture.audioApps.indexOf(modelData) !== -1
                                onClicked: Capture.toggleApp(modelData)
                            }
                        }
                    }

                    Text {
                        width: parent.width
                        wrapMode: Text.Wrap
                        color: Theme.cOnSurfaceVariant
                        font.family: Theme.fontText
                        font.pixelSize: 12
                        text: !Capture.gsr ? "Recording one application's sound needs gpu-screen-recorder (set in :settings → Capture: recorder). " + (Capture.recorder === "wf-recorder" ? "wf-recorder records the desktop sound or the microphone." : "") : Capture.audioChoices.length === 0 ? "No application is playing sound. Start it first, then open this again to list it." : "Pick the applications to record. Only the ones playing sound now are listed. Together with desktop audio, everything is mixed into one track."
                    }
                }
            }

            // ---- tools for marking up a screenshot --------------------------------------------------
            Rectangle {
                id: annBar
                visible: win.canDraw
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.bottom: toolbar.top
                anchors.bottomMargin: 10
                height: 48
                width: annTools.implicitWidth + 24
                radius: 24
                color: Theme.surfaceContainerHigh
                border.width: 1
                border.color: Theme.outlineVariant

                MouseArea {
                    anchors.fill: parent
                    hoverEnabled: true
                }

                Row {
                    id: annTools
                    anchors.centerIn: parent
                    spacing: 6

                    Repeater {
                        model: [["select", "Select"], ["pen", "Pen"], ["marker", "Marker"], ["arrow", "Arrow"], ["rect", "Box"], ["text", "Text"], ["blur", "Blur"], ["pixel", "Pixelate"]]

                        delegate: Chip {
                            required property var modelData
                            anchors.verticalCenter: parent.verticalCenter
                            height: 32
                            text: modelData[1]
                            active: win.tool === modelData[0]
                            onClicked: {
                                win.commitText();
                                win.tool = modelData[0];
                            }
                        }
                    }

                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        width: 1
                        height: 22
                        color: Theme.outlineVariant
                    }

                    Repeater {
                        model: ["#f7768e", "#ff9e64", "#e0af68", "#9ece6a", "#7aa2f7", "#ffffff", "#15161e"]

                        delegate: Rectangle {
                            required property string modelData
                            anchors.verticalCenter: parent.verticalCenter
                            width: 26
                            height: 26
                            radius: 13
                            color: modelData
                            border.width: String(win.annColor) === modelData ? 3 : 1
                            border.color: String(win.annColor) === modelData ? Theme.cOnSurface : Theme.outline

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: win.annColor = parent.modelData
                            }
                        }
                    }

                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        width: 1
                        height: 22
                        color: Theme.outlineVariant
                    }

                    Repeater {
                        model: ["S", "M", "L"]

                        delegate: Chip {
                            required property string modelData
                            required property int index
                            anchors.verticalCenter: parent.verticalCenter
                            height: 32
                            width: 36
                            text: modelData
                            active: win.annWidth === [3, 5, 9][index]
                            onClicked: win.setSize(index)
                        }
                    }

                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        width: 1
                        height: 22
                        color: Theme.outlineVariant
                    }

                    Chip {
                        anchors.verticalCenter: parent.verticalCenter
                        height: 32
                        text: "Undo"
                        dim: win.annItems.length === 0 && !win.textEdit
                        onClicked: win.undo()
                    }
                    Chip {
                        anchors.verticalCenter: parent.verticalCenter
                        height: 32
                        text: "Redo"
                        dim: win.annRedo.length === 0
                        onClicked: win.redo()
                    }
                    Chip {
                        anchors.verticalCenter: parent.verticalCenter
                        height: 32
                        text: "Clear"
                        dim: win.annItems.length === 0
                        onClicked: win.clearMarks()
                    }
                }
            }

            // ---- the bar ---------------------------------------------------------------------
            Rectangle {
                id: toolbar
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 48
                height: 60
                width: tools.implicitWidth + 24
                radius: 30
                color: Theme.surfaceContainerHigh
                border.width: 1
                border.color: Theme.outlineVariant

                // keeps clicks on the bar away from the picking area behind it
                MouseArea {
                    anchors.fill: parent
                    hoverEnabled: true
                }

                Row {
                    id: tools
                    anchors.centerIn: parent
                    spacing: 6

                    Repeater {
                        model: win.modes

                        delegate: Chip {
                            required property string modelData
                            anchors.verticalCenter: parent.verticalCenter
                            text: modelData === "region" ? "Region" : modelData === "window" ? "Window" : "Screen"
                            active: Capture.mode === modelData
                            onClicked: Capture.mode = modelData
                        }
                    }

                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        width: 1
                        height: 24
                        color: Theme.outlineVariant
                    }

                    Chip {
                        anchors.verticalCenter: parent.verticalCenter
                        text: "Screenshot"
                        active: Capture.kind === "shot"
                        onClicked: Capture.kind = "shot"
                    }
                    Chip {
                        anchors.verticalCenter: parent.verticalCenter
                        text: "Record"
                        active: Capture.kind === "record"
                        dim: Capture.recorder === ""
                        activeColor: Theme.errorContainer
                        activeText: Theme.cOnErrorContainer
                        onClicked: Capture.kind = "record"
                    }

                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        width: 1
                        height: 24
                        color: Theme.outlineVariant
                    }

                    Chip {
                        anchors.verticalCenter: parent.verticalCenter
                        text: Config.captureDelay > 0 ? "Delay " + Config.captureDelay + " s" : "No delay"
                        active: Config.captureDelay > 0
                        onClicked: win.cycleDelay()
                    }
                    Chip {
                        anchors.verticalCenter: parent.verticalCenter
                        visible: Capture.kind === "shot"
                        text: "Read text"
                        active: Capture.ocr
                        onClicked: Capture.ocr = !Capture.ocr
                    }
                    Chip {
                        anchors.verticalCenter: parent.verticalCenter
                        visible: Capture.kind === "shot" && !Capture.ocr
                        text: "Copy"
                        active: Config.captureCopy === 1
                        onClicked: win.toggleOpt("captureCopy")
                    }
                    Chip {
                        anchors.verticalCenter: parent.verticalCenter
                        visible: Capture.kind === "shot" && !Capture.ocr
                        text: "Save"
                        active: Config.captureSave === 1
                        onClicked: win.toggleOpt("captureSave")
                    }
                    Chip {
                        anchors.verticalCenter: parent.verticalCenter
                        visible: Capture.kind === "shot" && !Capture.ocr
                        text: "Pointer"
                        active: Config.captureCursor === 1
                        onClicked: Config.set("captureCursor", Config.captureCursor === 1 ? 0 : 1)
                    }
                    Chip {
                        anchors.verticalCenter: parent.verticalCenter
                        visible: Capture.kind === "record"
                        text: Capture.audioSummary
                        active: win.showAudio || Capture.audioSummary !== "Audio off"
                        onClicked: {
                            win.showAudio = !win.showAudio;
                            win.showRecent = false;
                            if (win.showAudio)
                                Capture.refreshApps();
                        }
                    }
                    Chip {
                        anchors.verticalCenter: parent.verticalCenter
                        text: "Recent"
                        active: win.showRecent
                        onClicked: {
                            win.showRecent = !win.showRecent;
                            win.showAudio = false;
                        }
                    }

                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        width: 1
                        height: 24
                        color: Theme.outlineVariant
                    }

                    // the button that captures (or stops the recording that is running)
                    Rectangle {
                        id: goBtn
                        readonly property bool stopping: Capture.kind === "record" && Recording.active
                        readonly property bool ready: goBtn.stopping || Capture.mode === "screen" || !!win.hole
                        anchors.verticalCenter: parent.verticalCenter
                        height: 42
                        width: goLabel.implicitWidth + 40
                        radius: 21
                        color: goBtn.stopping ? Theme.errorContainer : Capture.kind === "record" ? Theme.error : Theme.primary
                        opacity: goBtn.ready ? 1 : 0.4

                        Text {
                            id: goLabel
                            anchors.centerIn: parent
                            text: goBtn.stopping ? "Stop  " + Recording.format(Recording.seconds) : Capture.kind === "record" ? "Start recording" : Capture.ocr ? "Read text" : "Capture"
                            color: goBtn.stopping ? Theme.cOnErrorContainer : Capture.kind === "record" ? Theme.cOnError : Theme.cOnPrimary
                            font.family: Theme.fontText
                            font.pixelSize: 15
                            font.weight: Theme.weightBold
                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: win.go()
                        }
                    }
                }
            }
        }
    }
}
