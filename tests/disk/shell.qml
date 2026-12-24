import QtQuick
import Quickshell
import "service"

// NoteStore on a real disk, driven by tests/run-disk.
ShellRoot {
    id: r
    readonly property string dir: Quickshell.env("DIR")
    readonly property string act: Quickshell.env("ACT")
    function out(k, v) { console.log("OUT " + k + "=" + JSON.stringify(v)); }
    property int n: 0
    property int built: 0
    property var store
    property var files
    // as in Main.qml: side by side, and gone together
    Loader {
        id: service
        sourceComponent: Component {
            Item {
                id: both
                NoteFiles { id: files }
                NoteStore {
                    id: store
                    files: files
                    home: r.dir
                    stateDir: r.dir + "/state"
                    onReadyChanged: { r.store = store; r.files = files; if (r.built++ === 0) r[r.act](); else r.rebuilt(); }
                }
            }
        }
    }
    function rebuild() { type("Half a tho\n" + "x".repeat(3000000)); service.active = false; service.active = true; }
    function rebuilt() { out("kept", store.note.text.length === 3000011); Qt.quit(); }
    function type(t) { store.edit(store.current, t); }
    Timer { id: typing; interval: 20; repeat: true; onTriggered: { r.n++; r.type("Note " + r.n + "\n" + "x".repeat(200000) + "\nend " + r.n); } }
    Timer { id: next; property var then; onTriggered: then() }
    function after(ms, f) { next.then = f; next.interval = ms; next.restart(); }

    function endless() { typing.start(); }
    function show() {
        const t = store.note.text.split("\n");
        out("whole", t.length === 3 && t[0].slice(5) === t[2].slice(4) && t[1].length === 200000);
        out("unsaved", store.note.unsaved);
        Qt.quit();
    }
    function life() {
        type("Café plan\nline");
        out("saved", store.save()); out("path", store.note.path); out("unsaved", store.note.unsaved);
        const p = store.note.path;
        out("missing", files.exists(r.dir + "/none.md")); out("there", files.exists(p));
        Quickshell.execDetached(["sh", "-c", 'printf "from another app" > "$1"', "sh", p]);
        after(700, () => {
            out("followed", store.note.text);
            store.refresh();
            after(400, () => {
                out("listed", store.entries.map(e => e.title));
                type("newer"); store.remove();
                after(900, () => {
                    out("trashed", !files.exists(p) && store.deleted !== null);
                    store.undoDelete();
                    out("back", [files.read(p).text, store.note.text]);
                    after(400, () => Qt.quit());
                });
            });
        });
    }
    // each step, once what it started is over
    function steps(list) { const f = list.shift(); if (f) { f(); after(500, () => steps(list)); } else Qt.quit(); }
    function here() { return { uid: store.note.uid, path: store.note.path }; }
    function folders() {
        const root = r.dir + "/state/notes";
        steps([
            () => { type("-n odd"); store.save(); type("-n odd, unsaved"); out("problem", store.addCategory("Büro $(x) 'q'")); },
            () => store.place(here(), "Büro $(x) 'q'"),
            () => { out("placed", [store.note.path.slice(root.length), files.read(store.note.path).text, store.note.text, store.note.lost]); store.renameNote(here(), "-rf"); },
            () => { out("renamed", [store.note.path.slice(root.length), files.read(store.note.path).text, store.note.lost]); files.write(root + "/-rf.md", "another"); store.renameCategory("Büro $(x) 'q'", "Work"); },
            () => { out("category", [store.categories, store.note.path.slice(root.length), store.note.lost, store.note.unsaved]); files.write(root + "/Work/photo.png", "p"); store.dropCategory("Work"); },
            () => { out("stays", [store.categories, store.message, files.read(root + "/Work/photo.png").text, files.read(root + "/-rf 2.md").text, files.read(root + "/-rf.md").text]); files.remove(root + "/Work/photo.png"); },
            () => store.dropCategory("Work"),
            () => { out("gone", [store.categories, files.exists(root + "/Work")]); files.move(root + "/-rf 2.md", root + "/-rf.md", ok => out("over", ok)); },
            () => { out("whole", [files.read(root + "/-rf 2.md").text, files.read(root + "/-rf.md").text]); store.save(); out("saved", files.read(store.note.path).text); }
        ]);
    }
    function locked() { type("x"); out("locked", store.saveTo("/proc/x.md")); out("text", store.note.text); Qt.quit(); }
    function full() {
        type("small"); out("small", store.save());
        type("y".repeat(3000000)); out("big", store.save());
        out("file", files.read(store.note.path).text); out("unsaved", store.note.unsaved);
        after(900, () => { out("message", store.message); Qt.quit(); });
    }
}
