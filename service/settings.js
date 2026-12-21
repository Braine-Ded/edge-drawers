.pragma library
// How settings combine. No I/O: Main.qml owns the stored copy and the writer.
//
// defaults: { org: { key: v }, drawers: { <id>: { key: v } } }
// stored:   pluginApi.pluginSettings. Organising settings are flat keys (they
//           are the ones Ryoku Settings > Add-ons shows); each drawer's own
//           settings are one object under the drawer's id.
// pending:  unsaved edits: "key" for organising settings, "<id>/key" for a
//           drawer's own.

// one value: the default's type wins, so a hand edit can't break the view
function _pick(def, v) {
    if (v === undefined || v === null) return def;
    if (typeof def === "number") return (v === "" || !isFinite(Number(v))) ? def : Number(v);
    return v;
}
function _merge(defs, stored, edits) {
    const out = {};
    for (const k in defs) {
        const v = k in edits ? edits[k] : (stored ? stored[k] : undefined);
        out[k] = _pick(defs[k], v);
    }
    return out;
}
function _edits(pending, id) {
    const out = {};
    const pre = id + "/";
    for (const k in pending)
        if (id === null ? k.indexOf("/") < 0 : k.indexOf(pre) === 0) out[id === null ? k : k.slice(pre.length)] = pending[k];
    return out;
}

// { org: {...}, <id>: {...} } with every known key filled
function resolve(defaults, stored, pending) {
    const out = { org: _merge(defaults.org, stored, _edits(pending, null)) };
    for (const id in defaults.drawers) {
        const s = stored[id] && typeof stored[id] === "object" ? stored[id] : {};
        out[id] = _merge(defaults.drawers[id], s, _edits(pending, id));
    }
    return out;
}

function _storedValue(stored, key) {
    const i = key.indexOf("/");
    if (i < 0) return stored[key];
    const obj = stored[key.slice(0, i)];
    return obj && typeof obj === "object" ? obj[key.slice(i + 1)] : undefined;
}
function _same(a, b) { return String(a) === String(b); }

// what to hand ryoku-plugins-place: changed organising keys, and each changed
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
