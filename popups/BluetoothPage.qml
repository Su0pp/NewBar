import QtQuick
import QtQuick.Layouts
import Quickshell.Bluetooth
import qs
import qs.components

// The Bluetooth page of the hub: connected devices, a button to scan for new
// ones, then a list with the paired devices and the ones found. Tapping a device connects
// it; an unpaired one is paired first and connects as soon as that finishes.
Item {
    id: page

    property var adapter: null
    // true while the page is on screen
    property bool shown: false

    signal back

    readonly property var allDevices: page.adapter && page.adapter.devices ? page.adapter.devices.values : []
    readonly property var connectedDevices: page.allDevices.filter(d => d && d.connected)
    // known devices that are not connected right now
    readonly property var pairedDevices: {
        const list = page.allDevices.filter(d => d && !d.connected && d.paired);
        list.sort((a, b) => String(a.name).localeCompare(String(b.name)));
        return list;
    }
    // found devices that are not paired; ones that only have an address for a name are noise
    readonly property var availableDevices: {
        const list = page.allDevices.filter(d => d && !d.connected && !d.paired && !page.looksLikeAddress(String(d.name || d.deviceName || "")));
        list.sort((a, b) => String(a.name).localeCompare(String(b.name)));
        return list;
    }
    // what the list shows: a header and its devices, for each section that has any
    readonly property var listModel: {
        const out = [];
        if (page.pairedDevices.length > 0) {
            out.push({
                kind: "header",
                text: "Paired"
            });
            for (const d of page.pairedDevices)
                out.push({
                    kind: "device",
                    dev: d
                });
        }
        if (page.availableDevices.length > 0) {
            out.push({
                kind: "header",
                text: "Available devices"
            });
            for (const d of page.availableDevices)
                out.push({
                    kind: "device",
                    dev: d
                });
        }
        return out;
    }
    readonly property bool scanning: page.adapter ? page.adapter.discovering : false

    function looksLikeAddress(s) {
        return s === "" || /^([0-9A-Fa-f]{2}[:-]){5}[0-9A-Fa-f]{2}$/.test(s);
    }

    function stopScan() {
        if (page.adapter && page.adapter.discovering)
            page.adapter.discovering = false;
    }

    // scanning is a drain: it ends when the page is left, and by itself after a minute
    onShownChanged: {
        if (!page.shown)
            page.stopScan();
    }

    Timer {
        interval: 60000
        running: page.scanning
        onTriggered: page.stopScan()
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
                text: "Bluetooth"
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
                visible: page.adapter !== null
                readonly property bool on: page.adapter ? page.adapter.enabled : false
                Layout.preferredWidth: 52
                Layout.preferredHeight: 32
                Layout.rightMargin: 6
                radius: 16
                color: toggle.on ? Theme.primary : Theme.surfaceContainerHighest
                border.width: toggle.on ? 0 : 2
                border.color: Theme.outline

                Behavior on color {
                    ColorAnimation {
                        duration: Theme.durMedium
                    }
                }

                Rectangle {
                    width: toggle.on ? 24 : 16
                    height: width
                    radius: width / 2
                    anchors.verticalCenter: parent.verticalCenter
                    x: toggle.on ? parent.width - width - 4 : 8 - (width - 16) / 2
                    color: toggle.on ? Theme.cOnPrimary : Theme.outline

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
                    onClicked: page.adapter.enabled = !page.adapter.enabled
                }
            }
        }

        // ---- nothing to show: no adapter, or it is off ---------------------
        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true
            visible: !page.adapter || !page.adapter.enabled

            Column {
                anchors.centerIn: parent
                spacing: 8

                Glyph {
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: 48
                    height: 48
                    icon: String.fromCodePoint(0xF00B2)
                    color: Theme.outline
                    size: 40
                }
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: page.adapter ? "Bluetooth is off" : "No Bluetooth adapter found"
                    color: Theme.cOnSurfaceVariant
                    font.family: Theme.fontText
                    font.weight: Theme.weightText
                    font.pixelSize: Theme.textMd
                }
            }
        }

        // ---- connected devices ---------------------------------------------
        Text {
            Layout.leftMargin: 6
            visible: page.adapter && page.adapter.enabled
            text: "Connected"
            color: Theme.cOnSurfaceVariant
            font.family: Theme.fontText
            font.pixelSize: Theme.textMd
            font.weight: Theme.weightBold
        }

        Repeater {
            model: page.adapter && page.adapter.enabled ? page.connectedDevices : []

            delegate: Rectangle {
                id: conn

                required property var modelData

                Layout.fillWidth: true
                implicitHeight: 60
                radius: Theme.shapeXl
                color: Theme.primaryContainer

                Glyph {
                    id: connIcon
                    x: 14
                    anchors.verticalCenter: parent.verticalCenter
                    width: 28
                    height: 28
                    icon: String.fromCodePoint(0xF00B1)
                    color: Theme.cOnPrimaryContainer
                    size: 22
                }

                Column {
                    anchors {
                        left: connIcon.right
                        leftMargin: 10
                        right: disconnectChip.left
                        rightMargin: 10
                        verticalCenter: parent.verticalCenter
                    }
                    spacing: 1

                    Text {
                        width: parent.width
                        text: String(conn.modelData.name || conn.modelData.deviceName)
                        elide: Text.ElideRight
                        color: Theme.cOnPrimaryContainer
                        font.family: Theme.fontText
                        font.pixelSize: Theme.textMd
                        font.weight: Theme.weightBold
                    }
                    Text {
                        width: parent.width
                        text: conn.modelData.batteryAvailable ? "Battery " + Math.round(conn.modelData.battery * 100) + "%" : "Connected"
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
                        text: conn.modelData.state === BluetoothDeviceState.Disconnecting ? "…" : "Disconnect"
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
                        onClicked: conn.modelData.connected = false
                    }
                }
            }
        }

        Text {
            Layout.leftMargin: 6
            visible: page.adapter && page.adapter.enabled && page.connectedDevices.length === 0
            text: "No devices connected"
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
            visible: page.adapter && page.adapter.enabled
            implicitHeight: 52
            radius: page.scanning ? Theme.shapeLg : 26
            color: page.scanning ? Theme.secondaryContainer : Theme.primary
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
                color: page.scanning ? Theme.cOnSecondaryContainer : Theme.cOnPrimary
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
                        id: scanIcon
                        anchors.fill: parent
                        icon: String.fromCodePoint(page.scanning ? 0xF04E6 : 0xF0349)
                        color: page.scanning ? Theme.cOnSecondaryContainer : Theme.cOnPrimary
                        size: 20

                        RotationAnimator on rotation {
                            from: 0
                            to: 360
                            duration: 1200
                            loops: Animation.Infinite
                            running: page.scanning
                        }
                    }
                }

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: page.scanning ? "Scanning… tap to stop" : "Scan for devices"
                    color: page.scanning ? Theme.cOnSecondaryContainer : Theme.cOnPrimary
                    font.family: Theme.fontText
                    font.pixelSize: Theme.textMd
                    font.weight: Theme.weightBold
                }
            }

            MouseArea {
                id: scanMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: page.adapter.discovering = !page.adapter.discovering
            }
        }

        // ---- paired and found devices, one scrolling list -------------------
        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.topMargin: 4
            visible: page.adapter && page.adapter.enabled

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
                    sourceComponent: cell.modelData.kind === "header" ? headerItem : deviceItem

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
                        id: deviceItem

                        Rectangle {
                            id: row

                            readonly property var dev: cell.modelData.dev
                            // set when tapped while unpaired, so connecting follows pairing
                            property bool wantConnect: false
                            readonly property bool busy: row.dev.pairing || row.dev.state === BluetoothDeviceState.Connecting
                            readonly property string status: row.dev.pairing ? "Pairing…" : row.dev.state === BluetoothDeviceState.Connecting ? "Connecting…" : row.dev.paired ? "Paired" : "Tap to pair"

                            height: 56
                            radius: Theme.shapeXl
                            color: Theme.surfaceContainerHigh

                            Connections {
                                target: row.dev

                                function onPairedChanged() {
                                    if (row.dev.paired && row.wantConnect) {
                                        row.wantConnect = false;
                                        row.dev.connect();
                                    }
                                }
                            }

                            Rectangle {
                                anchors.fill: parent
                                radius: parent.radius
                                color: Theme.cOnSurface
                                opacity: rowMouse.pressed ? 0.12 : rowMouse.containsMouse ? 0.08 : 0
                            }

                            Glyph {
                                id: rowIcon
                                x: 14
                                anchors.verticalCenter: parent.verticalCenter
                                width: 28
                                height: 28
                                icon: String.fromCodePoint(0xF00AF)
                                color: row.dev.paired ? Theme.primary : Theme.cOnSurfaceVariant
                                size: 20
                            }

                            Column {
                                anchors {
                                    left: rowIcon.right
                                    leftMargin: 10
                                    right: parent.right
                                    rightMargin: 14
                                    verticalCenter: parent.verticalCenter
                                }
                                spacing: 1

                                Text {
                                    width: parent.width
                                    text: String(row.dev.name || row.dev.deviceName)
                                    elide: Text.ElideRight
                                    color: Theme.cOnSurface
                                    font.family: Theme.fontText
                                    font.weight: Theme.weightText
                                    font.pixelSize: Theme.textMd
                                }
                                Text {
                                    width: parent.width
                                    text: row.status
                                    color: row.dev.paired ? Theme.primary : Theme.cOnSurfaceVariant
                                    font.family: Theme.fontText
                                    font.weight: Theme.weightText
                                    font.pixelSize: Theme.textSm
                                }
                            }

                            MouseArea {
                                id: rowMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                enabled: !row.busy
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    if (row.dev.paired) {
                                        row.dev.connect();
                                    } else {
                                        row.wantConnect = true;
                                        row.dev.pair();
                                    }
                                }
                            }
                        }
                    }
                }

                Text {
                    anchors.centerIn: parent
                    visible: page.listModel.length === 0
                    text: page.scanning ? "Looking for devices…" : "Nothing here yet. Tap Scan."
                    color: Theme.cOnSurfaceVariant
                    font.family: Theme.fontText
                    font.weight: Theme.weightText
                    font.pixelSize: Theme.textMd
                }
            }
        }
    }
}
