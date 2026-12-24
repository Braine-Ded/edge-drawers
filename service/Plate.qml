pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Shapes
import Ryoku.PluginKit.Singletons
import "look.js" as Look

// The shape behind a part of a drawer, in the style in force. Cyber's panel
// draws its circuit line up to 6 px outside itself.
Item {
    id: plate

    required property string style
    required property string part    // panel | field | chip | row | day
    property bool filled: false      // today
    property bool chosen: false      // selected, or has the keyboard
    property bool hovered: false
    property real cover: 1           // how solid a panel is

    readonly property var look: Look.of(plate.style)
    readonly property bool panel: plate.part === "panel"
    // these have an edge at rest; rows and days show nothing until used
    readonly property bool boxed: plate.panel || plate.part === "field" || plate.part === "chip"
    readonly property bool solid: plate.filled && plate.look.solid
    readonly property color base: plate.panel ? plate.tint(Theme.cardTop, plate.cover)
        : plate.solid ? Theme.accent
        : plate.part === "chip" && plate.chosen ? plate.tint(Theme.accent, 0.22)
        : plate.part === "field" || (plate.part === "chip" && !plate.hovered) ? Theme.tileBg
        : plate.chosen || plate.hovered ? Theme.sheen : "transparent"
    function tint(c, a) { return Qt.rgba(c.r, c.g, c.b, a); }

    Loader {
        anchors.fill: parent
        // most days and rows have nothing behind them
        active: plate.boxed || plate.solid || plate.chosen || plate.hovered
        sourceComponent: ({ tab: tab, cyber: cyber, line: line, bracket: bracket })[Look.known(plate.style)]
    }

    Component {
        id: tab
        Rectangle {
            radius: Math.min(plate.boxed ? plate.look.radius : plate.look.inner, height / 2)
            color: plate.base
            border.width: plate.solid && plate.chosen ? 2 : plate.boxed || plate.chosen ? 1 : 0
            border.color: plate.solid ? Theme.bright : plate.chosen ? Theme.accent : Theme.hair
        }
    }

    // two opposite corners cut off; the panel also gets a circuit line and slashes
    Component {
        id: cyber
        Shape {
            id: cy
            readonly property real cut: plate.panel ? 22 : Math.min(8, height / 3)
            readonly property real r: width - 0.5
            readonly property real b: height - 0.5
            readonly property color wire: plate.panel ? Theme.accent : "transparent"
            preferredRendererType: Shape.CurveRenderer
            ShapePath {
                fillColor: plate.base
                strokeColor: plate.solid && plate.chosen ? Theme.bright
                    : plate.panel || plate.chosen ? Theme.accent
                    : plate.boxed ? Theme.hair : "transparent"
                strokeWidth: plate.solid && plate.chosen ? 2 : 1
                joinStyle: ShapePath.MiterJoin
                PathPolyline {
                    path: [Qt.point(cy.cut, 0.5), Qt.point(cy.r, 0.5), Qt.point(cy.r, cy.height - cy.cut), Qt.point(cy.width - cy.cut, cy.b),
                        Qt.point(0.5, cy.b), Qt.point(0.5, cy.cut), Qt.point(cy.cut, 0.5)]
                }
            }
            ShapePath {
                fillColor: "transparent"
                strokeColor: cy.wire
                strokeWidth: 1.2
                joinStyle: ShapePath.MiterJoin
                PathPolyline {
                    path: [Qt.point(cy.width * 0.45, cy.height), Qt.point(cy.width * 0.45 + 5, cy.height + 5), Qt.point(cy.width - 20, cy.height + 5),
                        Qt.point(cy.width + 5, cy.height - 20), Qt.point(cy.width + 5, cy.height * 0.72)]
                }
            }
            ShapePath {
                fillColor: "transparent"
                strokeColor: cy.wire
                strokeWidth: 2.5
                capStyle: ShapePath.FlatCap
                PathMultiline { paths: [0, 7, 14, 21].map(x => [Qt.point(12 + x, cy.height - 3), Qt.point(18 + x, cy.height - 10)]) }
            }
        }
    }

    // a thin box for the panel, an underline for the rest
    Component {
        id: line
        Item {
            Rectangle {
                visible: plate.panel
                anchors.fill: parent
                color: plate.base
                border.width: 1
                border.color: Theme.dim
            }
            Rectangle {
                visible: !plate.panel
                anchors.bottom: parent.bottom
                width: parent.width
                height: plate.chosen && plate.part === "day" ? 2 : 1
                color: plate.chosen ? Theme.accent : plate.hovered ? Theme.dim : Theme.hair
            }
        }
    }

    // corner marks and no border
    Component {
        id: bracket
        Item {
            Rectangle {
                visible: plate.panel || plate.hovered
                anchors.fill: parent
                color: plate.base
            }
            Shape {
                id: br
                visible: plate.boxed || plate.chosen
                anchors.fill: parent
                readonly property real a: plate.panel ? 24 : 6
                readonly property real r: width - 1
                readonly property real b: height - 1
                preferredRendererType: Shape.CurveRenderer
                ShapePath {
                    fillColor: "transparent"
                    strokeColor: plate.panel || plate.chosen ? Theme.accent : Theme.faint
                    strokeWidth: plate.panel ? 2 : 1.5
                    capStyle: ShapePath.FlatCap
                    joinStyle: ShapePath.MiterJoin
                    PathMultiline {
                        paths: [
                            [Qt.point(1, br.a), Qt.point(1, 1), Qt.point(br.a, 1)],
                            [Qt.point(br.r - br.a, 1), Qt.point(br.r, 1), Qt.point(br.r, br.a)],
                            [Qt.point(br.r, br.b - br.a), Qt.point(br.r, br.b), Qt.point(br.r - br.a, br.b)],
                            [Qt.point(br.a, br.b), Qt.point(1, br.b), Qt.point(1, br.b - br.a)]
                        ]
                    }
                }
            }
        }
    }
}
