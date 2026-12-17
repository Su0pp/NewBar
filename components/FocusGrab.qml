import QtQuick
import Quickshell.Hyprland
import qs.services

// Closes a popup when you click away from it. On Hyprland that is its focus grab;
// niri has none, and there ClickCatcher (one transparent window per screen, shown
// while a popup is open) does the same job, so this does nothing there.
Item {
    id: root

    property var windows: []
    property bool active: false
    signal cleared

    Loader {
        active: Compositor.isHyprland

        sourceComponent: HyprlandFocusGrab {
            windows: root.windows
            active: root.active
            onCleared: root.cleared()
        }
    }
}
