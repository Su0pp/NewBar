import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.services

// niri only: while a popup is open, a transparent window covers each screen just
// under the popups, and a click on it closes the popup (what HyprlandFocusGrab does
// on Hyprland). The popups themselves sit above it in the overlay layer.
Variants {
    model: Compositor.isNiri ? Quickshell.screens : []

    delegate: PanelWindow {
        required property var modelData
        screen: modelData

        visible: Popups.active !== ""
        color: "transparent"
        anchors {
            top: true
            bottom: true
            left: true
            right: true
        }
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.namespace: "click-catcher"
        WlrLayershell.layer: WlrLayer.Top

        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
            onPressed: Popups.closedFromOutside(Popups.active)
        }
    }
}
