pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import Ryoku.PluginKit.Singletons
import "tasks.js" as Tasks

// The task list: header (settings, pin, close), the add field, the tasks and a
// footer. The field keeps the keyboard: Enter adds what is typed, or ticks the
// selected task when the field is empty. Up/Down or Ctrl+K/J select, Ctrl+E
// edits, Ctrl+D deletes, Ctrl+Z undoes a delete or clear. Escape clears the
// field, then closes the drawer.
Item {
    id: root

    required property var ctl
    required property var cfg
    required property var todos
    property bool live: false

    readonly property real fs: root.cfg.fontSize
    readonly property real rowH: Math.round(root.fs * 2.5)
    readonly property bool busy: input.text.length > 0 || editingCount > 0
    property int editingCount: 0
    property int tick: 0

    function focusInput() { input.forceActiveFocus(); }

    // ── selection ──
    // by id, so it stays on its task when the list changes elsewhere
    property string selectedId: ""
    readonly property int selectedIndex: root.ordered.findIndex(t => t.id === root.selectedId)
    onLiveChanged: if (!root.live) { root.selectedId = ""; root.undoHint = false; }
    function select(index) {
        root.selectedId = index >= 0 && index < root.ordered.length ? root.ordered[index].id : "";
        if (root.selectedIndex >= 0) listView.positionViewAtIndex(root.selectedIndex, ListView.Contain);
    }
    function move(delta) { root.select(Tasks.step(root.selectedIndex, delta, root.ordered.length)); }
    // acts on the selected task, then selects whatever now sits in its row
    function act(change) {
        const at = root.selectedIndex;
        if (at < 0 || !change(root.selectedId)) return false;
        root.select(Math.min(at, root.ordered.length - 1));
        return true;
    }
    property bool undoHint: false
    function removed(ok) { if (ok) { root.undoHint = true; undoHintTimer.restart(); } }
    Timer { id: undoHintTimer; interval: 5000; onTriggered: root.undoHint = false }
    function editSelected() {
        const row = root.selectedIndex >= 0 ? listView.itemAtIndex(root.selectedIndex) : null;
        if (row) row.startEdit();
    }
    // clears done tasks; with confirmClear on, the first call only asks
    function clearDone() {
        if ((root.todos ? root.todos.doneCount : 0) === 0) return;
        if (root.cfg.confirmClear && !footer.armed) { footer.armed = true; disarm.restart(); return; }
        footer.armed = false;
        root.removed(root.todos.clearDone());
    }
    function handleKey(event) {
        const ctrl = (event.modifiers & Qt.ControlModifier) && !(event.modifiers & (Qt.AltModifier | Qt.ShiftModifier));
        const ctrlShift = (event.modifiers & Qt.ControlModifier) && (event.modifiers & Qt.ShiftModifier) && !(event.modifiers & Qt.AltModifier);
        if (ctrlShift && event.key === Qt.Key_D) { root.clearDone(); event.accepted = true; return; }
        if (event.key === Qt.Key_Down || (ctrl && event.key === Qt.Key_J)) root.move(1);
        else if (event.key === Qt.Key_Up || (ctrl && event.key === Qt.Key_K)) root.move(-1);
        else if (ctrl && event.key === Qt.Key_E) root.editSelected();
        else if (ctrl && event.key === Qt.Key_D) root.removed(root.act(id => root.todos.remove(id)));
        else if (ctrl && event.key === Qt.Key_Z && input.text.length === 0) { if (root.todos.undo()) root.undoHint = false; }
        else return;
        event.accepted = true;
    }

    readonly property var ordered: {
        let list = (root.todos ? root.todos.items : []).slice();
        if (root.cfg.hideDone) list = list.filter(t => !t.done);
        const byNew = (a, b) => (b.created || 0) - (a.created || 0);
        const byOld = (a, b) => (a.created || 0) - (b.created || 0);
        if (root.cfg.sort === "newest") list.sort(byNew);
        else if (root.cfg.sort === "oldest") list.sort(byOld);
        else list = list.filter(t => !t.done).concat(list.filter(t => t.done));
        return list;
    }

    function fmtDate(ms) {
        if (!ms) return "";
        const d = new Date(ms);
        if (root.cfg.dateFormat === "relative") {
            const s = (Date.now() - ms) / 1000;
            if (s < 60) return "now";
            if (s < 3600) return Math.floor(s / 60) + "m";
            if (s < 86400) return Math.floor(s / 3600) + "h";
            if (s < 7 * 86400) return Math.floor(s / 86400) + "d";
            return Qt.formatDate(d, "d MMM");
        }
        return Qt.formatDate(d, root.cfg.dateFormat);
    }
    Timer { interval: 60000; repeat: true; running: root.live && root.cfg.showDates; onTriggered: root.tick++ }

    implicitHeight: header.height + 8 + (notice.visible ? notice.height + 8 : 0) + field.height + 8
        + Math.max(1, Math.min(root.ordered.length, root.cfg.maxRows)) * root.rowH
        + 6 + footer.height
    // at its tallest (a full list, no notice), and at 5 rows, the least the
    // settings and help pages get
    function heightFor(rows) { return header.height + 8 + field.height + 8 + rows * root.rowH + 6 + footer.height; }
    readonly property real fullHeight: root.heightFor(root.cfg.maxRows)
    readonly property real minPageHeight: root.heightFor(5)

    component IconButton: Text {
        id: ib
        property string tip: ""
        property bool on: false
        signal clicked()
        font.family: "Material Symbols Rounded"
        font.pixelSize: root.fs + 5
        color: ma.containsMouse || ib.on ? Theme.accent : Theme.dim
        MouseArea {
            id: ma
            anchors.fill: parent
            anchors.margins: -4
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: ib.clicked()
        }
    }

    Column {
        anchors.fill: parent
        spacing: 8

        Item {
            id: header
            width: parent.width
            height: root.fs * 2
            Text {
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                text: "Todo"
                color: Theme.bright
                font.family: Theme.font
                font.pixelSize: root.fs + 4
                font.weight: Font.DemiBold
            }
            Row {
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                spacing: 12
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: (root.todos ? root.todos.openCount : 0) + " open"
                    color: Theme.dim
                    font.family: Theme.font
                    font.pixelSize: root.fs - 1
                }
                IconButton {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "help"
                    onClicked: root.ctl.page = "help"
                }
                IconButton {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "settings"
                    onClicked: root.ctl.page = "settings"
                }
                IconButton {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "push_pin"
                    on: root.ctl.mode === "pinned" || root.ctl.mode === "key"
                    onClicked: root.ctl.mode = (on ? "hover" : "pinned")
                }
                IconButton {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "close"
                    onClicked: root.ctl.close()
                }
            }
        }

        Rectangle {
            id: notice
            width: parent.width
            height: noticeText.implicitHeight + 16
            visible: noticeText.text.length > 0
            radius: Math.min(root.cfg.radius, 10)
            color: Theme.tileBg
            border.width: 1
            border.color: Theme.accent
            Text {
                id: noticeText
                anchors.left: parent.left
                anchors.leftMargin: 10
                anchors.right: noticeClose.left
                anchors.rightMargin: 8
                anchors.verticalCenter: parent.verticalCenter
                text: root.todos ? root.todos.notice : ""
                wrapMode: Text.Wrap
                color: Theme.bright
                font.family: Theme.font
                font.pixelSize: root.fs - 1
            }
            IconButton {
                id: noticeClose
                anchors.right: parent.right
                anchors.rightMargin: 8
                anchors.verticalCenter: parent.verticalCenter
                text: "close"
                onClicked: root.todos.dismissNotice()
            }
        }

        Rectangle {
            id: field
            width: parent.width
            height: root.fs * 2.7
            radius: Math.min(root.cfg.radius, height / 2)
            color: Theme.tileBg
            border.width: 1
            border.color: input.activeFocus ? Theme.accent : Theme.hair
            Text {
                id: plus
                anchors.left: parent.left
                anchors.leftMargin: 10
                anchors.verticalCenter: parent.verticalCenter
                text: "add"
                color: Theme.accent
                font.family: "Material Symbols Rounded"
                font.pixelSize: root.fs + 5
            }
            TextField {
                id: input
                anchors.left: plus.right
                anchors.leftMargin: 6
                anchors.right: parent.right
                anchors.rightMargin: 10
                anchors.verticalCenter: parent.verticalCenter
                background: null
                padding: 0
                placeholderText: "Add a task and press Enter"
                placeholderTextColor: Theme.faint
                color: Theme.bright
                selectionColor: Theme.accent
                font.family: Theme.font
                font.pixelSize: root.fs
                onAccepted: {
                    if (text.trim().length > 0) { if (root.todos.add(text)) text = ""; }
                    else root.act(id => root.todos.toggle(id));
                }
                Keys.onPressed: event => root.handleKey(event)
                Keys.onEscapePressed: event => {
                    if (text.length > 0) { text = ""; event.accepted = true; }
                    else event.accepted = false;
                }
            }
        }

        ListView {
            id: listView
            width: parent.width
            height: Math.max(1, Math.min(root.ordered.length, root.cfg.maxRows)) * root.rowH
            clip: true
            model: root.ordered
            boundsBehavior: Flickable.StopAtBounds
            ScrollBar.vertical: ScrollBar { policy: listView.contentHeight > listView.height ? ScrollBar.AsNeeded : ScrollBar.AlwaysOff }

            Text {
                anchors.centerIn: parent
                visible: root.ordered.length === 0
                text: (root.todos ? root.todos.items : []).length === 0 ? "Nothing to do" : "All done"
                color: Theme.faint
                font.family: Theme.font
                font.pixelSize: root.fs
            }

            delegate: Item {
                id: row
                required property var modelData
                readonly property bool selected: row.modelData.id === root.selectedId
                property bool editing: false
                function startEdit() {
                    row.editing = true;
                    edit.text = row.modelData.text;
                    edit.forceActiveFocus();
                    edit.selectAll();
                }
                onEditingChanged: root.editingCount += editing ? 1 : -1
                Component.onDestruction: if (editing) root.editingCount -= 1
                width: listView.width
                height: root.rowH

                HoverHandler { id: hover }

                Rectangle {
                    anchors.fill: parent
                    anchors.topMargin: 2
                    anchors.bottomMargin: 2
                    radius: Math.min(root.cfg.radius, 10)
                    color: hover.hovered || row.selected ? Theme.sheen : "transparent"
                    border.width: row.selected ? 1 : 0
                    border.color: Theme.accent
                }

                Text {
                    id: check
                    anchors.left: parent.left
                    anchors.leftMargin: 6
                    anchors.verticalCenter: parent.verticalCenter
                    text: row.modelData.done ? "check_circle" : "radio_button_unchecked"
                    color: row.modelData.done ? Theme.accent : Theme.dim
                    font.family: "Material Symbols Rounded"
                    font.pixelSize: root.fs + 5
                    MouseArea {
                        anchors.fill: parent
                        anchors.margins: -4
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.todos.toggle(row.modelData.id)
                    }
                }

                Text {
                    id: when
                    anchors.right: del.left
                    anchors.rightMargin: 8
                    anchors.verticalCenter: parent.verticalCenter
                    visible: root.cfg.showDates && !row.editing && text.length > 0
                    text: root.cfg.showDates ? (void root.tick, root.fmtDate(row.modelData.created)) : ""
                    color: Theme.faint
                    font.family: Theme.font
                    font.pixelSize: root.fs - 2
                }

                Text {
                    id: label
                    visible: !row.editing
                    anchors.left: check.right
                    anchors.leftMargin: 8
                    anchors.right: when.visible ? when.left : del.left
                    anchors.rightMargin: 6
                    anchors.verticalCenter: parent.verticalCenter
                    text: row.modelData.text
                    elide: Text.ElideRight
                    color: row.modelData.done ? Theme.faint : Theme.bright
                    font.strikeout: row.modelData.done
                    font.family: Theme.font
                    font.pixelSize: root.fs
                    MouseArea {
                        anchors.fill: parent
                        onDoubleClicked: row.startEdit()
                    }
                }

                TextField {
                    id: edit
                    visible: row.editing
                    anchors.left: check.right
                    anchors.leftMargin: 4
                    anchors.right: del.left
                    anchors.rightMargin: 6
                    anchors.verticalCenter: parent.verticalCenter
                    background: null
                    padding: 0
                    color: Theme.bright
                    selectionColor: Theme.accent
                    font.family: Theme.font
                    font.pixelSize: root.fs
                    onAccepted: {
                        // renaming rebuilds the rows, this one included: do it last
                        const id = row.modelData.id, next = text, clearing = next.trim().length === 0;
                        row.editing = false;
                        root.focusInput();
                        const ok = root.todos.rename(id, next);
                        if (clearing) root.removed(ok);
                    }
                    onActiveFocusChanged: if (!activeFocus && row.editing) row.editing = false
                    Keys.onEscapePressed: event => { row.editing = false; root.focusInput(); event.accepted = true; }
                }

                Text {
                    id: del
                    anchors.right: parent.right
                    anchors.rightMargin: 6
                    anchors.verticalCenter: parent.verticalCenter
                    opacity: hover.hovered ? 1 : 0
                    text: "close"
                    color: delMa.containsMouse ? Theme.accent : Theme.dim
                    font.family: "Material Symbols Rounded"
                    font.pixelSize: root.fs + 3
                    MouseArea {
                        id: delMa
                        anchors.fill: parent
                        anchors.margins: -4
                        enabled: hover.hovered
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.removed(root.todos.remove(row.modelData.id))
                    }
                }
            }
        }

        Item {
            id: footer
            width: parent.width
            height: root.fs * 1.6
            property bool armed: false
            Timer { id: disarm; interval: 2500; onTriggered: footer.armed = false }
            Text {
                anchors.left: parent.left
                anchors.right: clearLabel.visible ? clearLabel.left : parent.right
                anchors.rightMargin: 8
                anchors.verticalCenter: parent.verticalCenter
                elide: Text.ElideRight
                text: root.undoHint ? "Ctrl+Z to undo"
                    : root.selectedIndex >= 0 ? "Enter tick, Ctrl+E edit, Ctrl+D delete"
                    : "Up and Down to select, F1 for keys"
                color: Theme.faint
                font.family: Theme.font
                font.pixelSize: root.fs - 2
            }
            Text {
                id: clearLabel
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                visible: (root.todos ? root.todos.doneCount : 0) > 0
                text: footer.armed ? "Again to clear" : "Clear done (" + (root.todos ? root.todos.doneCount : 0) + ")"
                color: clearMa.containsMouse || footer.armed ? Theme.accent : Theme.dim
                font.family: Theme.font
                font.pixelSize: root.fs - 2
                MouseArea {
                    id: clearMa
                    anchors.fill: parent
                    anchors.margins: -4
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.clearDone()
                }
            }
        }
    }
}
