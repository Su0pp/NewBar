import QtQuick
import qs

// An icon glyph centred by what is actually drawn, not by its text box. Nerd
// Font icons carry uneven side bearings and sit a little high or low in their
// line, so plain centring leaves them visibly off. Fill the space the icon
// should be centred in (anchors.fill: parent) and set `icon` and `size`.
Item {
    id: g

    property string icon: ""
    property real size: 16
    property color color: Theme.cOnSurface

    TextMetrics {
        id: tm
        text: g.icon
        font.family: Theme.fontIcon
        font.pixelSize: g.size
    }

    FontMetrics {
        id: fm
        font.family: Theme.fontIcon
        font.pixelSize: g.size
    }

    Text {
        text: g.icon
        color: g.color
        font.family: Theme.fontIcon
        font.pixelSize: g.size
        // tightBoundingRect is relative to the baseline, which sits `ascent` below the item's top
        x: Math.round((g.width - tm.tightBoundingRect.width) / 2 - tm.tightBoundingRect.x)
        y: Math.round(g.height / 2 - fm.ascent - tm.tightBoundingRect.y - tm.tightBoundingRect.height / 2)
    }
}
