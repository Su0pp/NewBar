import QtQuick
import qs
import qs.services

// The hub's notifications of one app. A single one is just its card; several get a
// header with the app's name and count, show only the newest until expanded, and
// can be cleared together. A muted app is marked and can be unmuted from here.
Column {
    id: root

    // { app, items }, see Notifs.groups
    property var group: ({
            app: "",
            items: []
        })

    readonly property int count: root.group.items.length
    readonly property bool muted: Notifs.isMuted(root.group.app)
    readonly property bool open: !!Notifs.expanded[root.group.app]
    // a header is worth it with several notifications, or to mark a muted app
    readonly property bool hasHeader: root.count > 1 || root.muted

    spacing: 6

    Item {
        id: header
        visible: root.hasHeader
        width: root.width
        height: visible ? 30 : 0

        Text {
            id: appName
            x: 6
            anchors.verticalCenter: parent.verticalCenter
            text: root.group.app
            color: Theme.primary
            font.family: Theme.fontText
            font.weight: Theme.weightBold
            font.pixelSize: Theme.textMd
        }

        // how many, as a small pill
        Rectangle {
            id: countPill
            visible: root.count > 1
            anchors {
                left: appName.right
                leftMargin: 8
                verticalCenter: parent.verticalCenter
            }
            width: Math.max(22, countText.implicitWidth + 14)
            height: 20
            radius: 10
            color: Theme.secondaryContainer

            Text {
                id: countText
                anchors.centerIn: parent
                text: root.count
                color: Theme.cOnSecondaryContainer
                font.family: Theme.fontText
                font.weight: Theme.weightBold
                font.pixelSize: Theme.textSm
            }
        }

        // muted marker, which also unmutes
        Rectangle {
            visible: root.muted
            anchors {
                left: countPill.visible ? countPill.right : appName.right
                leftMargin: 8
                verticalCenter: parent.verticalCenter
            }
            width: mutedText.implicitWidth + 18
            height: 22
            radius: 11
            color: "transparent"
            border.width: 1
            border.color: Theme.outline

            Text {
                id: mutedText
                anchors.centerIn: parent
                text: "Muted · Unmute"
                color: Theme.cOnSurfaceVariant
                font.family: Theme.fontText
                font.weight: Theme.weightText
                font.pixelSize: Theme.textSm
            }
            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: Notifs.unmute(root.group.app)
            }
        }

        // clear the whole group
        IconButton {
            id: clearGroup
            anchors {
                right: parent.right
                verticalCenter: parent.verticalCenter
            }
            size: 28
            iconSize: 14
            icon: String.fromCodePoint(0xF0156)
            iconColor: Theme.cOnSurfaceVariant
            onClicked: Notifs.dismissApp(root.group.app)
        }

        // show all / show less
        Text {
            visible: root.count > 1
            anchors {
                right: clearGroup.left
                rightMargin: 6
                verticalCenter: parent.verticalCenter
            }
            text: root.open ? "Show less" : "Show all"
            color: Theme.primary
            font.family: Theme.fontText
            font.weight: Theme.weightText
            font.pixelSize: Theme.textSm

            MouseArea {
                anchors.fill: parent
                anchors.margins: -6
                cursorShape: Qt.PointingHandCursor
                onClicked: Notifs.toggleExpanded(root.group.app)
            }
        }
    }

    Repeater {
        model: root.open ? root.group.items : root.group.items.slice(0, 1)

        delegate: NotifCard {
            required property var modelData

            width: root.width
            notif: modelData
            maxBodyLines: 4
            // in the hub a click does nothing; the × dismisses
            onPut: {}
        }
    }
}
