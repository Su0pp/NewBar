import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Quickshell.Bluetooth
import Quickshell.Widgets
import qs
import qs.components
import qs.services

// Control centre: slides in from the right edge when the bar's hub button is
// pressed. Banner (user, uptime, lock, power), quick tiles (Bluetooth, do-not-disturb, Wi-Fi, night mode), connected and
// paired Bluetooth devices, the player, the output volume slider, and every
// notification that has not been dismissed. Device volume and the theme are not
// here on purpose.
PanelWindow {
    id: win

    readonly property bool shown: Popups.active === "hub"
    property var target: Quickshell.screens[0]

    readonly property int panelWidth: 420
    // "main", "bluetooth" or "network"
    property string page: "main"
    // the power menu (log out, restart, power off) under the banner's power button
    property bool powerMenu: false
    readonly property var adapter: Bluetooth.defaultAdapter
    readonly property var btDevices: {
        const a = win.adapter;
        if (!a || !a.devices)
            return [];
        const list = a.devices.values.filter(d => d && d.paired);
        list.sort((x, y) => (y.connected ? 1 : 0) - (x.connected ? 1 : 0));
        return list;
    }
    readonly property int btConnected: win.btDevices.filter(d => d.connected).length

    onShownChanged: {
        if (win.shown) {
            // always open on the main page
            win.page = "main";
            win.powerMenu = false;
            Brightness.refresh();
            const mon = Compositor.focusedMonitor;
            const s = mon ? Quickshell.screens.find(x => x.name === mon.name) : null;
            win.target = s ? s : Quickshell.screens[0];
        }
    }

    screen: win.target
    visible: win.shown || panel.x < win.implicitWidth - 1
    color: "transparent"

    anchors {
        top: true
        right: true
        bottom: true
    }
    margins {
        top: Theme.barHeight + Theme.barMargin * 2 - 4
        bottom: 8
    }

    implicitWidth: win.panelWidth + 24
    exclusionMode: ExclusionMode.Ignore

    WlrLayershell.namespace: "hub"
    WlrLayershell.layer: WlrLayer.Overlay
    // the keyboard goes to it while it is open (the Network page has a password field, and
    // Escape closes it)
    WlrLayershell.keyboardFocus: win.shown ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    Shortcut {
        sequence: "Escape"
        enabled: win.shown
        onActivated: Popups.close("hub")
    }

    mask: Region {
        item: panel
    }

    FocusGrab {
        windows: [win]
        active: win.shown
        onCleared: Popups.closedFromOutside("hub")
    }

    Rectangle {
        id: panel

        width: win.panelWidth
        height: parent.height - 8
        y: 8
        // slides in from the right edge with a spring, and back out the same way
        x: win.shown ? 12 : win.implicitWidth
        radius: Theme.shapeXxl
        color: Theme.surface
        border.width: 1
        border.color: Theme.outlineVariant

        Behavior on x {
            NumberAnimation {
                duration: Theme.durLong
                easing.type: Theme.easeSpatial
                easing.overshoot: Theme.overshoot
            }
        }

        // keeps clicks on the panel's padding from counting as "outside"
        MouseArea {
            anchors.fill: parent
        }

        ColumnLayout {
            id: mainPage
            anchors {
                fill: parent
                margins: 14
            }
            spacing: 10
            visible: opacity > 0.01
            opacity: win.page === "main" ? 1 : 0
            transform: Translate {
                x: win.page === "main" ? 0 : -40

                Behavior on x {
                    NumberAnimation {
                        duration: Theme.durMedium
                        easing.type: Theme.easeEffects
                    }
                }
            }

            Behavior on opacity {
                NumberAnimation {
                    duration: Theme.durMedium
                    easing.type: Theme.easeEffects
                }
            }

            // ---- banner: who you are, uptime, lock and power ---------------
            Rectangle {
                Layout.fillWidth: true
                implicitHeight: 68
                radius: Theme.shapeXl
                color: Theme.surfaceContainerHigh

                Rectangle {
                    id: avatar
                    x: 14
                    anchors.verticalCenter: parent.verticalCenter
                    width: 42
                    height: 42
                    radius: 21
                    color: Theme.primaryContainer

                    Glyph {
                        anchors.fill: parent
                        icon: String.fromCodePoint(0xF0009)
                        color: Theme.cOnPrimaryContainer
                        size: 24
                    }
                }

                Column {
                    anchors {
                        left: avatar.right
                        leftMargin: 12
                        right: wallpaperButton.left
                        rightMargin: 8
                        verticalCenter: parent.verticalCenter
                    }
                    spacing: 1

                    Text {
                        width: parent.width
                        text: SystemInfo.user
                        elide: Text.ElideRight
                        color: Theme.cOnSurface
                        font.family: Theme.fontText
                        font.pixelSize: Theme.textLg
                        font.weight: Theme.weightBold
                    }
                    Text {
                        width: parent.width
                        text: SystemInfo.uptime
                        elide: Text.ElideRight
                        color: Theme.cOnSurfaceVariant
                        font.family: Theme.fontText
                        font.weight: Theme.weightText
                        font.pixelSize: Theme.textMd
                    }
                }

                // opens the wallpaper switcher along the bottom of the screen
                IconButton {
                    id: wallpaperButton
                    onClicked: Popups.toggle("wallpaper")
                    anchors {
                        right: lockButton.left
                        rightMargin: 8
                        verticalCenter: parent.verticalCenter
                    }
                    size: 40
                    iconSize: 18
                    icon: String.fromCodePoint(0xF02E9)
                    color: Theme.surfaceContainerHighest
                    iconColor: Theme.cOnSurfaceVariant
                }

                // lock starts the lock screen
                IconButton {
                    id: lockButton
                    onClicked: {
                        Popups.close("hub");
                        Lock.lock();
                    }
                    anchors {
                        right: powerButton.left
                        rightMargin: 8
                        verticalCenter: parent.verticalCenter
                    }
                    size: 40
                    iconSize: 18
                    icon: String.fromCodePoint(0xF033E)
                    color: Theme.surfaceContainerHighest
                    iconColor: Theme.cOnSurfaceVariant
                }

                IconButton {
                    id: powerButton
                    anchors {
                        right: parent.right
                        rightMargin: 14
                        verticalCenter: parent.verticalCenter
                    }
                    size: 40
                    iconSize: 18
                    icon: String.fromCodePoint(0xF0425)
                    color: win.powerMenu ? Theme.errorContainer : Theme.surfaceContainerHighest
                    iconColor: win.powerMenu ? Theme.cOnErrorContainer : Theme.cOnSurfaceVariant
                    onClicked: win.powerMenu = !win.powerMenu
                }
            }

            // ---- volume slider -----------------------------------------
            Rectangle {
                Layout.fillWidth: true
                implicitHeight: 60
                radius: Theme.shapeXl
                color: Theme.surfaceContainerHigh

                IconButton {
                    id: volButton
                    x: 10
                    anchors.verticalCenter: parent.verticalCenter
                    size: 40
                    iconSize: 20
                    radius: Audio.muted ? 12 : 20
                    icon: Audio.volumeGlyph(Audio.volume, Audio.muted)
                    color: Audio.muted ? Theme.surfaceContainerHighest : Theme.primaryContainer
                    iconColor: Audio.muted ? Theme.cOnSurfaceVariant : Theme.cOnPrimaryContainer
                    onClicked: Audio.toggleMute(Audio.sink)
                }

                VolumeSlider {
                    anchors {
                        left: volButton.right
                        leftMargin: 10
                        right: volPercent.left
                        rightMargin: 8
                        verticalCenter: parent.verticalCenter
                    }
                    value: Audio.volume
                    fillColor: Audio.muted ? Theme.outline : Theme.primary
                    onMoved: v => Audio.setVolume(Audio.sink, v)
                }

                Text {
                    id: volPercent
                    anchors {
                        right: parent.right
                        rightMargin: 14
                        verticalCenter: parent.verticalCenter
                    }
                    width: 36
                    horizontalAlignment: Text.AlignRight
                    text: Math.round(Audio.volume * 100) + "%"
                    color: Theme.cOnSurface
                    font.family: Theme.fontText
                    font.weight: Theme.weightText
                    font.pixelSize: Theme.textMd
                }
            }

            // ---- brightness slider (only when the machine has a backlight) --
            Rectangle {
                Layout.fillWidth: true
                visible: Brightness.available
                implicitHeight: 60
                radius: Theme.shapeXl
                color: Theme.surfaceContainerHigh

                // just an icon: there is nothing to mute
                Glyph {
                    id: brightIcon
                    x: 10
                    anchors.verticalCenter: parent.verticalCenter
                    width: 40
                    height: 40
                    icon: String.fromCodePoint(0xF00DF)
                    color: Theme.primary
                    size: 22
                }

                VolumeSlider {
                    anchors {
                        left: brightIcon.right
                        leftMargin: 10
                        right: brightPercent.left
                        rightMargin: 8
                        verticalCenter: parent.verticalCenter
                    }
                    value: Brightness.value
                    onMoved: v => Brightness.set(v)
                }

                Text {
                    id: brightPercent
                    anchors {
                        right: parent.right
                        rightMargin: 14
                        verticalCenter: parent.verticalCenter
                    }
                    width: 36
                    horizontalAlignment: Text.AlignRight
                    text: Math.round(Brightness.value * 100) + "%"
                    color: Theme.cOnSurface
                    font.family: Theme.fontText
                    font.weight: Theme.weightText
                    font.pixelSize: Theme.textMd
                }
            }

            // ---- quick tiles ---------------------------------------------
            GridLayout {
                Layout.fillWidth: true
                columns: 2
                columnSpacing: 10
                rowSpacing: 10

                HubTile {
                    Layout.fillWidth: true
                    Layout.preferredWidth: 1
                    icon: !Network.wifiEnabled ? String.fromCodePoint(0xF05AA) : Network.wifi && Network.active ? Network.signalGlyph(Network.active.signal) : Network.ethernet ? String.fromCodePoint(0xF0200) : String.fromCodePoint(0xF05A9)
                    label: "Wi-Fi"
                    on: Network.wifiEnabled
                    status: !Network.wifiEnabled ? "Off" : Network.wifi ? Network.name : Network.ethernet ? "Wired" : "Not connected"
                    // opens the Network page; the on/off switch lives there
                    onClicked: win.page = "network"
                }

                HubTile {
                    Layout.fillWidth: true
                    Layout.preferredWidth: 1
                    icon: win.adapter && win.adapter.enabled ? String.fromCodePoint(0xF00AF) : String.fromCodePoint(0xF00B2)
                    label: "Bluetooth"
                    on: win.adapter ? win.adapter.enabled : false
                    status: !win.adapter ? "No adapter" : !win.adapter.enabled ? "Off" : win.btConnected === 1 ? String(win.btDevices.find(d => d.connected).name) : win.btConnected > 1 ? win.btConnected + " connected" : "On"
                    // opens the Bluetooth page; the on/off switch lives there
                    onClicked: win.page = "bluetooth"
                }

                HubTile {
                    Layout.fillWidth: true
                    Layout.preferredWidth: 1
                    icon: Notifs.dnd ? String.fromCodePoint(0xF009B) : String.fromCodePoint(0xF009A)
                    label: "Do not disturb"
                    on: Notifs.dnd
                    status: Notifs.dnd ? "On" : "Off"
                    onClicked: Notifs.dnd = !Notifs.dnd
                }

                HubTile {
                    Layout.fillWidth: true
                    Layout.preferredWidth: 1
                    icon: String.fromCodePoint(0xF0594)
                    label: "Night mode"
                    on: Night.on
                    status: Night.on ? "On" : "Off"
                    onClicked: Night.toggle()
                }
            }

            // ---- player ----------------------------------------------------
            PlayerCard {
                Layout.fillWidth: true
                visible: NowPlaying.active !== null && NowPlaying.title !== ""
                active: win.shown
            }

            // ---- notifications ---------------------------------------------
            RowLayout {
                Layout.fillWidth: true
                Layout.topMargin: 4

                Text {
                    Layout.leftMargin: 6
                    text: "Notifications"
                    color: Theme.cOnSurface
                    font.family: Theme.fontText
                    font.pixelSize: Theme.textLg
                    font.weight: Theme.weightBold
                }

                Item {
                    Layout.fillWidth: true
                }

                // "History" chip: the notifications that were put away or timed out
                Rectangle {
                    id: historyToggle
                    property bool on: false
                    implicitWidth: historyToggleText.implicitWidth + 28
                    implicitHeight: 32
                    radius: 16
                    color: historyToggle.on ? Theme.secondaryContainer : "transparent"
                    border.width: historyToggle.on ? 0 : 1
                    border.color: Theme.outlineVariant

                    Text {
                        id: historyToggleText
                        anchors.centerIn: parent
                        text: "History"
                        color: historyToggle.on ? Theme.cOnSecondaryContainer : Theme.cOnSurfaceVariant
                        font.family: Theme.fontText
                        font.weight: Theme.weightText
                        font.pixelSize: Theme.textMd
                    }
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: historyToggle.on = !historyToggle.on
                    }
                }

                // "Muted" chip: lists the muted apps so they can be unmuted
                Rectangle {
                    id: mutedToggle
                    property bool on: false
                    visible: Notifs.muted.length > 0
                    implicitWidth: mutedToggleText.implicitWidth + 28
                    implicitHeight: 32
                    radius: 16
                    color: mutedToggle.on ? Theme.secondaryContainer : "transparent"
                    border.width: mutedToggle.on ? 0 : 1
                    border.color: Theme.outlineVariant

                    Text {
                        id: mutedToggleText
                        anchors.centerIn: parent
                        text: "Muted · " + Notifs.muted.length
                        color: mutedToggle.on ? Theme.cOnSecondaryContainer : Theme.cOnSurfaceVariant
                        font.family: Theme.fontText
                        font.weight: Theme.weightText
                        font.pixelSize: Theme.textMd
                    }
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: mutedToggle.on = !mutedToggle.on
                    }
                }

                // "Clear all" chip
                Rectangle {
                    visible: historyToggle.on ? Notifs.history.length > 0 : Notifs.count > 0
                    implicitWidth: clearText.implicitWidth + 28
                    implicitHeight: 32
                    radius: 16
                    color: Theme.secondaryContainer

                    Rectangle {
                        anchors.fill: parent
                        radius: parent.radius
                        color: Theme.cOnSecondaryContainer
                        opacity: clearMouse.pressed ? 0.12 : clearMouse.containsMouse ? 0.08 : 0
                    }
                    Text {
                        id: clearText
                        anchors.centerIn: parent
                        text: historyToggle.on ? "Clear history" : "Clear all"
                        color: Theme.cOnSecondaryContainer
                        font.family: Theme.fontText
                        font.weight: Theme.weightText
                        font.pixelSize: Theme.textMd
                    }
                    MouseArea {
                        id: clearMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: historyToggle.on ? Notifs.clearHistory() : Notifs.clearAll()
                    }
                }
            }

            // the muted apps, each a chip that unmutes when clicked
            Flow {
                Layout.fillWidth: true
                Layout.preferredHeight: visible ? childrenRect.height : 0
                visible: mutedToggle.on && Notifs.muted.length > 0
                spacing: 6

                Repeater {
                    model: Notifs.muted

                    delegate: Rectangle {
                        id: mutedChip
                        required property string modelData
                        width: mutedChipText.implicitWidth + 32
                        height: 28
                        radius: 14
                        color: "transparent"
                        border.width: 1
                        border.color: Theme.outline

                        Text {
                            id: mutedChipText
                            anchors.centerIn: parent
                            text: mutedChip.modelData + "  ×"
                            color: Theme.cOnSurface
                            font.family: Theme.fontText
                            font.weight: Theme.weightText
                            font.pixelSize: Theme.textSm
                        }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: Notifs.unmute(mutedChip.modelData)
                        }
                    }
                }
            }

            Item {
                Layout.fillWidth: true
                Layout.fillHeight: true

            ListView {
                id: notifList
                visible: !historyToggle.on
                anchors.fill: parent
                clip: true
                spacing: 8
                boundsBehavior: Flickable.StopAtBounds
                model: Notifs.groups

                delegate: NotifGroup {
                    required property var modelData

                    width: ListView.view.width
                    group: modelData
                }
            }

                // the history: one card per notification, newest first
                ListView {
                    id: histList
                    visible: historyToggle.on
                    anchors.fill: parent
                    clip: true
                    spacing: 8
                    boundsBehavior: Flickable.StopAtBounds
                    model: Notifs.history

                    delegate: Rectangle {
                        id: hcard

                        required property var modelData

                        width: ListView.view.width
                        height: hcol.implicitHeight + 24
                        radius: 18
                        color: Theme.surfaceContainerHigh

                        Column {
                            id: hcol
                            anchors {
                                left: parent.left
                                right: parent.right
                                top: parent.top
                                margins: 12
                            }
                            spacing: 3

                            Row {
                                width: parent.width
                                spacing: 8

                                Text {
                                    width: parent.width - whenText.implicitWidth - 8
                                    text: hcard.modelData.app
                                    elide: Text.ElideRight
                                    color: Theme.primary
                                    font.family: Theme.fontText
                                    font.weight: Theme.weightBold
                                    font.pixelSize: Theme.textSm
                                }
                                Text {
                                    id: whenText
                                    text: Notifs.when(hcard.modelData.time)
                                    color: Theme.cOnSurfaceVariant
                                    font.family: Theme.fontText
                                    font.weight: Theme.weightText
                                    font.pixelSize: Theme.textSm
                                }
                            }
                            Text {
                                width: parent.width
                                visible: text !== ""
                                text: hcard.modelData.summary
                                elide: Text.ElideRight
                                color: Theme.cOnSurface
                                font.family: Theme.fontText
                                font.weight: Theme.weightBold
                                font.pixelSize: Theme.textMd
                            }
                            Text {
                                width: parent.width
                                visible: text !== ""
                                text: hcard.modelData.body
                                wrapMode: Text.Wrap
                                maximumLineCount: 3
                                elide: Text.ElideRight
                                color: Theme.cOnSurfaceVariant
                                font.family: Theme.fontText
                                font.weight: Theme.weightText
                                font.pixelSize: Theme.textSm
                            }
                        }
                    }
                }

                // empty state (a sibling of the list, so it centres on the whole area)
                Column {
                    anchors.centerIn: parent
                    visible: historyToggle.on ? Notifs.history.length === 0 : Notifs.count === 0
                    spacing: 6

                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: Notifs.dnd ? String.fromCodePoint(0xF009B) : String.fromCodePoint(0xF009A)
                        color: Theme.outline
                        font.family: Theme.fontIcon
                        font.pixelSize: 40
                    }
                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: historyToggle.on ? "No history yet" : "No notifications"
                        color: Theme.cOnSurfaceVariant
                        font.family: Theme.fontText
                        font.weight: Theme.weightText
                        font.pixelSize: Theme.textMd
                    }
                }
            }
        }

        BluetoothPage {
            id: btPage
            anchors {
                fill: parent
                margins: 14
            }
            adapter: win.adapter
            shown: win.shown && win.page === "bluetooth"
            visible: opacity > 0.01
            opacity: win.page === "bluetooth" ? 1 : 0
            transform: Translate {
                x: win.page === "bluetooth" ? 0 : 40

                Behavior on x {
                    NumberAnimation {
                        duration: Theme.durMedium
                        easing.type: Theme.easeEffects
                    }
                }
            }

            Behavior on opacity {
                NumberAnimation {
                    duration: Theme.durMedium
                    easing.type: Theme.easeEffects
                }
            }

            onBack: win.page = "main"
        }

        NetworkPage {
            id: netPage
            anchors {
                fill: parent
                margins: 14
            }
            shown: win.shown && win.page === "network"
            visible: opacity > 0.01
            opacity: win.page === "network" ? 1 : 0
            transform: Translate {
                x: win.page === "network" ? 0 : 40

                Behavior on x {
                    NumberAnimation {
                        duration: Theme.durMedium
                        easing.type: Theme.easeEffects
                    }
                }
            }

            Behavior on opacity {
                NumberAnimation {
                    duration: Theme.durMedium
                    easing.type: Theme.easeEffects
                }
            }

            onBack: win.page = "main"
        }

        // ---- power menu ----------------------------------------------------
        // a click anywhere else closes it
        MouseArea {
            anchors.fill: parent
            visible: win.powerMenu
            onClicked: win.powerMenu = false
        }

        Rectangle {
            id: powerCard
            width: 208
            height: powerColumn.height + 16
            x: parent.width - width - 14
            // under the banner (14 margin + 68 banner + a small gap)
            y: 14 + 68 + 6
            radius: Theme.shapeXl
            color: Theme.surfaceContainerHighest
            border.width: 1
            border.color: Theme.outlineVariant
            visible: opacity > 0.01
            opacity: win.powerMenu ? 1 : 0
            scale: win.powerMenu ? 1 : 0.92
            transformOrigin: Item.TopRight

            Behavior on opacity {
                NumberAnimation {
                    duration: Theme.durMedium
                    easing.type: Theme.easeEffects
                }
            }
            Behavior on scale {
                NumberAnimation {
                    duration: Theme.durMedium
                    easing.type: Theme.easeSpatial
                    easing.overshoot: Theme.overshoot
                }
            }

            // keeps clicks on the card's padding from closing it
            MouseArea {
                anchors.fill: parent
            }

            Column {
                id: powerColumn
                x: 8
                y: 8
                width: parent.width - 16
                spacing: 2

                Repeater {
                    model: [
                        {
                            label: "Log out",
                            icon: 0xF0343,
                            action: "logout",
                            danger: false
                        },
                        {
                            label: "Restart",
                            icon: 0xF0709,
                            action: "reboot",
                            danger: false
                        },
                        {
                            label: "Power off",
                            icon: 0xF0425,
                            action: "poweroff",
                            danger: true
                        }
                    ]

                    delegate: Rectangle {
                        id: powerRow

                        required property var modelData

                        width: powerColumn.width
                        height: 44
                        radius: Theme.shapeXl
                        color: "transparent"

                        Rectangle {
                            anchors.fill: parent
                            radius: parent.radius
                            color: powerRow.modelData.danger ? Theme.error : Theme.cOnSurface
                            opacity: powerMouse.pressed ? 0.14 : powerMouse.containsMouse ? 0.08 : 0
                        }

                        Glyph {
                            id: powerIcon
                            x: 8
                            width: 32
                            height: parent.height
                            icon: String.fromCodePoint(powerRow.modelData.icon)
                            color: powerRow.modelData.danger ? Theme.error : Theme.cOnSurfaceVariant
                            size: 18
                        }

                        Text {
                            anchors {
                                left: powerIcon.right
                                leftMargin: 6
                                verticalCenter: parent.verticalCenter
                            }
                            text: powerRow.modelData.label
                            color: powerRow.modelData.danger ? Theme.error : Theme.cOnSurface
                            font.family: Theme.fontText
                            font.weight: Theme.weightText
                            font.pixelSize: Theme.textMd
                        }

                        MouseArea {
                            id: powerMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                win.powerMenu = false;
                                Popups.close("hub");
                                if (powerRow.modelData.action === "logout")
                                    Power.logout();
                                else if (powerRow.modelData.action === "reboot")
                                    Power.reboot();
                                else
                                    Power.poweroff();
                            }
                        }
                    }
                }
            }
        }
    }
}
