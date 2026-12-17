import QtQuick
import qs
import qs.components

// Log out / restart / power off on the lock screen. The first click arms the
// button (it widens into "Confirm"), the second one does it; the lock screen
// disarms it again after a few seconds. Nothing here needs the password, so
// the confirm step is what keeps a stray click from ending the session.
Item {
    id: btn

    property string icon: ""
    property string label: ""
    property bool armed: false

    // first click
    signal arm
    // second click
    signal activated

    readonly property int collapsed: 52

    height: collapsed
    width: armed ? collapsed + 8 + confirmText.implicitWidth + 16 : collapsed

    Behavior on width {
        NumberAnimation {
            duration: Theme.durMedium
            easing.type: Theme.easeSpatial
            easing.overshoot: Theme.overshoot
        }
    }

    Rectangle {
        id: bg
        anchors.fill: parent
        radius: btn.armed ? 20 : btn.height / 2
        color: btn.armed ? Theme.errorContainer : Theme.surfaceContainerHighest
        clip: true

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

        Rectangle {
            anchors.fill: parent
            radius: parent.radius
            color: btn.armed ? Theme.cOnErrorContainer : Theme.cOnSurface
            opacity: mouse.pressed ? 0.14 : mouse.containsMouse ? 0.08 : 0
        }

        Glyph {
            x: 0
            width: btn.collapsed
            height: btn.height
            icon: btn.icon
            color: btn.armed ? Theme.cOnErrorContainer : Theme.cOnSurface
            size: 22
        }

        Text {
            id: confirmText
            anchors {
                left: parent.left
                leftMargin: btn.collapsed + 2
                verticalCenter: parent.verticalCenter
            }
            opacity: btn.armed ? 1 : 0
            text: btn.label + "?"
            color: Theme.cOnErrorContainer
            font.family: Theme.fontText
            font.pixelSize: Theme.textLg
            font.weight: Theme.weightBold

            Behavior on opacity {
                NumberAnimation {
                    duration: Theme.durMedium
                }
            }
        }
    }

    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: {
            if (btn.armed)
                btn.activated();
            else
                btn.arm();
        }
    }
}
