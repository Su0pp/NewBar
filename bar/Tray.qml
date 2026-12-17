import QtQuick
import Quickshell
import Quickshell.Services.SystemTray
import Quickshell.Widgets
import qs
import qs.services

// System tray: one round button per app. Left click activates, middle click
// is the secondary action, right click opens the app's menu (drawn by
// popups/TrayMenu.qml), the wheel is passed on to the app.
//
// Reading SystemTray.items and the "?path=" icon workaround follow what Lucid's
// SysTray.qml does (MIT, Sn3akyy1/lucid); the rest is written fresh.
BarPill {
    id: root

    // the screen of the bar this pill sits on
    property var hostScreen: null

    readonly property var trayItems: {
        const list = [];
        for (const it of SystemTray.items.values) {
            // apps mark themselves passive when they have nothing to say
            if (it && it.status !== Status.Passive)
                list.push(it);
        }
        // apps asking for attention first, then by name so the order is stable
        list.sort((a, b) => {
            const an = a.status === Status.NeedsAttention ? 0 : 1;
            const bn = b.status === Status.NeedsAttention ? 0 : 1;
            if (an !== bn)
                return an - bn;
            return String(a.title || a.id).localeCompare(String(b.title || b.id));
        });
        return list;
    }

    // nothing in the tray, nothing on the bar
    visible: root.trayItems.length > 0
    padding: 6

    // tray icons often arrive as "image://icon/<name>?path=<theme dir>", which the
    // icon provider cannot always resolve; look the file up in that folder instead
    function resolveIcon(icon) {
        const s = String(icon || "");
        const m = s.match(/^image:\/\/icon\/(.*)\?path=(.*)$/);
        if (!m)
            return s;
        const file = m[1].split("/").pop();
        return "file://" + m[2] + "/" + file + (file.indexOf(".") >= 0 ? "" : ".png");
    }

    Row {
        anchors.verticalCenter: parent.verticalCenter
        spacing: 2

        Repeater {
            model: root.trayItems

            delegate: Item {
                id: slot

                required property var modelData
                readonly property var item: modelData
                readonly property bool attention: item.status === Status.NeedsAttention
                // flips to the raw icon string if the resolved file fails to load
                property bool useRaw: false

                width: 30
                height: 30

                Rectangle {
                    anchors.fill: parent
                    radius: width / 2
                    color: Theme.cOnSurface
                    opacity: area.pressed ? 0.12 : area.containsMouse ? 0.08 : 0

                    Behavior on opacity {
                        NumberAnimation {
                            duration: Theme.durShort
                        }
                    }
                }

                Image {
                    id: icon
                    anchors.centerIn: parent
                    width: 18
                    height: 18
                    sourceSize: Qt.size(36, 36)
                    fillMode: Image.PreserveAspectFit
                    smooth: true
                    asynchronous: true
                    source: slot.useRaw ? String(slot.item.icon || "") : root.resolveIcon(slot.item.icon)
                    visible: status === Image.Ready
                    scale: area.pressed ? 0.88 : 1

                    Behavior on scale {
                        NumberAnimation {
                            duration: Theme.durShort
                            easing.type: Theme.easeEffects
                        }
                    }

                    onStatusChanged: {
                        if (status === Image.Error && !slot.useRaw)
                            slot.useRaw = true;
                    }
                }

                // no usable icon: the app's first letter in a small circle
                Rectangle {
                    anchors.centerIn: parent
                    width: 20
                    height: 20
                    radius: 10
                    visible: icon.status !== Image.Ready
                    color: Theme.primaryContainer

                    Text {
                        anchors.centerIn: parent
                        text: String(slot.item.title || slot.item.id || "?").charAt(0).toUpperCase()
                        color: Theme.cOnPrimaryContainer
                        font.family: Theme.fontText
                        font.pixelSize: 11
                        font.weight: Theme.weightBold
                    }
                }

                // small dot while the app wants attention
                Rectangle {
                    visible: slot.attention
                    x: parent.width - 11
                    y: 3
                    width: 8
                    height: 8
                    radius: 4
                    color: Theme.error
                    border.width: 1.5
                    border.color: Theme.surfaceContainerHigh
                }

                // ---- tooltip: shows after the pointer rests on the icon ----------
                readonly property string tipTitle: String(item.tooltipTitle || item.title || item.id || "")
                readonly property string tipBody: String(item.tooltipDescription || "")
                property bool tipReady: false

                Timer {
                    id: tipDelay
                    interval: 500
                    onTriggered: slot.tipReady = true
                }

                Connections {
                    target: area

                    // a click dismisses the tooltip
                    function onPressed() {
                        tipDelay.stop();
                        slot.tipReady = false;
                    }

                    function onContainsMouseChanged() {
                        if (area.containsMouse) {
                            tipDelay.restart();
                        } else {
                            tipDelay.stop();
                            slot.tipReady = false;
                        }
                    }
                }

                PopupWindow {
                    id: tip
                    anchor.window: slot.QsWindow.window
                    anchor.item: slot
                    anchor.edges: Edges.Bottom
                    anchor.gravity: Edges.Bottom
                    // hidden while the app's menu is open, or when there is no text
                    visible: slot.tipReady && Popups.active !== "tray" && slot.tipTitle !== ""
                    color: "transparent"
                    implicitWidth: tipCard.width
                    implicitHeight: tipCard.height + 6

                    Rectangle {
                        id: tipCard
                        y: 6
                        width: Math.min(280, Math.max(tipTitleText.implicitWidth, tipBodyText.visible ? tipBodyText.implicitWidth : 0) + 24)
                        height: tipColumn.height + 16
                        radius: Theme.shapeMd
                        color: Theme.surfaceContainerHighest
                        border.width: 1
                        border.color: Theme.outlineVariant

                        Column {
                            id: tipColumn
                            x: 12
                            y: 8
                            width: parent.width - 24
                            spacing: 2

                            Text {
                                id: tipTitleText
                                width: parent.width
                                text: slot.tipTitle
                                elide: Text.ElideRight
                                color: Theme.cOnSurface
                                font.family: Theme.fontText
                                font.weight: Theme.weightText
                                font.pixelSize: Theme.textMd
                            }

                            Text {
                                id: tipBodyText
                                visible: slot.tipBody !== ""
                                width: parent.width
                                text: slot.tipBody
                                wrapMode: Text.WordWrap
                                maximumLineCount: 4
                                elide: Text.ElideRight
                                color: Theme.cOnSurfaceVariant
                                font.family: Theme.fontText
                                font.weight: Theme.weightText
                                font.pixelSize: Theme.textSm
                            }
                        }
                    }
                }

                MouseArea {
                    id: area
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton

                    function openMenu() {
                        if (!slot.item.hasMenu)
                            return;
                        // x of the icon's centre on the screen (the bar window starts at x = 0)
                        const cx = slot.mapToItem(null, slot.width / 2, 0).x;
                        Popups.open("tray", {
                            key: String(slot.item.id),
                            item: slot.item,
                            x: cx,
                            screen: root.hostScreen
                        });
                    }

                    onClicked: mouse => {
                        if (mouse.button === Qt.LeftButton) {
                            // menu-only apps have nothing to "activate"
                            if (slot.item.onlyMenu)
                                openMenu();
                            else
                                slot.item.activate();
                        } else if (mouse.button === Qt.MiddleButton) {
                            slot.item.secondaryActivate();
                        } else {
                            openMenu();
                        }
                    }

                    onWheel: wheel => {
                        slot.item.scroll(wheel.angleDelta.y, false);
                    }
                }
            }
        }
    }
}
