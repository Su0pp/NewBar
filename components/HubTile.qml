import QtQuick
import qs

// Quick-toggle tile for the hub: icon, label and a state line. When on it
// fills with the primary container and rounds a bit more (M3 Expressive
// shape morph).
Rectangle {
    id: tile

    property string icon: ""
    property string label: ""
    property string status: ""
    property bool on: false

    signal clicked

    implicitHeight: 68
    radius: tile.on ? Theme.shapeXl : Theme.shapeLg
    color: tile.on ? Theme.primaryContainer : Theme.surfaceContainerHigh
    scale: mouse.pressed ? 0.96 : 1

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
    Behavior on scale {
        NumberAnimation {
            duration: Theme.durShort
            easing.type: Theme.easeEffects
        }
    }

    Rectangle {
        anchors.fill: parent
        radius: tile.radius
        color: tile.on ? Theme.cOnPrimaryContainer : Theme.cOnSurface
        opacity: mouse.pressed ? 0.12 : mouse.containsMouse ? 0.08 : 0
    }

    // icon on the left, label and state stacked to its right
    Glyph {
        id: iconText
        x: 16
        anchors.verticalCenter: parent.verticalCenter
        width: 26
        height: 26
        icon: tile.icon
        color: tile.on ? Theme.cOnPrimaryContainer : Theme.cOnSurfaceVariant
        size: 22
    }

    Column {
        anchors {
            left: iconText.right
            leftMargin: 12
            right: parent.right
            rightMargin: 12
            verticalCenter: parent.verticalCenter
        }
        spacing: 1

        Text {
            width: parent.width
            text: tile.label
            elide: Text.ElideRight
            color: tile.on ? Theme.cOnPrimaryContainer : Theme.cOnSurface
            font.family: Theme.fontText
            font.pixelSize: Theme.textMd
            font.weight: Theme.weightBold
        }
        Text {
            width: parent.width
            text: tile.status
            elide: Text.ElideRight
            color: tile.on ? Theme.cOnPrimaryContainer : Theme.cOnSurfaceVariant
            opacity: 0.8
            font.family: Theme.fontText
            font.weight: Theme.weightText
            font.pixelSize: Theme.textSm
        }
    }

    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: tile.clicked()
    }
}
