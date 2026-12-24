import QtQuick
import Ryoku.PluginKit.Singletons

// What lies behind a row of a list: nothing, until it is hovered or selected.
Rectangle {
    id: plate

    required property var cfg
    property bool selected: false
    property bool hovered: false

    anchors.fill: parent
    anchors.topMargin: 2
    anchors.bottomMargin: 2
    radius: Math.min(plate.cfg.radius, 10)
    color: plate.hovered || plate.selected ? Theme.sheen : "transparent"
    border.width: plate.selected ? 1 : 0
    border.color: Theme.accent
}
