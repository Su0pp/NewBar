import QtQuick
import qs

// Progress bar whose played part is a gentle moving wave while the track plays
// (and goes flat when paused); the rest is a plain line. Display only.
Canvas {
    id: bar

    property real fraction: 0
    property bool playing: false
    property color color: Theme.primary
    property color trackColor: Theme.outlineVariant

    // wave height, eased between flat and wavy
    property real amp: bar.playing ? 3 : 0
    property real phase: 0

    readonly property real wavelength: 22
    readonly property real lineWidth: 4

    Behavior on amp {
        NumberAnimation {
            duration: Theme.durMedium
        }
    }

    onFractionChanged: requestPaint()
    onPhaseChanged: requestPaint()
    onAmpChanged: requestPaint()
    onColorChanged: requestPaint()
    onTrackColorChanged: requestPaint()
    onWidthChanged: requestPaint()

    Timer {
        interval: 33
        repeat: true
        running: bar.playing && bar.visible
        onTriggered: bar.phase = (bar.phase + 0.07) % (Math.PI * 2)
    }

    onPaint: {
        const ctx = getContext("2d");
        ctx.reset();
        const w = bar.width;
        const mid = bar.height / 2;
        const edge = bar.lineWidth / 2;
        const x1 = Math.max(edge, Math.min(w - edge, w * bar.fraction));

        ctx.lineCap = "round";
        ctx.lineWidth = bar.lineWidth;

        // the rest of the track
        ctx.strokeStyle = bar.trackColor;
        ctx.beginPath();
        ctx.moveTo(x1, mid);
        ctx.lineTo(w - edge, mid);
        ctx.stroke();

        // the played part
        ctx.strokeStyle = bar.color;
        ctx.beginPath();
        for (let x = edge; x <= x1; x += 2) {
            const y = mid + bar.amp * Math.sin(x / bar.wavelength * Math.PI * 2 - bar.phase);
            if (x === edge)
                ctx.moveTo(x, y);
            else
                ctx.lineTo(x, y);
        }
        // end exactly at the tip: the loop steps by 2px, which made the tip move in jumps
        ctx.lineTo(x1, mid + bar.amp * Math.sin(x1 / bar.wavelength * Math.PI * 2 - bar.phase));
        ctx.stroke();
    }
}
