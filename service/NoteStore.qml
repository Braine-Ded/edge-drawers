pragma ComponentBehavior: Bound
import QtQuick
import "notes.js" as Notes

// The notes, their tabs, and what is saved when.
//
// Typing never touches a note's file. It goes to a draft, half a second after
// the last key and at least every two seconds; save() writes the file, and only
// then is the draft dropped. A draft is read back when the drawers start, so a
// crash costs two seconds of typing.
//
// `files` does the reading and writing: NoteFiles, or a stand-in in the tests.
Item {
    id: store

    property bool on: true              // nothing is read or made until it is
    required property var files
    required property string home       // the user's home folder
    required property string stateDir
    property string chosen: ""          // the user's folder for new notes, if any
    readonly property string folder: store.chosen === "" ? store.stateDir + "/notes" : Notes.folder(store.chosen, store.home)
    readonly property string draftDir: store.stateDir + "/drafts"
    readonly property string stateFile: store.stateDir + "/notes.json"

    property bool ready: false
    property var notes: []               // every note that is open or unsaved
    readonly property ListModel tabs: ListModel {}   // { uid }, in order
    property string current: ""
    readonly property var note: store.byUid(store.current)
    property var outside: []             // notes kept in other folders
    property var entries: []             // the list of all notes
    property string message: ""
    property var deleted: null           // the last note deleted, for undoDelete

    function byUid(uid) { return store.notes.find(n => n.uid === uid) || null; }
    function say(text) { store.message = text; }
    function short(path) { return Notes.shorten(path, store.home); }
    function titleOf(note) { return Notes.title(note.text) || (note.path ? Notes.stemOf(note.path) : "New note"); }

    Component { id: noteType; Note {} }
    property int made: 0
    function make(props) {
        const n = noteType.createObject(store, Object.assign({ uid: Date.now().toString(36) + "-" + (store.made++) }, props));
        store.notes = store.notes.concat([n]);
        return n;
    }
    function drop(note) {
        store.notes = store.notes.filter(n => n !== note);
        note.destroy();
    }

    // ── files ──
    function sumOf(raw) { return Qt.md5(raw).toString(); }
    // take a file's text as the saved version
    function adopt(note, raw) {
        note.crlf = raw.indexOf("\r\n") >= 0;
        note.base = raw.replace(/\r\n/g, "\n");
        note.sum = store.sumOf(raw);
        note.lost = false;
    }
    function raw(note) { return note.crlf ? note.text.replace(/\n/g, "\r\n") : note.text; }
    function draftOf(note) { return store.draftDir + "/" + note.uid + ".json"; }

    // ── drafts ──
    property var due: []                 // uids with typing not yet in a draft
    Timer { id: pause; interval: 500; onTriggered: store.writeDrafts() }
    Timer { id: longest; interval: 2000; onTriggered: store.writeDrafts() }
    function edit(uid, text) {
        const n = store.byUid(uid);
        if (!n || n.text === text) return;
        n.text = text;
        n.touched = Date.now();
        if (store.due.indexOf(uid) < 0) store.due = store.due.concat([uid]);
        pause.restart();
        if (!longest.running) longest.start();
    }
    // a rebuilt service (Main.qml) must find everything that was typed
    Component.onDestruction: if (store.ready) { store.writeDrafts(); store.files.finish(); }
    function writeDrafts() {
        pause.stop(); longest.stop();
        const due = store.due;
        store.due = [];
        for (const uid of due) {
            const n = store.byUid(uid);
            if (!n) continue;
            if (n.unsaved) store.files.writeLater(store.draftOf(n), JSON.stringify({ path: n.path, sum: n.sum, crlf: n.crlf, touched: n.touched, text: n.text }));
            else store.files.remove(store.draftOf(n));
        }
    }
    function dropDraft(note) {
        store.due = store.due.filter(u => u !== note.uid);
        store.files.remove(store.draftOf(note));
    }
    Connections {
        target: store.files
        function onDraftFailed() { store.say("This text could not be backed up. Is the disk full?"); }
        function onChanged(path) { store.changedOutside(path); }
    }

    // ── starting ──
    property bool started: false
    Component.onCompleted: store.start()
    onOnChanged: store.start()
    function start() {
        if (!store.on || store.started) return;
        store.started = true;
        store.files.ensure([store.stateDir, store.folder, store.draftDir], () =>
            store.files.list(store.draftDir, found => store.restore(found)));
    }
    function parse(text) { try { return JSON.parse(text); } catch (e) { return null; } }
    function restore(found) {
        for (const f of found.filter(f => f.name.endsWith(".json"))) {
            const read = store.files.read(f.path), d = read.ok ? store.parse(read.text) : null;
            if (!d || typeof d.text !== "string") continue;
            const n = store.make({ uid: f.name.slice(0, -5), path: d.path || "", touched: d.touched || 0 });
            const file = n.path ? store.files.read(n.path) : { ok: false };
            if (file.ok) store.adopt(n, file.text);
            else if (n.path) n.lost = true;
            n.text = d.text;
            n.sum = d.sum || "";     // what it was written against, to notice a change since
            n.crlf = !!d.crlf;
            // saved, but stopped before the draft was dropped
            if (!n.unsaved) { store.dropDraft(n); store.drop(n); }
        }
        const read = store.files.read(store.stateFile), s = (read.ok && store.parse(read.text)) || {};
        store.outside = (s.outside || []).filter(p => typeof p === "string");
        for (const t of s.tabs || []) {
            const n = store.byUid(t.uid) || (t.path ? store.load(t.path) : null);
            if (n) store.tabs.append({ uid: n.uid });
        }
        if (store.tabs.count === 0) store.addTab(store.notes[0] || store.make({}));
        const at = Math.min(Math.max(0, s.current || 0), store.tabs.count - 1);
        store.current = store.tabs.get(at).uid;
        store.used = s.folder || store.folder;
        store.ready = true;
        store.follow();
        store.remember();
    }
    // the open tabs and where notes are, for next time
    function remember() {
        if (!store.ready) return;
        const tabs = [];
        for (let i = 0; i < store.tabs.count; i++) {
            const n = store.byUid(store.tabs.get(i).uid);
            tabs.push({ uid: n.uid, path: n.path });
        }
        store.files.watch(store.notes.map(n => n.path).filter(p => p));
        store.files.writeLater(store.stateFile, JSON.stringify({ tabs: tabs, current: store.indexOf(store.current), outside: store.outside, folder: store.used }));
    }

    // When another folder is chosen, the notes in the old one stay there, and
    // in the list.
    property string used: ""             // the folder when last looked at
    onFolderChanged: if (store.ready) store.follow()
    function follow() {
        const old = store.used, now = store.folder;
        if (old === now) return;
        store.used = now;
        store.files.ensure([now], ok => { if (!ok) store.say("Could not use the folder " + store.short(now)); });
        store.files.list(old, found => {
            const kept = found.filter(f => !f.isDir && Notes.isNote(f.name)).map(f => f.path);
            store.outside = store.outside.concat(kept).filter((p, i, all) => Notes.dirOf(p) !== store.folder && all.indexOf(p) === i);
            store.remember();
            store.refresh();
        });
    }

    // ── tabs ──
    function indexOf(uid) {
        for (let i = 0; i < store.tabs.count; i++) if (store.tabs.get(i).uid === uid) return i;
        return -1;
    }
    function addTab(note) {
        if (store.indexOf(note.uid) < 0) store.tabs.append({ uid: note.uid });
        store.show(note.uid);
    }
    function show(uid) { store.current = uid; store.remember(); }
    function step(by) {
        const n = store.tabs.count;
        store.show(store.tabs.get((store.indexOf(store.current) + by + n) % n).uid);
    }
    function blank(note) { return note && !note.path && note.text === ""; }
    function create() {
        store.say("");
        if (!store.blank(store.note)) store.addTab(store.make({ touched: Date.now() }));
    }
    // an unsaved note stays, with its draft
    function closeTab(uid) {
        const at = store.indexOf(uid), n = store.byUid(uid);
        if (at < 0) return;
        store.writeDrafts();
        if (store.tabs.count === 1) store.tabs.append({ uid: store.make({}).uid });
        if (store.current === uid) store.current = store.tabs.get(at + 1 < store.tabs.count ? at + 1 : at - 1).uid;
        store.tabs.remove(at);
        if (!n.unsaved) store.drop(n);
        store.remember();
    }

    // ── opening ──
    // a note from its file, or null with a message
    function load(path) {
        const have = store.notes.find(n => n.path === path);
        if (have) return have;
        const read = store.files.read(path);
        if (!read.ok) { store.say("Could not open " + store.short(path)); return null; }
        if (/[\0\ufffd]/.test(read.text)) { store.say("Not a text file: " + store.short(path)); return null; }
        const n = store.make({ path: path });
        store.adopt(n, read.text);
        n.text = n.base;
        return n;
    }
    function open(path) {
        store.say("");
        const n = store.load(path);
        if (!n) { store.outside = store.outside.filter(p => p !== path); return false; }
        const was = store.note;
        store.noteOutside(path);
        store.addTab(n);
        if (store.blank(was) && was !== n) store.closeTab(was.uid);
        return true;
    }
    // a large file is opened the second time it is asked for
    property string confirmed: ""
    function sure(path, size) {
        if (size <= Notes.LARGE || store.confirmed === path) return true;
        store.confirmed = path;
        store.say(Notes.size(size) + " is large, so typing may lag. Enter again to open it");
        return false;
    }
    function noteOutside(path) {
        if (Notes.dirOf(path) !== store.folder && store.outside.indexOf(path) < 0) store.outside = store.outside.concat([path]);
    }
    // the list: unsaved ones first, then the newest
    function refresh() {
        store.files.list(store.folder, found => {
            const rows = found.filter(f => !f.isDir && Notes.isNote(f.name)).map(f => ({ path: f.path, title: Notes.stemOf(f.path), touched: f.modified, size: f.size }));
            for (const p of store.outside) if (!rows.some(r => r.path === p)) rows.push({ path: p, title: Notes.stemOf(p), touched: 0, size: 0 });
            for (const n of store.notes) {
                if (!n.unsaved) continue;
                const row = n.path ? rows.find(r => r.path === n.path) : null;
                if (row) row.uid = n.uid;
                else rows.push({ path: n.path, title: store.titleOf(n), touched: n.touched, size: 0, uid: n.uid });
            }
            store.entries = rows.sort((a, b) => (b.uid ? 1 : 0) - (a.uid ? 1 : 0) || b.touched - a.touched);
        });
    }
    function openEntry(e) {
        if (!e.uid) return store.sure(e.path, e.size) && store.open(e.path);
        store.say("");
        store.addTab(store.byUid(e.uid));
        return true;
    }

    // ── saving ──
    function taken(path) { return store.files.exists(path); }
    function put(note, path) {
        const raw = store.raw(note);
        if (!store.files.write(path, raw)) {
            store.say("Could not save to " + store.short(path) + ". Your text is kept as a draft.");
            // it may not be in one yet
            store.due = store.due.concat([note.uid]);
            store.writeDrafts();
            return false;
        }
        note.path = path;
        store.adopt(note, raw);
        store.dropDraft(note);
        store.noteOutside(path);
        store.remember();
        return true;
    }
    function save() {
        const n = store.note;
        if (!n || store.blank(n)) { store.say("Nothing to save yet"); return false; }
        if (!n.path) {
            const ok = store.put(n, Notes.freePath(store.folder, Notes.fileName(n.text), store.taken));
            if (ok) store.say("Saved as " + Notes.nameOf(n.path));
            return ok;
        }
        if (!n.unsaved) { store.say("Already saved"); return true; }
        const now = store.files.read(n.path);
        if (now.ok ? store.sumOf(now.text) !== n.sum : store.taken(n.path)) {
            const was = Notes.nameOf(n.path);
            const ok = store.put(n, Notes.freePath(Notes.dirOf(n.path), Notes.stemOf(n.path) + " (mine)", store.taken));
            if (ok) store.say(was + " was changed elsewhere, so yours is " + Notes.nameOf(n.path));
            return ok;
        }
        const ok = store.put(n, n.path);
        if (ok) store.say("Saved");
        return ok;
    }
    // Moves the note. The old file goes to the trash once the new one is written.
    function saveTo(typed) {
        const n = store.note;
        if (!n || store.blank(n)) { store.say("Nothing to save yet"); return false; }
        const t = Notes.target(typed, store.home, n.text);
        if (t.error) { store.say(t.error); return false; }
        if (t.path === n.path) return store.save();
        if (store.taken(t.path)) { store.say(Notes.nameOf(t.path) + " is already there"); return false; }
        const from = n.path, there = from ? store.files.read(from) : { ok: false };
        const changed = there.ok && store.sumOf(there.text) !== n.sum;
        if (!store.put(n, t.path)) return false;
        store.outside = store.outside.filter(p => p !== from);
        store.say("Moved to " + store.short(t.path));
        // one changed elsewhere holds text this note doesn't, so it stays
        if (there.ok && !changed) store.files.trash([from], ok => { if (!ok) store.say("Moved, but the old file is still there"); });
        store.remember();
        return true;
    }
    // back to the file as it is now
    function revert() {
        const n = store.note;
        if (!n || !n.path) return;
        const now = store.files.read(n.path);
        if (!now.ok) { store.say("Its file is gone"); return; }
        store.adopt(n, now.text);
        n.text = n.base;
        store.dropDraft(n);
        store.say("Back to the saved version");
    }
    function changedOutside(path) {
        const n = store.notes.find(n => n.path === path);
        if (!n) return;
        const now = store.files.read(path);
        if (!now.ok) {
            // its text is kept, so that it can be saved again
            if (store.taken(path) || n.lost) return;
            n.lost = true;
            n.sum = "";
            store.due = store.due.concat([n.uid]);
            store.writeDrafts();
        } else if (!n.unsaved && store.sumOf(now.text) !== n.sum) {
            store.adopt(n, now.text);
            n.text = n.base;
        }
    }

    // ── deleting ──
    // To the trash. Text that is in no file is put in one first, so that the
    // trash holds that too.
    function remove() { store.removeNote(store.note); }
    // one from the list, open or not
    function removeEntry(e) {
        if (!e) return;
        const n = e.uid ? store.byUid(e.uid) : store.notes.find(n => n.path === e.path);
        if (n) { store.removeNote(n); return; }
        // its text as it is now, for undoDelete
        const now = store.files.read(e.path);
        if (!now.ok) { store.say("Could not read " + store.short(e.path) + ", so it was not deleted"); return; }
        store.files.trash([e.path], ok => {
            if (!ok) { store.say("Could not move it to the trash"); return; }
            store.outside = store.outside.filter(p => p !== e.path);
            store.remember();
            store.gone({ path: e.path, lost: false, base: now.text, text: now.text.replace(/\r\n/g, "\n"), title: e.title, tab: false });
        });
    }
    function gone(what) {
        store.deleted = what;
        store.say("Deleted " + what.title + ". Ctrl+Z brings it back");
        store.refresh();
    }
    function removeNote(n) {
        if (!n) return;
        if (store.blank(n)) { store.closeTab(n.uid); return; }
        const paths = n.path && !n.lost ? [n.path] : [];
        if (n.unsaved) {
            const p = Notes.freePath(store.folder, Notes.fileName(n.text), store.taken);
            if (!store.files.write(p, store.raw(n))) { store.say("Could not delete it: the trash needs a copy first"); return; }
            paths.push(p);
        }
        const gone = { path: n.path, lost: n.lost, base: n.crlf ? n.base.replace(/\n/g, "\r\n") : n.base, text: n.text, title: store.titleOf(n), tab: store.indexOf(n.uid) >= 0 }, uid = n.uid;
        store.files.trash(paths, ok => {
            const m = store.byUid(uid);
            if (!ok) { store.say("Could not move it to the trash"); return; }
            if (!m) return;
            store.dropDraft(m);
            m.lost = false; m.base = m.text;     // nothing left to keep
            store.outside = store.outside.filter(p => p !== gone.path);
            if (gone.tab) store.closeTab(uid); else store.drop(m);
            store.remember();
            store.gone(gone);
        });
    }
    function undoDelete() {
        const d = store.deleted;
        if (!d) return false;
        const back = d.path && !d.lost && !store.taken(d.path) && store.files.write(d.path, d.base);
        const n = store.make({ path: back ? d.path : "", touched: Date.now() });
        if (back) { store.adopt(n, d.base); store.noteOutside(d.path); }
        n.text = d.text;
        if (n.unsaved) { store.due = store.due.concat([n.uid]); store.writeDrafts(); }
        store.deleted = null;
        if (d.tab) store.addTab(n);
        // it was not open, so only its file and any draft are needed
        else if (!n.unsaved) { store.drop(n); store.remember(); }
        store.refresh();
        store.say("Brought back");
        return true;
    }
}
