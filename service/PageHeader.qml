import QtQuick
import Ryoku.PluginKit.Singletons

// The top line of a drawer's settings and help: back, and the page's title.
Item {
    id: header

    required property var ctl
    required property string title
    default property alias extra: extras.data    // at the right end
    readonly property real fs: header.ctl.cfg.fontSize

    width: parent ? parent.width : 0
    height: header.fs * 2
    Row {
        anchors.left: parent.left
        anchors.verticalCenter: parent.verticalCenter
        spacing: 8
        IconButton {
            objectName: "back"
            anchors.verticalCenter: parent.verticalCenter
            fs: header.fs
            text: "arrow_back"
            onClicked: header.ctl.page = "main"
        }
        PlainLabel {
            anchors.verticalCenter: parent.verticalCenter
            cfg: header.ctl.cfg
            text: header.title
            fs: header.fs + 4
            strong: true
            heading: true
        }
    }
    Row {
        id: extras
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
    }
}
