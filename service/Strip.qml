pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Shapes
import Ryoku.PluginKit.Singletons
import "layout.js" as Layout

// The visible handle of a drawer on its edge, in one of the styles below. It
// fills the item it is put in, which should be `depth` deep: everything a
// style draws lies within that. Every style scales with `thickness`.
//
//   tab      solid and rounded, with the name
//   cyber    hard diagonal ends, slashes, a circuit line alongside
//   line     a faint hairline just off the edge; never shows the name
//   bracket  two corner marks and the name
Item {
    id: strip

    required property string style
    required property string edge
    required property string label
    required property bool showLabel
    required property real thickness
    required property real radius
    required property bool hovered
    required property real restOpacity   // 0..1
    property real fade: 1                // 0 once the drawer is out

    readonly property bool vertical: Layout.vertical(strip.edge)
    readonly property bool named: strip.showLabel && strip.style !== "line"
    readonly property real length: strip.vertical ? strip.height : strip.width
    // the solid or bracketed part, wide enough for the name when it shows
    readonly property real body: strip.named ? Math.max(18, strip.thickness) : strip.thickness
    readonly property real circuitGap: 5
    readonly property real lineGap: 5
    readonly property real lineWeight: Math.max(1, strip.thickness / 3)
    readonly property real depth: strip.style === "cyber" ? strip.body + strip.circuitGap + 1
        : strip.style === "line" ? strip.lineGap + strip.lineWeight + 2
        : strip.style === "bracket" ? Math.max(8, strip.body)
        : strip.body

    // the line is meant to be barely there until hovered
    property real glow: strip.hovered ? 1 : strip.restOpacity * (strip.style === "line" ? 0.5 : 1)
    Behavior on glow { NumberAnimation { duration: 120 } }
    opacity: strip.glow * strip.fade

    // a point `along` the strip, `off` px in from the screen edge
    function at(along, off) {
        const p = Layout.point(strip.edge, along, off, strip.width, strip.height);
        return Qt.point(p.x, p.y);
    }
    function path(points) { return points.map(p => strip.at(p[0], p[1])); }

    component Name: Text {
        // centred on the body, not on the whole depth
        readonly property point c: strip.at(strip.length / 2, strip.body / 2)
        x: c.x - width / 2; y: c.y - height / 2
        visible: strip.named
        rotation: strip.vertical ? -90 : 0
        text: strip.label
        color: Theme.cardTop
        font.family: Theme.font
        font.pixelSize: 11
        font.weight: Font.Bold
        font.letterSpacing: 1
    }
    component Stroke: ShapePath {
        property var lines: []
        fillColor: "transparent"
        strokeColor: Theme.accent
        strokeWidth: 1.5
        capStyle: ShapePath.FlatCap
        joinStyle: ShapePath.MiterJoin
        PathMultiline { paths: lines }
    }

    Loader {
        anchors.fill: parent
        sourceComponent: strip.style === "cyber" ? cyber : strip.style === "line" ? line
            : strip.style === "bracket" ? bracket : tab
    }

    Component {
        id: tab
        Rectangle {
            // rounded on the side facing into the screen
            readonly property real r: Math.min(strip.radius, strip.body)
            topLeftRadius: strip.edge === "right" || strip.edge === "bottom" ? r : 0
            topRightRadius: strip.edge === "left" || strip.edge === "bottom" ? r : 0
            bottomLeftRadius: strip.edge === "right" || strip.edge === "top" ? r : 0
            bottomRightRadius: strip.edge === "left" || strip.edge === "top" ? r : 0
            color: Theme.accent
            Name {}
        }
    }

    Component {
        id: cyber
        Item {
            id: cy
            readonly property real len: strip.length
            readonly property real b: strip.body
            readonly property real cut: Math.min(cy.b * 0.9, cy.len / 4)
            readonly property real wire: cy.b + strip.circuitGap
            // the slashes sit before the far end, when the name leaves room
            readonly property real lean: (cy.b - 8) * 0.7
            readonly property real slashAt: cy.len - cy.cut - cy.lean - 17
            readonly property bool slashed: cy.b >= 12 && cy.slashAt > cy.len / 2 + (strip.named ? 36 : 0)
            readonly property var slashes: {
                const out = [], from = cy.slashAt;
                for (let i = 0; i < 3; i++) out.push(strip.path([[from + i * 7, cy.b - 4], [from + i * 7 + cy.lean, 4]]));
                return out;
            }
            Shape {
                anchors.fill: parent
                preferredRendererType: Shape.CurveRenderer
                ShapePath {
                    fillColor: Theme.accent
                    strokeColor: "transparent"
                    PathPolyline { path: strip.path([[0, 0], [cy.cut, cy.b], [cy.len - cy.cut, cy.b], [cy.len, 0], [0, 0]]) }
                }
                Stroke {
                    strokeWidth: 1.2
                    lines: [strip.path([[cy.len * 0.3, cy.wire], [cy.len * 0.7, cy.wire], [cy.len * 0.7 + strip.circuitGap, cy.b]])]
                }
                Stroke {
                    strokeColor: cy.slashed ? Theme.cardTop : "transparent"
                    strokeWidth: 2.5
                    lines: cy.slashes
                }
            }
            Name { font.letterSpacing: 2 }
        }
    }

    Component {
        id: line
        Item {
            Rectangle {
                readonly property real w: strip.lineWeight + (strip.hovered ? 1 : 0)
                readonly property var r: Layout.box(strip.edge, 0, strip.length, strip.lineGap, w, strip.width, strip.height)
                x: r.x; y: r.y; width: r.w; height: r.h
                radius: w / 2
                color: Theme.accent
            }
        }
    }

    Component {
        id: bracket
        Item {
            id: br
            readonly property real d: strip.depth - 2   // leaves room for the rim
            readonly property real arm: Math.min(20, strip.length / 4)
            readonly property var marks: [
                strip.path([[1, 2], [1, br.d], [br.arm, br.d]]),
                strip.path([[strip.length - 1, 2], [strip.length - 1, br.d], [strip.length - br.arm, br.d]])
            ]
            readonly property color shade: Qt.rgba(Theme.cardTop.r, Theme.cardTop.g, Theme.cardTop.b, 0.6)
            // nothing solid behind it, so a dark rim keeps it readable over
            // any window
            Shape {
                anchors.fill: parent
                preferredRendererType: Shape.CurveRenderer
                Stroke { strokeColor: br.shade; strokeWidth: 3.5; lines: br.marks }
                Stroke { strokeWidth: Math.min(4, 1.5 + strip.thickness / 16); lines: br.marks }
            }
            Name { color: Theme.accent; style: Text.Outline; styleColor: br.shade }
        }
    }
}
