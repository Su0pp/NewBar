import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Widgets
import qs
import qs.services

// "Screenshot copied": a small card in the bottom-right corner with the picture
// and its size. It leaves by itself after a few seconds; hovering keeps it.
PanelWindow {
    id: win

    property var target: Quickshell.screens[0]

    readonly property int cardWidth: 320
    readonly property int pad: 12
    readonly property int maxPreview: 220

    Connections {
        target: Screenshot

        function onShotChanged() {
            const mon = Compositor.focusedMonitor;
            const s = mon ? Quickshell.screens.find(x => x.name === mon.name) : null;
            win.target = s ? s : Quickshell.screens[0];
            life.restart();
        }
    }

    screen: win.target
    visible: Screenshot.shown || card.opacity > 0.01
    color: "transparent"

    anchors {
        bottom: true
        right: true
    }
    margins {
        bottom: Theme.barMargin + 8
        right: Theme.barMargin + 8
    }

    // fixed size: resizing a layer window while it animates stutters
    implicitWidth: win.cardWidth + 24
    implicitHeight: win.maxPreview + 170
    exclusionMode: ExclusionMode.Ignore

    WlrLayershell.namespace: "screenshot-toast"
    WlrLayershell.layer: WlrLayer.Overlay

    mask: Region {
        item: card
    }

    Rectangle {
        id: card

        // sits on the bottom-right of the window and slides up into place
        x: 12
        width: win.cardWidth
        height: previewBox.height + info.height + actions.height + win.pad * 3 + 14
        y: parent.height - height - 12 + (Screenshot.shown ? 0 : 40)
        radius: Theme.shapeXl
        color: Theme.surface
        border.width: 1
        border.color: Theme.outlineVariant

        opacity: Screenshot.shown ? 1 : 0

        Behavior on opacity {
            NumberAnimation {
                duration: Theme.durMedium
                easing.type: Theme.easeEffects
            }
        }
        Behavior on y {
            NumberAnimation {
                duration: Theme.durLong
                easing.type: Theme.easeSpatial
                easing.overshoot: Theme.overshoot
            }
        }

        HoverHandler {
            id: hover
        }

        TapHandler {
            onTapped: Screenshot.shown = false
        }

        ClippingRectangle {
            id: previewBox
            x: win.pad
            y: win.pad
            width: parent.width - win.pad * 2
            // as tall as the picture is, within limits
            height: preview.status === Image.Ready && preview.implicitWidth > 0 ? Math.max(70, Math.min(win.maxPreview, width * preview.implicitHeight / preview.implicitWidth)) : 120
            radius: Theme.shapeLg
            color: Theme.surfaceContainerHigh

            Image {
                id: preview
                anchors.fill: parent
                source: Screenshot.shot ? "file://" + Screenshot.shot.path : ""
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                cache: false
            }
        }

        Column {
            id: info
            x: win.pad + 4
            y: previewBox.y + previewBox.height + win.pad
            width: parent.width - win.pad * 2 - 8
            spacing: 1

            Text {
                text: Screenshot.label
                color: Theme.cOnSurface
                font.family: Theme.fontText
                font.weight: Theme.weightBold
                font.pixelSize: Theme.textMd
            }
            Text {
                visible: preview.status === Image.Ready
                text: preview.implicitWidth + " × " + preview.implicitHeight
                color: Theme.cOnSurfaceVariant
                font.family: Theme.fontText
                font.weight: Theme.weightText
                font.pixelSize: Theme.textSm
            }
        }

        // what can be done with the picture
        Row {
            id: actions
            x: win.pad + 4
            y: info.y + info.height + 8
            spacing: 6

            readonly property string path: Screenshot.shot ? Screenshot.shot.path : ""
            readonly property bool mine: Capture.inShotDir(actions.path)

            component Act: Rectangle {
                id: act
                property string text
                property bool danger: false
                signal clicked
                height: 28
                width: lbl.implicitWidth + 22
                radius: 14
                color: am.containsMouse ? (act.danger ? Theme.errorContainer : Theme.surfaceContainerHighest) : Theme.surfaceContainerHigh

                Text {
                    id: lbl
                    anchors.centerIn: parent
                    text: act.text
                    color: act.danger ? Theme.error : Theme.cOnSurface
                    font.family: Theme.fontText
                    font.weight: Theme.weightText
                    font.pixelSize: Theme.textSm
                }
                MouseArea {
                    id: am
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: act.clicked()
                }
            }

            Act {
                text: "Read text"
                visible: Capture.hasOcr
                onClicked: {
                    Capture.readText(actions.path);
                    Screenshot.shown = false;
                }
            }
            Act {
                text: "Open"
                onClicked: {
                    Quickshell.execDetached(["xdg-open", actions.path]);
                    Screenshot.shown = false;
                }
            }
            Act {
                text: "Folder"
                visible: actions.mine
                onClicked: {
                    Quickshell.execDetached(["xdg-open", Capture.folderOf(actions.path)]);
                    Screenshot.shown = false;
                }
            }
            Act {
                text: "Delete"
                danger: true
                visible: actions.mine
                onClicked: {
                    Quickshell.execDetached(["rm", "-f", "--", actions.path]);
                    Capture.refresh();
                    Screenshot.shown = false;
                }
            }
        }

        // time left, as a thin bar along the bottom
        Rectangle {
            x: win.pad + 4
            y: parent.height - 12
            height: 3
            radius: 2
            color: Theme.primary
            width: (parent.width - win.pad * 2 - 8) * life.fraction
        }
    }

    // counts down 1 → 0 over a few seconds; stands still while the mouse is on the card
    NumberAnimation {
        id: life
        property real fraction: 1
        target: life
        property: "fraction"
        from: 1
        to: 0
        duration: Config.screenshotSeconds * 1000
        paused: hover.hovered
        onFinished: Screenshot.shown = false
    }
}
