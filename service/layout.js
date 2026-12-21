.pragma library
// Where each drawer on one edge goes, and in what order. No I/O: Drawer.qml
// and Main.qml feed it the edge's settings, the drawers and the screen height.
//
// edge:    { anchor: "top"|"center"|"bottom", offset, spacing, margin }
// drawers: [{ id, rank, live }]  rank = place in the edge's order, live = its
//          height at rest (its list, not its settings page)
// returns: { <id>: { y, h } }, each drawer's own span: its strip and hover
//          zone fill it, and neighbours are exactly `spacing` apart

function place(edge, drawers, screenH) {
    const list = drawers.slice().sort((a, b) => a.rank - b.rank || (a.id < b.id ? -1 : a.id > b.id ? 1 : 0));
    let hs = list.map(d => d.live);
    // too tall for the screen: shrink every drawer by the same share, so the
    // stack fits between the margins and keeps its proportions
    const room = screenH - 2 * edge.margin;
    const gap = Math.min(edge.spacing, room / (4 * list.length));
    const gaps = gap * (list.length - 1);
    const sum = hs.reduce((a, b) => a + b, 0);
    if (sum + gaps > room) hs = hs.map(h => h * (room - gaps) / sum);
    const block = hs.reduce((a, b) => a + b, 0) + gaps;
    let y = edge.anchor === "top" ? edge.offset
        : edge.anchor === "center" ? (screenH - block) / 2
        : screenH - edge.offset - block;
    // a distance from the end too large to fit stops the stack at the far end
    y = Math.max(edge.margin, Math.min(y, screenH - edge.margin - block));
    const out = {};
    list.forEach((d, i) => {
        out[d.id] = { y: y, h: hs[i] };
        y += hs[i] + gap;
    });
    return out;
}

// a panel or strip of length `len` inside span `seg`, at the anchor's end
function span(seg, anchor, len) {
    const h = Math.min(len, seg.h);
    const k = anchor === "top" ? 0 : anchor === "center" ? 0.5 : 1;
    return { y: seg.y + (seg.h - h) * k, h: h };
}

// ── order ──
// Each edge stores one order, top to bottom, as drawer ids joined by commas,
// so two drawers can never share a place. Ids it doesn't name go last, by id.

function _names(list) {
    const seen = {};
    return String(list || "").split(",").map(s => s.trim()).filter(s => s && !seen[s] && (seen[s] = true));
}

// the drawers `ids`, in the order `list` gives them
function order(list, ids) {
    const names = _names(list);
    const listed = names.filter(n => ids.indexOf(n) >= 0);
    const rest = ids.filter(id => listed.indexOf(id) < 0).sort();
    return listed.concat(rest);
}

// `list` with drawer `id` moved to place `to` among the drawers `ids` (those
// on its edge); drawers elsewhere keep their place in the list
function move(list, ids, id, to) {
    const all = order(list, _names(list).concat(ids));
    const onEdge = order(list, ids).filter(x => x !== id);
    const at = Math.max(0, Math.min(onEdge.length, to));
    const next = onEdge.slice(0, at).concat([id], onEdge.slice(at));
    // refill the slots the edge's drawers held, in their new order
    let k = 0;
    return all.map(x => ids.indexOf(x) >= 0 ? next[k++] : x).join(",");
}
