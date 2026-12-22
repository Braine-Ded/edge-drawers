.pragma library
// The edge layout (ADR-0004). No I/O: Main.qml holds the layout, Drawer.qml
// and ArrangeView.qml ask it where things go.
//
// layout: { top|right|bottom|left: { anchor, items, separators, stretches? } }
//   anchor: "start" (top or left end) | "center" | "end" (bottom or right end)
//   items:  drawer ids, from the start of the edge to its end
//   separators:   the N+1 separators in px: before, between and after the drawers.
//           The stretching one(s) keep a value but it plays no part.
//   stretches: set while a drawer is held at an end the anchor is not at: the
//           separator that stretches instead of the anchor's (move)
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

// the separators of an edge that stretch
function stretching(edge) { return _held(edge) ? [edge.stretches] : _byAnchor(edge); }
function _byAnchor(edge) {
    const n = edge.items.length;
    return edge.anchor === "start" ? [n] : edge.anchor === "center" ? [0, n] : [0];
}
function _held(edge) { return edge.stretches !== undefined; }

// separator k stretches from now on; the anchor's own needs no mention
function _stretch(edge, k) {
    delete edge.stretches;
    const own = _byAnchor(edge);
    if (own.length > 1 || own[0] !== k) edge.stretches = k;
}

// the end of its edge a drawer holds to: the anchor, or the end on its side
// of the separator that stretches instead
function holdsTo(edge, id) {
    return !_held(edge) ? edge.anchor : edge.items.indexOf(id) < edge.stretches ? "start" : "end";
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
        // it counts separators, so it means nothing once some are gone
        const k = s.stretches;
        if (rawSeparators && items.length === raw.length && items.length > 0
            && typeof k === "number" && k % 1 === 0 && k >= 0 && k <= items.length) _stretch(out[e], k);
    }
    return out;
}

// where each drawer on one edge goes: { <id>: { pos, len } }, pos measured
// from the start of the edge. sizes: each drawer's length, in item order.
// Too long to fit: the set separators shrink by the same share, then the
// drawers; nothing leaves the edge.
function segments(edge, sizes, length) {
    const st = stretching(edge);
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
    const st = stretching(e);
    const set = _sum(e.separators.filter((v, i) => st.indexOf(i) < 0));
    const taken = _sum(e.items.map(id => fit.sizes[edge][id] || 0));
    return Math.max(0, fit.length[edge] - taken - set);
}

// the anchor's separator stretches again, and nothing moves: the one that did
// keeps its size
function _letGo(layout, edge, fit) {
    if (!_held(layout[edge])) return layout;
    const out = _copy(layout);
    out[edge].separators[layout[edge].stretches] = _room(layout, edge, fit);
    delete out[edge].stretches;
    return out;
}

// whether moving drawer i by d takes it off an end that only holding keeps it at
function _leavesEnd(e, i, d) {
    const n = e.items.length;
    return _held(e) && (d > 0 && i === 0 && e.anchor !== "start" && e.separators[0] === 0
                     || d < 0 && i === n - 1 && e.anchor !== "end" && e.separators[n] === 0);
}

// move drawer `id` by `delta` px toward the end of its edge: the separators
// on either side trade, so nothing else moves. Beside the stretching one, the
// other alone changes.
// Pushed until the stretching one has nothing left, the drawer is held there:
// the separator on its other side stretches instead, so it stays when another
// drawer changes length. Moved off the end again, it is let go.
function move(layout, id, delta, fit) {
    const edge = edgeOf(layout, id);
    if (!edge) return layout;
    const i = layout[edge].items.indexOf(id);
    const out = _copy(_leavesEnd(layout[edge], i, delta) ? _letGo(layout, edge, fit) : layout);
    const e = out[edge];
    const st = stretching(e);
    const before = st.indexOf(i) < 0, after = st.indexOf(i + 1) < 0;
    if (!before && !after) return layout;
    let d = delta;
    if (before) d = Math.max(d, -e.separators[i]);
    if (after) d = Math.min(d, e.separators[i + 1]);
    const room = _room(out, edge, fit);
    if (!before) d = Math.max(d, -room);
    if (!after) d = Math.min(d, room);
    // within half a px: lengths are fractions on a scaled screen
    const hold = !before && delta < 0 && d < 0.5 - room || !after && delta > 0 && d > room - 0.5;
    if (d === 0 && !hold) return layout;
    if (before) e.separators[i] += d;
    if (after) e.separators[i + 1] -= d;
    if (hold) {
        for (const k of st) e.separators[k] = 0;
        _stretch(e, before ? i : i + 1);
    }
    return out;
}

