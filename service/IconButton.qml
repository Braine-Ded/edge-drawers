import QtQuick
import Ryoku.PluginKit.Singletons

// A symbol to click, as in a drawer's header.
Text {
    id: button

    required property real fs       // the drawer's text size
    property bool on: false
    readonly property alias hovered: area.containsMouse
    signal clicked()

    font.family: "Material Symbols Rounded"
    font.pixelSize: button.fs + 5
    color: button.hovered || button.on ? Theme.accent : Theme.dim
    MouseArea {
        id: area
        anchors.fill: parent
        anchors.margins: -4
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: button.clicked()
    }
}
