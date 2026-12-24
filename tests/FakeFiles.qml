import QtQuick
// A disk in memory with NoteFiles' functions. `full` makes writes fail.
QtObject {
    property var disk: ({})
    property var trashed: []
    property bool full: false
    property bool trashWorks: true
    property var watched: []
    signal changed(string path)
    signal draftFailed()
    function ensure(dirs, done) { done(!dirs.some(d => d.startsWith("/locked"))); }
    function exists(path) { return disk[path] !== undefined; }
    function read(path) { return exists(path) ? { ok: true, text: disk[path] } : { ok: false, text: "" }; }
    function write(path, text) { if (full) return false; disk[path] = text; return true; }
    function writeLater(path, text) { if (!write(path, text)) draftFailed(); }
    function finish() {}
    function remove(path) { delete disk[path]; }
    function trash(paths, done) {
        if (trashWorks) for (const p of paths) { trashed.push([p, disk[p]]); delete disk[p]; }
        done(trashWorks);
    }
    function watch(paths) { watched = paths; }
    function list(dir, done) {
        dir = dir.replace(/(.)\/$/, "$1");
        done(Object.keys(disk).filter(p => p.startsWith(dir + "/") && p.indexOf("/", dir.length + 1) < 0)
            .map(p => ({ name: p.slice(dir.length + 1), path: p, size: disk[p].length, modified: 1, isDir: false })));
    }
}
