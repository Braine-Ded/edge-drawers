pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Shapes
import Ryoku.PluginKit.Singletons
import "layout.js" as Layout
import "look.js" as Look

// The visible handle of a drawer on its edge, in one of the styles below. It
// fills the item it is put in, which should be `depth` deep: everything a
// style draws lies within that. Every style grows with `thickness`.
//
//   tab      solid and rounded, with the name
//   cyber    hard diagonal ends, slashes, a circuit line alongside
//   line     a faint hairline just off the edge, with a faint name beside it
//   bracket  two corner marks and the name
//
// A drawer can give a live `face` in place of its name, such as the time, which
// shows in every style. It is an Item with `style`, `ink` (its colour), `outlined`
// (nothing solid is behind it) and `vertical`, all set here.
Item {
    id: strip

    required property string style
    required property string edge
    required property string label
    required property bool showLabel
    required property real thickness
    required property bool hovered
    required property real restOpacity   // 0..1
    property real fade: 1                // 0 once the drawer is out
    property Component face: null

    readonly property bool vertical: Layout.vertical(strip.edge)
    // what each style is: its view, how bright it is at rest, and how far it reaches past its body
    readonly property var styles: ({
        tab: { view: tab, rest: 1, past: 0 },
        cyber: { view: cyber, rest: 1, past: strip.circuitGap + 1 },
        // barely there until hovered
        line: { view: line, rest: strip.live || strip.showLabel ? 1 : 0.5, past: 0 },
        bracket: { view: bracket, rest: 1, past: 0 }
    })
    readonly property var look: strip.styles[strip.style] || strip.styles.tab
    readonly property bool live: strip.face !== null
    readonly property bool named: strip.showLabel && !strip.live
    readonly property real length: strip.vertical ? strip.height : strip.width
    readonly property real circuitGap: 5
    readonly property real lineGap: 5
    readonly property real lineWeight: Math.max(1, strip.thickness / 3)
    // the solid or bracketed part; the name needs 12 px of its own
    readonly property real lineBody: strip.lineGap + strip.lineWeight + 2
    readonly property real body: strip.style === "line" ? strip.lineBody + (strip.live ? strip.faceDepth + 2 : strip.named ? 14 : 0)
        : strip.live ? Math.max(strip.faceDepth + 2, strip.thickness + 12)
        : strip.named ? strip.thickness + 12
        : strip.style === "bracket" ? Math.max(8, strip.thickness) : strip.thickness
    readonly property real depth: strip.body + strip.look.past
    // a name or face starts past the line, and its size is along the edge and in from it
    readonly property real faceFrom: strip.style === "line" ? strip.lineBody : 0
    readonly property real faceLength: !faceItem.item ? 0 : strip.vertical ? faceItem.item.implicitHeight : faceItem.item.implicitWidth
    readonly property real faceDepth: !faceItem.item ? 0 : strip.vertical ? faceItem.item.implicitWidth : faceItem.item.implicitHeight
    // the shortest it can be and still show its name or its face, in any style:
    // the name is measured in the widest one
    readonly property real content: strip.live ? strip.faceLength : strip.named ? widest.advanceWidth : 0
    readonly property real least: Layout.stripLeast(strip.content, strip.thickness)
    TextMetrics {
        id: widest
        text: strip.label
        font { family: Look.font("cyber", Theme.font); pixelSize: 11; weight: Font.Bold; letterSpacing: 2 }
    }

    property real glow: strip.hovered ? 1 : strip.restOpacity * strip.look.rest
    Behavior on glow { NumberAnimation { duration: 120 } }
    opacity: strip.glow * strip.fade

    // a point `along` the strip, `off` px in from the screen edge
    function at(along, off) {
        const p = Layout.point(strip.edge, along, off, strip.width, strip.height);
        return Qt.point(p.x, p.y);
    }
    function path(points) { return points.map(p => strip.at(p[0], p[1])); }

    component Name: Text {
        // centred on what is left of the body, not on the whole depth
        readonly property point c: strip.at(strip.length / 2, (strip.faceFrom + strip.body) / 2)
        x: c.x - width / 2; y: c.y - height / 2
        visible: strip.named
        rotation: strip.vertical ? -90 : 0
        text: strip.label
        color: Theme.cardTop
        font.family: Look.font(strip.style, Theme.font)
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
        sourceComponent: strip.look.view
    }
    Item {
        // centred on what is left of the body, not on the whole depth
        readonly property point c: strip.at(strip.length / 2, (strip.faceFrom + strip.body) / 2)
        x: Math.round(c.x); y: Math.round(c.y)
        Loader {
            id: faceItem
            x: -Math.round(width / 2); y: -Math.round(height / 2)
            sourceComponent: strip.face
            onLoaded: {
                const f = faceItem.item;
                f.style = Qt.binding(() => strip.style);
                f.vertical = Qt.binding(() => strip.vertical);
                f.outlined = Qt.binding(() => !Look.of(strip.style).solid);
                f.ink = Qt.binding(() => Look.of(strip.style).solid ? Theme.cardTop : Theme.accent);
            }
        }
    }

    Component {
        id: tab
        Rectangle {
            // rounded on the side facing into the screen
            readonly property real r: Math.min(Look.of(strip.style).radius, strip.body)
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
            readonly property bool slashed: cy.b >= 12 && cy.slashAt > cy.len / 2 + (strip.content > 0 ? strip.content / 2 + 6 : 0)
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
                opacity: strip.named && !strip.hovered ? 0.5 : 1
            }
            Name {
                color: Theme.accent
                opacity: strip.hovered ? 1 : 0.7
                font.weight: Font.Medium
                style: Text.Outline
                styleColor: Qt.rgba(Theme.cardTop.r, Theme.cardTop.g, Theme.cardTop.b, 0.6)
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
