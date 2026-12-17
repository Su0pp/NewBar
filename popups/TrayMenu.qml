import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Widgets
import qs
import qs.components
import qs.services

// The right-click menu of a tray icon, drawn in the bar's own style instead of
// the app's toolkit menu. It drops in under the icon that was clicked. The
// entries come from the app through QsMenuOpener; submenus replace the list
// with a "back" row on top.
PanelWindow {
    id: win

    readonly property bool shown: Popups.active === "tray"

    // what the menu was opened for; kept after closing so it can fade out intact
    property var trayItem: null
    property var target: Quickshell.screens[0]
    property real anchorX: 0
    // submenu entries we have walked into; empty = the app's top menu
    property var stack: []

    readonly property var currentMenu: win.stack.length > 0 ? win.stack[win.stack.length - 1] : (win.trayItem ? win.trayItem.menu : null)

    readonly property int cardWidth: 224
    readonly property int topGap: Theme.barHeight + Theme.barMargin * 2 - 4
    // the menu may grow until it nearly reaches the bottom of the screen
    readonly property int maxListHeight: Math.max(200, (win.screen ? win.screen.height : 900) - win.topGap - 8 - 16 - 48 - 24)

    onShownChanged: {
        if (win.shown && Popups.payload) {
            const p = Popups.payload;
            win.trayItem = p.item;
            win.anchorX = p.x;
            win.stack = [];
            const s = p.screen ? Quickshell.screens.find(x => x.name === p.screen.name) : null;
            win.target = s ? s : Quickshell.screens[0];
        }
    }

    // opening the menu of another icon while one is open swaps the content in place
    Connections {
        target: Popups

        function onPayloadChanged() {
            if (win.shown && Popups.payload) {
                win.trayItem = Popups.payload.item;
                win.anchorX = Popups.payload.x;
                win.stack = [];
            }
        }
    }

    screen: win.target
    visible: win.shown || card.opacity > 0.01
    color: "transparent"

    anchors {
        top: true
        left: true
    }
    margins {
        top: win.topGap
        // centred under the icon, but never past the screen edges
        left: Math.max(Theme.barMargin, Math.min(win.anchorX - win.implicitWidth / 2, (win.screen ? win.screen.width : 0) - win.implicitWidth - Theme.barMargin))
    }

    // a fixed size, the full height below the bar: resizing a layer window
    // every frame while the card animates is what makes it stutter
    implicitWidth: win.cardWidth + 24
    implicitHeight: Math.max(300, (win.screen ? win.screen.height : 900) - win.topGap)
    exclusionMode: ExclusionMode.Ignore

    // only the card takes the mouse, the rest of the window is click-through
    mask: Region {
        item: card
    }

    WlrLayershell.namespace: "tray-menu"
    WlrLayershell.layer: WlrLayer.Overlay
    // the keyboard goes to it while it is open, so Escape can close it
    WlrLayershell.keyboardFocus: win.shown ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    Shortcut {
        sequence: "Escape"
        enabled: win.shown
        onActivated: Popups.close("tray")
    }

    FocusGrab {
        windows: [win]
        active: win.shown
        onCleared: Popups.closedFromOutside("tray")
    }

    QsMenuOpener {
        id: opener
        menu: win.currentMenu
    }

    function goBack() {
        const s = win.stack.slice();
        s.pop();
        win.stack = s;
    }

    function pick(entry) {
        if (entry.hasChildren) {
            win.stack = win.stack.concat([entry]);
            return;
        }
        entry.triggered();
        Popups.close("tray");
    }

    Rectangle {
        id: card

        x: 12
        width: win.cardWidth
        height: Math.min(list.contentHeight, win.maxListHeight) + (backRow.visible ? backRow.height : 0) + 16
        radius: Theme.shapeXl
        color: Theme.surfaceContainerHigh
        border.width: 1
        border.color: Theme.outlineVariant

        // drops in with a spring, like the other popups
        y: win.shown ? 8 : -height
        opacity: win.shown ? 1 : 0
        scale: win.shown ? 1 : 0.94
        transformOrigin: Item.Top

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
        Behavior on height {
            NumberAnimation {
                duration: Theme.durMedium
                easing.type: Theme.easeEffects
            }
        }

        // eats clicks on the card's own padding so they do not count as "outside"
        MouseArea {
            anchors.fill: parent
        }

        // row that leaves a submenu
        Rectangle {
            id: backRow
            visible: win.stack.length > 0
            x: 8
            y: 8
            width: parent.width - 16
            height: visible ? 34 : 0
            radius: Theme.shapeXl
            color: "transparent"

            // hover / press feedback
            Rectangle {
                anchors.fill: parent
                radius: parent.radius
                color: Theme.cOnSurface
                opacity: backMouse.pressed ? 0.12 : backMouse.containsMouse ? 0.08 : 0
            }

            Row {
                anchors.verticalCenter: parent.verticalCenter
                x: 12
                spacing: 8

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: Theme.glyphChevronLeft
                    color: Theme.cOnSurfaceVariant
                    font.family: Theme.fontIcon
                    font.pixelSize: Theme.iconMd
                }
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: win.stack.length > 0 ? String(win.stack[win.stack.length - 1].text) : ""
                    color: Theme.cOnSurface
                    font.family: Theme.fontText
                    font.pixelSize: Theme.textMd
                    font.weight: Theme.weightBold
                }
            }

            MouseArea {
                id: backMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: win.goBack()
            }
        }

        ListView {
            id: list
            x: 8
            y: 8 + (backRow.visible ? backRow.height : 0)
            width: parent.width - 16
            height: parent.height - 16 - (backRow.visible ? backRow.height : 0)
            clip: true
            spacing: 1
            boundsBehavior: Flickable.StopAtBounds
            model: opener.children

            delegate: Item {
                id: row

                required property var modelData
                readonly property bool separator: modelData.isSeparator || (String(modelData.text) === "" && !modelData.hasChildren)
                readonly property bool checkable: modelData.buttonType !== QsMenuButtonType.None
                readonly property bool checked: modelData.checkState === Qt.Checked

                width: ListView.view.width
                height: separator ? 11 : 34

                // divider line
                Rectangle {
                    visible: row.separator
                    anchors.centerIn: parent
                    width: parent.width - 24
                    height: 1
                    color: Theme.outlineVariant
                }

                // hover / press feedback, shaped like the row
                Rectangle {
                    visible: !row.separator
                    anchors.fill: parent
                    radius: Theme.shapeXl
                    color: Theme.cOnSurface
                    opacity: !row.modelData.enabled ? 0 : rowMouse.pressed ? 0.12 : rowMouse.containsMouse ? 0.08 : 0

                    Behavior on opacity {
                        NumberAnimation {
                            duration: Theme.durShort
                        }
                    }
                }

                // check / radio column, only for entries that have one
                Item {
                    id: mark
                    visible: row.checkable
                    x: 10
                    anchors.verticalCenter: parent.verticalCenter
                    width: 20
                    height: 20

                    Text {
                        visible: row.modelData.buttonType === QsMenuButtonType.CheckBox && row.checked
                        anchors.centerIn: parent
                        text: Theme.glyphCheck
                        color: Theme.primary
                        font.family: Theme.fontIcon
                        font.pixelSize: Theme.iconMd
                    }

                    // radio: a ring with a dot when selected
                    Rectangle {
                        visible: row.modelData.buttonType === QsMenuButtonType.RadioButton
                        anchors.centerIn: parent
                        width: 16
                        height: 16
                        radius: 8
                        color: "transparent"
                        border.width: 2
                        border.color: row.checked ? Theme.primary : Theme.outline

                        Rectangle {
                            visible: row.checked
                            anchors.centerIn: parent
                            width: 8
                            height: 8
                            radius: 4
                            color: Theme.primary
                        }
                    }
                }

                // the entry's own icon, when it has one
                Image {
                    id: entryIcon
                    visible: !row.separator && String(row.modelData.icon) !== "" && status === Image.Ready
                    x: row.checkable ? 34 : 12
                    anchors.verticalCenter: parent.verticalCenter
                    width: 16
                    height: 16
                    sourceSize: Qt.size(32, 32)
                    source: row.separator ? "" : String(row.modelData.icon)
                    fillMode: Image.PreserveAspectFit
                    asynchronous: true
                }

                Text {
                    visible: !row.separator
                    anchors.verticalCenter: parent.verticalCenter
                    x: (row.checkable ? 34 : 12) + (entryIcon.visible ? 24 : 0)
                    width: parent.width - x - (row.modelData.hasChildren ? 32 : 14)
                    text: String(row.modelData.text)
                    elide: Text.ElideRight
                    color: row.modelData.enabled ? Theme.cOnSurface : Qt.alpha(Theme.cOnSurface, 0.38)
                    font.family: Theme.fontText
                    font.weight: Theme.weightText
                    font.pixelSize: 12
                }

                // submenu arrow
                Text {
                    visible: row.modelData.hasChildren
                    anchors.verticalCenter: parent.verticalCenter
                    x: parent.width - width - 12
                    text: Theme.glyphChevronRight
                    color: Theme.cOnSurfaceVariant
                    font.family: Theme.fontIcon
                    font.pixelSize: Theme.iconMd
                }

                MouseArea {
                    id: rowMouse
                    visible: !row.separator
                    anchors.fill: parent
                    enabled: !row.separator && row.modelData.enabled
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: win.pick(row.modelData)
                }
            }
        }
    }
}
