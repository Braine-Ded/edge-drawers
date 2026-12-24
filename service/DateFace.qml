import QtQuick
import Ryoku.PluginKit.Singletons
import "look.js" as Look

// The calendar strip's face (Strip.qml): the date and the time, on one line
// along the top or bottom, stacked upright on a side edge.
Item {
    id: root

    required property date now
    required property string timeFormat
    property string style: "tab"
    property color ink: Theme.accent
    property bool outlined: false
    property bool vertical: false

    implicitWidth: root.vertical ? stack.implicitWidth : line.implicitWidth
    implicitHeight: root.vertical ? stack.implicitHeight : line.implicitHeight

    component Part: Text {
        color: root.ink
        style: root.outlined ? Text.Outline : Text.Normal
        styleColor: Qt.rgba(Theme.cardTop.r, Theme.cardTop.g, Theme.cardTop.b, 0.6)
        font.family: Look.font(root.style, Theme.font)
        font.capitalization: Look.of(root.style).caps ? Font.AllUppercase : Font.MixedCase
        font.pixelSize: 13
        font.weight: Font.Bold
        // digits as wide as each other, so the strip keeps still
        font.features: ({ tnum: 1 })
    }

    Row {
        id: line
        visible: !root.vertical
        spacing: 9
        Part { text: Qt.formatDate(root.now, "ddd d MMM"); font.weight: Font.Medium }
        Part { objectName: "time"; text: Qt.formatTime(root.now, root.timeFormat) }
    }
    Column {
        id: stack
        visible: root.vertical
        // hours over minutes; am or pm, if the format has it, below them
        Repeater {
            model: Qt.formatTime(root.now, root.timeFormat).split(/[: ]/)
            Part {
                required property string modelData
                anchors.horizontalCenter: parent.horizontalCenter
                text: modelData
                font.pixelSize: /\d/.test(modelData) ? 14 : 10
                lineHeight: 0.95
            }
        }
        Item { width: 1; height: 5 }
        Repeater {
            model: [Qt.formatDate(root.now, "ddd"), Qt.formatDate(root.now, "d")]
            Part {
                required property string modelData
                anchors.horizontalCenter: parent.horizontalCenter
                text: modelData
                font.pixelSize: 10
                font.weight: Font.Medium
            }
        }
    }
}
