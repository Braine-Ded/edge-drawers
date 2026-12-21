.pragma library
// Task list logic with no I/O, so it can be tested on its own.

// Reads the task file's text. `damaged` means something in it could not be kept,
// so the file must be backed up before anything is written over it.
function parse(raw, newId) {
    if (String(raw || "").trim() === "") return { items: [], damaged: false, unreadable: false };
    let data;
    try { data = JSON.parse(raw); } catch (e) { data = null; }
    if (!Array.isArray(data)) return { items: [], damaged: true, unreadable: true };
    const good = data.filter(t => t && typeof t === "object" && typeof t.text === "string");
    return {
        // unknown fields are kept, so a newer version's data survives
        items: good.map(t => Object.assign({}, t, {
            id: String(t.id || newId()), done: !!t.done, created: Number(t.created) || 0
        })),
        damaged: good.length !== data.length,
        unreadable: false
    };
}

// Splits out the tasks `drop` matches, remembering where each one was.
function take(items, drop) {
    const kept = [], taken = [];
    items.forEach((t, i) => { if (drop(t)) taken.push({ task: t, index: i }); else kept.push(t); });
    return { kept: kept, taken: taken };
}

// Puts taken tasks back where they were, or as near as the list now allows.
function putBack(items, taken) {
    const out = items.slice();
    for (const e of taken)
        if (!out.some(t => t.id === e.task.id)) out.splice(Math.min(e.index, out.length), 0, e.task);
    return out;
}

// The row to select after moving by `delta`; -1 is the text field above the list.
function step(index, delta, count) {
    if (index < 0 && delta < 0) return -1;
    return Math.max(-1, Math.min(index + delta, count - 1));
}
