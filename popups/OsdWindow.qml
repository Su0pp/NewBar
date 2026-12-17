import QtQuick
import Quickshell
import Quickshell.Wayland
import qs
import qs.components
import qs.services

// The on-screen display: a small pill at the bottom centre of the focused monitor
// that appears for a moment when something changes (the Osd service
// decides what and when). It never takes the mouse or the keyboard.
PanelWindow {
    id: win

    property var target: Quickshell.screens[0]

    // follow the announcement to the monitor in use (only while hidden, so a
    // display that is already up does not jump)
    Connections {
        target: Osd

        function onSerialChanged() {
            if (win.visible && pill.opacity > 0.5)
                return;
            const mon = Compositor.focusedMonitor;
            const s = mon ? Quickshell.screens.find(x => x.name === mon.name) : null;
            win.target = s ? s : Quickshell.screens[0];
        }
    }

    screen: win.target
    visible: Osd.shown || pill.opacity > 0.01
    color: "transparent"

    anchors {
        bottom: true
    }
    margins {
        bottom: 56
    }

    // fixed size: resizing a layer window while it animates stutters
    implicitWidth: 520
    implicitHeight: 96
    exclusionMode: ExclusionMode.Ignore

    WlrLayershell.namespace: "osd"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    // an empty mask makes the whole window click-through
    mask: Region {}

    Rectangle {
        id: pill

        readonly property bool level: Osd.kind === "level"
        // the text block of an event: widest of title and subtitle, within limits
        readonly property real textWidth: Math.min(300, Math.max(titleText.implicitWidth, subText.implicitWidth))

        anchors.horizontalCenter: parent.horizontalCenter
        height: pill.level ? 44 : 64
        // a level is a slider (its track fills the pill); an event is icon and text
        width: pill.level ? 8 + 300 + 8 : 12 + 44 + 14 + pill.textWidth + 22
        radius: height / 2
        color: pill.level ? Theme.surfaceContainerLow : Theme.surfaceContainerHigh
        // the slider has no outline; the icon-and-text pill keeps its own
        border.width: pill.level ? 0 : 1
        border.color: Theme.outlineVariant

        // rises a little and fades in, and sinks as it leaves
        y: Osd.shown ? parent.height - height - 8 : parent.height - height + 6
        opacity: Osd.shown ? 1 : 0
        scale: Osd.shown ? 1 : 0.96

        Behavior on width {
            NumberAnimation {
                duration: Theme.durMedium
                easing.type: Theme.easeEffects
            }
        }
        Behavior on y {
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
        Behavior on scale {
            NumberAnimation {
                duration: Theme.durMedium
                easing.type: Theme.easeSpatial
                easing.overshoot: Theme.overshoot
            }
        }

        // icon in a round tile
        Rectangle {
            id: iconTile
            visible: !pill.level
            x: 10
            anchors.verticalCenter: parent.verticalCenter
            width: 44
            height: 44
            radius: Osd.muted ? 16 : 22
            color: Osd.muted ? Theme.errorContainer : Theme.primaryContainer

            Behavior on radius {
                NumberAnimation {
                    duration: Theme.durMedium
                    easing.type: Theme.easeSpatial
                    easing.overshoot: Theme.overshoot
                }
            }
            Behavior on color {
                ColorAnimation {
                    duration: Theme.durMedium
                }
            }

            Glyph {
                anchors.fill: parent
                icon: Osd.icon
                color: Osd.muted ? Theme.cOnErrorContainer : Theme.cOnPrimaryContainer
                size: 22
            }
        }

        // level: a slider. The filled part carries the icon and the percentage, a
        // handle marks the end of it, and a dot sits at the far end of the track.
        Item {
            id: slider

            readonly property real fillWidth: Math.max(36, track.width * Math.min(1, Osd.value))
            // the percentage sits inside the fill when there is room, else beside the handle
            readonly property bool textInside: slider.fillWidth > 100

            visible: pill.level
            anchors.fill: parent

            Rectangle {
                id: track
                x: 8
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width - 16
                height: 28
                radius: 14
                color: Theme.surfaceContainerHighest

                // end of the track
                Rectangle {
                    anchors {
                        right: parent.right
                        rightMargin: 14
                        verticalCenter: parent.verticalCenter
                    }
                    width: 6
                    height: 6
                    radius: 3
                    color: Theme.cOnSurfaceVariant
                    opacity: 0.8
                }

                // filled part: round at the left, a little squarer where the handle is
                Item {
                    id: fill
                    width: slider.fillWidth - 4
                    height: parent.height
                    clip: true

                    Behavior on width {
                        NumberAnimation {
                            duration: Theme.durShort
                            easing.type: Theme.easeEffects
                        }
                    }

                    Rectangle {
                        width: fill.width
                        height: fill.height
                        radius: 14
                        color: Osd.muted ? Theme.outline : Theme.primary
                    }
                    Rectangle {
                        x: Math.max(0, fill.width - 24)
                        width: Math.min(24, fill.width)
                        height: fill.height
                        radius: 4
                        color: Osd.muted ? Theme.outline : Theme.primary
                    }

                    Glyph {
                        x: 4
                        width: 28
                        height: parent.height
                        icon: Osd.icon
                        color: Theme.cOnPrimary
                        size: 16
                    }

                    Text {
                        visible: slider.textInside
                        anchors {
                            right: parent.right
                            rightMargin: 14
                            verticalCenter: parent.verticalCenter
                        }
                        text: Osd.muted ? "Muted" : Math.round(Osd.value * 100) + "%"
                        color: Theme.cOnPrimary
                        font.family: Theme.fontText
                        font.pixelSize: Theme.textMd
                        font.weight: Theme.weightBold
                    }
                }

                // percentage when the fill is too short to hold it
                Text {
                    visible: !slider.textInside
                    x: slider.fillWidth + 16
                    anchors.verticalCenter: parent.verticalCenter
                    text: Osd.muted ? "Muted" : Math.round(Osd.value * 100) + "%"
                    color: Theme.cOnSurface
                    font.family: Theme.fontText
                    font.pixelSize: Theme.textLg
                    font.weight: Theme.weightBold
                }

                // handle
                Rectangle {
                    x: slider.fillWidth
                    anchors.verticalCenter: parent.verticalCenter
                    width: 5
                    height: 36
                    radius: 2.5
                    color: Osd.muted ? Theme.outline : Theme.primary

                    Behavior on x {
                        NumberAnimation {
                            duration: Theme.durShort
                            easing.type: Theme.easeEffects
                        }
                    }
                }
            }
        }

        // event: a title and a line under it
        Column {
            visible: !pill.level
            anchors {
                left: iconTile.right
                leftMargin: 14
                verticalCenter: parent.verticalCenter
            }
            width: pill.textWidth
            spacing: 1

            Text {
                id: titleText
                width: parent.width
                text: Osd.title
                elide: Text.ElideRight
                color: Theme.cOnSurface
                font.family: Theme.fontText
                font.pixelSize: Theme.textLg
                font.weight: Theme.weightBold
            }
            Text {
                id: subText
                width: parent.width
                text: Osd.subtitle
                elide: Text.ElideRight
                color: Theme.cOnSurfaceVariant
                font.family: Theme.fontText
                font.weight: Theme.weightText
                font.pixelSize: Theme.textMd
            }
        }
    }
}
