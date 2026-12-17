import QtQuick
import Quickshell
import Quickshell.Wayland
import qs
import qs.components
import qs.services

// Month calendar that drops in under the bar when the clock is clicked.
// Monday-first, ISO week numbers, today in the primary colour. Scroll or use the
// arrows to change month; click the month title (or "Today") to jump back.
PanelWindow {
    id: win

    readonly property bool shown: Popups.active === "calendar"
    property var target: Quickshell.screens[0]

    // the month being looked at (month is 0-11)
    property int viewYear: new Date().getFullYear()
    property int viewMonth: new Date().getMonth()

    readonly property var monthNames: ["January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December"]
    readonly property var weekdayNames: ["Mo", "Tu", "We", "Th", "Fr", "Sa", "Su"]

    readonly property int cellW: 40
    readonly property int cellH: 38

    readonly property var today: Clock.date
    readonly property bool onCurrentMonth: win.viewYear === win.today.getFullYear() && win.viewMonth === win.today.getMonth()

    // 6 weeks x 7 days starting on the Monday on or before the 1st
    readonly property var cells: {
        const first = new Date(win.viewYear, win.viewMonth, 1);
        const offset = (first.getDay() + 6) % 7;
        const out = [];
        for (let i = 0; i < 42; i++)
            out.push(new Date(win.viewYear, win.viewMonth, 1 - offset + i));
        return out;
    }

    // ISO 8601 week number
    function isoWeek(date) {
        const t = new Date(Date.UTC(date.getFullYear(), date.getMonth(), date.getDate()));
        const dayNum = t.getUTCDay() || 7;
        t.setUTCDate(t.getUTCDate() + 4 - dayNum);
        const yearStart = new Date(Date.UTC(t.getUTCFullYear(), 0, 1));
        return Math.ceil(((t - yearStart) / 86400000 + 1) / 7);
    }

    function shiftMonth(n) {
        const d = new Date(win.viewYear, win.viewMonth + n, 1);
        win.viewYear = d.getFullYear();
        win.viewMonth = d.getMonth();
    }

    function goToday() {
        const t = new Date();
        win.viewYear = t.getFullYear();
        win.viewMonth = t.getMonth();
    }

    onShownChanged: {
        if (win.shown) {
            // open on the focused monitor, on the current month
            const mon = Compositor.focusedMonitor;
            let s = null;
            if (mon)
                s = Quickshell.screens.find(x => x.name === mon.name);
            win.target = s ? s : Quickshell.screens[0];
            win.goToday();
        }
    }

    onViewMonthChanged: fade.restart()

    screen: win.target
    visible: win.shown || card.opacity > 0.01
    color: "transparent"

    anchors {
        top: true
    }
    margins {
        top: Theme.barHeight + Theme.barMargin * 2
    }

    implicitWidth: card.width + 24
    implicitHeight: card.height + 24
    exclusionMode: ExclusionMode.Ignore

    WlrLayershell.namespace: "calendar"
    WlrLayershell.layer: WlrLayer.Overlay
    // the keyboard goes to it while it is open, so Escape can close it
    WlrLayershell.keyboardFocus: win.shown ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    Shortcut {
        sequence: "Escape"
        enabled: win.shown
        onActivated: Popups.close("calendar")
    }

    // only the card takes the mouse, the rest of the window is click-through
    mask: Region {
        item: card
    }

    // a click anywhere else closes it
    FocusGrab {
        windows: [win]
        active: win.shown
        onCleared: Popups.closedFromOutside("calendar")
    }

    Rectangle {
        id: card

        width: win.cellW * 8 + 32
        height: content.height + 32
        anchors.horizontalCenter: parent.horizontalCenter

        // drops in with a spring, leaves with the same curve
        y: win.shown ? 8 : -height
        opacity: win.shown ? 1 : 0
        scale: win.shown ? 1 : 0.92
        transformOrigin: Item.Top

        radius: Theme.shapeXl
        color: Theme.surfaceContainerHigh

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

        // scrolling changes month; touchpads send many small events, so add them up
        WheelHandler {
            property real acc: 0
            onWheel: event => {
                acc += event.angleDelta.y;
                if (acc >= 120) {
                    win.shiftMonth(-1);
                    acc = 0;
                } else if (acc <= -120) {
                    win.shiftMonth(1);
                    acc = 0;
                }
            }
        }

        Column {
            id: content
            x: 16
            y: 16
            width: parent.width - 32
            spacing: 8

            // ---- header: month, jump-to-today, arrows ---------------------
            Item {
                width: parent.width
                height: 40

                Text {
                    id: title
                    anchors.left: parent.left
                    anchors.leftMargin: 8
                    anchors.verticalCenter: parent.verticalCenter
                    text: win.monthNames[win.viewMonth] + " " + win.viewYear
                    color: Theme.cOnSurface
                    font.family: Theme.fontText
                    font.pixelSize: 17
                    font.weight: Theme.weightBold

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: win.goToday()
                    }
                }

                Row {
                    id: arrows
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 2

                    IconButton {
                        icon: Theme.glyphChevronLeft
                        size: 36
                        iconSize: 20
                        onClicked: win.shiftMonth(-1)
                    }
                    IconButton {
                        icon: Theme.glyphChevronRight
                        size: 36
                        iconSize: 20
                        onClicked: win.shiftMonth(1)
                    }
                }

                // appears when you have wandered off the current month
                Rectangle {
                    anchors.right: arrows.left
                    anchors.rightMargin: 8
                    anchors.verticalCenter: parent.verticalCenter
                    width: todayLabel.implicitWidth + 22
                    height: 28
                    radius: height / 2
                    color: Theme.primaryContainer
                    opacity: win.onCurrentMonth ? 0 : 1
                    visible: opacity > 0.01

                    Behavior on opacity {
                        NumberAnimation {
                            duration: Theme.durMedium
                        }
                    }

                    Text {
                        id: todayLabel
                        anchors.centerIn: parent
                        text: "Today"
                        color: Theme.cOnPrimaryContainer
                        font.family: Theme.fontText
                        font.weight: Theme.weightText
                        font.pixelSize: Theme.textSm
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: win.goToday()
                    }
                }
            }

            // ---- weekday names ---------------------------------------------
            Row {
                Item {
                    width: win.cellW
                    height: 24

                    Text {
                        anchors.centerIn: parent
                        text: "Wk"
                        color: Theme.outline
                        font.family: Theme.fontText
                        font.weight: Theme.weightText
                        font.pixelSize: Theme.textSm
                    }
                }

                Repeater {
                    model: win.weekdayNames

                    delegate: Item {
                        required property string modelData

                        width: win.cellW
                        height: 24

                        Text {
                            anchors.centerIn: parent
                            text: parent.modelData
                            color: Theme.cOnSurfaceVariant
                            font.family: Theme.fontText
                            font.weight: Theme.weightText
                            font.pixelSize: Theme.textSm
                        }
                    }
                }
            }

            // ---- the weeks ---------------------------------------------------
            Column {
                id: weeks

                NumberAnimation {
                    id: fade
                    target: weeks
                    property: "opacity"
                    from: 0.3
                    to: 1
                    duration: Theme.durMedium
                    easing.type: Theme.easeEffects
                }

                Repeater {
                    model: 6

                    delegate: Row {
                        id: weekRow

                        required property int index

                        // week number
                        Item {
                            width: win.cellW
                            height: win.cellH

                            Text {
                                anchors.centerIn: parent
                                text: win.isoWeek(win.cells[weekRow.index * 7])
                                color: Theme.outline
                                font.family: Theme.fontText
                                font.weight: Theme.weightText
                                font.pixelSize: Theme.textSm
                            }
                        }

                        Repeater {
                            model: 7

                            delegate: Item {
                                id: day

                                required property int index
                                readonly property var date: win.cells[weekRow.index * 7 + day.index]
                                readonly property bool inMonth: day.date.getMonth() === win.viewMonth
                                readonly property bool isToday: day.date.getFullYear() === win.today.getFullYear() && day.date.getMonth() === win.today.getMonth() && day.date.getDate() === win.today.getDate()

                                width: win.cellW
                                height: win.cellH

                                Rectangle {
                                    anchors.centerIn: parent
                                    width: 34
                                    height: 34
                                    radius: 17
                                    color: day.isToday ? Theme.primary : Theme.cOnSurface
                                    opacity: day.isToday ? 1 : dayMouse.containsMouse ? 0.08 : 0

                                    Behavior on opacity {
                                        NumberAnimation {
                                            duration: Theme.durShort
                                        }
                                    }
                                }

                                Text {
                                    anchors.centerIn: parent
                                    text: day.date.getDate()
                                    color: day.isToday ? Theme.cOnPrimary : day.inMonth ? Theme.cOnSurface : Theme.outline
                                    font.family: Theme.fontText
                                    font.pixelSize: Theme.textMd
                                    font.weight: (day.isToday) ? Theme.weightBold : Theme.weightText
                                }

                                MouseArea {
                                    id: dayMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
