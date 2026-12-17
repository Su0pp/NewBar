import QtQuick
import qs
import qs.services

// Output volume: speaker icon and percentage. The wheel changes the volume in
// 2% steps from anywhere on the pill, middle click mutes, a click opens the
// audio popup.
BarPill {
    id: root

    interactive: true
    padding: 14

    // touchpads send many small wheel events; add them up and step per full notch
    property real wheelAcc: 0

    onScrolled: wheel => {
        root.wheelAcc += wheel.angleDelta.y;
        while (Math.abs(root.wheelAcc) >= 120) {
            const dir = root.wheelAcc > 0 ? 1 : -1;
            Audio.changeVolume(Audio.sink, dir * Audio.step);
            root.wheelAcc -= dir * 120;
        }
    }

    onClicked: mouse => {
        if (mouse.button === Qt.MiddleButton)
            Audio.toggleMute(Audio.sink);
        else if (mouse.button === Qt.LeftButton)
            Popups.toggle("audio");
    }

    Row {
        anchors.verticalCenter: parent.verticalCenter
        spacing: 8

        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: Audio.volumeGlyph(Audio.volume, Audio.muted)
            color: Audio.muted ? Theme.cOnSurfaceVariant : Theme.primary
            font.family: Theme.fontIcon
            font.pixelSize: Theme.iconLg
        }

        Text {
            anchors.verticalCenter: parent.verticalCenter
            // as wide as the text itself, so the pill is centred on what it shows;
            // the change of width glides instead of jumping (9% → 10%, 99% → 100%)
            width: implicitWidth
            Behavior on width {
                NumberAnimation {
                    duration: Theme.durShort
                    easing.type: Theme.easeEffects
                }
            }
            text: Audio.muted ? "Mute" : Math.round(Audio.volume * 100) + "%"
            color: Audio.muted ? Theme.cOnSurfaceVariant : Theme.cOnSurface
            font.family: Theme.fontText
            font.weight: Theme.weightText
            font.pixelSize: Theme.textMd
        }
    }
}
