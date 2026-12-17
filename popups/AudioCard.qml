import QtQuick
import qs
import qs.components
import qs.services

// One half of the audio popup: the default output or input. Device icon button
// (mute), name, a ⋮ button that drops a device list right under it, and a slider.
Rectangle {
    id: card

    // the PipeWire node this card controls, and every node it can be switched to
    property var node: null
    property var devices: []
    property bool isSink: true
    property string title: "Output"

    // whether the device dropdown is open; the popup reads this to widen its click area
    property bool menuOpen: false

    readonly property real volume: card.node && card.node.audio ? card.node.audio.volume : 0
    readonly property bool muted: card.node && card.node.audio ? card.node.audio.muted : false

    readonly property string glyph: card.isSink ? Audio.volumeGlyph(card.volume, card.muted) : (card.muted ? Theme.glyphMicOff : Theme.glyphMic)

    height: 112
    radius: Theme.shapeXl
    color: Theme.surfaceContainer
    // an open dropdown has to sit above the card below
    z: card.menuOpen ? 10 : 0

    // ---- header: mute button, title and device name, ⋮ ----------------------
    IconButton {
        id: muteButton
        x: 14
        y: 14
        size: 44
        iconSize: 22
        radius: card.muted ? 14 : 22
        icon: card.glyph
        color: card.muted ? Theme.surfaceContainerHighest : Theme.primaryContainer
        iconColor: card.muted ? Theme.cOnSurfaceVariant : Theme.cOnPrimaryContainer
        onClicked: Audio.toggleMute(card.node)
    }

    Column {
        anchors {
            left: muteButton.right
            leftMargin: 12
            right: kebab.left
            rightMargin: 8
            verticalCenter: muteButton.verticalCenter
        }
        spacing: 1

        Text {
            width: parent.width
            text: card.title
            color: Theme.cOnSurfaceVariant
            font.family: Theme.fontText
            font.weight: Theme.weightText
            font.pixelSize: Theme.textSm
        }

        Text {
            width: parent.width
            text: Audio.label(card.node)
            elide: Text.ElideRight
            color: Theme.cOnSurface
            font.family: Theme.fontText
            font.weight: Theme.weightText
            font.pixelSize: Theme.textMd
        }
    }

    IconButton {
        id: kebab
        anchors {
            right: parent.right
            rightMargin: 14
        }
        y: 18
        size: 36
        iconSize: 18
        icon: Theme.glyphKebab
        color: card.menuOpen ? Theme.secondaryContainer : "transparent"
        iconColor: card.menuOpen ? Theme.cOnSecondaryContainer : Theme.cOnSurfaceVariant
        onClicked: card.menuOpen = !card.menuOpen
    }

    // ---- slider ------------------------------------------------------------
    Item {
        id: slider
        x: 16
        y: 74
        width: parent.width - 32 - 52
        height: 24

        // drag position follows the pointer, otherwise the real volume
        property bool dragging: false

        Rectangle {
            id: track
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width
            height: 16
            radius: 8
            color: Theme.surfaceContainerHighest

            Rectangle {
                width: Math.max(16, parent.width * card.volume)
                height: parent.height
                radius: 8
                color: card.muted ? Theme.outline : Theme.primary

                Behavior on width {
                    enabled: !slider.dragging
                    NumberAnimation {
                        duration: Theme.durShort
                        easing.type: Theme.easeEffects
                    }
                }
                Behavior on color {
                    ColorAnimation {
                        duration: Theme.durMedium
                    }
                }
            }
        }

        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor

            function setFrom(mx) {
                Audio.setVolume(card.node, mx / width);
            }

            onPressed: m => {
                slider.dragging = true;
                setFrom(m.x);
            }
            onPositionChanged: m => {
                if (pressed)
                    setFrom(m.x);
            }
            onReleased: slider.dragging = false
            onCanceled: slider.dragging = false

            // same 2% step as the bar pill
            onWheel: w => {
                Audio.changeVolume(card.node, (w.angleDelta.y > 0 ? 1 : -1) * Audio.step);
            }
        }
    }

    Text {
        anchors {
            right: parent.right
            rightMargin: 16
            verticalCenter: slider.verticalCenter
        }
        width: 36
        horizontalAlignment: Text.AlignRight
        text: Math.round(card.volume * 100) + "%"
        color: card.muted ? Theme.cOnSurfaceVariant : Theme.cOnSurface
        font.family: Theme.fontText
        font.weight: Theme.weightText
        font.pixelSize: Theme.textMd
    }

    // ---- device dropdown, right under the ⋮ button -----------------------
    Rectangle {
        id: dropdown
        visible: opacity > 0.01
        opacity: card.menuOpen ? 1 : 0
        scale: card.menuOpen ? 1 : 0.94
        transformOrigin: Item.TopRight
        x: kebab.x + kebab.width - width
        y: kebab.y + kebab.height + 4
        width: 280
        height: deviceColumn.height + 12
        radius: Theme.shapeLg
        color: Theme.surfaceContainerHighest
        border.width: 1
        border.color: Theme.outlineVariant

        Behavior on opacity {
            NumberAnimation {
                duration: Theme.durShort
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

        // swallow clicks on the dropdown's padding
        MouseArea {
            anchors.fill: parent
        }

        Column {
            id: deviceColumn
            x: 6
            y: 6
            width: parent.width - 12
            spacing: 2

            Repeater {
                model: card.devices

                delegate: Item {
                    id: dev

                    required property var modelData
                    readonly property bool current: card.node !== null && dev.modelData.id === card.node.id

                    width: deviceColumn.width
                    height: 40

                    Rectangle {
                        anchors.fill: parent
                        radius: Theme.shapeMd
                        color: dev.current ? Theme.secondaryContainer : Theme.cOnSurface
                        opacity: dev.current ? 1 : devMouse.pressed ? 0.12 : devMouse.containsMouse ? 0.08 : 0
                    }

                    Text {
                        id: tick
                        anchors.verticalCenter: parent.verticalCenter
                        x: 10
                        width: 18
                        text: dev.current ? Theme.glyphCheck : ""
                        color: Theme.cOnSecondaryContainer
                        font.family: Theme.fontIcon
                        font.pixelSize: Theme.iconMd
                    }

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        x: 34
                        width: parent.width - 34 - 12
                        text: Audio.label(dev.modelData)
                        elide: Text.ElideRight
                        color: dev.current ? Theme.cOnSecondaryContainer : Theme.cOnSurface
                        font.family: Theme.fontText
                        font.weight: Theme.weightText
                        font.pixelSize: Theme.textMd
                    }

                    MouseArea {
                        id: devMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            Audio.setDefault(dev.modelData, card.isSink);
                            card.menuOpen = false;
                        }
                    }
                }
            }
        }
    }
}
