import QtQuick
import qs
import qs.services

// The row of chips for picking a player. Stays inside its width: when there are
// more chips than fit, the row scrolls sideways (mouse wheel, drag or touch) and
// the chip that gets picked is brought into view.
Flickable {
    id: root

    // chips only matter when there is a choice
    visible: NowPlaying.players.length > 1
    height: visible ? 30 : 0
    clip: true
    contentWidth: row.width
    contentHeight: 30
    flickableDirection: Flickable.HorizontalFlick
    boundsBehavior: Flickable.StopAtBounds

    function scrollTo(x) {
        const max = Math.max(0, root.contentWidth - root.width);
        glide.stop();
        glide.from = root.contentX;
        glide.to = Math.max(0, Math.min(max, x));
        glide.start();
    }

    NumberAnimation {
        id: glide
        target: root
        property: "contentX"
        duration: 200
        easing.type: Easing.OutCubic
    }

    // the wheel scrolls sideways
    WheelHandler {
        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
        onWheel: event => {
            const d = event.angleDelta.y !== 0 ? event.angleDelta.y : event.angleDelta.x;
            root.scrollTo((glide.running ? glide.to : root.contentX) - d);
        }
    }

    Row {
        id: row
        spacing: 8

        Repeater {
            model: NowPlaying.players

            delegate: Rectangle {
                id: chip

                required property var modelData
                readonly property bool selected: chip.modelData === NowPlaying.active

                height: 30
                width: chipText.implicitWidth + 28
                radius: height / 2
                color: chip.selected ? Theme.secondaryContainer : "transparent"
                border.width: chip.selected ? 0 : 1
                border.color: Theme.outlineVariant

                Behavior on color {
                    ColorAnimation {
                        duration: Theme.durMedium
                    }
                }

                // bring the picked chip into view
                onSelectedChanged: {
                    if (!chip.selected)
                        return;
                    if (chip.x < root.contentX)
                        root.scrollTo(chip.x);
                    else if (chip.x + chip.width > root.contentX + root.width)
                        root.scrollTo(chip.x + chip.width - root.width);
                }

                Text {
                    id: chipText
                    anchors.centerIn: parent
                    text: chip.modelData.identity || chip.modelData.dbusName
                    color: chip.selected ? Theme.cOnSecondaryContainer : Theme.cOnSurfaceVariant
                    font.family: Theme.fontText
                    font.weight: Theme.weightText
                    font.pixelSize: Theme.textSm
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: NowPlaying.selectPlayer(chip.modelData.dbusName)
                }
            }
        }
    }
}
