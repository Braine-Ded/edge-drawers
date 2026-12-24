pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import Ryoku.PluginKit.Singletons
import "notes.js" as Notes
import "look.js" as Look

// The notes drawer's page: tabs, and below them the note, the list of all
// notes, or the box that asks for a path (NotePath.qml). NoteStore holds the
// notes and decides what is saved when. The keys are in NotesBody.qml.
FocusScope {
    id: root

    required property var ctl
    required property var store
    property bool live: false

    readonly property var cfg: root.ctl.cfg
    readonly property real fs: root.cfg.fontSize
    readonly property real rowH: Math.round(root.fs * 2.5)
    readonly property bool busy: root.page !== "note"
    implicitHeight: 440
    readonly property real minHeight: 240
    readonly property real restHeight: root.implicitHeight
    readonly property real maxHeight: root.implicitHeight

    property string page: "note"         // note | list | path
    property bool reading: false         // the note as Markdown
    readonly property var note: root.store.note
    readonly property var editor: {
        void root.store.tabs.count;
        const at = root.store.indexOf(root.store.current);
        return at >= 0 && at < editors.count ? editors.itemAt(at) : null;
    }

    onLiveChanged: if (!root.live) { root.page = "note"; root.store.writeDrafts(); }
    onNoteChanged: Qt.callLater(root.refocus)
    // not from under the drawer's settings or help
    function refocus() { if (root.live && root.ctl.page === "main") root.focusInput(); }
    function focusInput() {
        if (root.page === "path") pathBox.take();
        else if (root.page === "list") listView.forceActiveFocus();
        else if (root.reading) reader.forceActiveFocus();
        else if (root.editor) root.editor.take();
        else root.forceActiveFocus();
    }
    function show(page) {
        root.page = page;
        if (page === "list") { root.store.refresh(); listView.currentIndex = 0; }
        Qt.callLater(root.refocus);
    }
    function askPath(placing) { pathBox.start(placing); root.show("path"); }
    function create() { root.reading = false; root.store.create(); root.show("note"); }
    function toggleReading() { root.reading = !root.reading; root.show("note"); }
    function toggleList() { root.show(root.page === "list" ? "note" : "list"); }
    function openEntry(entry) { if (entry && root.store.openEntry(entry)) root.show("note"); }

    // ── vim (Vim.qml) ──
    // what was last copied or deleted, and looked for, whichever the note
    readonly property var vimShared: ({ reg: "", line: false, found: null })
    readonly property var vim: root.editor ? root.editor.vim : null
    function toggleVim() {
        root.ctl.set("vim", !root.cfg.vim);
        root.store.say(root.cfg.vim ? "Vim keys are on" : "Vim keys are off");
        root.focusInput();
    }
    function vimCommand(line) {
        const s = root.store, set = /^set\s+escape=(.*)$/.exec(line);
        if (line === "") return;
        if (line === "w") s.save();
        else if (line === "q") s.closeTab(s.current);
        else if (line === "wq") { if (s.save()) s.closeTab(s.current); }
        else if (set) {
            const problem = Notes.escapeProblem(set[1]);
            if (problem === "") root.ctl.set("vimEscape", set[1]);
            s.say(problem || (set[1] || "Only Escape") + " leaves insert mode");
        }
        else s.say("There is no :" + line);
    }

    function handleKey(event) {
        const mods = event.modifiers & (Qt.ControlModifier | Qt.ShiftModifier | Qt.AltModifier);
        const ctrl = mods === Qt.ControlModifier, both = mods === (Qt.ControlModifier | Qt.ShiftModifier);
        const s = root.store, k = event.key;
        if (ctrl && k === Qt.Key_S) s.save();
        else if (both && k === Qt.Key_S) root.askPath(true);
        else if (ctrl && k === Qt.Key_O) root.askPath(false);
        else if (ctrl && k === Qt.Key_N) root.create();
        else if (ctrl && k === Qt.Key_L) root.toggleList();
        else if (ctrl && k === Qt.Key_W) s.closeTab(s.current);
        else if (ctrl && k === Qt.Key_Tab) s.step(1);
        else if (both && (k === Qt.Key_Backtab || k === Qt.Key_Tab)) s.step(-1);
        else if (both && k === Qt.Key_D) s.remove();
        else if (ctrl && k === Qt.Key_R) root.toggleReading();
        else if (ctrl && k === Qt.Key_Z && s.deleted) s.undoDelete();
        else if (k === Qt.Key_Escape && root.page !== "note") root.show("note");
        else return;
        event.accepted = true;
    }
    Keys.onPressed: event => root.handleKey(event)

    DrawerHeader {
        id: header
        ctl: root.ctl
        title: "Notes"
        IconButton { fs: root.fs; text: "add"; onClicked: root.create() }
        IconButton { fs: root.fs; text: "menu_book"; on: root.reading; onClicked: root.toggleReading() }
        IconButton { fs: root.fs; text: "list"; on: root.page === "list"; onClicked: root.toggleList() }
    }

    // ── tabs ──
    ListView {
        id: tabRow
        anchors.top: header.bottom
        anchors.topMargin: 6
        width: parent.width
        height: root.rowH
        orientation: ListView.Horizontal
        clip: true
        spacing: 4
        boundsBehavior: Flickable.StopAtBounds
        model: root.store.tabs
        currentIndex: (void root.store.tabs.count, root.store.indexOf(root.store.current))
        highlightMoveDuration: 120
        delegate: Item {
            id: tab
            required property string uid
            readonly property var note: root.store.byUid(tab.uid)
            readonly property bool here: tab.uid === root.store.current
            objectName: "tab-" + tab.uid
            width: Math.min(150, name.implicitWidth + 34)
            height: tabRow.height
            HoverHandler { id: tabHover }
            RowPlate { cfg: root.cfg; selected: tab.here; hovered: tabHover.hovered }
            PlainLabel {
                id: name
                anchors.left: parent.left
                anchors.leftMargin: 10
                anchors.right: end.left
                anchors.rightMargin: 2
                anchors.verticalCenter: parent.verticalCenter
                cfg: root.cfg
                fs: root.fs - 1
                text: tab.note ? root.store.titleOf(tab.note) : ""
                color: tab.here ? Theme.bright : Theme.dim
            }
            MouseArea {
                anchors.fill: parent
                acceptedButtons: Qt.LeftButton | Qt.MiddleButton
                onClicked: mouse => {
                    if (mouse.button === Qt.MiddleButton) root.store.closeTab(tab.uid);
                    else { root.store.show(tab.uid); root.show("note"); }
                }
            }
            // a dot while unsaved, a cross under the pointer
            Item {
                id: end
                anchors.right: parent.right
                anchors.rightMargin: 6
                anchors.verticalCenter: parent.verticalCenter
                width: 14
                height: 14
                Rectangle {
                    objectName: "unsaved"
                    anchors.centerIn: parent
                    visible: !tabHover.hovered && tab.note !== null && tab.note.unsaved
                    width: 6
                    height: 6
                    radius: Math.min(3, Look.of(root.cfg.stripStyle).inner)
                    color: Theme.accent
                }
                IconButton { anchors.centerIn: parent; visible: tabHover.hovered; fs: root.fs - 4; text: "close"; onClicked: root.store.closeTab(tab.uid) }
            }
        }
    }
    Rectangle { id: rule; anchors.top: tabRow.bottom; anchors.topMargin: 6; width: parent.width; height: 1; color: Theme.hair }

    Item {
        id: middle
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: rule.bottom
        anchors.topMargin: 8
        anchors.bottom: footer.top
        anchors.bottomMargin: 6

        Repeater {
            id: editors
            model: root.store.tabs
            NoteEditor {
                anchors.fill: parent
                visible: root.page === "note" && !root.reading && uid === root.store.current
                store: root.store
                cfg: root.cfg
                vimShared: root.vimShared
                onCommand: line => root.vimCommand(line)
                onKey: event => root.handleKey(event)
            }
        }

        // ── reading ──
        Flickable {
            id: reader
            anchors.fill: parent
            visible: root.page === "note" && root.reading
            contentHeight: rendered.implicitHeight
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            ScrollBar.vertical: ScrollBar { policy: reader.contentHeight > reader.height ? ScrollBar.AsNeeded : ScrollBar.AlwaysOff }
            function scroll(by) { reader.contentY = Math.max(0, Math.min(reader.contentHeight - reader.height, reader.contentY + by)); }
            Keys.onPressed: event => {
                if (event.key === Qt.Key_Down) reader.scroll(40);
                else if (event.key === Qt.Key_Up) reader.scroll(-40);
                else if (event.key === Qt.Key_PageDown || event.key === Qt.Key_Space) reader.scroll(reader.height * 0.9);
                else if (event.key === Qt.Key_PageUp) reader.scroll(-reader.height * 0.9);
                else return;
                event.accepted = true;
            }
            Text {
                id: rendered
                objectName: "rendered"
                width: reader.width - 8
                textFormat: Text.MarkdownText
                wrapMode: Notes.solid(rendered.text) ? Text.WordWrap : Text.Wrap
                text: reader.visible && root.note ? Notes.readable(root.note.text) : ""
                color: Theme.bright
                linkColor: Theme.accent
                font.family: Look.font(root.cfg.stripStyle, Theme.font)
                font.pixelSize: root.fs
                onLinkActivated: link => { if (/^(https?|mailto):/i.test(link)) Qt.openUrlExternally(link); }
                HoverHandler { cursorShape: rendered.hoveredLink ? Qt.PointingHandCursor : Qt.ArrowCursor }
            }
        }

        // ── all notes ──
        ListView {
            id: listView
            objectName: "notes"
            anchors.fill: parent
            visible: root.page === "list"
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            model: root.store.entries
            readonly property var current: root.store.entries[listView.currentIndex]
            Keys.onPressed: event => {
                const both = event.modifiers === (Qt.ControlModifier | Qt.ShiftModifier);
                if (event.key === Qt.Key_Down) listView.incrementCurrentIndex();
                else if (event.key === Qt.Key_Up) listView.decrementCurrentIndex();
                else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) root.openEntry(listView.current);
                else if (event.key === Qt.Key_Delete || (both && event.key === Qt.Key_D)) root.store.removeEntry(listView.current);
                else return;
                event.accepted = true;
            }
            PlainLabel {
                anchors.centerIn: parent
                visible: root.store.entries.length === 0
                cfg: root.cfg
                text: "No notes yet"
                color: Theme.faint
            }
            delegate: Item {
                id: row
                required property var modelData
                required property int index
                readonly property bool selected: row.index === listView.currentIndex
                width: listView.width
                height: root.rowH
                HoverHandler { id: hover }
                RowPlate { cfg: root.cfg; hovered: hover.hovered; selected: row.selected }
                PlainLabel {
                    anchors.left: parent.left
                    anchors.leftMargin: 8
                    anchors.right: where.left
                    anchors.rightMargin: 8
                    anchors.verticalCenter: parent.verticalCenter
                    cfg: root.cfg
                    text: row.modelData.title
                }
                PlainLabel {
                    id: where
                    anchors.right: bin.visible ? bin.left : parent.right
                    anchors.rightMargin: 8
                    anchors.verticalCenter: parent.verticalCenter
                    width: Math.min(implicitWidth, row.width * 0.5)
                    elide: Text.ElideLeft
                    cfg: root.cfg
                    fs: root.fs - 2
                    text: row.modelData.uid ? "unsaved"
                        : Notes.dirOf(row.modelData.path) !== root.store.folder ? root.store.short(Notes.dirOf(row.modelData.path))
                        : Qt.formatDate(new Date(row.modelData.touched), "d MMM")
                    color: row.modelData.uid ? Theme.accent : Theme.faint
                }
                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.openEntry(row.modelData) }
                IconButton {
                    id: bin
                    objectName: "delete-" + row.modelData.title
                    anchors.right: parent.right
                    anchors.rightMargin: 8
                    anchors.verticalCenter: parent.verticalCenter
                    visible: hover.hovered || row.selected
                    fs: root.fs - 2
                    text: "delete"
                    onClicked: root.store.removeEntry(row.modelData)
                }
            }
        }

        NotePath {
            id: pathBox
            objectName: "path-box"
            anchors.fill: parent
            visible: root.page === "path"
            store: root.store
            cfg: root.cfg
            onDone: root.show("note")
            onKey: event => root.handleKey(event)
        }
    }

    // ── what just happened, or where the note is ──
    Item {
        id: footer
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        height: root.fs * 1.6
        readonly property bool writing: root.page === "note" && !root.reading
        Timer { id: fade; interval: 6000; onTriggered: root.store.say("") }
        Connections {
            target: root.store
            function onMessageChanged() { if (root.store.message) fade.restart(); }
        }
        component Hint: PlainLabel { anchors.verticalCenter: parent.verticalCenter; cfg: root.cfg; fs: root.fs - 2; color: Theme.faint }
        component Press: Hint {
            id: press
            property bool on: false
            signal clicked()
            color: press.on || area.containsMouse ? Theme.accent : Theme.dim
            MouseArea { id: area; anchors.fill: parent; anchors.margins: -4; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: press.clicked() }
        }
        Hint {
            id: mode
            objectName: "mode"
            anchors.left: parent.left
            visible: footer.writing && root.cfg.vim && root.vim !== null
            width: visible ? implicitWidth : 0
            text: !root.vim ? "" : root.vim.mode === "command" ? ":" + root.vim.line + "\u2581"
                : ({ insert: "INSERT", normal: "NORMAL", visual: "VISUAL", lines: "VISUAL LINE" })[root.vim.mode] + (root.vim.pending ? "  " + root.vim.pending : "")
            color: Theme.accent
        }
        Hint {
            objectName: "footer"
            anchors.left: mode.right
            anchors.leftMargin: mode.visible ? 8 : 0
            anchors.right: actions.left
            anchors.rightMargin: 8
            readonly property string where: !root.note ? "" : root.note.path ? root.store.short(root.note.path)
                : root.note.unsaved ? "Not saved yet" : "Ctrl+L lists your notes, F1 for keys"
            text: root.store.message || (root.page === "path" ? "Tab completes, Enter " + (pathBox.placing ? "saves" : "opens")
                : root.page === "list" ? "Enter opens, Delete deletes" : where)
            elide: root.store.message ? Text.ElideRight : Text.ElideMiddle
            color: root.store.message ? Theme.bright : Theme.faint
        }
        Row {
            id: actions
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            spacing: 12
            Press {
                visible: footer.writing && root.note !== null && root.note.unsaved && root.note.path !== "" && !root.note.lost
                text: "Revert"
                onClicked: root.store.revert()
            }
            Press { objectName: "vim"; visible: footer.writing; text: "Vim"; on: root.cfg.vim; onClicked: root.toggleVim() }
        }
    }
}
