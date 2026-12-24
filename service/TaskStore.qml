import QtQuick
import "leader.js" as Leader
import "list.js" as List
import "categories.js" as Categories

// Tasks: an array of { id, text, done, created, category } in todos.json, in the
// plugin's own folder (JsonFile.qml). One in no category has none of that name.
// Their categories (see categories.js) are { names, shown } in a file of their own.
Item {
    id: svc

    property alias lead: file.lead
    required property string dir

    property var items: []
    // those of the category shown, which is what the counts are about
    readonly property var shown: svc.items.filter(svc._here)
    function _here(t) { return svc.category === "" || t.category === svc.category; }
    readonly property int openCount: svc.shown.filter(t => !t.done).length
    readonly property int doneCount: svc.shown.length - svc.openCount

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
        return svc._commit([svc._put({ id: List.newId(), text: t, done: false, created: Date.now() }, svc.category)].concat(svc.items));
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
    function clearDone() { return svc._take(t => t.done && svc._here(t)); }
    function _take(drop) {
        const r = List.take(svc.items, drop);
        if (r.taken.length === 0 || !svc._commit(r.kept)) return false;
        Leader.state.undo = Leader.state.undo.concat([r.taken]).slice(-20);
        return true;
    }
    // brings back the last delete or clear, where it can be seen
    function undo() {
        const stack = Leader.state.undo;
        if (stack.length === 0) return false;
        const back = stack[stack.length - 1].map(e => svc.categories.indexOf(e.item.category) >= 0 ? e : Object.assign({}, e, { item: svc._put(e.item, "") }));
        if (!svc._commit(List.putBack(svc.items, back))) return false;
        Leader.state.undo = stack.slice(0, -1);
        if (!back.some(e => svc._here(e.item))) svc.showCategory("");
        return true;
    }

    // ── categories ──
    property var listed: ({ names: [], shown: "" })
    // one that tasks are in is there, whatever its file says
    readonly property var categories: Categories.ordered(svc.listed.names.concat(svc.items.map(t => t.category || ""))
        .filter((n, i, all) => n !== "" && all.indexOf(n) === i), svc.listed.names)
    readonly property string category: svc.categories.indexOf(svc.listed.shown) >= 0 ? svc.listed.shown : ""
    JsonFile {
        id: names
        lead: file.lead
        dir: svc.dir
        name: "todo-categories"
        what: "list of task categories"
        value: svc.listed
        read: text => {
            let d = null;
            try { d = text.trim() === "" ? {} : JSON.parse(text); } catch (e) {}
            const list = d && Array.isArray(d.names) ? d.names : [];
            const good = list.filter(n => typeof n === "string" && Categories.problem(n, [], "") === "");
            if (d) svc.listed = { names: good, shown: String(d.shown || "") };
            return { damaged: !d || good.length !== list.length };
        }
        onProblem: text => svc.notice = text
    }
    function _list(names_, shown) {
        const next = { names: names_, shown: shown };
        if (!names.save(next)) return false;
        svc.listed = next;
        return true;
    }
    function _put(task, name) {
        const t = Object.assign({}, task);
        if (name === "") delete t.category; else t.category = name;
        return t;
    }
    // every task in one category to another
    function _refile(from, to) {
        return !svc.items.some(t => t.category === from) || svc._commit(svc.items.map(t => t.category === from ? svc._put(t, to) : t));
    }
    function place(id, name) { return svc._commit(svc.items.map(t => t.id === id ? svc._put(t, name) : t)); }
    function showCategory(name) { svc._list(svc.categories, name); }
    function orderCategories(list) { svc._list(list, svc.category); }
    function addCategory(typed, done) {
        const name = typed.trim(), wrong = Categories.problem(name, svc.categories, "");
        if (wrong !== "") return wrong;
        if (!svc._list(svc.categories.concat([name]), svc.category)) return "It could not be saved";
        if (done) done(name);
        return "";
    }
    // the tasks last: a category that lost its name still shows, by its tasks
    function renameCategory(name, typed) {
        const to = typed.trim(), wrong = Categories.problem(to, svc.categories, name);
        if (wrong !== "" || to === name) return wrong;
        const ok = svc._list(svc.categories.map(n => n === name ? to : n), svc.category === name ? to : svc.category);
        return ok && svc._refile(name, to) ? "" : "It could not be saved";
    }
    function dropCategory(name) {
        if (svc._refile(name, "")) svc._list(svc.categories.filter(n => n !== name), svc.category === name ? "" : svc.category);
    }
}
