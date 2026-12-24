import QtQuick
import Ryoku.PluginKit.Singletons

// One line of text in a drawer, shown as it is and cut off where it must be.
Text {
    required property real fs       // the drawer's text size
    textFormat: Text.PlainText
    elide: Text.ElideRight
    color: Theme.bright
    font.family: Theme.font
    font.pixelSize: fs
}
