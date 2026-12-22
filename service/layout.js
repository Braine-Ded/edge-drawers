.pragma library
// The edge layout (ADR-0004). No I/O: Main.qml holds the layout, Drawer.qml
// and ArrangeView.qml ask it where things go.
//
// layout: { top|right|bottom|left: { anchor, items, separators } }
//   anchor: "start" (top or left end) | "center" | "end" (bottom or right end)
//   items:  drawer ids, from the start of the edge to its end
//   separators:   the N+1 separators in px: before, between and after the drawers.
//           The stretching one(s) keep a value but it plays no part.
// A drawer is on at most one edge; on none, it is off.
//
// Edits return a new layout. `fit` bounds how far separators may grow:
//   { length: { <edge>: px }, sizes: { <edge>: { <id>: length } } }

var EDGES = ["top", "right", "bottom", "left"];
var ANCHORS = ["start", "center", "end"];
var JOIN_SEPARATOR = 8;    // before a drawer that joins an edge
var EDGE_SEPARATOR = 24;   // an edge's outer separators when nothing says otherwise

function _sum(a) { return a.reduce((x, y) => x + y, 0); }
function _copy(layout) { return JSON.parse(JSON.stringify(layout)); }
function _separator(v) { const n = Number(v); return isFinite(n) && n > 0 ? Math.round(n) : 0; }

// the separators that stretch, for an edge with n drawers
function stretching(anchor, n) {
    return anchor === "start" ? [n] : anchor === "center" ? [0, n] : [0];
}

function edgeOf(layout, id) {
    for (const e of EDGES) if (layout[e].items.indexOf(id) >= 0) return e;
    return "";
}

// a stored layout made whole: every edge, valid anchors and separators, each
// known drawer at most once, unknown ones gone (with the separator after them)
function normalize(stored, ids) {
    const seen = {};
    const out = {};
    for (const e of EDGES) {
        const s = stored && stored[e] && typeof stored[e] === "object" ? stored[e] : {};
        const raw = Array.isArray(s.items) ? s.items : [];
        const rawSeparators = Array.isArray(s.separators) && s.separators.length === raw.length + 1 ? s.separators : null;
        const items = [], separators = [rawSeparators ? _separator(rawSeparators[0]) : EDGE_SEPARATOR];
        raw.forEach((id, i) => {
            if (ids.indexOf(id) < 0 || seen[id]) return;
            seen[id] = true;
            items.push(id);
            separators.push(rawSeparators ? _separator(rawSeparators[i + 1]) : JOIN_SEPARATOR);
        });
        if (!rawSeparators && items.length > 0) separators[separators.length - 1] = EDGE_SEPARATOR;
        out[e] = { anchor: ANCHORS.indexOf(s.anchor) >= 0 ? s.anchor : "end", items: items, separators: separators };
    }
    return out;
}

// where each drawer on one edge goes: { <id>: { pos, len } }, pos measured
// from the start of the edge. sizes: each drawer's length, in item order.
// Too long to fit: the set separators shrink by the same share, then the
// drawers; nothing leaves the edge.
function segments(edge, sizes, length) {
    const st = stretching(edge.anchor, edge.items.length);
    let g = edge.separators.map((v, i) => st.indexOf(i) >= 0 ? 0 : v);
    let s = sizes.slice();
    const gs = _sum(g), ss = _sum(s);
    if (gs + ss > length) {
        const over = gs + ss - length;
        if (over <= gs) g = g.map(v => v * (gs - over) / gs);
        else { g = g.map(() => 0); s = s.map(v => v * length / ss); }
    }
    const free = length - _sum(g) - _sum(s);
    for (const i of st) g[i] += free / st.length;
    const out = {};
    let pos = 0;
    edge.items.forEach((id, i) => {
        pos += g[i];
        out[id] = { pos: pos, len: s[i] };
        pos += s[i];
    });
    return out;
}

// how much the set separators of `edge` may still grow. A drawer that grows
// later makes them shrink (segments), so no room is kept for that.
function _room(layout, edge, fit) {
    const e = layout[edge];
    const st = stretching(e.anchor, e.items.length);
    const set = _sum(e.separators.filter((v, i) => st.indexOf(i) < 0));
    const taken = _sum(e.items.map(id => fit.sizes[edge][id] || 0));
    return Math.max(0, fit.length[edge] - taken - set);
}

// move drawer `id` by `delta` px toward the end of its edge: the separators
// on either side trade, so nothing else moves. Beside the stretching one, the
// other alone changes.
function move(layout, id, delta, fit) {
    const edge = edgeOf(layout, id);
    if (!edge) return layout;
    const e = layout[edge];
    const i = e.items.indexOf(id);
    const st = stretching(e.anchor, e.items.length);
    const before = st.indexOf(i) < 0, after = st.indexOf(i + 1) < 0;
    if (!before && !after) return layout;
    let d = delta;
    if (before) d = Math.max(d, -e.separators[i]);
    if (after) d = Math.min(d, e.separators[i + 1]);
    const room = _room(layout, edge, fit);
    if (!before) d = Math.max(d, -room);
    if (!after) d = Math.min(d, room);
    const out = _copy(layout);
    if (before) out[edge].separators[i] += d;
    if (after) out[edge].separators[i + 1] -= d;
    return out;
}

// separator `k` of `edge` grows by `delta`; the stretching one gives or takes
function resize(layout, edge, k, delta, fit) {
    const e = layout[edge];
    if (k < 0 || k >= e.separators.length || stretching(e.anchor, e.items.length).indexOf(k) >= 0) return layout;
    const out = _copy(layout);
    out[edge].separators[k] = Math.max(0, e.separators[k] + Math.min(delta, _room(layout, edge, fit)));
    return out;
}

