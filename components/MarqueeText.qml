import QtQuick
import qs

// One line of text that stays still when it fits and scrolls when it does not.
// It waits a moment, scrolls the whole line past (the start comes round again
// after a gap, so the loop has no jump), then waits again.
//
// Set `width`; the height follows the text. Bind `active` to whether the thing
// showing it is on screen, so nothing animates while it is hidden.
Item {
    id: root

    property string text: ""
    property color color: Theme.cOnSurface
    property int pixelSize: Theme.textMd
    property bool bold: false
    // true when `text` is styled text (<font color="…">), as the lyric lines with lit words are
    property bool rich: false
    property string family: Theme.fontText

    property bool active: true
    // wait before each scroll, in ms
    property int pause: 2000
    // scroll speed, in pixels per second
    property real speed: 40
    // empty space between the end of the line and its next appearance
    property int gap: 56

    // the line's natural width, whatever space it is given
    readonly property real textWidth: first.implicitWidth
    readonly property bool overflowing: root.textWidth > root.width + 0.5

    implicitHeight: first.implicitHeight
    clip: true

    // start over whenever something that decides the scrolling changes
    function sync() {
        anim.stop();
        strip.x = 0;
        if (root.active && root.overflowing)
            anim.start();
    }

    onActiveChanged: root.sync()
    onOverflowingChanged: root.sync()
    onTextWidthChanged: root.sync()
    onWidthChanged: root.sync()
    Component.onCompleted: root.sync()

    Row {
        id: strip
        spacing: root.gap

        Text {
            id: first
            textFormat: root.rich ? Text.StyledText : Text.PlainText
            text: root.text
            color: root.color
            font.family: root.family
            font.pixelSize: root.pixelSize
            font.weight: root.bold ? Theme.weightBold : Theme.weightText
        }

        // the second copy is what scrolls in behind the first, so it only exists when scrolling
        Text {
            visible: root.overflowing
            textFormat: root.rich ? Text.StyledText : Text.PlainText
            text: root.text
            color: root.color
            font.family: root.family
            font.pixelSize: root.pixelSize
            font.weight: root.bold ? Theme.weightBold : Theme.weightText
        }
    }

    // at the end of each scroll the second copy sits exactly where the first
    // started, so the next loop begins without a visible jump
    SequentialAnimation {
        id: anim
        loops: Animation.Infinite

        PauseAnimation {
            duration: root.pause
        }
        NumberAnimation {
            target: strip
            property: "x"
            from: 0
            to: -(root.textWidth + root.gap)
            duration: Math.max(1, Math.round((root.textWidth + root.gap) / root.speed * 1000))
            easing.type: Easing.Linear
        }
    }
}
