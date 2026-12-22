.pragma library
.import "layout.js" as Layout
// A drawer dragged in the Arrange view: where it is held, and the layout it
// would leave if let go now. No I/O; ArrangeView.qml draws it.
//
// On an edge it slides along it like a browser tab: it follows the pointer
// over its neighbours, which step aside. Pulled away from the edge it is in
// the hand, and follows the pointer anywhere; its place is then on the edge
// nearest to the pointer. Close to an edge it clicks on and slides there.
// Why these rules: .scratch/edge-drawers-drag-feel/research.md in the
// collection repo.
//
// drag: {
//   id, start,       the drawer, and the layout the drag began with
//   on,              the edge it slides along, "" = in the hand
//   shape,           the edge whose shape it has: the last it was on, "" = none
//   target,          the edge it lands on, "" = off
//   layout,          with the drawer landed
//   along, across,   where it is held, as shares of its length and depth
// }

var DEPTH = 56;      // of a drawer in the Arrange view, and how near an edge it clicks on
var PULL = 24;       // px away from the edge that take it off
var REJOIN = 16;     // px back that put it on again
var EDGE_SLACK = 32; // px another edge must be nearer before the place moves there
var SWAP_SLACK = 6;  // px past a neighbour's middle before it steps aside
var GAP = 8;         // kept to a neighbour that has to make room

// start dragging `id` at x, y of a w-by-h window. box: where it is drawn now.
// inHand: take it off its edge at once.
function begin(layout, id, x, y, box, w, h, fit, inHand) {
    const edge = Layout.edgeOf(layout, id);
    const share = (v, from, size) => Math.max(0, Math.min(1, (v - from) / size));
    const sx = share(x, box.x, box.width), sy = share(y, box.y, box.height);
    const flat = edge !== "" && !Layout.vertical(edge);
    const d = {
        id: id, start: layout, layout: layout, w: w, h: h, fit: fit,
        on: inHand ? "" : edge, shape: edge, target: edge,
        along: flat || !edge ? sx : sy, across: flat || !edge ? sy : sx,
        index: -1, heldAt: 0, left: "", rejoin: 0
    };
    if (edge) d.heldAt = _depth(d, edge, x, y);
    if (inHand) { d.left = edge; d.rejoin = -1; }
    return d;
}

// the drag with the pointer at x, y. overOff: on the card that turns it off.
function move(drag, x, y, overOff) {
    const d = Object.assign({}, drag);
    if (d.on && _depth(d, d.on, x, y) > d.heldAt + PULL) {
        d.left = d.on;
        d.rejoin = d.heldAt + PULL - REJOIN;
        d.on = "";
    }
    // the edge it came off takes it back at once only when really going back
    if (d.left && _depth(d, d.left, x, y) > DEPTH + PULL) d.left = "";
    if (!d.on && !overOff) {
        const near = Layout.EDGES.filter(e => _depth(d, e, x, y) <= (e === d.left ? d.rejoin : DEPTH));
        if (near.length > 0) {
            d.on = d.shape = near.reduce((a, b) => _depth(d, b, x, y) < _depth(d, a, x, y) ? b : a);
            d.heldAt = _depth(d, d.on, x, y);
            d.left = "";
        }
    }
    const target = d.on || (overOff ? "" : _nearest(d, x, y));
    if (target !== d.target) d.index = -1;
    d.target = target;
    _land(d, target === "" ? 0 : Layout.vertical(target) ? y : x);
    return d;
}

function _depth(d, edge, x, y) {
    return edge === "left" ? x : edge === "right" ? d.w - x : edge === "top" ? y : d.h - y;
}
function _nearest(d, x, y) {
    const far = e => _depth(d, e, x, y) - (e === d.target ? EDGE_SLACK : 0);
    return Layout.EDGES.reduce((a, b) => far(b) < far(a) ? b : a);
}

// sets d.layout, and d.index: its place among the others on the target edge
function _land(d, at) {
    const from = Layout.edgeOf(d.start, d.id);
    let out = d.start;
    if (from && from !== d.target) out = Layout.withPlaces(out, from, _home(d, from).filter(o => o.id !== d.id), "", d.fit.length[from]);
    if (d.target) {
        const T = d.fit.length[d.target], len = d.fit.sizes[d.target][d.id] || 0;
        const s = Math.max(0, Math.min(T - len, Math.round(at - d.along * len)));
        const all = _home(d, d.target);
        const placed = d.target === from ? _slide(d, all, s, len, T) : _join(d, all, s, len, T);
        out = Layout.withPlaces(out, d.target, placed, d.id, T);
    }
    d.layout = out;
}

