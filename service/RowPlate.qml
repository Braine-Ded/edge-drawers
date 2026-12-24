import QtQuick

// What lies behind a row of a list: nothing, until it is hovered or selected.
Plate {
    id: plate
    required property var cfg
    property bool selected: false

    anchors.fill: parent
    anchors.topMargin: 2
    anchors.bottomMargin: 2
    style: plate.cfg.stripStyle
    part: "row"
    chosen: plate.selected
}
