import QtQuick
import qs
import qs.services

// The colours of the song's cover, for the players: put one inside the cover picture, under
// the image (a canvas that is not shown is not painted, and the image hides this one).
// The cover is shrunk to a few pixels and their average is taken, weighted towards the
// saturated, mid-bright ones. A grey or missing cover keeps the theme's colours, and so does
// `tinted: false`.
//   hi / hiOn            a bright accent and the dark text colour that sits on it
//   container / containerText   a muted version for softer buttons, and the text on it
//   shade                dark base for the blurred background overlay
Canvas {
    id: root

    // set from the setting that turns the colours on
    property bool tinted: true

    property color accent: Theme.primary
    property color base: Theme.surface
    property color soft: Theme.primaryContainer
    property bool found: false

    readonly property bool active: root.tinted && root.found
    readonly property color hi: root.active ? root.accent : Theme.primary
    readonly property color hiOn: root.active ? Qt.darker(root.accent, 4) : Theme.cOnPrimary
    readonly property color container: root.active ? root.soft : Theme.primaryContainer
    readonly property color containerText: root.active ? root.accent : Theme.cOnPrimaryContainer
    readonly property color shade: root.active ? root.base : Theme.surface

    width: 16
    height: 16
    renderTarget: Canvas.Image
    renderStrategy: Canvas.Cooperative

    readonly property string art: NowPlaying.artUrl

    function load() {
        if (root.art === "") {
            root.found = false;
            return;
        }
        // coming back to a cover loaded earlier gives no imageLoaded: paint at once
        if (root.isImageLoaded(root.art))
            root.requestPaint();
        else
            root.loadImage(root.art);
    }

    onArtChanged: root.load()
    Component.onCompleted: root.load()
    onImageLoaded: root.requestPaint()

    onPaint: {
        if (root.art === "" || !root.isImageLoaded(root.art))
            return;
        try {
            const ctx = root.getContext("2d");
            ctx.clearRect(0, 0, 16, 16);
            ctx.drawImage(root.art, 0, 0, 16, 16);
            const d = ctx.getImageData(0, 0, 16, 16).data;
            let r = 0, g = 0, b = 0, w = 0;
            for (let i = 0; i < d.length; i += 4) {
                if (d[i + 3] < 200)
                    continue;
                const mx = Math.max(d[i], d[i + 1], d[i + 2]) / 255;
                const mn = Math.min(d[i], d[i + 1], d[i + 2]) / 255;
                const l = (mx + mn) / 2;
                const sat = mx === mn ? 0 : (mx - mn) / (1 - Math.abs(2 * l - 1) + 0.0001);
                const k = sat * sat * Math.max(0.05, 1 - Math.abs(l - 0.5) * 1.6) + 0.001;
                r += d[i] * k;
                g += d[i + 1] * k;
                b += d[i + 2] * k;
                w += k;
            }
            if (w <= 0)
                return;
            const c = Qt.rgba(r / w / 255, g / w / 255, b / w / 255, 1);
            // a grey cover has no hue worth using
            if (c.hslSaturation < 0.12) {
                root.found = false;
                return;
            }
            const sat = Math.min(0.9, Math.max(0.5, c.hslSaturation));
            root.accent = Qt.hsla(c.hslHue, sat, 0.76, 1);
            root.base = Qt.hsla(c.hslHue, Math.min(0.5, sat), 0.13, 1);
            root.soft = Qt.hsla(c.hslHue, Math.min(0.55, sat * 0.7), 0.3, 1);
            root.found = true;
        } catch (e) {
            console.log("cover colours: could not read the cover:", e);
            root.found = false;
        }
    }
}
