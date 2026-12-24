import QtQuick
import Ryoku.PluginKit.Singletons
import "look.js" as Look

// One line of text in a drawer, in its style. It is shown as it is and cut off
// where it must be.
Text {
    id: label

    required property var cfg
    property real fs: label.cfg.fontSize
    property bool strong: false
    property bool heading: false    // ours, not the user's words: a style may capitalise it

    readonly property var look: Look.of(label.cfg.stripStyle)
    textFormat: Text.PlainText
    elide: Text.ElideRight
    color: Theme.bright
    font.family: Look.font(label.cfg.stripStyle, Theme.font)
    font.pixelSize: label.fs
    font.weight: label.strong ? (label.look.light ? Font.Normal : Font.DemiBold) : label.look.light ? Font.Light : Font.Normal
    font.capitalization: label.heading && label.look.caps ? Font.AllUppercase : Font.MixedCase
}
