import QtQuick
import qs

// Chunky M3 Expressive slider: a thick capsule track, filled up to the value,
// with a slim handle that grows while it is dragged. Drag or click to set the
// value, scroll to nudge it by `step`.
Item {
    id: root

    // 0..1
    property real value: 0
    property real step: 0.02
    property color fillColor: Theme.primary
    property color trackColor: Theme.surfaceContainerHighest

    // the user moved it; the owner applies the value
    signal moved(real value)

    implicitHeight: 36

    readonly property real _span: Math.max(1, root.width - handle.width)

    // a gap either side of the handle splits the bar in two, so at 0 there is no stub of
    // fill left over, just the handle at the end of the track
    readonly property real _gap: 6

    // the track beyond the handle
    Rectangle {
        anchors.verticalCenter: parent.verticalCenter
        x: handle.x + handle.width + root._gap
        width: Math.max(0, root.width - x)
        height: 16
        radius: height / 2
        color: root.trackColor
        visible: width > 1
    }

    // the filled part, up to the handle
    Rectangle {
        anchors.verticalCenter: parent.verticalCenter
        width: Math.max(0, handle.x - root._gap)
        height: 16
        radius: height / 2
        color: root.fillColor
        visible: width > 1

        Behavior on color {
            ColorAnimation {
                duration: Theme.durMedium
            }
        }
    }

    Rectangle {
        id: handle
        anchors.verticalCenter: parent.verticalCenter
        width: area.pressed ? 3 : 4
        height: area.pressed ? 32 : 28
        radius: width / 2
        color: root.fillColor
        x: Math.max(0, Math.min(1, root.value)) * root._span

        Behavior on height {
            NumberAnimation {
                duration: Theme.durShort
                easing.type: Theme.easeEffects
            }
        }
        // follows the value directly while dragging, eases when it changes from elsewhere
        Behavior on x {
            enabled: !area.pressed
            NumberAnimation {
                duration: Theme.durShort
                easing.type: Theme.easeEffects
            }
        }
    }

    MouseArea {
        id: area
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor

        function setFrom(mx) {
            root.moved(Math.max(0, Math.min(1, (mx - handle.width / 2) / root._span)));
        }

        onPressed: mouse => area.setFrom(mouse.x)
        onPositionChanged: mouse => {
            if (pressed)
                area.setFrom(mouse.x);
        }
        onWheel: wheel => {
            const d = wheel.angleDelta.y > 0 ? root.step : -root.step;
            root.moved(Math.max(0, Math.min(1, Math.round((root.value + d) * 100) / 100)));
        }
    }
}
