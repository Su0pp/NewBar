import QtQuick
import QtQuick.Layouts
import qs
import qs.components
import qs.services

// The Network page of the hub, laid out like the Bluetooth one: the Wi-Fi switch,
// the network you are on, a button to scan, then one scrolling list with the saved
// networks and the others in range. Tapping a saved or open network connects to it;
// a secured one that is new asks for its password in the row first.
Item {
    id: page

    // true while the page is on screen
    property bool shown: false
    // the network whose password is being asked for ("" = none)
    property string askingFor: ""

    signal back

    readonly property bool on: Network.wifiEnabled
    readonly property bool hasRadio: Network.wifiDevice !== ""
    readonly property var activeNet: Network.active
    readonly property var others: Network.networks.filter(n => !n.inUse)
    readonly property var listModel: {
        const out = [];
        const saved = page.others.filter(n => n.saved);
        const fresh = page.others.filter(n => !n.saved);
        if (saved.length > 0) {
            out.push({
                kind: "header",
                text: "Saved"
            });
            for (const n of saved)
                out.push({
                    kind: "net",
                    net: n
                });
        }
        if (fresh.length > 0) {
            out.push({
                kind: "header",
                text: "Available networks"
            });
            for (const n of fresh)
                out.push({
                    kind: "net",
                    net: n
                });
        }
        return out;
    }

    // typing a password must not have the list rebuilt under it
    Binding {
        target: Network
        property: "holdUpdates"
        value: page.askingFor !== ""
    }

    onShownChanged: {
        page.askingFor = "";
        if (page.shown) {
            Network.refresh();
            Network.scan();
        }
    }

    Timer {
        interval: 12000
        running: page.shown && page.on && page.askingFor === ""
        repeat: true
        onTriggered: {
            Network.refresh();
            Network.refreshList();
        }
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 10

        // ---- header: back, title, on/off switch ---------------------------
        RowLayout {
            Layout.fillWidth: true
            spacing: 6

            IconButton {
                icon: Theme.glyphChevronLeft
                size: 40
                iconSize: 20
                iconColor: Theme.cOnSurface
                onClicked: page.back()
            }

            Text {
                text: "Wi-Fi"
                color: Theme.cOnSurface
                font.family: Theme.fontText
                font.pixelSize: Theme.textLg
                font.weight: Theme.weightBold
            }

            Item {
                Layout.fillWidth: true
            }

            // M3 switch
            Rectangle {
                id: toggle
                visible: page.hasRadio
                Layout.preferredWidth: 52
                Layout.preferredHeight: 32
                Layout.rightMargin: 6
                radius: 16
                color: page.on ? Theme.primary : Theme.surfaceContainerHighest
                border.width: page.on ? 0 : 2
                border.color: Theme.outline

                Behavior on color {
                    ColorAnimation {
                        duration: Theme.durMedium
                    }
                }

                Rectangle {
                    width: page.on ? 24 : 16
                    height: width
                    radius: width / 2
                    anchors.verticalCenter: parent.verticalCenter
                    x: page.on ? parent.width - width - 4 : 8 - (width - 16) / 2
                    color: page.on ? Theme.cOnPrimary : Theme.outline

                    Behavior on x {
                        NumberAnimation {
                            duration: Theme.durMedium
                            easing.type: Theme.easeSpatial
                            easing.overshoot: Theme.overshoot
                        }
                    }
                    Behavior on width {
                        NumberAnimation {
                            duration: Theme.durShort
                        }
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: Network.setWifi(!page.on)
                }
            }
        }

        // ---- nothing to show: no Wi-Fi hardware, or it is off ----------------
        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true
            visible: !page.hasRadio || !page.on

            Column {
                anchors.centerIn: parent
                spacing: 8

                Glyph {
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: 48
                    height: 48
                    icon: String.fromCodePoint(0xF05AA)
                    color: Theme.outline
                    size: 40
                }
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: page.hasRadio ? "Wi-Fi is off" : "No Wi-Fi adapter found"
                    color: Theme.cOnSurfaceVariant
                    font.family: Theme.fontText
                    font.weight: Theme.weightText
                    font.pixelSize: Theme.textMd
                }
            }
        }

        // ---- current connection ----------------------------------------------
        Text {
            Layout.leftMargin: 6
            visible: page.hasRadio && page.on
            text: "Connected"
            color: Theme.cOnSurfaceVariant
            font.family: Theme.fontText
            font.pixelSize: Theme.textMd
            font.weight: Theme.weightBold
        }

        Rectangle {
            id: current
            Layout.fillWidth: true
            visible: page.hasRadio && page.on && (page.activeNet !== null || Network.ethernet)
            implicitHeight: 60
            radius: Theme.shapeXl
            color: Theme.primaryContainer

            Glyph {
                id: curIcon
                x: 14
                anchors.verticalCenter: parent.verticalCenter
                width: 28
                height: 28
                icon: page.activeNet ? Network.signalGlyph(page.activeNet.signal) : String.fromCodePoint(0xF0200)
                color: Theme.cOnPrimaryContainer
                size: 22
            }

            Column {
                anchors {
                    left: curIcon.right
                    leftMargin: 10
                    right: disconnectChip.visible ? disconnectChip.left : parent.right
                    rightMargin: 10
                    verticalCenter: parent.verticalCenter
                }
                spacing: 1

                Text {
                    width: parent.width
                    text: page.activeNet ? page.activeNet.ssid : "Wired connection"
                    elide: Text.ElideRight
                    color: Theme.cOnPrimaryContainer
                    font.family: Theme.fontText
                    font.pixelSize: Theme.textMd
                    font.weight: Theme.weightBold
                }
                Text {
                    width: parent.width
                    text: page.activeNet ? "Connected · " + (page.activeNet.secure ? "Secured" : "Open") + " · " + page.activeNet.signal + "%" : "Ethernet"
                    elide: Text.ElideRight
                    color: Theme.cOnPrimaryContainer
                    opacity: 0.8
                    font.family: Theme.fontText
                    font.weight: Theme.weightText
                    font.pixelSize: Theme.textSm
                }
            }

            Rectangle {
                id: disconnectChip
                visible: page.activeNet !== null
                anchors {
                    right: parent.right
                    rightMargin: 12
                    verticalCenter: parent.verticalCenter
                }
                width: disconnectText.implicitWidth + 28
                height: 34
                radius: 17
                color: Theme.surfaceContainerHighest

                Rectangle {
                    anchors.fill: parent
                    radius: parent.radius
                    color: Theme.cOnSurface
                    opacity: disconnectMouse.pressed ? 0.12 : disconnectMouse.containsMouse ? 0.08 : 0
                }
                Text {
                    id: disconnectText
                    anchors.centerIn: parent
                    text: "Disconnect"
                    color: Theme.cOnSurface
                    font.family: Theme.fontText
                    font.weight: Theme.weightText
                    font.pixelSize: Theme.textMd
                }
                MouseArea {
                    id: disconnectMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: Network.disconnectWifi()
                }
            }
        }

        Text {
            Layout.leftMargin: 6
            visible: page.hasRadio && page.on && page.activeNet === null && !Network.ethernet
            text: "Not connected"
            color: Theme.cOnSurfaceVariant
            font.family: Theme.fontText
            font.weight: Theme.weightText
            font.pixelSize: Theme.textMd
        }

        // ---- scan button -----------------------------------------------------
        Rectangle {
            id: scanButton
            Layout.fillWidth: true
            Layout.topMargin: 4
            visible: page.hasRadio && page.on
            implicitHeight: 52
            radius: Network.scanning ? Theme.shapeLg : 26
            color: Network.scanning ? Theme.secondaryContainer : Theme.primary
            scale: scanMouse.pressed ? 0.98 : 1

            Behavior on radius {
                NumberAnimation {
                    duration: Theme.durMedium
                    easing.type: Theme.easeSpatial
                    easing.overshoot: Theme.overshoot
                }
            }
            Behavior on color {
                ColorAnimation {
                    duration: Theme.durMedium
                }
            }
            Behavior on scale {
                NumberAnimation {
                    duration: Theme.durShort
                }
            }

            Rectangle {
                anchors.fill: parent
                radius: parent.radius
                color: Network.scanning ? Theme.cOnSecondaryContainer : Theme.cOnPrimary
                opacity: scanMouse.pressed ? 0.12 : scanMouse.containsMouse ? 0.08 : 0
            }

            Row {
                anchors.centerIn: parent
                spacing: 10

                // the sync glyph turns while scanning
                Item {
                    width: 24
                    height: 24
                    anchors.verticalCenter: parent.verticalCenter

                    Glyph {
                        anchors.fill: parent
                        icon: String.fromCodePoint(Network.scanning ? 0xF04E6 : 0xF0349)
                        color: Network.scanning ? Theme.cOnSecondaryContainer : Theme.cOnPrimary
                        size: 20

                        RotationAnimator on rotation {
                            from: 0
                            to: 360
                            duration: 1200
                            loops: Animation.Infinite
                            running: Network.scanning
                        }
                    }
                }

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: Network.scanning ? "Scanning…" : "Scan for networks"
                    color: Network.scanning ? Theme.cOnSecondaryContainer : Theme.cOnPrimary
                    font.family: Theme.fontText
                    font.pixelSize: Theme.textMd
                    font.weight: Theme.weightBold
                }
            }

            MouseArea {
                id: scanMouse
                anchors.fill: parent
                hoverEnabled: true
                enabled: !Network.scanning
                cursorShape: Qt.PointingHandCursor
                onClicked: Network.scan()
            }
        }

        // ---- saved and nearby networks, one scrolling list ---------------------
        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.topMargin: 4
            visible: page.hasRadio && page.on

            ListView {
                anchors.fill: parent
                clip: true
                spacing: 6
                boundsBehavior: Flickable.StopAtBounds
                model: page.listModel

                delegate: Loader {
                    id: cell

                    required property var modelData

                    width: ListView.view.width
                    sourceComponent: cell.modelData.kind === "header" ? headerItem : netItem

                    Component {
                        id: headerItem

                        Item {
                            height: 26

                            Text {
                                x: 6
                                anchors.bottom: parent.bottom
                                text: cell.modelData.text
                                color: Theme.cOnSurfaceVariant
                                font.family: Theme.fontText
                                font.pixelSize: Theme.textMd
                                font.weight: Theme.weightBold
                            }
                        }
                    }

                    Component {
                        id: netItem

                        Rectangle {
                            id: row

                            readonly property var net: cell.modelData.net
                            readonly property bool asking: page.askingFor === row.net.ssid
                            readonly property bool connecting: Network.connectingTo === row.net.ssid
                            readonly property bool failed: Network.errorFor === row.net.ssid && Network.error !== ""
                            readonly property string status: row.connecting ? "Connecting…" : row.failed ? Network.error : row.net.saved ? "Saved" : row.net.secure ? "Secured" : "Open"

                            height: row.asking ? 124 : 56
                            radius: Theme.shapeXl
                            color: Theme.surfaceContainerHigh
                            clip: true

                            Behavior on height {
                                NumberAnimation {
                                    duration: Theme.durMedium
                                    easing.type: Theme.easeEffects
                                }
                            }

                            // tapping the top part of the row
                            Item {
                                id: top
                                width: parent.width
                                height: 56

                                Rectangle {
                                    anchors.fill: parent
                                    radius: Theme.shapeXl
                                    color: Theme.cOnSurface
                                    opacity: rowMouse.pressed ? 0.12 : rowMouse.containsMouse ? 0.08 : 0
                                }

                                Glyph {
                                    id: rowIcon
                                    x: 14
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: 28
                                    height: 28
                                    icon: Network.signalGlyph(row.net.signal)
                                    color: row.net.saved ? Theme.primary : Theme.cOnSurfaceVariant
                                    size: 20
                                }

                                Column {
                                    anchors {
                                        left: rowIcon.right
                                        leftMargin: 10
                                        right: lockIcon.left
                                        rightMargin: 8
                                        verticalCenter: parent.verticalCenter
                                    }
                                    spacing: 1

                                    Text {
                                        width: parent.width
                                        text: row.net.ssid
                                        elide: Text.ElideRight
                                        color: Theme.cOnSurface
                                        font.family: Theme.fontText
                                        font.weight: Theme.weightText
                                        font.pixelSize: Theme.textMd
                                    }
                                    Text {
                                        width: parent.width
                                        text: row.status
                                        elide: Text.ElideRight
                                        color: row.failed ? Theme.error : row.net.saved ? Theme.primary : Theme.cOnSurfaceVariant
                                        font.family: Theme.fontText
                                        font.weight: Theme.weightText
                                        font.pixelSize: Theme.textSm
                                    }
                                }

                                Glyph {
                                    id: lockIcon
                                    anchors {
                                        right: parent.right
                                        rightMargin: 14
                                        verticalCenter: parent.verticalCenter
                                    }
                                    width: 20
                                    height: 20
                                    visible: row.net.secure
                                    icon: String.fromCodePoint(0xF033E)
                                    color: Theme.cOnSurfaceVariant
                                    size: 16
                                }

                                MouseArea {
                                    id: rowMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    enabled: Network.connectingTo === ""
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        if (row.net.saved || !row.net.secure) {
                                            page.askingFor = "";
                                            Network.connectTo(row.net.ssid, "");
                                        } else {
                                            page.askingFor = row.asking ? "" : row.net.ssid;
                                        }
                                    }
                                }
                            }

                            // password for a new secured network
                            Item {
                                visible: row.asking
                                y: 60
                                x: 12
                                width: parent.width - 24
                                height: 52

                                Rectangle {
                                    anchors.fill: parent
                                    radius: height / 2
                                    color: Theme.surfaceContainerHighest
                                    border.width: pass.activeFocus ? 2 : 0
                                    border.color: Theme.primary
                                }

                                TextInput {
                                    id: pass
                                    anchors {
                                        left: parent.left
                                        leftMargin: 18
                                        right: go.left
                                        rightMargin: 8
                                        verticalCenter: parent.verticalCenter
                                    }
                                    echoMode: TextInput.Password
                                    passwordCharacter: "●"
                                    clip: true
                                    color: Theme.cOnSurface
                                    selectionColor: Theme.primary
                                    selectedTextColor: Theme.cOnPrimary
                                    font.family: Theme.fontText
                                    font.weight: Theme.weightText
                                    font.pixelSize: 16

                                    onAccepted: row.submit()

                                    Text {
                                        visible: pass.text === ""
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: "Password"
                                        color: Theme.cOnSurfaceVariant
                                        font: pass.font
                                    }
                                }

                                IconButton {
                                    id: go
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
                                    onClicked: row.submit()
                                }
                            }

                            function submit() {
                                if (pass.text === "")
                                    return;
                                const p = pass.text;
                                pass.text = "";
                                page.askingFor = "";
                                Network.connectTo(row.net.ssid, p);
                            }

                            onAskingChanged: {
                                if (row.asking)
                                    pass.forceActiveFocus();
                                else
                                    pass.text = "";
                            }
                        }
                    }
                }

                Text {
                    anchors.centerIn: parent
                    visible: page.listModel.length === 0
                    text: Network.scanning ? "Looking for networks…" : "Nothing here yet. Tap Scan."
                    color: Theme.cOnSurfaceVariant
                    font.family: Theme.fontText
                    font.weight: Theme.weightText
                    font.pixelSize: Theme.textMd
                }
            }
        }
    }
}
