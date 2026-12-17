import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Wayland
import Quickshell.Widgets
import qs
import qs.components
import qs.services

// Player panel that drops in under the bar when the media half of the clock pill
// is clicked: blurred cover as the background, a big cover with the cava bars along
// its bottom edge, track info, a seek bar, controls, and (with more than one player
// open) chips to pick which one the widget controls.
PanelWindow {
    id: win

    readonly property bool shown: Popups.active === "media"
    property var target: Quickshell.screens[0]

    readonly property int pad: 20
    readonly property int coverSize: 300
    readonly property int barsHeight: 52
    // the lyrics column to the right of the player, and the space before it
    readonly property int lyricsWidth: 320
    readonly property int lyricsGap: 24
    // the card without lyrics; with them it grows to the right by gap + width
    readonly property int baseWidth: win.coverSize + win.pad * 2

    // seek bar: while you drag (and a moment after letting go) show the drag
    // position, so the bar does not jump back before the player has caught up
    property bool seeking: false
    property real seekFraction: 0
    readonly property real fraction: NowPlaying.length > 0 ? Math.min(1, NowPlaying.position / NowPlaying.length) : 0
    readonly property real shownFraction: win.seeking ? win.seekFraction : win.fraction

    function fmt(sec) {
        const s = Math.max(0, Math.floor(sec));
        const r = s % 60;
        return Math.floor(s / 60) + ":" + (r < 10 ? "0" : "") + r;
    }

    onShownChanged: {
        if (win.shown) {
            // open on the focused monitor
            const mon = Compositor.focusedMonitor;
            let s = null;
            if (mon)
                s = Quickshell.screens.find(x => x.name === mon.name);
            win.target = s ? s : Quickshell.screens[0];
        }
        // cava runs only while the panel is open
        Cava.want("media-panel", win.shown);
        // the window stays up while the card slides out
        if (!win.shown)
            leaveHold.restart();
    }

    Timer {
        id: leaveHold
        interval: Theme.durLong + 250
    }

    screen: win.target
    visible: win.shown || leaveHold.running
    color: "transparent"

    anchors {
        top: true
    }
    margins {
        top: Theme.barHeight + Theme.barMargin * 2
    }

    // wide enough for the lyrics panel on either side, so the card stays centred
    // and the window never changes size (the empty part is click-through)
    implicitWidth: win.baseWidth + (win.lyricsWidth + win.lyricsGap) * 2 + 24
    implicitHeight: card.height + 24
    exclusionMode: ExclusionMode.Ignore

    WlrLayershell.namespace: "media-panel"
    WlrLayershell.layer: WlrLayer.Overlay
    // the keyboard goes to it while it is open, so Escape can close it
    WlrLayershell.keyboardFocus: win.shown ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    Shortcut {
        sequence: "Escape"
        enabled: win.shown
        onActivated: Popups.close("media")
    }

    // only the card takes the mouse, the rest of the window is click-through
    mask: Region {
        item: card
    }

    // a click anywhere else closes it
    FocusGrab {
        windows: [win]
        active: win.shown
        onCleared: Popups.closedFromOutside("media")
    }

    // MPRIS does not push the position, so ask for it while the panel is open
    Timer {
        interval: 250
        repeat: true
        running: win.shown && NowPlaying.playing
        onTriggered: NowPlaying.refreshPosition()
    }

    Timer {
        id: seekHold
        interval: 500
        onTriggered: win.seeking = false
    }

    Item {
        id: card

        // stays centred under the clock while the lyrics make it wider
        width: win.baseWidth + Math.max(0, card.lyricsExtent)
        height: content.height + win.pad * 2
        x: (parent.width - width) / 2

        // drops in with a spring, leaves with the same curve
        y: win.shown ? 8 : -height
        // slide only: fading or scaling a blurred, clipped card means re-rendering it
        // offscreen on every frame

        Behavior on y {
            NumberAnimation {
                duration: Theme.durLong
                easing.type: Theme.easeSpatial
                easing.overshoot: Theme.overshoot
            }
        }

        // how far the card reaches past the player to hold the lyrics
        property real lyricsExtent: Lyrics.available ? win.lyricsWidth + win.lyricsGap : 0

        // no animation on purpose: growing or shrinking the card live, with the blurred
        // clipped background, stuttered however it was done; the lyrics fade in and out
        // instead (see lyricsColumn)

        // background: the cover, blurred and dimmed, same look as the song-change popup;
        // one panel that gets wider to the right while lyrics are showing
        ClippingRectangle {
            anchors.fill: parent
            radius: Theme.shapeXxl
            color: Theme.surfaceContainerHigh

            // the blur is drawn at the widest size and only clipped by the card, so it is not
            // recomputed on every frame while the card grows or shrinks
            Image {
                id: bgArt
                width: win.baseWidth + win.lyricsWidth + win.lyricsGap
                height: parent.height
                source: NowPlaying.artUrl
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                cache: true
                visible: false
            }

            MultiEffect {
                width: bgArt.width
                height: bgArt.height
                source: bgArt
                visible: bgArt.status === Image.Ready
                blurEnabled: true
                blur: 1.0
                blurMax: 64
                autoPaddingEnabled: false
            }

            // keeps the text readable whatever the cover looks like
            Rectangle {
                anchors.fill: parent
                color: Qt.alpha(tint.shade, 0.68)
            }
        }

        Column {
            id: content
            x: win.pad
            y: win.pad
            width: card.width - win.pad * 2
            spacing: 14

            // ---- player chips, only when there is a choice; they scroll sideways when many
            PlayerChips {
                width: parent.width
            }

            // ---- the player (cover and info) and, beside it, the lyrics ----------
            Item {
                id: body

                readonly property bool lyricsOpen: win.shown && Lyrics.available

                // the lines are built a moment after the panel starts opening, so creating
                // them does not stall the opening animation
                property bool listReady: false
                onLyricsOpenChanged: {
                    if (body.lyricsOpen)
                        listDelay.restart();
                    else {
                        listDelay.stop();
                        body.listReady = false;
                        lineList.settled = false;
                    }
                }
                Timer {
                    id: listDelay
                    interval: 250
                    onTriggered: {
                        body.listReady = true;
                        settle.restart();
                    }
                }

                // the list jumps to the line being sung when it is built, and only follows
                // with the slow glide after that
                Timer {
                    id: settle
                    interval: 80
                    onTriggered: lineList.settled = true
                }

                width: parent.width
                height: leftColumn.height

                Column {
                    id: leftColumn
                    width: win.coverSize
                    spacing: 14

            // ---- big cover, with the visualiser along its bottom edge ---------
            ClippingRectangle {
                width: win.coverSize
                height: win.coverSize
                radius: Theme.shapeXl
                color: Theme.primaryContainer

                CoverTint {
                    id: tint
                    tinted: Config.playerTint === 1
                }

                Text {
                    anchors.centerIn: parent
                    visible: coverImage.status !== Image.Ready
                    text: Theme.glyphMusic
                    color: Theme.cOnPrimaryContainer
                    font.family: Theme.fontIcon
                    font.pixelSize: 72
                }

                Image {
                    id: coverImage
                    anchors.fill: parent
                    source: NowPlaying.artUrl
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                    cache: true
                    visible: status === Image.Ready
                }

                // darkens the bottom so the bars read on any cover
                Rectangle {
                    anchors {
                        left: parent.left
                        right: parent.right
                        bottom: parent.bottom
                    }
                    height: 96

                    gradient: Gradient {
                        GradientStop {
                            position: 0
                            color: "transparent"
                        }
                        GradientStop {
                            position: 1
                            color: Qt.rgba(0, 0, 0, 0.6)
                        }
                    }
                }

                Row {
                    anchors {
                        left: parent.left
                        leftMargin: 14
                        right: parent.right
                        rightMargin: 14
                        bottom: parent.bottom
                        bottomMargin: 14
                    }
                    spacing: 3

                    Repeater {
                        model: Cava.bands

                        delegate: Item {
                            id: slot

                            required property int index

                            width: (win.coverSize - 28 - 3 * (Cava.bands - 1)) / Cava.bands
                            height: win.barsHeight

                            Rectangle {
                                anchors.bottom: parent.bottom
                                width: parent.width
                                height: Math.max(4, (Cava.levels[slot.index] || 0) * win.barsHeight)
                                radius: width / 2
                                color: Theme.cOnSurface
                                opacity: 0.9
                            }
                        }
                    }
                }
            }

            // ---- track info --------------------------------------------------
            Column {
                width: parent.width
                spacing: 3

                // long titles scroll
                MarqueeText {
                    width: parent.width
                    active: win.shown
                    text: NowPlaying.title !== "" ? NowPlaying.title : "Nothing playing"
                    color: Theme.cOnSurface
                    pixelSize: 20
                    bold: true
                }

                // artist and album scroll together as one line, if the line is too long
                MarqueeText {
                    width: parent.width
                    visible: text !== ""
                    active: win.shown
                    text: [NowPlaying.artist, NowPlaying.album].filter(s => s !== "").join("  •  ")
                    color: Theme.cOnSurfaceVariant
                    pixelSize: 14
                }
            }

                }

                // ---- lyrics (Kaiku) ---------------------------------------------------
                // All the lines, scrolling so the one being sung stays near the middle
                // and gliding as it changes; the line being sung is big and lit, with its
                // words lighting up one by one when the lyrics are timed per word, and
                // the others fade with their distance from it. Untimed lyrics are shown
                // plain and scroll with the mouse wheel.
                Item {
                    id: lyricsColumn

                    x: win.coverSize + win.lyricsGap
                    width: win.lyricsWidth
                    height: body.height
                    opacity: body.lyricsOpen ? 1 : 0
                    visible: opacity > 0.01

                    Behavior on opacity {
                        NumberAnimation {
                            duration: Theme.durMedium
                            easing.type: Theme.easeEffects
                        }
                    }

                    // back to the line being sung after scrolling away
                    Rectangle {
                        id: resync
                        z: 2
                        anchors.horizontalCenter: parent.horizontalCenter
                        anchors.bottom: parent.bottom
                        anchors.bottomMargin: 6
                        width: resyncText.implicitWidth + 28
                        height: 32
                        radius: Theme.shapeFull
                        color: tint.hi
                        opacity: lineList.userScrolling && Lyrics.synced ? 1 : 0
                        visible: opacity > 0.01
                        scale: resyncMouse.pressed ? 0.95 : 1

                        Behavior on opacity {
                            NumberAnimation {
                                duration: Theme.durMedium
                                easing.type: Theme.easeEffects
                            }
                        }
                        Behavior on scale {
                            NumberAnimation {
                                duration: Theme.durShort
                            }
                        }

                        Text {
                            id: resyncText
                            anchors.centerIn: parent
                            text: "Current line"
                            color: tint.hiOn
                            font.family: Theme.fontText
                            font.pixelSize: 13
                            font.weight: Theme.weightBold
                        }

                        MouseArea {
                            id: resyncMouse
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: lineList.userScrolling = false
                        }
                    }

                    // catches the wheel where no line is (above the first, below the last)
                    MouseArea {
                        anchors.fill: parent
                        z: -1
                        acceptedButtons: Qt.NoButton
                        onWheel: e => lineList.scrollWheel(e)
                    }

                    ListView {
                        id: lineList

                        anchors.fill: parent
                        clip: true
                        model: body.listReady ? Lyrics.lines : []
                        interactive: !Lyrics.synced
                        boundsBehavior: Flickable.StopAtBounds

                        // the line being sung rests between 35% and 55% of the way down
                        currentIndex: Lyrics.synced && body.listReady ? Lyrics.index : -1
                        // scrolling by hand lets go of the line being sung; the "current line"
                        // button (or clicking a line) brings the list back to it
                        property bool userScrolling: false
                        property bool settled: false
                        highlightRangeMode: Lyrics.synced && !lineList.userScrolling ? ListView.StrictlyEnforceRange : ListView.NoHighlightRange
                        preferredHighlightBegin: height * 0.35
                        preferredHighlightEnd: height * 0.55
                        highlightMoveDuration: lineList.settled ? 450 : 0
                        highlightMoveVelocity: -1
                        highlightFollowsCurrentItem: true
                        // a new song starts at its current line again
                        Connections {
                            target: Lyrics
                            function onLinesChanged() {
                                lineList.userScrolling = false;
                            }
                        }

                        // the range enforcement would hold a timed list in place, so the wheel
                        // moves it directly (untimed lyrics scroll natively)
                        function scrollWheel(e) {
                            if (!Lyrics.synced)
                                return;
                            lineList.userScrolling = true;
                            // Wayland usually reports pixel steps even for a wheel, so those are scaled too
                            const dy = e.pixelDelta.y !== 0 ? e.pixelDelta.y * 4 : e.angleDelta.y * 2.4;
                            const lo = lineList.originY;
                            const hi = lineList.originY + Math.max(0, lineList.contentHeight - lineList.height);
                            lineList.contentY = Math.max(lo, Math.min(hi, lineList.contentY - dy));
                        }

                        header: Item {
                            width: 1
                            height: lineList.height * 0.35
                        }
                        footer: Item {
                            width: 1
                            height: lineList.height * 0.45
                        }

                        delegate: Item {
                            id: lineItem

                            required property var modelData
                            required property int index

                            readonly property int distance: Lyrics.synced && Lyrics.index >= 0 ? Math.abs(index - Lyrics.index) : 1
                            readonly property bool current: Lyrics.synced && index === Lyrics.index
                            readonly property bool wordLit: lineItem.current && Lyrics.wordSynced && modelData.words.length > 0

                            // the line as rich text, the words reached so far lit
                            readonly property string rich: {
                                if (!lineItem.wordLit)
                                    return "";
                                const words = modelData.words;
                                const sep = words.some(w => /\s/.test(w.text)) ? "" : " ";
                                const lit = String(tint.hi);
                                const dim = String(Theme.cOnSurfaceVariant);
                                let out = "";
                                for (let i = 0; i < words.length; i++) {
                                    const t = words[i].text.replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;");
                                    out += '<font color="' + (i <= Lyrics.word ? lit : dim) + '">' + t + '</font>' + (i < words.length - 1 ? sep : "");
                                }
                                return out;
                            }

                            width: lineList.width
                            height: lineText.implicitHeight + 16

                            // click a line to jump the song to it
                            MouseArea {
                                id: lineMouse
                                anchors.fill: parent
                                enabled: Lyrics.synced && NowPlaying.canSeek
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onWheel: e => lineList.scrollWheel(e)
                                onClicked: {
                                    NowPlaying.seekTo(lineItem.modelData.t / 1000);
                                    lineList.userScrolling = false;
                                }
                            }

                            Text {
                                id: lineText
                                y: 8
                                width: parent.width
                                text: lineItem.wordLit ? lineItem.rich : lineItem.modelData.text
                                textFormat: lineItem.wordLit ? Text.StyledText : Text.PlainText
                                wrapMode: Text.Wrap
                                color: lineItem.current ? (lineItem.wordLit ? Theme.cOnSurfaceVariant : tint.hi) : Theme.cOnSurface
                                opacity: !Lyrics.synced ? 0.8 : lineItem.current ? 1 : Math.max(lineMouse.containsMouse ? 0.85 : 0.15, 0.55 - 0.15 * (lineItem.distance - 1))
                                font.family: Theme.fontText
                                font.weight: Theme.weightBold
                                font.pixelSize: lineItem.current ? 24 : 18

                                Behavior on opacity {
                                    NumberAnimation {
                                        duration: 300
                                    }
                                }
                                Behavior on font.pixelSize {
                                    NumberAnimation {
                                        duration: 250
                                        easing.type: Easing.OutCubic
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // ---- seek bar and controls --------------------------------------------
            Item {
                id: bottom

                readonly property bool wide: Lyrics.available
                readonly property int rowHeight: 64
                // wide: [prev play next]  [ bar and times ]  [shuffle repeat]
                readonly property real seekX: 176 + 20
                readonly property real seekWidth: bottom.width - bottom.seekX - (40 + 8 + 40) - 20

                width: parent.width
                height: bottom.wide ? bottom.rowHeight : seekColumn.height + 14 + bottom.rowHeight

                // no animation on the height: it is the card's height, and so the window's, and
                // resizing the window on every frame is what stutters

            // ---- seek bar and times -------------------------------------------
            // Below the cover and above the controls; with lyrics they share one row,
            // the bar filling the space between the playback buttons and shuffle/repeat.
            Column {
                id: seekColumn
                x: bottom.wide ? bottom.seekX : 0
                y: bottom.wide ? (bottom.rowHeight - height) / 2 : 0
                width: bottom.wide ? bottom.seekWidth : bottom.width
                spacing: 2

                Behavior on x {
                    NumberAnimation {
                        duration: 460
                        easing.type: Easing.OutCubic
                    }
                }
                Behavior on y {
                    NumberAnimation {
                        duration: 460
                        easing.type: Easing.OutCubic
                    }
                }
                Behavior on width {
                    NumberAnimation {
                        duration: 460
                        easing.type: Easing.OutCubic
                    }
                }

                Item {
                    id: seekBar

                    width: parent.width
                    height: 22

                    readonly property real handleX: win.shownFraction * seekBar.width

                    // the track
                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width
                        height: 6
                        radius: 3
                        color: Theme.outlineVariant
                    }

                    // the played part
                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        width: Math.max(0, seekBar.handleX - 3)
                        height: 6
                        radius: 3
                        color: tint.hi

                        Behavior on width {
                            enabled: !win.seeking
                            NumberAnimation {
                                duration: 250
                            }
                        }
                    }

                    // the handle
                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        x: Math.min(seekBar.width - width, Math.max(0, seekBar.handleX - width / 2))
                        width: seekMouse.pressed ? 6 : 4
                        height: 20
                        radius: width / 2
                        color: tint.hi

                        Behavior on x {
                            enabled: !win.seeking
                            NumberAnimation {
                                duration: 250
                            }
                        }
                        Behavior on width {
                            NumberAnimation {
                                duration: Theme.durShort
                            }
                        }
                    }

                    MouseArea {
                        id: seekMouse
                        anchors.fill: parent
                        enabled: NowPlaying.canSeek && NowPlaying.length > 0
                        cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor

                        function fractionAt(x) {
                            return Math.max(0, Math.min(1, x / width));
                        }

                        onPressed: m => {
                            seekHold.stop();
                            win.seeking = true;
                            win.seekFraction = seekMouse.fractionAt(m.x);
                        }
                        onPositionChanged: m => {
                            if (pressed)
                                win.seekFraction = seekMouse.fractionAt(m.x);
                        }
                        onReleased: {
                            NowPlaying.seekTo(win.seekFraction * NowPlaying.length);
                            seekHold.restart();
                        }
                        onCanceled: seekHold.restart()
                        // scrolling over the bar skips 5 seconds
                        onWheel: w => NowPlaying.seekTo(NowPlaying.position + (w.angleDelta.y > 0 ? 5 : -5))
                    }
                }

                Item {
                    width: parent.width
                    height: 16

                    Text {
                        anchors.left: parent.left
                        text: win.fmt(win.shownFraction * NowPlaying.length)
                        color: Theme.cOnSurfaceVariant
                        font.family: Theme.fontText
                        font.weight: Theme.weightText
                        font.pixelSize: Theme.textSm
                    }

                    Text {
                        anchors.right: parent.right
                        text: win.fmt(NowPlaying.length)
                        color: Theme.cOnSurfaceVariant
                        font.family: Theme.fontText
                        font.weight: Theme.weightText
                        font.pixelSize: Theme.textSm
                    }
                }
            }

            // ---- controls ----------------------------------------------------
            // Centred under the cover, shuffle and repeat either side. With lyrics the
            // playback buttons move left and shuffle and repeat to the right end, so the
            // row spans the card.
            Item {
                id: controls
                width: bottom.width
                height: bottom.rowHeight
                y: bottom.wide ? 0 : seekColumn.height + 14
                Behavior on y {
                    NumberAnimation {
                        duration: 460
                        easing.type: Easing.OutCubic
                    }
                }

                readonly property bool wide: Lyrics.available
                readonly property real mainX: controls.wide ? 0 : (controls.width - main.width) / 2

                IconButton {
                    id: shuffleButton
                    y: (parent.height - height) / 2
                    x: controls.wide ? controls.width - repeatButton.width - 8 - width : controls.mainX - 8 - width
                    icon: Theme.glyphShuffle
                    size: 40
                    iconSize: 20
                    iconColor: NowPlaying.shuffle ? tint.hi : Theme.cOnSurfaceVariant
                    enabled: NowPlaying.shuffleSupported
                    onClicked: NowPlaying.toggleShuffle()

                    Behavior on x {
                        NumberAnimation {
                            duration: Theme.durLong
                            easing.type: Theme.easeSpatial
                            easing.overshoot: Theme.overshoot
                        }
                    }
                }

                Row {
                    id: main
                    x: controls.mainX
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 8

                    Behavior on x {
                        NumberAnimation {
                            duration: Theme.durLong
                            easing.type: Theme.easeSpatial
                            easing.overshoot: Theme.overshoot
                        }
                    }

                    IconButton {
                        anchors.verticalCenter: parent.verticalCenter
                        icon: Theme.glyphPrev
                        size: 48
                        iconSize: 26
                        enabled: NowPlaying.canPrevious
                        onClicked: NowPlaying.previous()
                    }

                    // circle while playing, softer rounded square while paused
                    IconButton {
                        anchors.verticalCenter: parent.verticalCenter
                        icon: NowPlaying.playing ? Theme.glyphPause : Theme.glyphPlay
                        size: 64
                        iconSize: 30
                        radius: NowPlaying.playing ? 32 : 22
                        color: tint.container
                        iconColor: tint.containerText
                        enabled: NowPlaying.canToggle
                        onClicked: NowPlaying.togglePlaying()
                    }

                    IconButton {
                        anchors.verticalCenter: parent.verticalCenter
                        icon: Theme.glyphNext
                        size: 48
                        iconSize: 26
                        enabled: NowPlaying.canNext
                        onClicked: NowPlaying.next()
                    }
                }

                IconButton {
                    id: repeatButton
                    y: (parent.height - height) / 2
                    x: controls.wide ? controls.width - width : controls.mainX + main.width + 8
                    icon: NowPlaying.loopMode === "track" ? Theme.glyphRepeatOnce : Theme.glyphRepeat
                    size: 40
                    iconSize: 20
                    iconColor: NowPlaying.loopMode !== "none" ? tint.hi : Theme.cOnSurfaceVariant
                    enabled: NowPlaying.loopSupported
                    onClicked: NowPlaying.cycleLoop()

                    Behavior on x {
                        NumberAnimation {
                            duration: Theme.durLong
                            easing.type: Theme.easeSpatial
                            easing.overshoot: Theme.overshoot
                        }
                    }
                }
            }
            }
        }
    }
}
