import QtQuick
import Quickshell
import Quickshell.Wayland
import qs
import qs.services

// "Capturing in 3": a pill at the top of the screen while a delayed capture waits. It does not
// take clicks, and it is gone before the picture is taken. `qs -c NewBar ipc call capture cancel`
// drops the capture.
PanelWindow {
    id: win

    property var target: Quickshell.screens[0]
    readonly property bool counting: Capture.countdown > 0

    onCountingChanged: {
        if (win.counting) {
            const mon = Compositor.focusedMonitor;
            const s = mon ? Quickshell.screens.find(x => x.name === mon.name) : null;
            win.target = s ? s : Quickshell.screens[0];
        }
    }

    screen: win.target
    visible: win.counting
    color: "transparent"

    anchors {
        top: true
    }
    margins {
        top: Theme.barHeight + Theme.barMargin * 2 + 12
    }

    implicitWidth: pill.width
    implicitHeight: pill.height
    exclusionMode: ExclusionMode.Ignore

    WlrLayershell.namespace: "capture-countdown"
    WlrLayershell.layer: WlrLayer.Overlay

    // nothing in the window takes clicks
    mask: Region {}

    Rectangle {
        id: pill
        width: label.implicitWidth + 44
        height: 48
        radius: 24
        color: Theme.surfaceContainerHigh
        border.width: 1
        border.color: Theme.outlineVariant

        Text {
            id: label
            anchors.centerIn: parent
            text: (Capture.kind === "record" ? "Recording" : "Capturing") + " in " + Capture.countdown
            color: Theme.cOnSurface
            font.family: Theme.fontText
            font.pixelSize: 17
            font.weight: Theme.weightBold
        }
    }
}
