.pragma library
// Ryoku loads one plugin service per monitor. Only one of them may draw the
// drawers and own the IPC target; this module is shared by every instance in
// the shell's engine, so it elects that one.
var owner = null;
// survives the service being rebuilt (Ryoku rebuilds plugin services when
// plugins.json changes): each drawer's open state, unsaved setting edits, the
// todo list's notice, what can be undone in the task and event lists, the
// hardware the system drawer found, and how often a drawer came to the front
var state = { drawers: {}, pending: {}, notice: "", undo: [], undoEvents: [], sysShape: null, turns: 0 };
function drawer(id) {
    if (!state.drawers[id]) state.drawers[id] = { mode: "", page: "main", openScreen: "" };
    return state.drawers[id];
}
function claim(o) {
    if (owner === null || owner === o) { owner = o; return true; }
    return false;
}
function release(o) {
    if (owner === o) owner = null;
}
