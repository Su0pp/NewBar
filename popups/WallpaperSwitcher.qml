import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Widgets
import qs
import qs.components
import qs.services

// Wallpaper switcher: a panel along the bottom of the screen with the pictures
// of the wallpaper folder as a carousel (the selected one big in the middle, its
// neighbours smaller to each side), the name under it, and a search bar. Type to
// filter, ← → (or the scroll wheel) to move, Enter or a click on the middle one
// to set it, Esc to close. The wallpaper itself is set through hyprpaper.
PanelWindow {
    id: win

    readonly property bool shown: Popups.active === "wallpaper"
    property var target: Quickshell.screens[0]

    readonly property string monitorName: win.target ? win.target.name : ""
    readonly property int panelWidth: Math.min(1500, (win.target ? win.target.width : 1500) - 32)
    // carousel, name row and search bar stacked with their gaps, so they never overlap
    readonly property int panelHeight: Math.round(300 * win.sc + 154)
    readonly property int pad: 24

    // everything is drawn at this scale so the carousel fits narrower screens
    readonly property real sc: Math.max(0.5, Math.min(1.15, (win.panelWidth - win.pad * 2) / 1400))

    // what the search bar lets through
    readonly property string query: search.text.trim().toLowerCase()
    readonly property var items: Wallpaper.files.filter(f => win.query === "" || Wallpaper.nameOf(f).toLowerCase().indexOf(win.query) !== -1)
    property int index: 0
    // the carousel position follows the index with an animation
    property real pos: 0
    // true while the carousel is being dragged with the mouse
    property bool dragging: false
    readonly property string current: Wallpaper.byMonitor[win.monitorName] || Wallpaper.fallback
    readonly property string selected: win.index >= 0 && win.index < win.items.length ? win.items[win.index] : ""

    // size and place of the item d steps from the middle: width, centre and opacity
    // are read off these tables, with straight lines in between, so items glide
    readonly property var widthTable: [420, 294, 186, 118, 118].map(w => w * win.sc)
    readonly property real gap: 14 * win.sc
    readonly property var centerTable: {
        const w = win.widthTable;
        const c = [0];
        for (let k = 0; k < w.length - 1; k++)
            c.push(c[k] + w[k] / 2 + win.gap + w[k + 1] / 2);
        return c;
    }
    readonly property var opacityTable: [1, 1, 0.85, 0.5, 0]

    function interp(table, d) {
        const a = Math.min(Math.abs(d), table.length - 1.001);
        const i = Math.floor(a);
        return table[i] + (table[i + 1] - table[i]) * (a - i);
    }

    // which wallpaper sits under this x position of the carousel (-1 for none)
    function indexAtX(px, cw) {
        let best = -1;
        let bestD = 99;
        const lo = Math.max(0, Math.floor(win.pos) - 4);
        const hi = Math.min(win.items.length - 1, Math.ceil(win.pos) + 4);
        for (let i = lo; i <= hi; i++) {
            const d = i - win.pos;
            const w = win.interp(win.widthTable, d);
            const cx = cw / 2 + (d < 0 ? -1 : 1) * win.interp(win.centerTable, d);
            if (Math.abs(px - cx) <= w / 2 && Math.abs(d) < bestD) {
                best = i;
                bestD = Math.abs(d);
            }
        }
        return best;
    }

    function move(by) {
        if (win.items.length === 0)
            return;
        win.index = Math.max(0, Math.min(win.items.length - 1, win.index + by));
    }

    function applySelected() {
        if (win.selected !== "")
            Wallpaper.apply(win.selected, win.monitorName);
    }

    function indexOfCurrent() {
        let i = win.items.indexOf(win.current);
        // the path hyprpaper reports can be spelled differently (a symlink, ~): fall back to the file name
        if (i < 0 && win.current !== "") {
            const base = win.current.split("/").pop();
            i = win.items.findIndex(f => f.split("/").pop() === base);
        }
        return i >= 0 ? i : 0;
    }

    onIndexChanged: {
        if (!win.dragging)
            win.pos = win.index;
    }

    // a new search starts from the first match
    onQueryChanged: {
        win.index = 0;
        win.pos = 0;
    }

    onShownChanged: {
        if (win.shown) {
            const mon = Compositor.focusedMonitor;
            const s = mon ? Quickshell.screens.find(x => x.name === mon.name) : null;
            win.target = s ? s : Quickshell.screens[0];
            search.text = "";
            Wallpaper.reload();
            Wallpaper.refresh();
            // open on the wallpaper that is showing now
            win.index = win.indexOfCurrent();
            win.pos = win.index;
            search.forceActiveFocus();
        }
    }

    // the folder listing arrives a moment after opening
    Connections {
        target: Wallpaper

        function onFilesChanged() {
            if (win.shown && win.query === "") {
                win.index = win.indexOfCurrent();
                win.pos = win.index;
            }
        }
    }

    Behavior on pos {
        enabled: !win.dragging

        NumberAnimation {
            duration: 320
            easing.type: Easing.OutCubic
        }
    }

    screen: win.target
    visible: win.shown || panel.y < win.height - 1
    color: "transparent"

    anchors {
        bottom: true
    }
    margins {
        bottom: 8
    }

    // fixed size: resizing a layer window while it animates stutters
    implicitWidth: win.panelWidth
    implicitHeight: win.panelHeight + 8
    exclusionMode: ExclusionMode.Ignore

    WlrLayershell.namespace: "wallpapers"
    WlrLayershell.layer: WlrLayer.Overlay
    // typing goes straight to the search bar
    WlrLayershell.keyboardFocus: win.shown ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    mask: Region {
        item: panel
    }

    FocusGrab {
        windows: [win]
        active: win.shown
        onCleared: Popups.closedFromOutside("wallpaper")
    }

    Rectangle {
        id: panel

        width: win.panelWidth
        height: win.panelHeight
        radius: Theme.shapeXxl
        color: Theme.surface
        border.width: 1
        border.color: Theme.outlineVariant

        // rises from the bottom edge with a spring
        y: win.shown ? 0 : win.height + 8
        opacity: win.shown ? 1 : 0
        transformOrigin: Item.Bottom

        Behavior on y {
            NumberAnimation {
                duration: Theme.durLong
                easing.type: Theme.easeSpatial
                easing.overshoot: Theme.overshoot
            }
        }
        Behavior on opacity {
            NumberAnimation {
                duration: Theme.durMedium
                easing.type: Theme.easeEffects
            }
        }

        // keeps clicks on the panel's padding from counting as "outside"
        MouseArea {
            anchors.fill: parent
            onWheel: w => win.move(w.angleDelta.y > 0 || w.angleDelta.x > 0 ? -1 : 1)
        }

        // ---- carousel ---------------------------------------------------
        Item {
            id: carousel
            x: 0
            y: 16
            width: parent.width
            height: 300 * win.sc + 20
            clip: true

            Repeater {
                model: win.items

                delegate: Item {
                    id: card

                    required property int index
                    required property string modelData

                    readonly property real d: card.index - win.pos
                    readonly property real near: Math.max(0, 1 - Math.abs(card.d))
                    readonly property bool isCurrent: card.modelData === win.current

                    visible: Math.abs(card.d) < 3.9
                    width: win.interp(win.widthTable, card.d)
                    height: card.width * 0.62
                    x: carousel.width / 2 + (card.d < 0 ? -1 : 1) * win.interp(win.centerTable, card.d) - card.width / 2
                    y: carousel.height / 2 - card.height / 2
                    z: 10 - Math.abs(card.d)
                    opacity: win.interp(win.opacityTable, card.d)

                    ClippingRectangle {
                        anchors.fill: parent
                        radius: 14 + 14 * card.near
                        color: Theme.surfaceContainerHighest

                        Image {
                            anchors.fill: parent
                            // only the ones on screen are loaded
                            source: card.visible ? "file://" + card.modelData : ""
                            fillMode: Image.PreserveAspectCrop
                            asynchronous: true
                            cache: true
                            sourceSize: Qt.size(720, 720)
                        }
                    }

                    // check mark on the wallpaper that is showing now
                    Rectangle {
                        visible: card.isCurrent
                        anchors {
                            top: parent.top
                            right: parent.right
                            topMargin: 10
                            rightMargin: 10
                        }
                        width: 28
                        height: 28
                        radius: 14
                        color: Theme.primary

                        Glyph {
                            anchors.fill: parent
                            icon: Theme.glyphCheck
                            color: Theme.cOnPrimary
                            size: 16
                        }
                    }
                }
            }

            // click a picture to select it (the middle one to set it), or drag the row
            // sideways to scroll through them
            MouseArea {
                id: dragArea
                anchors.fill: parent
                cursorShape: pressed && win.dragging ? Qt.ClosedHandCursor : Qt.PointingHandCursor

                property real startX: 0
                property real startPos: 0
                property real lastX: 0
                property real lastT: 0
                // scrolling speed in pictures per second, for a little glide on release
                property real velocity: 0
                property bool moved: false

                // distance between the middle picture and the next one
                readonly property real step: Math.max(1, win.centerTable[1])

                onPressed: m => {
                    startX = m.x;
                    startPos = win.pos;
                    lastX = m.x;
                    lastT = Date.now();
                    velocity = 0;
                    moved = false;
                }
                onPositionChanged: m => {
                    if (!pressed || win.items.length === 0)
                        return;
                    if (!moved && Math.abs(m.x - startX) < 6)
                        return;
                    moved = true;
                    win.dragging = true;
                    const now = Date.now();
                    const dt = Math.max(1, now - lastT);
                    velocity = velocity * 0.6 + (-(m.x - lastX) / step / dt * 1000) * 0.4;
                    lastX = m.x;
                    lastT = now;
                    win.pos = Math.max(0, Math.min(win.items.length - 1, startPos - (m.x - startX) / step));
                    win.index = Math.round(win.pos);
                }
                onReleased: m => {
                    if (moved) {
                        // glide a little further in the direction of the throw
                        const target = win.pos + Math.max(-4, Math.min(4, velocity * 0.2));
                        win.dragging = false;
                        win.index = Math.max(0, Math.min(win.items.length - 1, Math.round(target)));
                        win.pos = win.index;
                    } else {
                        const i = win.indexAtX(m.x, width);
                        if (i === win.index)
                            win.applySelected();
                        else if (i >= 0)
                            win.index = i;
                    }
                }
                onCanceled: {
                    win.dragging = false;
                    win.pos = win.index;
                }
                onWheel: w => win.move(w.angleDelta.y > 0 || w.angleDelta.x > 0 ? -1 : 1)
            }

            // nothing to show
            Column {
                anchors.centerIn: parent
                visible: win.items.length === 0
                spacing: 6

                Glyph {
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: 44
                    height: 44
                    icon: String.fromCodePoint(0xF02E9)
                    color: Theme.outline
                    size: 36
                }
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: win.query !== "" ? "No wallpaper matches “" + search.text.trim() + "”" : "No pictures found in " + Wallpaper.dir
                    color: Theme.cOnSurfaceVariant
                    font.family: Theme.fontText
                    font.weight: Theme.weightText
                    font.pixelSize: Theme.textMd
                }
            }
        }

        // ---- name, state, position ---------------------------------------------
        Row {
            anchors.horizontalCenter: parent.horizontalCenter
            y: carousel.y + carousel.height + 6
            height: 30
            spacing: 12
            visible: win.items.length > 0

            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: Wallpaper.nameOf(win.selected)
                color: Theme.cOnSurface
                font.family: Theme.fontText
                font.pixelSize: Theme.textLg
                font.weight: Theme.weightBold
            }

            Rectangle {
                visible: win.selected === win.current
                anchors.verticalCenter: parent.verticalCenter
                width: chipText.implicitWidth + 24
                height: 26
                radius: 13
                color: Theme.primary

                Text {
                    id: chipText
                    anchors.centerIn: parent
                    text: "On the desktop"
                    color: Theme.cOnPrimary
                    font.family: Theme.fontText
                    font.pixelSize: Theme.textSm
                    font.weight: Theme.weightBold
                }
            }

            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: (win.index + 1) + " / " + win.items.length
                color: Theme.primary
                font.family: Theme.fontText
                font.pixelSize: Theme.textMd
                font.weight: Theme.weightBold
            }
        }

        // ---- search bar --------------------------------------------------------
        Rectangle {
            id: searchBar
            x: win.pad
            y: parent.height - height - 20
            width: parent.width - win.pad * 2
            height: 48
            radius: height / 2
            color: Theme.surfaceContainerHighest
            border.width: search.activeFocus ? 2 : 0
            border.color: Theme.primary

            IconButton {
                id: backButton
                x: 6
                anchors.verticalCenter: parent.verticalCenter
                size: 36
                iconSize: 18
                icon: String.fromCodePoint(0xF004D)
                iconColor: Theme.primary
                onClicked: Popups.close("wallpaper")
            }

            TextInput {
                id: search
                anchors {
                    left: backButton.right
                    leftMargin: 8
                    right: clearButton.left
                    rightMargin: 8
                    verticalCenter: parent.verticalCenter
                }
                clip: true
                color: Theme.cOnSurface
                selectionColor: Theme.primary
                selectedTextColor: Theme.cOnPrimary
                font.family: Theme.fontText
                font.weight: Theme.weightText
                font.pixelSize: 15

                onAccepted: win.applySelected()

                Keys.onPressed: event => {
                    if (event.key === Qt.Key_Left) {
                        win.move(-1);
                        event.accepted = true;
                    } else if (event.key === Qt.Key_Right) {
                        win.move(1);
                        event.accepted = true;
                    } else if (event.key === Qt.Key_PageUp) {
                        win.move(-5);
                        event.accepted = true;
                    } else if (event.key === Qt.Key_PageDown) {
                        win.move(5);
                        event.accepted = true;
                    } else if (event.key === Qt.Key_Escape) {
                        Popups.close("wallpaper");
                        event.accepted = true;
                    }
                }

                Text {
                    visible: search.text === ""
                    anchors.verticalCenter: parent.verticalCenter
                    text: "Search wallpapers"
                    color: Theme.cOnSurfaceVariant
                    font: search.font
                }
            }

            IconButton {
                id: clearButton
                anchors {
                    right: parent.right
                    rightMargin: 6
                    verticalCenter: parent.verticalCenter
                }
                size: 36
                iconSize: 16
                icon: String.fromCodePoint(0xF0156)
                iconColor: Theme.cOnSurfaceVariant
                // clears the search; with nothing typed it closes the switcher
                onClicked: {
                    if (search.text !== "")
                        search.text = "";
                    else
                        Popups.close("wallpaper");
                }
            }
        }
    }
}
