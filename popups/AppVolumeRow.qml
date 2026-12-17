import QtQuick
import qs
import qs.components
import qs.services

// One application in the audio popup: its icon and name, a volume slider and a
// mute button.
Rectangle {
    id: row

    property var node: null

    readonly property real volume: row.node && row.node.audio ? row.node.audio.volume : 0
    readonly property bool muted: row.node && row.node.audio ? row.node.audio.muted : false
    readonly property string iconFile: row.node ? Audio.streamIcon(row.node) : ""

    height: 64
    radius: Theme.shapeLg
    color: Theme.surfaceContainer

    // app icon, or the first letter of its name in a circle
    Item {
        id: appIcon
        x: 12
        anchors.verticalCenter: parent.verticalCenter
        width: 32
        height: 32

        Image {
            id: iconImage
            anchors.fill: parent
            source: row.iconFile
            sourceSize: Qt.size(64, 64)
            fillMode: Image.PreserveAspectFit
            asynchronous: true
            visible: status === Image.Ready
            opacity: row.muted ? 0.5 : 1
        }

        Rectangle {
            anchors.fill: parent
            radius: 16
            visible: iconImage.status !== Image.Ready
            color: Theme.primaryContainer

            Text {
                anchors.centerIn: parent
                text: row.node ? Audio.streamLabel(row.node).charAt(0).toUpperCase() : "?"
                color: Theme.cOnPrimaryContainer
                font.family: Theme.fontText
                font.pixelSize: 15
                font.weight: Theme.weightBold
            }
        }
    }

    Text {
        id: appName
        anchors {
            left: appIcon.right
            leftMargin: 12
            right: percent.left
            rightMargin: 8
            top: parent.top
            topMargin: 9
        }
        text: row.node ? Audio.streamLabel(row.node) : ""
        elide: Text.ElideRight
        color: Theme.cOnSurface
        font.family: Theme.fontText
        font.weight: Theme.weightText
        font.pixelSize: Theme.textMd
    }

    VolumeSlider {
        anchors {
            left: appIcon.right
            leftMargin: 12
            right: percent.left
            rightMargin: 8
            top: appName.bottom
            topMargin: -2
        }
        height: 28
        value: row.volume
        fillColor: row.muted ? Theme.outline : Theme.primary
        onMoved: v => Audio.setVolume(row.node, v)
    }

    Text {
        id: percent
        anchors {
            right: muteButton.left
            rightMargin: 4
            verticalCenter: parent.verticalCenter
        }
        width: 34
        horizontalAlignment: Text.AlignRight
        text: Math.round(row.volume * 100) + "%"
        color: row.muted ? Theme.cOnSurfaceVariant : Theme.cOnSurface
        font.family: Theme.fontText
        font.weight: Theme.weightText
        font.pixelSize: Theme.textSm
    }

    IconButton {
        id: muteButton
        anchors {
            right: parent.right
            rightMargin: 8
            verticalCenter: parent.verticalCenter
        }
        size: 36
        iconSize: 18
        icon: Audio.volumeGlyph(row.volume, row.muted)
        iconColor: row.muted ? Theme.cOnSurfaceVariant : Theme.primary
        onClicked: Audio.toggleMute(row.node)
    }
}
