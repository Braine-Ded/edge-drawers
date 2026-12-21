pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io
import "leader.js" as Leader
import "tasks.js" as Tasks

// Tasks: an array of { id, text, done, created } in
// $XDG_STATE_HOME/ryoku/plugins/edge-drawers/todos.json (R8). Watched, so every
// instance and view sees the same list. Nothing is written until the file has
// been read, and a damaged file is copied aside before it is replaced.
Item {
    id: svc

    // only the leading service instance repairs a damaged file
    property bool lead: true

    readonly property string dir: (Quickshell.env("XDG_STATE_HOME") || (Quickshell.env("HOME") + "/.local/state")) + "/ryoku/plugins/edge-drawers"
    readonly property string filePath: svc.dir + "/todos.json"
    property bool ready: false
    property bool writable: false
    property bool damaged: false
    property bool rechecked: false

    property var items: []
    readonly property int openCount: svc.items.filter(t => !t.done).length
    readonly property int doneCount: svc.items.length - svc.openCount

    // a problem to show above the list; kept across service rebuilds
    property string notice: Leader.state.notice
    onNoticeChanged: Leader.state.notice = svc.notice
    function dismissNotice() { svc.notice = ""; }

    // every edit returns whether it was saved, so a view can keep unsaved text
    function _commit(next) {
        if (!svc.writable) return false;
        svc.items = next;
        store.setText(JSON.stringify(next, null, 2));
        return true;
    }
    function _id() {
        return Date.now().toString(36) + Math.floor(Math.random() * 1e6).toString(36);
    }
    function add(text) {
        const t = String(text || "").trim();
        if (t.length === 0) return false;
        return svc._commit([{ id: svc._id(), text: t, done: false, created: Date.now() }].concat(svc.items));
    }
    function toggle(id) {
        return svc._commit(svc.items.map(t => t.id === id ? Object.assign({}, t, { done: !t.done }) : t));
    }
    function rename(id, text) {
        const t = String(text || "").trim();
        if (t.length === 0) return svc.remove(id);
        return svc._commit(svc.items.map(e => e.id === id ? Object.assign({}, e, { text: t }) : e));
    }
    function remove(id) { return svc._take(t => t.id === id); }
    function clearDone() { return svc._take(t => t.done); }
    function _take(drop) {
        const r = Tasks.take(svc.items, drop);
        if (r.taken.length === 0 || !svc._commit(r.kept)) return false;
        Leader.state.undo = Leader.state.undo.concat([r.taken]).slice(-20);
        return true;
    }
    // brings back the last delete or clear
    function undo() {
        const stack = Leader.state.undo;
        if (stack.length === 0 || !svc._commit(Tasks.putBack(svc.items, stack[stack.length - 1]))) return false;
        Leader.state.undo = stack.slice(0, -1);
        return true;
    }

    function _loaded(raw) {
        const r = Tasks.parse(raw, svc._id);
        svc.damaged = r.damaged;
        svc.writable = !r.damaged;
        // keep the tasks already in memory if the file gives us nothing
        if (!r.unreadable) svc.items = r.items;
        if (r.damaged) svc._repair();
        else svc.rechecked = false;
    }
    // another program may be halfway through writing, so look twice first
    function _repair() {
        if (!svc.lead || !svc.damaged || backup.running) return;
        if (!svc.rechecked) { recheck.restart(); return; }
        svc.rechecked = false;
        backup.name = "todos.corrupt-" + Qt.formatDateTime(new Date(), "yyyy-MM-dd-HHmmss") + ".json";
        backup.command = ["cp", "--", svc.filePath, svc.dir + "/" + backup.name];
        backup.running = true;
    }
    onLeadChanged: svc._repair()
    Timer { id: recheck; interval: 500; onTriggered: { svc.rechecked = true; store.reload(); } }
    Process {
        id: backup
        property string name: ""
        onExited: code => {
            if (code !== 0) {
                svc.notice = "The task file is damaged and could not be backed up, so changes are not being saved: " + svc.filePath;
                return;
            }
            svc.damaged = false;
            svc.writable = true;
            svc._commit(svc.items);
            svc.notice = "The task file was damaged. The original is saved as " + svc.dir + "/" + backup.name;
        }
    }

    Process {
        command: ["mkdir", "-p", svc.dir]
        running: true
        onExited: svc.ready = true
    }
    FileView {
        id: store
        path: svc.ready ? svc.filePath : ""
        watchChanges: true
        atomicWrites: true
        printErrors: false
        onLoaded: svc._loaded(store.text())
        onLoadFailed: error => {
            if (!svc.ready) return;
            if (error === FileViewError.FileNotFound) { svc.items = []; svc.damaged = false; svc.writable = true; return; }
            svc.writable = false;
            svc.notice = "The task file can't be read, so changes are not being saved: " + svc.filePath;
        }
        onSaveFailed: svc.notice = "The last change could not be saved to " + svc.filePath
        onFileChanged: reload()
    }
}
