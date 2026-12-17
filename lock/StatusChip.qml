import QtQuick
import qs
import qs.components

// Small pill of the lock screen's status cluster: an icon and a short text.
Rectangle {
    id: chip

    property string icon: ""
    property string text: ""
    property color iconColor: Theme.cOnSurface
    property int maxTextWidth: 200

    implicitHeight: 40
    implicitWidth: 12 + 22 + (label.text !== "" ? 6 + label.implicitWidth : 0) + 14
    radius: height / 2
    color: Qt.alpha(Theme.surfaceContainerHigh, 0.82)

    Glyph {
        id: iconBox
        x: 12
        width: 22
        height: parent.height
        icon: chip.icon
        color: chip.iconColor
        size: 18
    }

    Text {
        id: label
        anchors {
            left: iconBox.right
            leftMargin: 6
            verticalCenter: parent.verticalCenter
        }
        width: Math.min(implicitWidth, chip.maxTextWidth)
        text: chip.text
        elide: Text.ElideRight
        color: Theme.cOnSurface
        font.family: Theme.fontText
        font.weight: Theme.weightText
        font.pixelSize: Theme.textMd
    }
}
