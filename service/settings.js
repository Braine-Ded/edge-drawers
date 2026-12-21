.pragma library
// How settings combine. No I/O: Main.qml owns the stored copy and the writer.
//
// defaults: { layout: {...}, drawers: { <id>: { key: v } } }
// stored:   pluginApi.pluginSettings: the layout whole under "layout" (see
//           layout.js), and each drawer's own settings as one object under
//           its id
// pending:  unsaved edits: "layout" for the whole layout, "<id>/key" for one
//           of a drawer's settings

// one value: the default's type wins, so a hand edit can't break the view
function _pick(def, v) {
    if (v === undefined || v === null) return def;
    if (typeof def === "number") return (v === "" || !isFinite(Number(v))) ? def : Number(v);
    if (typeof def === "object") return typeof v === "object" ? v : def;
    return v;
}

// { layout, <id>: {...} } with every known key filled
function resolve(defaults, stored, pending) {
    const out = { layout: _pick(defaults.layout, "layout" in pending ? pending.layout : stored.layout) };
    for (const id in defaults.drawers) {
        const s = stored[id] && typeof stored[id] === "object" ? stored[id] : {};
        const pre = id + "/";
        const cfg = {};
        for (const k in defaults.drawers[id]) {
            const v = (pre + k) in pending ? pending[pre + k] : s[k];
            cfg[k] = _pick(defaults.drawers[id][k], v);
        }
        out[id] = cfg;
    }
    return out;
}

function _storedValue(stored, key) {
    const i = key.indexOf("/");
    if (i < 0) return stored[key];
    const obj = stored[key.slice(0, i)];
    return obj && typeof obj === "object" ? obj[key.slice(i + 1)] : undefined;
}
function _same(a, b) {
    return typeof a === "object" || typeof b === "object" ? JSON.stringify(a) === JSON.stringify(b) : String(a) === String(b);
}

// what to hand ryoku-plugins-place: the layout if it changed, and each changed
// drawer's whole object (the writer replaces it, so it carries the rest along)
function changes(stored, pending) {
    const out = {};
    for (const k in pending) {
        if (_same(_storedValue(stored, k), pending[k])) continue;
        const i = k.indexOf("/");
        if (i < 0) { out[k] = pending[k]; continue; }
        const id = k.slice(0, i);
        if (!out[id]) out[id] = Object.assign({}, stored[id] && typeof stored[id] === "object" ? stored[id] : {});
        out[id][k.slice(i + 1)] = pending[k];
    }
    return out;
}

// the edits the stored copy does not carry yet
function settle(stored, pending) {
    const out = {};
    for (const k in pending)
        if (!_same(_storedValue(stored, k), pending[k])) out[k] = pending[k];
    return out;
}