// separator `k` of `edge` grows by `delta`; the stretching one gives or takes
function resize(layout, edge, k, delta, fit) {
    const e = layout[edge];
    if (k < 0 || k >= e.separators.length || stretching(e).indexOf(k) >= 0) return layout;
    // the one between a held drawer and its end: the drawer moves off it
    const n = e.items.length;
    if (k === 0 && _leavesEnd(e, 0, delta)) return move(layout, e.items[0], delta, fit);
    if (k === n && _leavesEnd(e, n - 1, -delta)) return move(layout, e.items[n - 1], -delta, fit);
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

// drawer `id` leaves edge `e`: its two separators merge, so the drawers on the
// anchor side stay put
function _takeOff(e, id) {
    const i = e.items.indexOf(id);
    const st = stretching(e);
    const a = e.separators[i], b = e.separators[i + 1];
    e.items.splice(i, 1);
    e.separators.splice(i, 2, st.indexOf(i) >= 0 ? b : st.indexOf(i + 1) >= 0 ? a : a + b);
    if (e.items.length === 0) delete e.stretches;
    else if (_held(e)) _stretch(e, e.stretches > i ? e.stretches - 1 : e.stretches);
}

// drawer `id` to edge `to` ("" = off). It joins at the end away from the
// anchor, JOIN_SEPARATOR from its neighbour, as far as there is room; a held
// drawer keeps its end, so it joins before that one.
function send(layout, id, to, fit) {
    const from = edgeOf(layout, id);
    if (from === to) return layout;
    const out = _copy(layout);
    if (from) _takeOff(out[from], id);
    if (!to) return out;
    const e = out[to];
    const n = e.items.length;
    if (n === 0) {
        // an empty edge's one separator becomes the distance from the anchor end
        e.items = [id];
        e.separators = [e.separators[0], e.separators[0]];
        return out;
    }
    // it goes on the anchor's side of the separator that stretches, with a new
    // separator on its own anchor side
    const atEnd = e.anchor === "end";
    const i = _held(e) ? e.stretches : atEnd ? 0 : n;
    const k = atEnd ? i + 1 : i;
    const gap = i === (atEnd ? n : 0) ? EDGE_SEPARATOR : JOIN_SEPARATOR;
    e.items.splice(i, 0, id);
    e.separators.splice(k, 0, 0);
    if (_held(e)) _stretch(e, atEnd ? i : i + 1);
    e.separators[k] = Math.min(gap, _room(out, to, fit));
    return out;
}

// drawer `id` dragged to where the pointer is, `at` px along edge `to`, held
// by the point `grab` (0..1) of its length. It goes past every drawer whose
// middle the pointer is beyond. The others keep their places if it fits.
function place(layout, id, to, at, grab, fit) {
    const sizes = e => e.items.map(d => fit.sizes[to][d] || 0);
    const placed = e => segments(e, sizes(e), fit.length[to]);
    const seg = placed(layout[to]);
    const i = layout[to].items.filter(d => d !== id && seg[d].pos + seg[d].len / 2 < at).length;
    let out = layout;
    let fits = true;
    if (edgeOf(layout, id) === to) {
        for (let k = layout[to].items.indexOf(id); k !== i; k += Math.sign(i - k)) out = swap(out, id, Math.sign(i - k));
    } else {
        out = _copy(send(layout, id, "", fit));
        fits = _insert(out, id, to, i, fit);
    }
    if (!fits) return out;
    const e = out[to], len = fit.sizes[to][id] || 0;
    let by = Math.round(at - grab * len) - placed(e)[id].pos;
    // with a center anchor the rest moves the other way by as much
    const st = stretching(e);
    if (st.length > 1 && e.items.length > 1 && (i === 0 || i === e.items.length - 1)) by *= 2;
    return move(out, id, by, fit);
}

// drawer `id` into separator `i` of edge `to`, changing `layout`. False if it
// is longer than that: then it gets JOIN_SEPARATOR on both sides and the
// drawers away from the anchor make room.
function _insert(layout, id, to, i, fit) {
    const e = layout[to];
    const n = e.items.length;
    const st = stretching(e);
    const stretches = st.indexOf(i) >= 0;
    const free = (stretches ? _room(layout, to, fit) / st.length : e.separators[i]) - (fit.sizes[to][id] || 0);
    e.items.splice(i, 0, id);
    if (n === 0) { e.separators = [0, 0]; return true; }
    // the anchor's side of a stretching one is a new separator, the other
    // side goes on stretching
    e.separators.splice(i, 1, free >= 0 && !stretches ? free : 0, 0);
    if (e.stretches > i || e.stretches === i && e.anchor !== "end") e.stretches += 1;
    if (free < 0) {
        for (const k of [i, i + 1]) if (stretching(e).indexOf(k) < 0) e.separators[k] = Math.min(JOIN_SEPARATOR, _room(layout, to, fit));
    }
    return free >= 0;
}

// another anchor decides, for held drawers too
function setAnchor(layout, edge, anchor, fit) {
    if (ANCHORS.indexOf(anchor) < 0 || layout[edge].anchor === anchor) return layout;
    const out = _copy(_letGo(layout, edge, fit));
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

// how far toward the edge's end a shorter thing sits in a longer span, for a
// drawer that holds to `anchor` (holdsTo)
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

// the edge nearest to x, y in a w-by-h window. The one a dragged drawer is on
// (`now`, "" = none) stays until another is clearly nearer, so it doesn't
// flicker between two in a corner.
var CORNER_SLACK = 16;
function nearestEdge(x, y, w, h, now) {
    const d = { left: x, right: w - x, top: y, bottom: h - y };
    if (now) d[now] -= CORNER_SLACK;
    return EDGES.reduce((best, e) => d[e] < d[best] ? e : best);
}
