import QtQuick
import qs
import qs.components
import qs.services

// Round button at the right end of the bar that opens the hub. The bell shows
// a count badge while notifications wait, and turns into a crossed-out bell
// under do-not-disturb.
BarPill {
    id: root

    interactive: true
    padding: 0
    implicitWidth: Theme.barHeight
    // open hub: the button keeps its filled look
    color: Popups.active === "hub" ? Theme.primaryContainer : Theme.surfaceContainerHigh
    stateColor: Popups.active === "hub" ? Theme.cOnPrimaryContainer : Theme.cOnSurface

    onClicked: mouse => Popups.toggle("hub")

    // the pill's content holder is only as wide as its children, so the glyph
    // and badge live in a box with the button's real size
    Item {
        width: Theme.barHeight
        height: Theme.barHeight

        Glyph {
            anchors.fill: parent
            icon: Notifs.dnd ? String.fromCodePoint(0xF009B) : String.fromCodePoint(0xF009A)
            color: Popups.active === "hub" ? Theme.cOnPrimaryContainer : Notifs.dnd ? Theme.cOnSurfaceVariant : Theme.cOnSurface
            size: Theme.iconLg
        }

        // badge
        Rectangle {
            visible: Notifs.count > 0
            x: parent.width - width - 4
            y: 4
            width: Math.max(16, badgeText.implicitWidth + 8)
            height: 16
            radius: 8
            color: Theme.primary

            Text {
                id: badgeText
                anchors.centerIn: parent
                text: Notifs.count > 9 ? "9+" : String(Notifs.count)
                color: Theme.cOnPrimary
                font.family: Theme.fontText
                font.pixelSize: 10
                font.weight: Theme.weightBold
            }
        }
    }
}
