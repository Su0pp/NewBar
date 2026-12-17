import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Services.Notifications
import qs
import qs.components
import qs.services

// Notifications that just arrived, stacked under the right end of the bar.
// Each one leaves by itself after a while (critical ones stay until dismissed);
// hovering keeps it, and it remains in the hub after the toast is gone.
PanelWindow {
    id: win

    property var target: Quickshell.screens[0]

    readonly property int cardWidth: 400
    readonly property bool wanted: Notifs.toasts.length > 0 && Popups.active !== "hub"

    // appear on the monitor that has focus when the first toast arrives
    Connections {
        target: Notifs

        function onToastsChanged() {
            if (Notifs.toasts.length === 1) {
                const mon = Compositor.focusedMonitor;
                const s = mon ? Quickshell.screens.find(x => x.name === mon.name) : null;
                win.target = s ? s : Quickshell.screens[0];
            }
        }
    }

    screen: win.target
    visible: win.wanted
    color: "transparent"

    anchors {
        top: true
        right: true
    }
    margins {
        top: Theme.barHeight + Theme.barMargin * 2 - 4
        right: Theme.barMargin - 12
    }

    // fixed size: the window must not resize as toasts come and go
    implicitWidth: win.cardWidth + 24
    implicitHeight: 640
    exclusionMode: ExclusionMode.Ignore

    WlrLayershell.namespace: "toasts"
    WlrLayershell.layer: WlrLayer.Overlay

    // only the cards take the mouse
    mask: Region {
        item: stack
    }

    Column {
        id: stack
        x: 12
        y: 8
        width: win.cardWidth
        spacing: 8

        add: Transition {
            ParallelAnimation {
                NumberAnimation {
                    property: "opacity"
                    from: 0
                    to: 1
                    duration: Theme.durMedium
                    easing.type: Theme.easeEffects
                }
                NumberAnimation {
                    property: "x"
                    from: 60
                    duration: Theme.durLong
                    easing.type: Theme.easeSpatial
                    easing.overshoot: Theme.overshoot
                }
            }
        }
        move: Transition {
            NumberAnimation {
                property: "y"
                duration: Theme.durMedium
                easing.type: Theme.easeSpatial
                easing.overshoot: Theme.overshoot
            }
        }

        Repeater {
            model: Notifs.toasts

            delegate: NotifCard {
                id: toast

                required property var modelData

                width: win.cardWidth
                notif: modelData
                maxBodyLines: 3

                onPut: Notifs.dropToast(modelData)

                // leaves after a few seconds; longer when it has a lot to read, never when critical
                Timer {
                    id: life
                    interval: toast.notif && toast.notif.expireTimeout > 0 ? toast.notif.expireTimeout * 1000 : Config.notificationSeconds * 1000
                    running: toast.valid && !toast.critical && !hover.hovered
                    onTriggered: Notifs.dropToast(toast.modelData)
                }

                HoverHandler {
                    id: hover
                }
            }
        }
    }
}
