import QtQuick
import QtQuick.Shapes
import QtQuick.Effects
import qs

// The marks drawn on a screenshot, as vectors: pen strokes, arrows, boxes and text. The capture
// overlay shows one over the picture and another over the cut-out that is saved, so what is drawn
// is what is saved (at the picture's own resolution). Coordinates are those of the screen.
//   { type: "pen",   points: [[x, y], ...], color, width }
//   { type: "arrow", x1, y1, x2, y2, color, width }
//   { type: "rect",  x1, y1, x2, y2, color, width }
//   { type: "text",  x, y, text, color, size }
//   { type: "marker", points, color, width }     a wide see-through stroke
//   { type: "blur" | "pixel", x1, y1, x2, y2, width }   hides what is under the box (width = strength)
Item {
    id: root

    // the picture the marks are on (for blur and pixelate, which change what is under them)
    property url source: ""
    property var items: []
    // the mark being drawn now, if any
    property var live: null
    readonly property var all: root.live ? root.items.concat([root.live]) : root.items

    layer.enabled: true
    layer.samples: 4

    Image {
        id: base
        width: root.width
        height: root.height
        source: root.source
        fillMode: Image.Stretch
        asynchronous: false
        cache: true
        visible: false
    }

    Repeater {
        model: root.all

        delegate: Item {
            id: mark

            required property var modelData
            readonly property var m: mark.modelData

            anchors.fill: parent

            // arrow: the shaft stops where the head starts
            readonly property var arrow: {
                const a = mark.m;
                if (a.type !== "arrow")
                    return {
                        shaft: [],
                        head: []
                    };
                const dx = a.x2 - a.x1;
                const dy = a.y2 - a.y1;
                const len = Math.hypot(dx, dy);
                if (len < 1)
                    return {
                        shaft: [],
                        head: []
                    };
                const ux = dx / len;
                const uy = dy / len;
                const hl = Math.min(len * 0.7, 12 + a.width * 3);
                const hw = hl * 0.5;
                const bx = a.x2 - ux * hl;
                const by = a.y2 - uy * hl;
                return {
                    shaft: [Qt.point(a.x1, a.y1), Qt.point(bx, by)],
                    head: [Qt.point(a.x2, a.y2), Qt.point(bx - uy * hw, by + ux * hw), Qt.point(bx + uy * hw, by - ux * hw), Qt.point(a.x2, a.y2)]
                };
            }

            Shape {
                anchors.fill: parent
                visible: mark.m.type === "pen"

                ShapePath {
                    strokeColor: mark.m.color
                    strokeWidth: mark.m.width || 1
                    fillColor: "transparent"
                    capStyle: ShapePath.RoundCap
                    joinStyle: ShapePath.RoundJoin

                    PathPolyline {
                        path: mark.m.type === "pen" ? mark.m.points.map(p => Qt.point(p[0], p[1])) : []
                    }
                }
            }

            Shape {
                anchors.fill: parent
                visible: mark.m.type === "arrow"

                ShapePath {
                    strokeColor: mark.m.color
                    strokeWidth: mark.m.width || 1
                    fillColor: "transparent"
                    capStyle: ShapePath.RoundCap

                    PathPolyline {
                        path: mark.arrow.shaft
                    }
                }
                ShapePath {
                    strokeColor: mark.m.color
                    strokeWidth: 1
                    fillColor: mark.m.color
                    joinStyle: ShapePath.RoundJoin

                    PathPolyline {
                        path: mark.arrow.head
                    }
                }
            }

            Shape {
                anchors.fill: parent
                visible: mark.m.type === "marker"
                opacity: 0.4
                layer.enabled: visible
                layer.samples: 4

                ShapePath {
                    strokeColor: mark.m.color || "#ffffff"
                    strokeWidth: (mark.m.width || 3) * 3
                    fillColor: "transparent"
                    capStyle: ShapePath.FlatCap
                    joinStyle: ShapePath.RoundJoin

                    PathPolyline {
                        path: mark.m.type === "marker" ? mark.m.points.map(p => Qt.point(p[0], p[1])) : []
                    }
                }
            }

            // blur and pixelate: the picture under the box, changed. (the box is cut from a
            // slightly larger piece so the blur does not fade out at its edges)
            Item {
                id: fx
                readonly property bool on: mark.m.type === "blur" || mark.m.type === "pixel"
                readonly property real rx: Math.min(mark.m.x1 || 0, mark.m.x2 || 0)
                readonly property real ry: Math.min(mark.m.y1 || 0, mark.m.y2 || 0)
                readonly property real rw: Math.abs((mark.m.x2 || 0) - (mark.m.x1 || 0))
                readonly property real rh: Math.abs((mark.m.y2 || 0) - (mark.m.y1 || 0))
                readonly property real pad: 96

                visible: fx.on && fx.rw > 0 && fx.rh > 0
                x: fx.rx
                y: fx.ry
                width: fx.rw
                height: fx.rh
                clip: true

                ShaderEffectSource {
                    id: blurSource
                    visible: false
                    x: -fx.pad
                    y: -fx.pad
                    width: fx.rw + fx.pad * 2
                    height: fx.rh + fx.pad * 2
                    sourceItem: base
                    sourceRect: Qt.rect(fx.rx - fx.pad, fx.ry - fx.pad, fx.rw + fx.pad * 2, fx.rh + fx.pad * 2)
                    // shrunk first, so the blur below reaches several times as far
                    textureSize: Qt.size(Math.max(1, Math.round((fx.rw + fx.pad * 2) / (2 + (mark.m.width || 5)))), Math.max(1, Math.round((fx.rh + fx.pad * 2) / (2 + (mark.m.width || 5)))))
                    smooth: true
                }

                MultiEffect {
                    visible: mark.m.type === "blur"
                    x: -fx.pad
                    y: -fx.pad
                    width: fx.rw + fx.pad * 2
                    height: fx.rh + fx.pad * 2
                    source: blurSource
                    blurEnabled: true
                    blur: 1.0
                    blurMax: 64
                    autoPaddingEnabled: false
                }

                ShaderEffectSource {
                    visible: mark.m.type === "pixel"
                    width: fx.rw
                    height: fx.rh
                    sourceItem: base
                    sourceRect: Qt.rect(fx.rx, fx.ry, fx.rw, fx.rh)
                    textureSize: Qt.size(Math.max(1, Math.round(fx.rw / Math.max(4, (mark.m.width || 5) * 2.4))), Math.max(1, Math.round(fx.rh / Math.max(4, (mark.m.width || 5) * 2.4))))
                    smooth: false
                }
            }

            Rectangle {
                visible: mark.m.type === "rect"
                x: Math.min(mark.m.x1 || 0, mark.m.x2 || 0)
                y: Math.min(mark.m.y1 || 0, mark.m.y2 || 0)
                width: Math.abs((mark.m.x2 || 0) - (mark.m.x1 || 0))
                height: Math.abs((mark.m.y2 || 0) - (mark.m.y1 || 0))
                color: "transparent"
                radius: 3
                border.width: mark.m.width || 1
                border.color: mark.m.color || "transparent"
            }

            Text {
                visible: mark.m.type === "text"
                x: mark.m.x || 0
                y: mark.m.y || 0
                text: mark.m.text || ""
                color: mark.m.color || "white"
                font.family: Theme.fontText
                font.pixelSize: mark.m.size || 28
                font.weight: Font.Bold
                // an outline in the opposite shade keeps it readable on any picture
                style: Text.Outline
                styleColor: mark.m.color === "#15161e" ? "#ddffffff" : "#aa000000"
            }
        }
    }
}
