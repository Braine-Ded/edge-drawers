.pragma library
// Ryoku loads one plugin service per monitor. Only one of them may draw the
// drawer and own the IPC target; this module is shared by every instance in
// the shell's engine, so it elects that one.
var owner = null;
// survives the service being rebuilt (Ryoku rebuilds plugin services when
// plugins.json changes): the drawer's open state, unsaved setting edits, the list's
// notice and its undo history
var state = { mode: "", page: "list", openScreen: "", pending: {}, notice: "", undo: [] };
function claim(o) {
    if (owner === null || owner === o) { owner = o; return true; }
    return false;
}
function release(o) {
    if (owner === o) owner = null;
}
