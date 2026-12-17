import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Bluetooth
import Quickshell.Wayland
import Quickshell.Widgets
import qs
import qs.components
import qs.services

// One monitor's lock screen: blurred wallpaper, a huge two-line clock with the
// date and a greeting, a status cluster top right, session buttons bottom left,
// and on the right a login card, a compact player and the notifications.
WlSessionLockSurface {
    id: surface

    color: Theme.tnBgDark

    readonly property string wallpaper: Wallpaper.sourceFor(surface.screen ? surface.screen.name : "")
    readonly property int margin: 56
    readonly property int columnWidth: 420
    // which session button is waiting for its confirming click ("" = none)
    property string armed: ""

    readonly property var btAdapter: Bluetooth.defaultAdapter
    readonly property var btDevice: {
        const a = surface.btAdapter;
        if (!a || !a.devices)
            return null;
        return a.devices.values.find(d => d && d.connected) || null;
    }

    readonly property var en: Qt.locale("en_US")
    readonly property int hour: Number(Qt.formatDateTime(Clock.date, "H"))
    readonly property string greeting: hour < 5 ? "Good night" : hour < 12 ? "Good morning" : hour < 18 ? "Good afternoon" : "Good evening"

    Timer {
        id: disarm
        interval: 3500
        onTriggered: surface.armed = ""
    }

    // ---- background -----------------------------------------------------
    Image {
        id: wall
        anchors.fill: parent
        source: surface.wallpaper
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        // no bigger than the screen needs
        sourceSize: Qt.size(surface.width, surface.height)
    }

    MultiEffect {
        anchors.fill: parent
        source: wall
        visible: wall.status === Image.Ready
        blurEnabled: true
        blur: 1.0
        blurMax: 64
        brightness: -0.12
        saturation: -0.1
    }

    // darkens the picture so text reads on any wallpaper (and is the whole
    // background when there is no wallpaper)
    Rectangle {
        anchors.fill: parent
        color: Theme.tnBgDark
        opacity: wall.status === Image.Ready ? 0.45 : 1
    }

    // clicks anywhere bring the password field back
    MouseArea {
        anchors.fill: parent
        onClicked: input.forceActiveFocus()
    }

    Item {
        id: content
        anchors.fill: parent
        opacity: 0

        NumberAnimation on opacity {
            from: 0
            to: 1
            duration: Theme.durLong
            easing.type: Theme.easeEffects
        }

        // ---- clock, date, greeting ------------------------------------------
        Column {
            id: clockBlock
            x: surface.margin
            anchors.verticalCenter: parent.verticalCenter

            readonly property real fontSize: Math.min(surface.height * 0.14, 150)

            Column {
                spacing: -clockBlock.fontSize * 0.36

                Text {
                    text: Qt.formatDateTime(Clock.date, "HH")
                    color: Theme.cOnSurface
                    font.family: Theme.fontText
                    font.pixelSize: clockBlock.fontSize
                    font.weight: Theme.weightBold
                }
                Text {
                    text: Qt.formatDateTime(Clock.date, "mm")
                    color: Theme.primary
                    font.family: Theme.fontText
                    font.pixelSize: clockBlock.fontSize
                    font.weight: Theme.weightBold
                }
            }

            Item {
                width: 1
                height: 4
            }

            Text {
                text: surface.en.toString(Clock.date, "dddd, d MMMM")
                color: Theme.cOnSurface
                font.family: Theme.fontText
                font.weight: Theme.weightText
                font.pixelSize: 22
            }

            Text {
                text: surface.greeting + ", " + SystemInfo.user
                color: Theme.cOnSurfaceVariant
                font.family: Theme.fontText
                font.weight: Theme.weightText
                font.pixelSize: 16
            }
        }

        // ---- status cluster (top right) --------------------------------------
        Row {
            anchors {
                top: parent.top
                topMargin: 28
                right: parent.right
                rightMargin: surface.margin
            }
            spacing: 8

            StatusChip {
                visible: Battery.present
                icon: Battery.glyph
                text: Battery.percent + "%"
                iconColor: Battery.charging ? Theme.tnGreen : Battery.percent <= 15 ? Theme.error : Theme.cOnSurface
            }

            StatusChip {
                icon: Network.connected ? (Network.wifi ? String.fromCodePoint(0xF05A9) : String.fromCodePoint(0xF059F)) : String.fromCodePoint(0xF05AA)
                text: Network.connected ? Network.name : "Offline"
                iconColor: Network.connected ? Theme.cOnSurface : Theme.cOnSurfaceVariant
            }

            StatusChip {
                visible: surface.btDevice !== null
                icon: String.fromCodePoint(0xF00AF)
                text: surface.btDevice ? String(surface.btDevice.name) : ""
                iconColor: Theme.primary
            }
        }

        // ---- session buttons (bottom left) -----------------------------------
        Rectangle {
            id: sessionPill
            anchors {
                left: parent.left
                leftMargin: surface.margin
                bottom: parent.bottom
                bottomMargin: 40
            }
            height: 68
            width: sessionRow.width + 16
            radius: height / 2
            color: Qt.alpha(Theme.surfaceContainerHigh, 0.82)

            Row {
                id: sessionRow
                x: 8
                anchors.verticalCenter: parent.verticalCenter
                spacing: 8

                SessionButton {
                    icon: String.fromCodePoint(0xF0343)
                    label: "Log out"
                    armed: surface.armed === "logout"
                    onArm: {
                        surface.armed = "logout";
                        disarm.restart();
                    }
                    onActivated: Power.logout()
                }
                SessionButton {
                    icon: String.fromCodePoint(0xF0709)
                    label: "Restart"
                    armed: surface.armed === "reboot"
                    onArm: {
                        surface.armed = "reboot";
                        disarm.restart();
                    }
                    onActivated: Power.reboot()
                }
                SessionButton {
                    icon: String.fromCodePoint(0xF0425)
                    label: "Power off"
                    armed: surface.armed === "poweroff"
                    onArm: {
                        surface.armed = "poweroff";
                        disarm.restart();
                    }
                    onActivated: Power.poweroff()
                }
            }
        }

        // ---- right column ---------------------------------------------------
        Column {
            id: rightColumn
            anchors {
                right: parent.right
                rightMargin: surface.margin
                verticalCenter: parent.verticalCenter
            }
            width: surface.columnWidth
            spacing: 14

            // login card
            Rectangle {
                id: loginCard
                width: parent.width
                height: loginContent.height + 40
                radius: Theme.shapeXl
                color: Qt.alpha(Theme.surfaceContainerHigh, 0.88)

                // wrong password: a quick shake
                transform: Translate {
                    id: shift
                }
                SequentialAnimation {
                    id: shake
                    NumberAnimation {
                        target: shift
                        property: "x"
                        to: -14
                        duration: 50
                    }
                    NumberAnimation {
                        target: shift
                        property: "x"
                        to: 12
                        duration: 80
                    }
                    NumberAnimation {
                        target: shift
                        property: "x"
                        to: -8
                        duration: 70
                    }
                    NumberAnimation {
                        target: shift
                        property: "x"
                        to: 0
                        duration: 60
                    }
                }

                Column {
                    id: loginContent
                    x: 20
                    y: 20
                    width: parent.width - 40
                    spacing: 18

                    // avatar (a soft scalloped shape with the initials), name, and a
                    // line that only shows while checking or after a failure
                    Column {
                        width: parent.width
                        spacing: 8

                        Item {
                            id: avatar
                            anchors.horizontalCenter: parent.horizontalCenter
                            width: 72
                            height: 72

                            Rectangle {
                                anchors.centerIn: parent
                                width: 56
                                height: 56
                                radius: 18
                                color: Theme.primaryContainer
                            }
                            Rectangle {
                                anchors.centerIn: parent
                                width: 56
                                height: 56
                                radius: 18
                                rotation: 45
                                color: Theme.primaryContainer
                            }
                            Text {
                                anchors.centerIn: parent
                                text: SystemInfo.user.slice(0, 2).toUpperCase()
                                color: Theme.cOnPrimaryContainer
                                font.family: Theme.fontText
                                font.pixelSize: 22
                                font.weight: Theme.weightBold
                            }
                        }

                        Text {
                            width: parent.width
                            horizontalAlignment: Text.AlignHCenter
                            text: SystemInfo.user
                            elide: Text.ElideRight
                            color: Theme.cOnSurface
                            font.family: Theme.fontText
                            font.pixelSize: 20
                            font.weight: Theme.weightBold
                        }
                        Text {
                            visible: Lock.state !== "idle"
                            width: parent.width
                            horizontalAlignment: Text.AlignHCenter
                            elide: Text.ElideRight
                            text: Lock.state === "checking" ? "Checking…" : Lock.message
                            color: Lock.state === "failed" ? Theme.error : Theme.cOnSurfaceVariant
                            font.family: Theme.fontText
                            font.weight: Theme.weightText
                            font.pixelSize: Theme.textMd
                        }
                    }

                    // password field and submit
                    Item {
                        width: parent.width
                        height: 52

                        Rectangle {
                            anchors.fill: parent
                            radius: height / 2
                            color: Theme.surfaceContainerHighest
                            border.width: input.activeFocus ? 2 : 0
                            border.color: Lock.state === "failed" ? Theme.error : Theme.primary
                        }

                        Glyph {
                            id: lockIcon
                            x: 8
                            width: 36
                            height: parent.height
                            icon: String.fromCodePoint(0xF033E)
                            color: Theme.cOnSurfaceVariant
                            size: 18
                        }

                        TextInput {
                            id: input
                            anchors {
                                left: lockIcon.right
                                leftMargin: 2
                                right: submit.left
                                rightMargin: 8
                                verticalCenter: parent.verticalCenter
                            }
                            echoMode: TextInput.Password
                            passwordCharacter: "●"
                            readOnly: Lock.state === "checking"
                            clip: true
                            color: Theme.cOnSurface
                            selectionColor: Theme.primary
                            selectedTextColor: Theme.cOnPrimary
                            font.family: Theme.fontText
                            font.weight: Theme.weightText
                            font.pixelSize: 18
                            focus: true

                            onAccepted: surface.trySubmit()

                            Text {
                                visible: input.text === ""
                                anchors.verticalCenter: parent.verticalCenter
                                text: "Password"
                                color: Theme.cOnSurfaceVariant
                                font: input.font
                            }
                        }

                        IconButton {
                            id: submit
                            anchors {
                                right: parent.right
                                rightMargin: 6
                                verticalCenter: parent.verticalCenter
                            }
                            size: 40
                            iconSize: 20
                            icon: String.fromCodePoint(0xF0054)
                            color: Theme.primary
                            iconColor: Theme.cOnPrimary
                            enabled: Lock.state !== "checking"
                            onClicked: surface.trySubmit()
                        }
                    }
                }
            }

            // player: the cover large over a blurred copy of itself, the lyrics below the
            // controls, and colours taken from the cover
            Rectangle {
                id: playerCard
                width: parent.width
                height: playerCard.lyricsOn ? 328 : 196
                radius: Theme.shapeXl
                color: Qt.alpha(Theme.surfaceContainerHigh, 0.88)
                visible: NowPlaying.active !== null && NowPlaying.title !== ""

                readonly property real fraction: NowPlaying.length > 0 ? Math.min(1, NowPlaying.position / NowPlaying.length) : 0

                // the position is only read twice a second, and the readings jitter, so the bar
                // does not follow them directly: a clock runs here at the speed of the song and
                // each reading only nudges its speed (never backwards). A jump (a seek, a new
                // song) or a pause snaps to the reading.
                property real est: 0
                property real lastTick: 0
                readonly property real smoothFraction: NowPlaying.length > 0 ? Math.min(1, playerCard.est / NowPlaying.length) : 0

                Timer {
                    interval: 33
                    repeat: true
                    running: playerCard.visible && NowPlaying.playing
                    onTriggered: {
                        const now = Date.now();
                        const dt = playerCard.lastTick > 0 ? Math.min(0.25, (now - playerCard.lastTick) / 1000) : 0;
                        playerCard.lastTick = now;
                        const err = NowPlaying.position - playerCard.est;
                        // ahead of the reading: slow down, behind it: speed up, within 25%
                        const rate = 1 + Math.max(-0.25, Math.min(0.25, err * 0.5));
                        playerCard.est = Math.max(0, playerCard.est + dt * rate);
                    }
                }

                function snap() {
                    playerCard.est = NowPlaying.position;
                    playerCard.lastTick = 0;
                }

                Connections {
                    target: NowPlaying

                    function onPositionChanged() {
                        if (!NowPlaying.playing || Math.abs(NowPlaying.position - playerCard.est) > 1.5)
                            playerCard.snap();
                    }
                    function onPlayingChanged() {
                        playerCard.snap();
                    }
                }

                Component.onCompleted: playerCard.snap()

                // the lyrics of the song, when there are timed ones to show
                readonly property bool lyricsOn: Config.lockLyrics === 1 && NowPlaying.active !== null && Lyrics.available && Lyrics.synced

                // colours of the cover (see CoverTint, which sits under the cover picture)
                readonly property color hi: tint.hi
                readonly property color hiOn: tint.hiOn
                readonly property color shade: tint.shade

                function fmt(sec) {
                    const s = Math.max(0, Math.floor(sec));
                    const r = s % 60;
                    return Math.floor(s / 60) + ":" + (r < 10 ? "0" : "") + r;
                }

                function lineAt(k) {
                    const i = Lyrics.index + k;
                    return i >= 0 && i < Lyrics.lines.length ? Lyrics.lines[i].text.trim() : "";
                }

                // MPRIS does not push the position, so ask for it while the card shows
                Timer {
                    interval: 500
                    repeat: true
                    running: parent.visible && NowPlaying.playing
                    onTriggered: NowPlaying.refreshPosition()
                }

                // background: the cover, blurred and dimmed, like the bar's player popups
                ClippingRectangle {
                    anchors.fill: parent
                    radius: Theme.shapeXl
                    color: "transparent"
                    visible: bgArt.status === Image.Ready

                    MultiEffect {
                        anchors.fill: parent
                        source: bgArt
                        blurEnabled: true
                        blur: 1.0
                        blurMax: 48
                        autoPaddingEnabled: false
                    }

                    // keeps the text readable whatever the cover looks like
                    Rectangle {
                        anchors.fill: parent
                        color: Qt.alpha(playerCard.shade, 0.64)
                    }
                }

                Image {
                    id: bgArt
                    width: 240
                    height: 240
                    source: NowPlaying.artUrl
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                    cache: true
                    sourceSize: Qt.size(240, 240)
                    visible: false

                }

                ClippingRectangle {
                    id: cover
                    x: 20
                    y: 20
                    width: 104
                    height: 104
                    radius: Theme.shapeLg
                    color: Theme.primaryContainer

                    CoverTint {
                        id: tint
                        tinted: Config.lockPlayerTint === 1
                    }

                    Glyph {
                        anchors.fill: parent
                        visible: coverImage.status !== Image.Ready
                        icon: Theme.glyphMusic
                        color: Theme.cOnPrimaryContainer
                        size: 40
                    }
                    Image {
                        id: coverImage
                        anchors.fill: parent
                        source: NowPlaying.artUrl
                        fillMode: Image.PreserveAspectCrop
                        asynchronous: true
                        sourceSize: Qt.size(240, 240)
                        visible: status === Image.Ready
                    }
                }

                Column {
                    x: 138
                    y: 22
                    width: parent.width - 138 - 20
                    spacing: 3

                    Text {
                        width: parent.width
                        text: NowPlaying.title
                        elide: Text.ElideRight
                        color: Theme.cOnSurface
                        font.family: Theme.fontText
                        font.pixelSize: 20
                        font.weight: Theme.weightBold
                    }
                    Text {
                        width: parent.width
                        text: NowPlaying.artist
                        elide: Text.ElideRight
                        color: playerCard.hi
                        font.family: Theme.fontText
                        font.weight: Theme.weightText
                        font.pixelSize: Theme.textMd
                    }
                }

                Row {
                    id: controls
                    x: 138
                    y: 20 + 104 - 42
                    spacing: 4

                    IconButton {
                        icon: Theme.glyphPrev
                        size: 38
                        iconSize: 18
                        anchors.verticalCenter: parent.verticalCenter
                        enabled: NowPlaying.canPrevious
                        onClicked: NowPlaying.previous()
                    }
                    IconButton {
                        icon: NowPlaying.playing ? Theme.glyphPause : Theme.glyphPlay
                        size: 42
                        iconSize: 20
                        radius: NowPlaying.playing ? 21 : 14
                        color: playerCard.hi
                        iconColor: playerCard.hiOn
                        enabled: NowPlaying.canToggle
                        onClicked: NowPlaying.togglePlaying()
                    }
                    IconButton {
                        icon: Theme.glyphNext
                        size: 38
                        iconSize: 18
                        anchors.verticalCenter: parent.verticalCenter
                        enabled: NowPlaying.canNext
                        onClicked: NowPlaying.next()
                    }
                }

                // progress (display only)
                WaveBar {
                    x: 20
                    y: 140
                    width: parent.width - 40
                    height: 20
                    fraction: playerCard.smoothFraction
                    playing: NowPlaying.playing
                    color: playerCard.hi
                }

                // elapsed and total time
                Text {
                    x: 20
                    y: 162
                    text: playerCard.fmt(playerCard.est)
                    color: Theme.cOnSurfaceVariant
                    font.family: Theme.fontText
                    font.weight: Theme.weightText
                    font.pixelSize: Theme.textSm
                }
                Text {
                    anchors.right: parent.right
                    anchors.rightMargin: 20
                    y: 162
                    text: playerCard.fmt(NowPlaying.length)
                    color: Theme.cOnSurfaceVariant
                    font.family: Theme.fontText
                    font.weight: Theme.weightText
                    font.pixelSize: Theme.textSm
                }

                // lyrics: a list that slides to the line being sung (the words lit as they are
                // sung when the lyrics are timed per word), with the lines around it faded, like
                // the media panel. The card changes height at once, only the lyrics fade and
                // slide, so nothing animates a resize.
                ListView {
                    id: lyricList

                    x: 20
                    y: 194
                    width: parent.width - 40
                    height: 116
                    clip: true
                    interactive: false
                    opacity: playerCard.lyricsOn ? 1 : 0
                    visible: opacity > 0.01

                    // the list is filled a moment after it shows (and after new lyrics arrive) and
                    // only then glides, so it starts at the current line instead of the top
                    property bool ready: false
                    property bool settled: false

                    function restart() {
                        lyricList.ready = false;
                        lyricList.settled = false;
                        readyTimer.restart();
                        settleTimer.restart();
                    }

                    Timer {
                        id: readyTimer
                        interval: 60
                        onTriggered: lyricList.ready = true
                    }
                    Timer {
                        id: settleTimer
                        interval: 450
                        onTriggered: lyricList.settled = true
                    }
                    Connections {
                        target: Lyrics
                        function onLinesChanged() {
                            lyricList.restart();
                        }
                    }
                    Connections {
                        target: playerCard
                        function onLyricsOnChanged() {
                            if (playerCard.lyricsOn)
                                lyricList.restart();
                        }
                    }
                    Component.onCompleted: lyricList.restart()

                    Behavior on opacity {
                        NumberAnimation {
                            duration: Theme.durLong
                            easing.type: Theme.easeEffects
                        }
                    }

                    model: lyricList.ready && playerCard.lyricsOn ? Lyrics.lines : []
                    currentIndex: lyricList.ready && Lyrics.synced ? Lyrics.index : -1
                    // the line being sung rests a little below the top, the one before it above
                    highlightRangeMode: ListView.StrictlyEnforceRange
                    preferredHighlightBegin: height * 0.28
                    preferredHighlightEnd: height * 0.28 + 12
                    highlightMoveDuration: lyricList.settled ? 450 : 0
                    highlightMoveVelocity: -1
                    highlightFollowsCurrentItem: true

                    delegate: Item {
                        id: ly

                        required property var modelData
                        required property int index
                        readonly property bool current: ly.index === Lyrics.index
                        readonly property int distance: Math.abs(ly.index - Lyrics.index)
                        readonly property bool lit: ly.current && Lyrics.lineWordLit

                        width: lyricList.width
                        height: lyText.implicitHeight + 10

                        Text {
                            id: lyText
                            y: 5
                            width: parent.width
                            wrapMode: Text.Wrap
                            textFormat: ly.lit ? Text.StyledText : Text.PlainText
                            text: ly.lit ? Lyrics.richWith(playerCard.hi) : ly.modelData.text.trim()
                            color: ly.current ? playerCard.hi : Theme.cOnSurface
                            opacity: ly.current ? 1 : ly.distance === 1 ? 0.45 : 0.15
                            font.family: Theme.fontText
                            font.weight: Theme.weightBold
                            font.pixelSize: ly.current ? 24 : 15

                            Behavior on opacity {
                                NumberAnimation {
                                    duration: 300
                                }
                            }
                            Behavior on font.pixelSize {
                                NumberAnimation {
                                    duration: 250
                                    easing.type: Easing.OutCubic
                                }
                            }
                        }
                    }
                }
            }

            // notifications (what arrived, not actions: those wait for the unlock)
            Rectangle {
                id: notifCard
                width: parent.width
                height: Math.min(300, notifContent.height + 36)
                radius: Theme.shapeXl
                color: Qt.alpha(Theme.surfaceContainerHigh, 0.88)
                clip: true

                Column {
                    id: notifContent
                    x: 20
                    y: 18
                    width: parent.width - 40
                    spacing: 18

                    Text {
                        text: Notifs.count > 0 ? "Notifications  ·  " + Notifs.count : "Notifications"
                        color: Theme.cOnSurface
                        font.family: Theme.fontText
                        font.pixelSize: Theme.textLg
                        font.weight: Theme.weightBold
                    }

                    // empty state: a bell and a reassuring line
                    Item {
                        visible: Notifs.count === 0
                        width: parent.width
                        height: 72

                        Column {
                            anchors.centerIn: parent
                            spacing: 6

                            Glyph {
                                anchors.horizontalCenter: parent.horizontalCenter
                                width: 32
                                height: 32
                                icon: Notifs.dnd ? String.fromCodePoint(0xF009B) : String.fromCodePoint(0xF009A)
                                color: Theme.primary
                                size: 28
                            }
                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: Notifs.dnd ? "Do not disturb is on" : "You are all caught up"
                                color: Theme.cOnSurfaceVariant
                                font.family: Theme.fontText
                                font.weight: Theme.weightText
                                font.pixelSize: Theme.textMd
                            }
                        }
                    }

                    Repeater {
                        model: Notifs.list.slice(0, 3)

                        delegate: Item {
                            id: row

                            required property var modelData

                            // the notification's own picture (a chat avatar, a cover), else its app icon
                            readonly property string picture: {
                                const n = row.modelData;
                                if (String(n.image) !== "")
                                    return String(n.image);
                                const ic = String(n.appIcon || "");
                                if (ic === "")
                                    return "";
                                return ic.startsWith("/") ? "file://" + ic : Quickshell.iconPath(ic, true);
                            }
                            readonly property bool hasPicture: row.picture !== ""
                            readonly property int picSize: 44

                            width: notifContent.width
                            height: Math.max(row.hasPicture ? row.picSize : 0, textCol.height)

                            ClippingRectangle {
                                id: pic
                                visible: row.hasPicture
                                width: row.picSize
                                height: row.picSize
                                radius: Theme.shapeMd
                                color: Theme.surfaceContainerHighest

                                Image {
                                    anchors.fill: parent
                                    source: row.picture
                                    fillMode: Image.PreserveAspectCrop
                                    asynchronous: true
                                    sourceSize: Qt.size(row.picSize * 2, row.picSize * 2)
                                }
                            }

                            Column {
                                id: textCol
                                x: row.hasPicture ? row.picSize + 12 : 0
                                width: row.width - x
                                spacing: 1

                                Row {
                                    width: parent.width
                                    spacing: 6

                                    Text {
                                        width: parent.width - ageText.implicitWidth - 6
                                        text: String(row.modelData.appName)
                                        elide: Text.ElideRight
                                        color: Theme.cOnSurfaceVariant
                                        font.family: Theme.fontText
                                        font.weight: Theme.weightText
                                        font.pixelSize: Theme.textSm
                                    }
                                    Text {
                                        id: ageText
                                        text: Notifs.ago(row.modelData, Notifs.tick)
                                        color: Theme.cOnSurfaceVariant
                                        font.family: Theme.fontText
                                        font.weight: Theme.weightText
                                        font.pixelSize: Theme.textSm
                                    }
                                }
                                Text {
                                    width: parent.width
                                    text: String(row.modelData.summary)
                                    elide: Text.ElideRight
                                    color: Theme.cOnSurface
                                    font.family: Theme.fontText
                                    font.pixelSize: 15
                                    font.weight: Theme.weightBold
                                }
                                Text {
                                    visible: text !== ""
                                    width: parent.width
                                    text: String(row.modelData.body)
                                    textFormat: Text.StyledText
                                    maximumLineCount: 1
                                    elide: Text.ElideRight
                                    color: Theme.cOnSurfaceVariant
                                    font.family: Theme.fontText
                                    font.weight: Theme.weightText
                                    font.pixelSize: Theme.textMd
                                }
                            }
                        }
                    }

                    Text {
                        visible: Notifs.count > 3
                        text: "+" + (Notifs.count - 3) + " more"
                        color: Theme.primary
                        font.family: Theme.fontText
                        font.weight: Theme.weightText
                        font.pixelSize: Theme.textMd
                    }
                }
            }
        }
    }

    function trySubmit() {
        if (input.text === "")
            return;
        const p = input.text;
        // empty the field before anything else; the password goes only to PAM
        input.text = "";
        Lock.submit(p);
    }

    Connections {
        target: Lock

        function onFailed() {
            input.text = "";
            shake.restart();
            input.forceActiveFocus();
        }
    }

    Component.onCompleted: input.forceActiveFocus()
}
