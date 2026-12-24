import QtQuick
import "leader.js" as Leader
import "list.js" as List

// Tasks: an array of { id, text, done, created } in todos.json, in the plugin's
// own folder (JsonFile.qml).
Item {
    id: svc

    property alias lead: file.lead
    required property string dir

    property var items: []
    readonly property int openCount: svc.items.filter(t => !t.done).length
    readonly property int doneCount: svc.items.length - svc.openCount

    // a problem to show above the list; kept across service rebuilds
    property string notice: Leader.state.notice
    onNoticeChanged: Leader.state.notice = svc.notice
    function dismissNotice() { svc.notice = ""; }

    // unknown fields are kept, so a newer version's data survives
    function clean(t) { return Object.assign({}, t, { id: String(t.id || List.newId()), done: !!t.done, created: Number(t.created) || 0 }); }
    JsonFile {
        id: file
        dir: svc.dir
        name: "todos"
        what: "task file"
        value: svc.items
        read: text => {
            const r = List.parse(text, svc.clean);
            // keep the tasks already in memory if the file gives us nothing
            if (!r.unreadable) svc.items = r.items;
            return r;
        }
        onProblem: text => svc.notice = text
    }

    // every edit returns whether it was saved, so a view can keep unsaved text
    function _commit(next) {
        if (!file.save(next)) return false;
        svc.items = next;
        return true;
    }
    function add(text) {
        const t = String(text || "").trim();
        if (t.length === 0) return false;
        return svc._commit([{ id: List.newId(), text: t, done: false, created: Date.now() }].concat(svc.items));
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
        const r = List.take(svc.items, drop);
        if (r.taken.length === 0 || !svc._commit(r.kept)) return false;
        Leader.state.undo = Leader.state.undo.concat([r.taken]).slice(-20);
        return true;
    }
    // brings back the last delete or clear
    function undo() {
        const stack = Leader.state.undo;
        if (stack.length === 0 || !svc._commit(List.putBack(svc.items, stack[stack.length - 1]))) return false;
        Leader.state.undo = stack.slice(0, -1);
        return true;
    }
}
