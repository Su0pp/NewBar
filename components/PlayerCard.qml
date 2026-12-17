import QtQuick
import QtQuick.Effects
import Quickshell.Widgets
import qs
import qs.services

// The player as a card, for the hub: chips to pick between players (only when
// there is more than one), cover, title and artist, a seek bar with times, and
// shuffle / previous / play / next / repeat. Same controls as the media panel.
Rectangle {
    id: card

    // set to whether the card is on screen: nothing polls or scrolls while hidden
    property bool active: true

    property bool seeking: false
    property real seekFraction: 0
    readonly property real fraction: NowPlaying.length > 0 ? Math.min(1, NowPlaying.position / NowPlaying.length) : 0
    readonly property real shownFraction: card.seeking ? card.seekFraction : card.fraction

    function fmt(sec) {
        const s = Math.max(0, Math.floor(sec));
        const r = s % 60;
        return Math.floor(s / 60) + ":" + (r < 10 ? "0" : "") + r;
    }

    implicitHeight: content.height + 32
    radius: Theme.shapeXl
    color: Theme.surfaceContainerHigh

    // MPRIS does not push the position, so ask for it while the card is visible
    Timer {
        interval: 250
        repeat: true
        running: card.active && NowPlaying.playing
        onTriggered: NowPlaying.refreshPosition()
    }

    // after letting go of the bar, keep showing the drag position until the player catches up
    Timer {
        id: seekHold
        interval: 500
        onTriggered: card.seeking = false
    }

    // background: the cover, blurred and dimmed, like the bar's player popups
    ClippingRectangle {
        anchors.fill: parent
        radius: card.radius
        color: "transparent"
        visible: bgArt.status === Image.Ready

        Image {
            id: bgArt
            anchors.fill: parent
            source: NowPlaying.artUrl
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            cache: true
            sourceSize: Qt.size(240, 240)
            visible: false
        }

        MultiEffect {
            anchors.fill: parent
            source: bgArt
            blurEnabled: true
            blur: 1.0
            blurMax: 48
            autoPaddingEnabled: false
        }

        // keeps the text readable whatever the cover looks like
        Rectangle {
            anchors.fill: parent
            color: Qt.alpha(tint.shade, 0.62)
        }
    }

    Column {
        id: content
        x: 16
        y: 16
        width: parent.width - 32
        spacing: 14

        // ---- player chips, only when there is a choice; they scroll sideways when many
        PlayerChips {
            width: parent.width
        }

        // ---- cover and text ----------------------------------------------
        Item {
            width: parent.width
            height: 84

            ClippingRectangle {
                id: cover
                width: 84
                height: 84
                radius: Theme.shapeLg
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
                    font.pixelSize: 30
                }
                Image {
                    id: coverImage
                    anchors.fill: parent
                    source: NowPlaying.artUrl
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                    visible: status === Image.Ready
                }
            }

            Column {
                anchors {
                    left: cover.right
                    leftMargin: 16
                    right: parent.right
                    verticalCenter: parent.verticalCenter
                }
                spacing: 3

                MarqueeText {
                    width: parent.width
                    active: card.active
                    text: NowPlaying.title !== "" ? NowPlaying.title : "Nothing playing"
                    color: Theme.cOnSurface
                    pixelSize: 17
                    bold: true
                }
                // artist and album scroll together when the line is too long; with Kaiku's timed
                // lyrics the line being sung takes their place
                MarqueeText {
                    readonly property bool lyric: Config.lyricsInPlayers === 1 && Lyrics.lineText !== ""
                    width: parent.width
                    active: card.active
                    rich: lyric && Lyrics.lineWordLit
                    text: lyric ? (Lyrics.lineWordLit ? Lyrics.richWith(tint.hi) : Lyrics.lineText) : [NowPlaying.artist, NowPlaying.album].filter(s => s !== "").join("  •  ")
                    color: tint.hi
                    pixelSize: Theme.textMd
                }
            }
        }

        // ---- seek bar ----------------------------------------------------
        Column {
            width: parent.width
            spacing: 4

            Item {
                id: seekBar
                width: parent.width
                height: 20

                readonly property real handleX: seekBar.width * card.shownFraction

                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width
                    height: 6
                    radius: 3
                    color: Theme.outlineVariant
                }

                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    width: Math.max(0, seekBar.handleX - 3)
                    height: 6
                    radius: 3
                    color: tint.hi

                    Behavior on width {
                        enabled: !card.seeking
                        NumberAnimation {
                            duration: 250
                        }
                    }
                }

                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    x: Math.min(seekBar.width - width, Math.max(0, seekBar.handleX - width / 2))
                    width: seekMouse.pressed ? 6 : 4
                    height: 20
                    radius: width / 2
                    color: tint.hi

                    Behavior on x {
                        enabled: !card.seeking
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
                        card.seeking = true;
                        card.seekFraction = seekMouse.fractionAt(m.x);
                    }
                    onPositionChanged: m => {
                        if (pressed)
                            card.seekFraction = seekMouse.fractionAt(m.x);
                    }
                    onReleased: {
                        NowPlaying.seekTo(card.seekFraction * NowPlaying.length);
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
                    text: card.fmt(card.shownFraction * NowPlaying.length)
                    color: Theme.cOnSurfaceVariant
                    font.family: Theme.fontText
                    font.weight: Theme.weightText
                    font.pixelSize: Theme.textSm
                }
                Text {
                    anchors.right: parent.right
                    text: card.fmt(NowPlaying.length)
                    color: Theme.cOnSurfaceVariant
                    font.family: Theme.fontText
                    font.weight: Theme.weightText
                    font.pixelSize: Theme.textSm
                }
            }
        }

        // ---- controls ----------------------------------------------------
        Item {
            width: parent.width
            height: 56

            Row {
                anchors.centerIn: parent
                spacing: 8

                IconButton {
                    anchors.verticalCenter: parent.verticalCenter
                    icon: Theme.glyphShuffle
                    size: 38
                    iconSize: 18
                    iconColor: NowPlaying.shuffle ? tint.hi : Theme.cOnSurfaceVariant
                    enabled: NowPlaying.shuffleSupported
                    onClicked: NowPlaying.toggleShuffle()
                }
                IconButton {
                    anchors.verticalCenter: parent.verticalCenter
                    icon: Theme.glyphPrev
                    size: 42
                    iconSize: 20
                    enabled: NowPlaying.canPrevious
                    onClicked: NowPlaying.previous()
                }
                IconButton {
                    anchors.verticalCenter: parent.verticalCenter
                    icon: NowPlaying.playing ? Theme.glyphPause : Theme.glyphPlay
                    size: 56
                    iconSize: 26
                    radius: NowPlaying.playing ? 28 : 18
                    color: tint.hi
                    iconColor: tint.hiOn
                    enabled: NowPlaying.canToggle
                    onClicked: NowPlaying.togglePlaying()
                }
                IconButton {
                    anchors.verticalCenter: parent.verticalCenter
                    icon: Theme.glyphNext
                    size: 42
                    iconSize: 20
                    enabled: NowPlaying.canNext
                    onClicked: NowPlaying.next()
                }
                IconButton {
                    anchors.verticalCenter: parent.verticalCenter
                    icon: NowPlaying.loopMode === "track" ? Theme.glyphRepeatOnce : Theme.glyphRepeat
                    size: 38
                    iconSize: 18
                    iconColor: NowPlaying.loopMode !== "none" ? tint.hi : Theme.cOnSurfaceVariant
                    enabled: NowPlaying.loopSupported
                    onClicked: NowPlaying.cycleLoop()
                }
            }
        }
    }
}
