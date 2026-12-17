import QtQuick
import Quickshell
import Quickshell.Widgets
import Quickshell.Services.Notifications
import qs
import qs.services

// One notification, used by both the toasts and the hub list: picture (or app
// icon), summary, body, age, action buttons and a close button. Text is a size
// up from the rest of the bar so it reads at a glance.
Rectangle {
    id: card

    property var notif: null
    // toasts allow fewer body lines than the hub list
    property int maxBodyLines: 3

    // the card was put away without dismissing the notification (toast click)
    signal put

    readonly property bool valid: card.notif !== null && card.notif !== undefined
    readonly property bool critical: card.valid && card.notif.urgency === NotificationUrgency.Critical

    // the notification's picture, or its app icon
    readonly property string picture: {
        if (!card.valid)
            return "";
        if (String(card.notif.image) !== "")
            return String(card.notif.image);
        const ic = String(card.notif.appIcon || "");
        if (ic === "")
            return "";
        return ic.startsWith("/") ? "file://" + ic : Quickshell.iconPath(ic, true);
    }
    readonly property bool hasPicture: card.picture !== ""

    readonly property var shownActions: {
        if (!card.valid)
            return [];
        return card.notif.actions.filter(a => String(a.text) !== "").slice(0, 3);
    }

    // with buttons the card ends below them (they sit under the picture or the text,
    // whichever reaches lower); without, it ends below the text
    implicitHeight: actionsRow.visible ? actionsRow.y + actionsRow.height + 14 : Math.max(88, body.y + body.height + 14)
    height: implicitHeight
    radius: Theme.shapeXl
    color: card.critical ? Theme.errorContainer : Theme.surfaceContainerHigh
    border.width: card.critical ? 1 : 0
    border.color: Theme.error

    Behavior on height {
        NumberAnimation {
            duration: Theme.durMedium
            easing.type: Theme.easeEffects
        }
    }

    // clicking the card itself puts a toast away without dismissing it
    MouseArea {
        anchors.fill: parent
        onClicked: card.put()
    }

    HoverHandler {
        id: cardHover
    }

    ClippingRectangle {
        id: pic
        visible: card.hasPicture
        x: 14
        y: 14
        width: 60
        height: 60
        radius: Theme.shapeLg
        color: Theme.surfaceContainerHighest

        Image {
            anchors.fill: parent
            source: card.picture
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            sourceSize: Qt.size(120, 120)
        }
    }

    readonly property real textX: card.hasPicture ? 14 + 60 + 14 : 18

    Text {
        id: summary
        x: card.textX
        y: 14
        width: parent.width - card.textX - 14 - 28 - 6 - Math.max(age.visible ? age.width : 0, muteButton.visible ? 28 : 0)
        text: card.valid ? String(card.notif.summary) : ""
        elide: Text.ElideRight
        color: card.critical ? Theme.cOnErrorContainer : Theme.cOnSurface
        font.family: Theme.fontText
        font.pixelSize: 16
        font.weight: Theme.weightBold
    }

    Text {
        id: age
        anchors {
            right: closeButton.left
            rightMargin: 4
        }
        y: 17
        // the age gives way to the mute button while the mouse is on the card
        visible: !muteButton.visible
        text: card.valid ? Notifs.ago(card.notif, Notifs.tick) : ""
        color: Theme.cOnSurfaceVariant
        font.family: Theme.fontText
        font.weight: Theme.weightText
        font.pixelSize: Theme.textSm
    }

    // mutes the app: its notifications stop popping up (the hub still lists them)
    IconButton {
        id: muteButton
        visible: cardHover.hovered && card.valid && !Notifs.isMuted(String(card.notif.appName || ""))
        anchors {
            right: closeButton.left
            rightMargin: 2
        }
        y: 8
        size: 28
        iconSize: 14
        icon: String.fromCodePoint(0xF009B)
        iconColor: Theme.cOnSurfaceVariant
        onClicked: {
            Notifs.mute(String(card.notif.appName || ""));
            card.put();
        }
    }

    IconButton {
        id: closeButton
        anchors {
            right: parent.right
            rightMargin: 8
        }
        y: 8
        size: 28
        iconSize: 14
        icon: String.fromCodePoint(0xF0156)
        iconColor: Theme.cOnSurfaceVariant
        onClicked: {
            if (card.valid)
                card.notif.dismiss();
        }
    }

    Text {
        id: body
        x: card.textX
        y: summary.y + summary.height + 4
        width: parent.width - card.textX - 16
        visible: text !== ""
        text: card.valid ? String(card.notif.body) : ""
        textFormat: Text.StyledText
        wrapMode: Text.Wrap
        maximumLineCount: card.maxBodyLines
        elide: Text.ElideRight
        color: Theme.cOnSurfaceVariant
        font.family: Theme.fontText
        font.weight: Theme.weightText
        font.pixelSize: 14
        lineHeight: 1.1
    }

    Row {
        id: actionsRow
        visible: card.shownActions.length > 0
        x: card.textX
        y: Math.max(pic.visible ? pic.y + pic.height : 0, body.visible ? body.y + body.height : summary.y + summary.height) + 10
        spacing: 8

        Repeater {
            model: card.shownActions

            delegate: Rectangle {
                id: actionButton

                required property var modelData

                width: actionText.implicitWidth + 28
                height: 32
                radius: 16
                color: Theme.secondaryContainer

                Rectangle {
                    anchors.fill: parent
                    radius: parent.radius
                    color: Theme.cOnSecondaryContainer
                    opacity: actionMouse.pressed ? 0.12 : actionMouse.containsMouse ? 0.08 : 0
                }

                Text {
                    id: actionText
                    anchors.centerIn: parent
                    text: String(actionButton.modelData.text)
                    color: Theme.cOnSecondaryContainer
                    font.family: Theme.fontText
                    font.weight: Theme.weightText
                    font.pixelSize: Theme.textMd
                }

                MouseArea {
                    id: actionMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        actionButton.modelData.invoke();
                        if (card.valid)
                            card.notif.dismiss();
                    }
                }
            }
        }
    }
}
