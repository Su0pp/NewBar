import QtQuick
import Quickshell
import Quickshell.Widgets
import qs
import qs.components
import qs.services

// One split pill in the middle of the bar: the clock on the left, the player on
// the right. With nothing playing, the right half folds away and it is just the clock.
BarPill {
    id: root

    readonly property bool mediaPresent: NowPlaying.active !== null && NowPlaying.title !== ""

    // longest the "artist - title" text may get before it is elided
    property int maxTextWidth: 190

    // the date and time were clicked (opens the calendar)
    signal clockClicked
    // the cover or the title was clicked (opens the media panel)
    signal mediaClicked

    padding: 6
    // the media half animates its own width, so the pill must not lag behind it
    animateWidth: false

    Row {
        anchors.verticalCenter: parent.verticalCenter
        spacing: 0

        // ---- left half: date and time ------------------------------------
        Item {
            id: clockSection
            anchors.verticalCenter: parent.verticalCenter
            width: clockRow.width + 24
            height: 32

            Rectangle {
                anchors.fill: parent
                radius: height / 2
                color: Theme.cOnSurface
                opacity: clockMouse.pressed ? 0.12 : clockMouse.containsMouse ? 0.08 : 0

                Behavior on opacity {
                    NumberAnimation {
                        duration: Theme.durShort
                    }
                }
            }

            Row {
                id: clockRow
                x: 12
                anchors.verticalCenter: parent.verticalCenter
                spacing: 10

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: Qt.formatDateTime(Clock.date, "ddd, dd/MM")
                    color: Theme.cOnSurfaceVariant
                    font.family: Theme.fontText
                    font.weight: Theme.weightText
                    font.pixelSize: Theme.textMd
                }

                // the time sits in a highlighted capsule
                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    width: timeText.implicitWidth + 22
                    height: 28
                    radius: height / 2
                    color: Theme.primaryContainer

                    Text {
                        id: timeText
                        anchors.centerIn: parent
                        text: Qt.formatDateTime(Clock.date, "HH:mm")
                        color: Theme.cOnPrimaryContainer
                        font.family: Theme.fontText
                        font.pixelSize: Theme.textMd
                        font.weight: Theme.weightBold
                    }
                }
            }

            MouseArea {
                id: clockMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.clockClicked()
            }
        }

        // ---- right half: the player --------------------------------------
        Item {
            id: mediaSection
            anchors.verticalCenter: parent.verticalCenter
            height: 32
            clip: true
            width: root.mediaPresent ? mediaRow.width + 24 : 0
            opacity: root.mediaPresent ? 1 : 0

            Behavior on width {
                NumberAnimation {
                    duration: Theme.durMedium
                    easing.type: Theme.easeEffects
                }
            }
            Behavior on opacity {
                NumberAnimation {
                    duration: Theme.durMedium
                    easing.type: Theme.easeEffects
                }
            }

            // hover feedback and the click that opens the panel; declared first so
            // the buttons below sit on top and keep their own clicks
            Rectangle {
                anchors.fill: parent
                radius: height / 2
                color: Theme.cOnSurface
                opacity: mediaMouse.pressed ? 0.12 : mediaMouse.containsMouse ? 0.08 : 0

                Behavior on opacity {
                    NumberAnimation {
                        duration: Theme.durShort
                    }
                }
            }

            MouseArea {
                id: mediaMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.mediaClicked()
            }

            // thin divider between the two halves
            Rectangle {
                x: 4
                anchors.verticalCenter: parent.verticalCenter
                width: 1
                height: 20
                color: Theme.outlineVariant
            }

            Row {
                id: mediaRow
                x: 16
                anchors.verticalCenter: parent.verticalCenter
                spacing: 10

                // cover, as a circle, inside a ring that fills as the song plays
                Item {
                    id: coverBox
                    anchors.verticalCenter: parent.verticalCenter
                    width: 32
                    height: 32

                    // 0..1, updated once a second. (Animating it would redraw the whole bar 60
                    // times a second for as long as a song plays; a step of under a pixel
                    // a second looks just as smooth and costs almost nothing.)
                    property real progress: NowPlaying.length > 0 ? Math.min(1, NowPlaying.position / NowPlaying.length) : 0

                    onProgressChanged: ring.requestPaint()

                    // MPRIS does not push the position, so ask for it while playing
                    Timer {
                        interval: 1000
                        repeat: true
                        running: root.mediaPresent && NowPlaying.playing
                        triggeredOnStart: true
                        onTriggered: NowPlaying.refreshPosition()
                    }

                    Canvas {
                        id: ring
                        anchors.fill: parent
                        onPaint: {
                            const ctx = getContext("2d");
                            ctx.reset();
                            const c = width / 2;
                            const r = c - 1.5;
                            ctx.lineWidth = 2.5;
                            ctx.lineCap = "round";
                            // the whole ring, faint
                            ctx.strokeStyle = Theme.outlineVariant;
                            ctx.beginPath();
                            ctx.arc(c, c, r, 0, Math.PI * 2);
                            ctx.stroke();
                            // what has been played, from the top, clockwise
                            if (coverBox.progress > 0.002) {
                                ctx.strokeStyle = Theme.primary;
                                ctx.beginPath();
                                ctx.arc(c, c, r, -Math.PI / 2, -Math.PI / 2 + Math.PI * 2 * coverBox.progress);
                                ctx.stroke();
                            }
                        }
                    }

                    ClippingRectangle {
                        anchors.centerIn: parent
                        width: 24
                        height: 24
                        radius: 12
                        color: Theme.primaryContainer

                        Text {
                            anchors.centerIn: parent
                            visible: cover.status !== Image.Ready
                            text: Theme.glyphMusic
                            color: Theme.cOnPrimaryContainer
                            font.family: Theme.fontIcon
                            font.pixelSize: 11
                        }

                        Image {
                            id: cover
                            anchors.fill: parent
                            source: NowPlaying.artUrl
                            fillMode: Image.PreserveAspectCrop
                            asynchronous: true
                            cache: true
                            visible: status === Image.Ready
                        }
                    }
                }

                // scrolls when "artist - title" is wider than maxTextWidth
                // (while a lyric line is showing the width stays at its maximum, so the pill
                // does not change size with every line)
                MarqueeText {
                    id: mediaText
                    readonly property bool lyric: Config.lyricsInBar === 1 && Lyrics.lineText !== ""
                    anchors.verticalCenter: parent.verticalCenter
                    width: mediaText.lyric ? root.maxTextWidth : Math.min(mediaText.textWidth, root.maxTextWidth)
                    active: root.mediaPresent
                    rich: mediaText.lyric && Lyrics.lineWordLit
                    text: mediaText.lyric ? (Lyrics.lineWordLit ? Lyrics.lineRich : Lyrics.lineText) : (NowPlaying.artist !== "" ? NowPlaying.artist + " - " + NowPlaying.title : NowPlaying.title)
                    color: mediaText.lyric ? Theme.primary : Theme.cOnSurface
                    pixelSize: Theme.textMd
                }

                Row {
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 2

                    IconButton {
                        anchors.verticalCenter: parent.verticalCenter
                        icon: Theme.glyphPrev
                        size: 28
                        iconSize: 16
                        enabled: NowPlaying.canPrevious
                        onClicked: NowPlaying.previous()
                    }

                    // circle while playing, softer rounded square while paused
                    IconButton {
                        anchors.verticalCenter: parent.verticalCenter
                        icon: NowPlaying.playing ? Theme.glyphPause : Theme.glyphPlay
                        size: 32
                        iconSize: 18
                        radius: NowPlaying.playing ? 16 : 11
                        color: Theme.primaryContainer
                        iconColor: Theme.cOnPrimaryContainer
                        enabled: NowPlaying.canToggle
                        onClicked: NowPlaying.togglePlaying()
                    }

                    IconButton {
                        anchors.verticalCenter: parent.verticalCenter
                        icon: Theme.glyphNext
                        size: 28
                        iconSize: 16
                        enabled: NowPlaying.canNext
                        onClicked: NowPlaying.next()
                    }
                }
            }
        }
    }
}
