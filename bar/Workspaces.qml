import QtQuick
import qs
import qs.services

// Workspace dots for ONE monitor: only that monitor's workspaces, and of those
// only the ones that have windows plus the one in view (even when it is empty).
// The one in view stretches into a wide primary-coloured capsule. Hovering the
// pill swells every dot to show its workspace number.
//
// There is one slot per workspace number, and a slot opens or closes by animating
// its width. The list is never rebuilt, so dots slide in and out smoothly.
BarPill {
    id: root

    // the screen of the bar this pill sits on
    property var hostScreen: null

    // highest workspace number in use on any monitor (capped), one slot each
    readonly property int slots: {
        let m = 0;
        for (const ws of Compositor.workspaces) {
            if (ws.id > m)
                m = ws.id;
        }
        return Math.min(m, 32);
    }

    // this monitor's workspace with that number, or null
    function workspaceFor(id) {
        if (!root.hostScreen)
            return null;
        for (const ws of Compositor.workspaces) {
            if (ws.id === id && ws.monitor === root.hostScreen.name)
                return ws;
        }
        return null;
    }

    // the slots add their own widths, so the pill follows them instead of animating twice
    animateWidth: false
    interactive: true
    // 6 here plus the row's 6 of leading space gives 12 on the left, and the
    // last slot's trailing 6 plus this 6 gives 12 on the right
    padding: 6

    Row {
        id: row
        leftPadding: 6
        anchors.verticalCenter: parent.verticalCenter

        Repeater {
            model: root.slots

            delegate: Item {
                id: slot

                required property int index
                readonly property int wsId: index + 1
                readonly property var ws: root.workspaceFor(wsId)

                // the one showing on this monitor (every monitor has one up)
                readonly property bool active: slot.ws !== null && slot.ws.active
                // shown when it has windows, or when it is the one in view
                readonly property bool present: slot.ws !== null && (slot.active || slot.ws.occupied)

                height: Theme.barHeight
                // dot width plus 6 of space after it; 0 closes the slot completely
                width: slot.present ? (slot.active ? (root.hovered ? 36 : 28) : (root.hovered ? 22 : 12)) + 6 : 0
                opacity: slot.present ? 1 : 0

                Behavior on width {
                    NumberAnimation {
                        duration: Theme.durMedium
                        easing.type: Theme.easeSpatial
                        easing.overshoot: Theme.overshoot
                    }
                }
                Behavior on opacity {
                    NumberAnimation {
                        duration: Theme.durMedium
                        easing.type: Theme.easeEffects
                    }
                }

                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    height: root.hovered ? 22 : 12
                    // follows the slot, so the dot grows and shrinks with it
                    width: Math.max(0, slot.width - 6)
                    radius: Theme.shapeFull
                    color: slot.active ? Theme.primary : Theme.cOnSurfaceVariant

                    Behavior on color {
                        ColorAnimation {
                            duration: Theme.durMedium
                        }
                    }
                    Behavior on height {
                        NumberAnimation {
                            duration: Theme.durMedium
                            easing.type: Theme.easeSpatial
                            easing.overshoot: Theme.overshoot
                        }
                    }

                    // the workspace number, shown while hovering
                    Text {
                        anchors.centerIn: parent
                        text: slot.wsId
                        opacity: root.hovered ? 1 : 0
                        color: slot.active ? Theme.cOnPrimary : Theme.surfaceContainerHigh
                        font.family: Theme.fontText
                        font.pixelSize: 12
                        font.weight: Theme.weightBold

                        Behavior on opacity {
                            NumberAnimation {
                                duration: Theme.durMedium
                                easing.type: Theme.easeEffects
                            }
                        }
                    }
                }

                // generous hit area, the dots themselves are tiny
                MouseArea {
                    anchors.fill: parent
                    enabled: slot.present
                    cursorShape: Qt.PointingHandCursor
                    onClicked: Compositor.focusWorkspace(root.hostScreen ? root.hostScreen.name : "", slot.wsId)
                }
            }
        }
    }

    // scrolling over the pill steps through this monitor's workspaces
    onScrolled: wheel => Compositor.stepWorkspace(wheel.angleDelta.y > 0 ? -1 : 1)
}
