pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import Ryoku.PluginKit.Singletons

// The keys and mouse actions of a drawer: its own, then those they all have.
// F1 or Ctrl+/ opens it; so does the `?` button. Up and Down scroll it.
//
// own: [[title, [[keys, what they do], ...]], ...]
FocusScope {
    id: root

    required property var ctl
    property var own: []
    readonly property real fs: root.ctl.cfg.fontSize

    readonly property var sections: root.own.concat([
        ["Drawer", [
            ["Click elsewhere", "close it"],
            ["The pin", "keep it open"],
            ["F1, Ctrl+/", "these keys"],
            ["Ctrl+,", "settings"],
            ["Escape", "go back, then close"]
        ]],
        ["Settings", [
            ["Up / Down, Tab", "move between settings"],
            ["Left / Right", "change the setting"],
            ["Enter, Space", "flip a switch, the next choice, or type"]
        ]]
    ])

    Keys.onPressed: event => {
        const step = root.fs * 2;
        if (event.key === Qt.Key_Down) flick.contentY = Math.min(flick.contentY + step, Math.max(0, flick.contentHeight - flick.height));
        else if (event.key === Qt.Key_Up) flick.contentY = Math.max(0, flick.contentY - step);
        else return;
        event.accepted = true;
    }

    PageHeader { id: head; ctl: root.ctl; title: "Keys" }

    Flickable {
        id: flick
        anchors.top: head.bottom
        anchors.topMargin: 8
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        contentHeight: body.implicitHeight
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        ScrollBar.vertical: ScrollBar { policy: flick.contentHeight > flick.height ? ScrollBar.AsNeeded : ScrollBar.AlwaysOff }

        Column {
            id: body
            width: flick.width - 6
            spacing: 2
            Repeater {
                model: root.sections
                delegate: Column {
                    id: sec
                    required property var modelData
                    width: body.width
                    spacing: 2
                    Text {
                        topPadding: 10
                        bottomPadding: 2
                        text: sec.modelData[0]
                        color: Theme.accent
                        font.family: Theme.font
                        font.pixelSize: root.fs - 2
                        font.weight: Font.DemiBold
                        font.capitalization: Font.AllUppercase
                        font.letterSpacing: 1
                    }
                    Repeater {
                        model: sec.modelData[1]
                        delegate: Item {
                            id: row
                            required property var modelData
                            width: sec.width
                            height: Math.max(keyText.implicitHeight, what.implicitHeight) + 6
                            Text {
                                id: keyText
                                width: parent.width * 0.42
                                text: row.modelData[0]
                                wrapMode: Text.Wrap
                                color: Theme.bright
                                font.family: Theme.font
                                font.pixelSize: root.fs - 1
                                font.weight: Font.DemiBold
                            }
                            Text {
                                id: what
                                anchors.left: keyText.right
                                anchors.leftMargin: 8
                                anchors.right: parent.right
                                text: row.modelData[1]
                                wrapMode: Text.Wrap
                                color: Theme.dim
                                font.family: Theme.font
                                font.pixelSize: root.fs - 1
                            }
                        }
                    }
                }
            }
            Item { width: 1; height: 8 }
        }
    }
}
