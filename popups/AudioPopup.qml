import QtQuick
import Quickshell
import Quickshell.Wayland
import qs
import qs.components
import qs.services

// Sound panel that drops in under the bar's right end when the volume pill is
// clicked, on a background of its own: an Output card, an Input card and the
// applications that are playing sound, each with its own volume. Switching
// devices happens only in the ⋮ dropdown of the Output and Input cards.
PanelWindow {
    id: win

    readonly property bool shown: Popups.active === "audio"
    property var target: Quickshell.screens[0]

    // the background panel's width and the padding inside it
    readonly property int panelWidth: 384
    readonly property int pad: 12
    readonly property int topGap: Theme.barHeight + Theme.barMargin * 2 - 4

    // at most this many application rows show before the list scrolls
    readonly property int maxAppRows: 4
    readonly property int appRowHeight: 64
    readonly property int appSpacing: 6
    readonly property int appCount: Audio.streams.length
    readonly property int appListHeight: win.appCount === 0 ? 0 : Math.min(win.appCount, win.maxAppRows) * win.appRowHeight + (Math.min(win.appCount, win.maxAppRows) - 1) * win.appSpacing

    onShownChanged: {
        if (win.shown) {
            // open on the focused monitor, with the dropdowns closed
            const mon = Compositor.focusedMonitor;
            let s = null;
            if (mon)
                s = Quickshell.screens.find(x => x.name === mon.name);
            win.target = s ? s : Quickshell.screens[0];
            outCard.menuOpen = false;
            inCard.menuOpen = false;
        }
    }

    screen: win.target
    visible: win.shown || panel.opacity > 0.01
    color: "transparent"

    anchors {
        top: true
        right: true
    }
    margins {
        top: win.topGap
        right: Theme.barMargin - 12
    }

    // fixed size with room for an open dropdown; resizing a layer window while
    // it animates stutters
    implicitWidth: win.panelWidth + 24
    implicitHeight: 680
    exclusionMode: ExclusionMode.Ignore

    WlrLayershell.namespace: "audio"
    WlrLayershell.layer: WlrLayer.Overlay
    // the keyboard goes to it while it is open, so Escape can close it
    WlrLayershell.keyboardFocus: win.shown ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    Shortcut {
        sequence: "Escape"
        enabled: win.shown
        onActivated: Popups.close("audio")
    }

    // the panel takes the mouse; with a dropdown open the whole window does, as the
    // list can reach past the panel's edge
    mask: Region {
        item: hit
    }

    Item {
        id: hit
        x: 12
        width: win.panelWidth
        height: outCard.menuOpen || inCard.menuOpen ? win.implicitHeight : panel.height + 16
    }

    FocusGrab {
        windows: [win]
        active: win.shown
        onCleared: Popups.closedFromOutside("audio")
    }

    Rectangle {
        id: panel

        x: 12
        width: win.panelWidth
        height: win.pad + outCard.height + 8 + inCard.height + (win.appCount > 0 ? 12 + appsHeader.height + 6 + win.appListHeight : 0) + win.pad
        radius: Theme.shapeXxl
        color: Theme.surface
        border.width: 1
        border.color: Theme.outlineVariant

        // drops in with a spring, like the other popups
        y: win.shown ? 8 : -height
        opacity: win.shown ? 1 : 0
        scale: win.shown ? 1 : 0.94
        transformOrigin: Item.TopRight

        Behavior on y {
            NumberAnimation {
                duration: Theme.durLong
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
        Behavior on scale {
            NumberAnimation {
                duration: Theme.durLong
                easing.type: Theme.easeSpatial
                easing.overshoot: Theme.overshoot
            }
        }
        // apps starting and stopping sound change the height; ease it
        Behavior on height {
            NumberAnimation {
                duration: Theme.durMedium
                easing.type: Theme.easeEffects
            }
        }

        // keeps clicks on the panel's padding from counting as "outside"
        MouseArea {
            anchors.fill: parent
        }

        AudioCard {
            id: outCard
            x: win.pad
            y: win.pad
            width: parent.width - win.pad * 2
            title: "Output"
            isSink: true
            node: Audio.sink
            devices: Audio.sinks
            // only one dropdown at a time
            onMenuOpenChanged: if (menuOpen)
                inCard.menuOpen = false
        }

        AudioCard {
            id: inCard
            x: win.pad
            y: outCard.y + outCard.height + 8
            width: parent.width - win.pad * 2
            title: "Input"
            isSink: false
            node: Audio.source
            devices: Audio.sources
            onMenuOpenChanged: if (menuOpen)
                outCard.menuOpen = false
        }

        // ---- applications -------------------------------------------------
        Text {
            id: appsHeader
            visible: win.appCount > 0
            x: win.pad + 8
            y: inCard.y + inCard.height + 12
            text: "Applications"
            color: Theme.cOnSurfaceVariant
            font.family: Theme.fontText
            font.pixelSize: Theme.textMd
            font.weight: Theme.weightBold
        }

        ListView {
            id: appList
            visible: win.appCount > 0
            x: win.pad
            y: appsHeader.y + appsHeader.height + 6
            width: parent.width - win.pad * 2
            height: win.appListHeight
            clip: true
            spacing: win.appSpacing
            boundsBehavior: Flickable.StopAtBounds
            model: Audio.streams

            delegate: AppVolumeRow {
                required property var modelData

                width: ListView.view.width
                node: modelData
            }
        }
    }
}
