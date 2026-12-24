import QtQuick
// A disk in memory with NoteFiles' functions. `full` makes writes fail, `stuck`
// makes moves fail, `slow` holds them until finishMoves().
QtObject {
    id: fake
    property var disk: ({})
    property var dirs: []
    property var trashed: []
    property bool full: false
    property bool stuck: false
    property bool slow: false
    property var waiting: []
    property bool trashWorks: true
    property var watched: []
    signal changed(string path)
    signal draftFailed()
    function ensure(dirs, done) { const ok = !dirs.some(d => d.startsWith("/locked")); if (ok) fake.dirs = fake.dirs.concat(dirs); done(ok); }
    function exists(path) { return disk[path] !== undefined || dirs.indexOf(path) >= 0; }
    function read(path) { return disk[path] !== undefined ? { ok: true, text: disk[path] } : { ok: false, text: "" }; }
    function write(path, text) { if (full) return false; disk[path] = text; return true; }
    function writeLater(path, text) { if (!write(path, text)) draftFailed(); }
    function finish() {}
    function remove(path) { delete disk[path]; }
    function trash(paths, done) {
        if (trashWorks) for (const p of paths) { trashed.push([p, disk[p]]); delete disk[p]; }
        done(trashWorks);
    }
    function watch(paths) { watched = paths; }
    function move(from, to, done) {
        const go = () => {
            if (stuck || !exists(from) || exists(to)) { done(false); return; }
            const at = p => p === from ? to : p.startsWith(from + "/") ? to + p.slice(from.length) : p, next = {};
            for (const p in disk) next[at(p)] = disk[p];
            disk = next; dirs = dirs.map(at);
            changed(from);      // the watcher can be first to notice
            done(true);
        };
        if (slow) waiting.push(go); else go();
    }
    function finishMoves() { const w = waiting; waiting = []; for (const go of w) go(); }
    function rmdir(path, done) {
        const empty = !Object.keys(disk).concat(dirs).some(p => p.startsWith(path + "/"));
        if (empty) dirs = dirs.filter(d => d !== path);
        done(empty);
    }
    function list(dir, done, depth) {
        const base = dir.replace(/(.)\/$/, "$1") + "/", out = {};
        for (const p of Object.keys(disk).concat(dirs)) {
            if (!p.startsWith(base)) continue;
            const parts = p.slice(base.length).split("/");
            for (let n = 1; n <= Math.min(parts.length, depth || 1); n++) {
                const path = base + parts.slice(0, n).join("/"), file = disk[path];
                out[path] = { name: parts[n - 1], path: path, size: file === undefined ? 0 : file.length, modified: 1, isDir: file === undefined };
            }
        }
        done(Object.values(out));
    }
}
