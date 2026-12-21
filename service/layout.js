.pragma library
// Where each drawer on one edge goes. No I/O: Drawer.qml feeds it the edge's
// settings, the enabled drawers on that edge and the screen height.
//
// edge:    { anchor: "top"|"center"|"bottom", offset, spacing, margin }
// drawers: [{ id, order, live, full }]  live = current height, full = tallest
// returns: { <id>: { y, h } }, the segment each drawer owns

function place(edge, drawers, screenH) {
    const list = drawers.slice().sort((a, b) => a.order - b.order || (a.id < b.id ? -1 : a.id > b.id ? 1 : 0));
    // alone, a drawer's segment follows its live height; sharing, each gets
    // its tallest height so segments never move
    const shared = list.length > 1;
    let hs = list.map(d => shared ? d.full : d.live);
    // too tall for the screen: shrink every segment by the same share, so the
    // block fits between the margins and keeps its proportions
    const room = screenH - 2 * edge.margin;
    const gap = Math.min(edge.spacing, room / (4 * list.length));
    const gaps = gap * (list.length - 1);
    const sum = hs.reduce((a, b) => a + b, 0);
    if (sum + gaps > room) hs = hs.map(h => h * (room - gaps) / sum);
    const block = hs.reduce((a, b) => a + b, 0) + gaps;
    let y = edge.anchor === "top" ? edge.offset
        : edge.anchor === "center" ? (screenH - block) / 2
        : screenH - edge.offset - block;
    // a large offset pushes the block back on screen rather than off it
    y = Math.max(edge.margin, Math.min(y, screenH - edge.margin - block));
    const out = {};
    list.forEach((d, i) => {
        out[d.id] = { y: y, h: hs[i] };
        y += hs[i] + gap;
    });
    return out;
}

// a panel or strip of length `len` inside segment `seg`, at the anchor's end
function span(seg, anchor, len) {
    const h = Math.min(len, seg.h);
    const k = anchor === "top" ? 0 : anchor === "center" ? 0.5 : 1;
    return { y: seg.y + (seg.h - h) * k, h: h };
}
