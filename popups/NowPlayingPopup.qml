import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Wayland
import Quickshell.Widgets
import qs
import qs.components
import qs.services

// Short-lived card that drops in under the bar when the song changes: blurred
// cover art as the background, the cover as a thumbnail, title, "artist • album"
// and playback controls. One window, shown on whichever monitor has focus.
PanelWindow {
    id: win

    property bool shown: false
    property var target: Quickshell.screens[0]

    // how long the card stays up before leaving by itself
    readonly property int visibleMs: 3000


    screen: win.target
    visible: win.shown || card.opacity > 0.01
    color: "transparent"

    anchors {
        top: true
    }
    margins {
        top: Theme.barHeight + Theme.barMargin * 2
    }

    implicitWidth: card.width + 24
    implicitHeight: card.height + 24
    exclusionMode: ExclusionMode.Ignore

    WlrLayershell.namespace: "now-playing"
    WlrLayershell.layer: WlrLayer.Overlay

    // only the card takes the mouse, the rest of the window is click-through
    mask: Region {
        item: card
    }

    function show() {
        const mon = Compositor.focusedMonitor;
        let s = null;
        if (mon)
            s = Quickshell.screens.find(x => x.name === mon.name);
        win.target = s ? s : Quickshell.screens[0];
        win.shown = true;
        hideTimer.restart();
    }

    function hide() {
        hideTimer.stop();
        win.shown = false;
    }

    Connections {
        target: NowPlaying

        function onSongChanged() {
            // stay out of the way while another popup is open
            if (Popups.active === "")
                win.show();
        }
    }

    // opening another popup (the calendar) sends this one away
    Connections {
        target: Popups

        function onActiveChanged() {
            if (Popups.active !== "")
                win.hide();
        }
    }

    Timer {
        id: hideTimer
        interval: win.visibleMs
        onTriggered: win.shown = false
    }

    Item {
        id: card

        width: 486
        height: 84
        anchors.horizontalCenter: parent.horizontalCenter

        // drops in with a spring, leaves with the same curve
        y: win.shown ? 8 : -height
        opacity: win.shown ? 1 : 0
        scale: win.shown ? 1 : 0.92
        transformOrigin: Item.Top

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
        Behavior on scale {
            NumberAnimation {
                duration: Theme.durLong
                easing.type: Theme.easeSpatial
                easing.overshoot: Theme.overshoot
            }
        }

        // background: the cover, blurred and dimmed, clipped to the pill
        ClippingRectangle {
            anchors.fill: parent
            radius: card.height / 2
            color: Theme.surfaceContainerHigh

            Image {
                id: bgArt
                anchors.fill: parent
                source: NowPlaying.artUrl
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                cache: true
                visible: false
            }

            MultiEffect {
                anchors.fill: parent
                source: bgArt
                visible: bgArt.status === Image.Ready
                blurEnabled: true
                blur: 1.0
                blurMax: 48
                autoPaddingEnabled: false
            }

            // keeps the text readable whatever the cover looks like
            Rectangle {
                anchors.fill: parent
                color: Qt.alpha(Theme.surface, 0.62)
            }
        }

        // clicking the card body dismisses it; the buttons sit above this
        MouseArea {
            anchors.fill: parent
            onClicked: win.hide()
        }

        // thumbnail, with a note glyph when there is no cover
        ClippingRectangle {
            id: art
            // equal margin above, below and to the left: (84 - 58) / 2
            x: 13
            anchors.verticalCenter: parent.verticalCenter
            width: 58
            height: 58
            radius: Theme.shapeMd
            color: Theme.primaryContainer

            Text {
                anchors.centerIn: parent
                visible: thumb.status !== Image.Ready
                text: ""
                color: Theme.cOnPrimaryContainer
                font.family: Theme.fontIcon
                font.pixelSize: 24
            }

            Image {
                id: thumb
                anchors.fill: parent
                source: NowPlaying.artUrl
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                cache: true
                visible: status === Image.Ready
            }
        }

        Column {
            anchors {
                left: art.right
                leftMargin: 16
                right: controls.left
                rightMargin: 14
                verticalCenter: parent.verticalCenter
            }
            spacing: 3

            // long text scrolls; the card only stays up a few seconds, so it starts
            // moving sooner than in the panel
            MarqueeText {
                width: parent.width
                active: win.shown
                pause: 600
                speed: 45
                text: NowPlaying.title
                color: Theme.cOnSurface
                pixelSize: 16
                bold: true
            }

            // artist and album scroll together as one line, if the line is too long
            MarqueeText {
                width: parent.width
                active: win.shown
                pause: 600
                speed: 45
                text: [NowPlaying.artist, NowPlaying.album].filter(s => s !== "").join("  •  ")
                color: Theme.cOnSurfaceVariant
                pixelSize: 13
            }
        }

        Row {
            id: controls
            anchors {
                right: parent.right
                rightMargin: 20
                verticalCenter: parent.verticalCenter
            }
            spacing: 4

            IconButton {
                anchors.verticalCenter: parent.verticalCenter
                icon: Theme.glyphPrev
                size: 38
                iconSize: 20
                enabled: NowPlaying.canPrevious
                onClicked: NowPlaying.previous()
            }

            // circle while playing, softer rounded square while paused
            IconButton {
                anchors.verticalCenter: parent.verticalCenter
                icon: NowPlaying.playing ? Theme.glyphPause : Theme.glyphPlay
                size: 48
                iconSize: 24
                radius: NowPlaying.playing ? 24 : 16
                color: Theme.primaryContainer
                iconColor: Theme.cOnPrimaryContainer
                enabled: NowPlaying.canToggle
                onClicked: NowPlaying.togglePlaying()
            }

            IconButton {
                anchors.verticalCenter: parent.verticalCenter
                icon: Theme.glyphNext
                size: 38
                iconSize: 20
                enabled: NowPlaying.canNext
                onClicked: NowPlaying.next()
            }
        }

        // hovering keeps it up, leaving restarts the countdown
        HoverHandler {
            onHoveredChanged: {
                if (hovered)
                    hideTimer.stop();
                else if (win.shown)
                    hideTimer.restart();
            }
        }
    }
}
