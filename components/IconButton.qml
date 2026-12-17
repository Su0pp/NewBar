import QtQuick
import qs

// Round icon button with the M3 state layer (8% hover, 12% press) and a small
// squeeze on press. `radius` is animated, so a button can morph its shape
// (the play / pause button does) just by changing it.
Item {
    id: btn

    property string icon: ""
    property int size: 36
    property int iconSize: Theme.iconLg
    property color color: "transparent"
    property color iconColor: Theme.cOnSurface
    property real radius: size / 2

    signal clicked

    width: size
    height: size
    opacity: enabled ? 1 : 0.38
    scale: mouse.pressed ? 0.9 : 1

    Behavior on scale {
        NumberAnimation {
            duration: Theme.durShort
            easing.type: Theme.easeEffects
        }
    }

    Rectangle {
        id: bg
        anchors.fill: parent
        radius: btn.radius
        color: btn.color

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
    }

    Rectangle {
        anchors.fill: parent
        radius: bg.radius
        color: btn.iconColor
        opacity: !btn.enabled ? 0 : mouse.pressed ? 0.14 : mouse.containsMouse ? 0.08 : 0

        Behavior on opacity {
            NumberAnimation {
                duration: Theme.durShort
            }
        }
    }

    Glyph {
        anchors.fill: parent
        icon: btn.icon
        color: btn.iconColor
        size: btn.iconSize
    }

    MouseArea {
        id: mouse
        anchors.fill: parent
        enabled: btn.enabled
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: btn.clicked()
    }
}
