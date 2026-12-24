import QtQuick
import Ryoku.PluginKit.Singletons

// A problem to tell about, above a drawer's list, until it is dismissed.
Rectangle {
    id: notice

    required property var cfg
    required property string text
    signal dismissed()

    readonly property real fs: notice.cfg.fontSize
    width: parent ? parent.width : 0
    height: words.implicitHeight + 16
    visible: notice.text !== ""
    radius: Math.min(notice.cfg.radius, 10)
    color: Theme.tileBg
    border.width: 1
    border.color: Theme.accent
    Text {
        id: words
        anchors.left: parent.left
        anchors.leftMargin: 10
        anchors.right: cross.left
        anchors.rightMargin: 8
        anchors.verticalCenter: parent.verticalCenter
        text: notice.text
        wrapMode: Text.Wrap
        color: Theme.bright
        font.family: Theme.font
        font.pixelSize: notice.fs - 1
    }
    IconButton {
        id: cross
        anchors.right: parent.right
        anchors.rightMargin: 8
        anchors.verticalCenter: parent.verticalCenter
        fs: notice.fs
        text: "close"
        onClicked: notice.dismissed()
    }
}
