import QtQuick
import Ryoku.PluginKit.Singletons

// The name of a group of rows.
PlainLabel {
    id: label
    fs: label.cfg.fontSize - 2
    strong: true
    color: Theme.accent
    font.capitalization: Font.AllUppercase
    font.letterSpacing: 1
}