// where an edge's drawers were when the drag began
function _home(d, edge) {
    const items = d.start[edge].items, sizes = items.map(id => d.fit.sizes[edge][id] || 0);
    const seg = Layout.segments(d.start[edge], sizes, d.fit.length[edge]);
    return items.map((id, i) => ({ id: id, pos: seg[id].pos, len: sizes[i] }));
}
function _middle(o) { return o.pos + o.len / 2; }
function _end(o) { return o.pos + o.len; }

// along the edge it began on: a drawer steps into the space it leaves once
// its front edge is past that one's middle, and back again likewise
function _slide(d, all, s, len, T) {
    const began = all.findIndex(o => o.id === d.id);
    const own = all[began], rest = all.filter(o => o.id !== d.id);
    const before = own.pos - (began > 0 ? _end(rest[began - 1]) : 0);
    const after = (began < rest.length ? rest[began].pos : T) - _end(own);
    const back = len + Math.min(GAP, Math.max(0, after)), on = len + Math.min(GAP, Math.max(0, before));
    const others = i => rest.map((o, j) => Object.assign({}, o, {
        pos: j >= began && j < i ? o.pos - back : j < began && j >= i ? o.pos + on : o.pos
    }));
    let i = d.index < 0 ? began : d.index;
    while (i < rest.length && s + len > _middle(others(i)[i]) + SWAP_SLACK) i++;
    while (i > 0 && s < _middle(others(i)[i - 1]) - SWAP_SLACK) i--;
    d.index = i;
    return _fit(others(i), i, d.id, s, len, T);
}

// among the drawers of another edge: before or after each by its middle
function _join(d, others, s, len, T) {
    const middle = s + len / 2;
    let i = d.index < 0 ? others.filter(o => _middle(o) < middle).length : d.index;
    while (i < others.length && middle > _middle(others[i]) + SWAP_SLACK) i++;
    while (i > 0 && middle < _middle(others[i - 1]) - SWAP_SLACK) i--;
    d.index = i;
    return _fit(others, i, d.id, s, len, T);
}

// the drawer at `i` among the others, as near to `s` as its neighbours allow;
// where the space is too short they move over
function _fit(others, i, id, s, len, T) {
    const clamp = (v, lo, hi) => Math.max(lo, Math.min(hi, v));
    const out = others.slice(0, i).concat([{ id: id, pos: s, len: len }], others.slice(i)).map(o => Object.assign({}, o));
    const lo = i > 0 ? _end(out[i - 1]) : 0, hi = (i < others.length ? out[i + 1].pos : T) - len;
    if (hi >= lo - 0.5) { out[i].pos = clamp(s, lo, Math.max(lo, hi)); return out; }
    const total = list => list.reduce((sum, o) => sum + o.len, 0);
    const gaps = (i > 0 ? 1 : 0) + (i < others.length ? 1 : 0);
    const gap = total(out) + gaps * GAP <= T ? GAP : 0;
    const a = i > 0 ? lo + gap : 0, b = i < others.length ? hi - gap : hi;
    const first = total(out.slice(0, i)) + (i > 0 ? gap : 0);
    const last = T - len - total(out.slice(i + 1)) - (i < others.length ? gap : 0);
    out[i].pos = clamp(clamp(s, Math.min(a, b), Math.max(a, b)), first, Math.max(first, last));
    let limit = out[i].pos - gap;
    for (let j = i - 1; j >= 0; j--) { out[j].pos = Math.min(out[j].pos, limit - out[j].len); limit = out[j].pos; }
    limit = _end(out[i]) + gap;
    for (let j = i + 1; j < out.length; j++) { out[j].pos = Math.max(out[j].pos, limit); limit = _end(out[j]); }
    return out;
}

// ── how it is drawn while held ──

// its size: as on the edge it was last on; one from the tray is a small chip
function size(d) {
    if (!d.shape) return { w: 120, h: 36 };
    const len = d.fit.sizes[d.shape][d.id] || 0;
    return Layout.vertical(d.shape) ? { w: DEPTH, h: len } : { w: len, h: DEPTH };
}
// the point of it that is held, as shares of its width and height
function grip(d) {
    return Layout.vertical(d.shape) && d.shape ? { x: d.across, y: d.along } : { x: d.along, y: d.across };
}
// its top left corner with the pointer at x, y, drawn w by h and held at
// gx, gy. loose: 0 on its edge .. 1 in the hand
function corner(d, x, y, w, h, gx, gy, loose) {
    const hand = { x: x - gx * w, y: y - gy * h };
    if (!d.shape || loose >= 1) return hand;
    const up = Layout.vertical(d.shape);
    const len = up ? h : w;
    const pos = Math.max(0, Math.min((up ? d.h : d.w) - len, up ? hand.y : hand.x));
    const rail = Layout.box(d.shape, pos, len, 0, up ? w : h, d.w, d.h);
    return { x: rail.x + (hand.x - rail.x) * loose, y: rail.y + (hand.y - rail.y) * loose };
}