// swap drawer `id` with its neighbour toward the start (-1) or end (+1); the
// separators stay where they are
function swap(layout, id, dir) {
    const edge = edgeOf(layout, id);
    if (!edge) return layout;
    const items = layout[edge].items;
    const i = items.indexOf(id), j = i + dir;
    if (j < 0 || j >= items.length) return layout;
    const out = _copy(layout);
    out[edge].items[i] = items[j];
    out[edge].items[j] = id;
    return out;
}

// drawer `id` to edge `to` ("" = off). It joins at the end away from the
// anchor, JOIN_SEPARATOR from its neighbour, as far as there is room.
function send(layout, id, to, fit) {
    const from = edgeOf(layout, id);
    if (from === to) return layout;
    const out = _copy(layout);
    if (from) {
        // its two separators merge, so the drawers on the anchor side stay put
        const e = out[from];
        const i = e.items.indexOf(id);
        const st = stretching(e.anchor, e.items.length);
        const a = e.separators[i], b = e.separators[i + 1];
        e.items.splice(i, 1);
        e.separators.splice(i, 2, st.indexOf(i) >= 0 ? b : st.indexOf(i + 1) >= 0 ? a : a + b);
    }
    if (!to) return out;
    const e = out[to];
    const n = e.items.length;
    if (n === 0) {
        // an empty edge's one separator becomes the distance from the anchor end
        e.items = [id];
        e.separators = [e.separators[0], e.separators[0]];
        return out;
    }
    const k = e.anchor === "end" ? 1 : n;
    if (e.anchor === "end") e.items.unshift(id); else e.items.push(id);
    e.separators.splice(k, 0, 0);
    e.separators[k] = Math.min(JOIN_SEPARATOR, _room(out, to, fit));
    return out;
}

function setAnchor(layout, edge, anchor) {
    if (ANCHORS.indexOf(anchor) < 0 || layout[edge].anchor === anchor) return layout;
    const out = _copy(layout);
    out[edge].anchor = anchor;
    return out;
}

// ── geometry on screen ──

// drawers stack on the left and right edges, sit side by side on the others
function vertical(edge) { return edge === "left" || edge === "right"; }

// How much of the space reserved along `edge` is only the rim of Ryoku's
// screen frame. A drawer reaches over it, so a pointer pushed against the
// screen edge is on the drawer. A bar's space is the bar's, down to the one
// pixel a hidden bar keeps to be hovered.
//
// reserved: px on the left, top, right and bottom; nothing if not known.
// rail: the bar Ryoku has set up for this edge, if any (its frameBars).
//
// The frame reserves the same on every edge without a bar: 1 px plus its
// thickness, which goes up to 24. A dock adds to that, so more than the
// least-reserved edge is not all rim. An edge with nothing reserved means
// there is no frame.
var RIM_MAX = 25;
function rim(reserved, edge, rail) {
    if (!reserved || reserved.some(v => !(v >= 1)) || _holdsBar(rail)) return 0;
    const px = reserved[["left", "top", "right", "bottom"].indexOf(edge)];
    // 1 px is an edge whose bar is hidden, or a frame with no thickness
    const thinnest = Math.min.apply(null, reserved.filter(v => v > 1).concat(RIM_MAX));
    return px <= thinnest ? px : 0;
}
function _holdsBar(rail) {
    return !!rail && rail.enabled === true
        && ["start", "top", "center", "end", "bottom"].some(zone => Array.isArray(rail[zone]) && rail[zone].length > 0);
}

// how far toward the edge's end a shorter thing sits in a longer span
function anchorShare(anchor) { return anchor === "start" ? 0 : anchor === "center" ? 0.5 : 1; }

// a strip or panel of length `len` inside segment `seg`, at the anchor's end
function span(seg, anchor, len) {
    const l = Math.min(len, seg.len);
    return { pos: seg.pos + (seg.len - l) * anchorShare(anchor), len: l };
}

// the point `along` the edge and `off` px in from it, in a w-by-h window
function point(edge, along, off, w, h) {
    if (edge === "left") return { x: off, y: along };
    if (edge === "right") return { x: w - off, y: along };
    if (edge === "top") return { x: along, y: off };
    return { x: along, y: h - off };
}

// the rectangle { x, y, w, h } in a w-by-h window of a box `len` long at
// `pos` along `edge`, `size` deep, `from` px off the screen edge
function box(edge, pos, len, from, size, w, h) {
    if (edge === "left") return { x: from, y: pos, w: size, h: len };
    if (edge === "right") return { x: w - from - size, y: pos, w: size, h: len };
    if (edge === "top") return { x: pos, y: from, w: len, h: size };
    return { x: pos, y: h - from - size, w: len, h: size };
}

// the edge a drawer dragged from edge `from` ("" = off) lands on when dropped
// at x, y in a w-by-h window: the nearest within DROP_REACH, or "" in the
// middle. Over its own edge's blocks it stays there, so pushing it along into
// a corner doesn't send it round to the next edge.
var DROP_REACH = 160;
var BLOCK_DEPTH = 56;   // how deep the Arrange view draws a drawer
function dropEdge(x, y, w, h, from) {
    const d = { left: x, right: w - x, top: y, bottom: h - y };
    if (from && d[from] <= BLOCK_DEPTH) return from;
    let best = "";
    for (const e of EDGES) if (d[e] < DROP_REACH && (best === "" || d[e] < d[best])) best = e;
    return best;
}
