import QtQuick
import QtQuick.Controls
import Ryoku.PluginKit.Singletons

// A line to type in. `key` comes before the field acts on a key, and keeps it
// when the event is accepted.
Rectangle {
    id: field

    required property var cfg
    property string icon: ""
    property alias text: input.text
    property alias placeholder: input.placeholderText
    property alias maximumLength: input.maximumLength
    readonly property alias active: input.activeFocus
    signal accepted()
    signal edited()                 // by typing, not by setting `text`
    signal key(var event)
    function take() { input.forceActiveFocus(); }
    function selectAll() { input.selectAll(); }

    readonly property real fs: field.cfg.fontSize
    height: field.fs * 2.7
    radius: Math.min(field.cfg.radius, height / 2)
    color: Theme.tileBg
    border.width: 1
    border.color: input.activeFocus ? Theme.accent : Theme.hair
    Text {
        id: symbol
        anchors.left: parent.left
        anchors.leftMargin: 10
        anchors.verticalCenter: parent.verticalCenter
        visible: field.icon !== ""
        text: field.icon
        color: Theme.accent
        font.family: "Material Symbols Rounded"
        font.pixelSize: field.fs + 5
    }
    TextField {
        id: input
        anchors.left: symbol.visible ? symbol.right : parent.left
        anchors.leftMargin: symbol.visible ? 6 : 10
        anchors.right: parent.right
        anchors.rightMargin: 10
        anchors.verticalCenter: parent.verticalCenter
        background: null
        padding: 0
        placeholderTextColor: Theme.faint
        color: Theme.bright
        selectionColor: Theme.accent
        font.family: Theme.font
        font.pixelSize: field.fs
        onAccepted: field.accepted()
        onTextEdited: field.edited()
        Keys.onPressed: event => field.key(event)
    }
}
