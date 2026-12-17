import QtQuick
import qs
import qs.services

// Shows while the screen is being recorded: a pulsing red dot and the running time.
// A click stops the recording.
BarPill {
    id: root

    visible: Recording.active
    interactive: true
    padding: 12
    color: Theme.errorContainer
    stateColor: Theme.cOnErrorContainer

    onClicked: mouse => Recording.stop()

    Row {
        anchors.verticalCenter: parent.verticalCenter
        spacing: 8

        Rectangle {
            id: dot
            anchors.verticalCenter: parent.verticalCenter
            width: 10
            height: 10
            radius: 5
            color: Theme.error

            // only runs while a recording does
            SequentialAnimation on opacity {
                running: Recording.active
                loops: Animation.Infinite
                NumberAnimation {
                    to: 0.3
                    duration: 700
                    easing.type: Easing.InOutSine
                }
                NumberAnimation {
                    to: 1
                    duration: 700
                    easing.type: Easing.InOutSine
                }
            }
        }

        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: Recording.format(Recording.seconds)
            color: Theme.cOnErrorContainer
            font.family: Theme.fontText
            font.weight: Theme.weightBold
            font.pixelSize: Theme.textMd
        }
    }
}
