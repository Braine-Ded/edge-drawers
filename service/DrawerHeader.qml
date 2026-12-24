import QtQuick
import Ryoku.PluginKit.Singletons

// The top line of every drawer: its title, whatever it adds, and the buttons
// they all have.
Item {
    id: header

    required property var ctl
    required property string title
    // goes before the buttons; centre it on the line
    default property alias extra: extras.data
    readonly property real fs: header.ctl.cfg.fontSize

    width: parent ? parent.width : 0
    height: header.fs * 2
    PlainLabel {
        anchors.left: parent.left
        anchors.right: buttons.left
        anchors.rightMargin: 8
        anchors.verticalCenter: parent.verticalCenter
        cfg: header.ctl.cfg
        text: header.title
        fs: header.fs + 4
        strong: true
        heading: true
    }
    Row {
        id: buttons
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        spacing: 12
        Row {
            id: extras
            anchors.verticalCenter: parent.verticalCenter
            spacing: 12
        }
        IconButton { objectName: "help"; fs: header.fs; text: "help"; onClicked: header.ctl.page = "help" }
        IconButton { objectName: "settings"; fs: header.fs; text: "settings"; onClicked: header.ctl.page = "settings" }
        IconButton {
            objectName: "pin"
            fs: header.fs
            text: "push_pin"
            on: header.ctl.mode === "pinned"
            onClicked: header.ctl.mode = on ? "used" : "pinned"
        }
        IconButton { objectName: "close"; fs: header.fs; text: "close"; onClicked: header.ctl.close() }
    }
}
