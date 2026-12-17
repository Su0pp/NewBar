import QtQuick
import qs

// The base shape of everything on the bar: a floating rounded pill.
// Content goes inside as children. Set `interactive` for hover / press
// feedback (an M3 "state layer") and listen to `clicked`.
Item {
    id: pill

    default property alias content: holder.data

    property color color: Theme.surfaceContainerHigh
    property color stateColor: Theme.cOnSurface
    property bool interactive: false
    property int padding: Theme.pillPadding
    property int radius: Theme.shapeFull
    // turn off for pills whose content already animates its own width
    property bool animateWidth: true

    readonly property bool hovered: mouse.containsMouse
    readonly property bool pressed: mouse.pressed

    signal clicked(var mouse)
    signal scrolled(var wheel)

    implicitHeight: Theme.barHeight
    implicitWidth: holder.childrenRect.width + padding * 2
    width: implicitWidth
    height: implicitHeight

    // springy width changes when content grows or shrinks
    Behavior on implicitWidth {
        enabled: pill.animateWidth

        NumberAnimation {
            duration: Theme.durMedium
            easing.type: Theme.easeSpatial
            easing.overshoot: Theme.overshoot
        }
    }

    // press squeeze, the small expressive "give" on tap
    scale: pressed ? 0.96 : 1
    Behavior on scale {
        NumberAnimation {
            duration: Theme.durShort
            easing.type: Theme.easeEffects
        }
    }

    Rectangle {
        id: bg
        anchors.fill: parent
        radius: pill.radius
        color: pill.color

        Behavior on color {
            ColorAnimation {
                duration: Theme.durMedium
                easing.type: Theme.easeEffects
            }
        }
    }

    // state layer: 8% on hover, 12% on press
    Rectangle {
        anchors.fill: parent
        radius: pill.radius
        color: pill.stateColor
        opacity: !pill.interactive ? 0 : pill.pressed ? 0.12 : pill.hovered ? 0.08 : 0

        Behavior on opacity {
            NumberAnimation {
                duration: Theme.durShort
            }
        }
    }

    Item {
        id: holder
        x: pill.padding
        height: parent.height
        width: childrenRect.width
    }

    MouseArea {
        id: mouse
        anchors.fill: parent
        // under the content, so children with their own MouseArea (workspace
        // dots, buttons) get clicks first; wheel and unclaimed clicks fall through to this
        z: -1
        enabled: pill.interactive
        hoverEnabled: true
        cursorShape: pill.interactive ? Qt.PointingHandCursor : Qt.ArrowCursor
        // nothing on the bar uses a right click on a pill; leaving it out also keeps
        // right clicks from reaching this area (Qt crashed in its context-menu delivery)
        acceptedButtons: Qt.LeftButton | Qt.MiddleButton
        onClicked: m => pill.clicked(m)
        onWheel: w => pill.scrolled(w)
    }
}
