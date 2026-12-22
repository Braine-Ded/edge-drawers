import QtQuick
import QtTest
import "../service/layout.js" as Layout

// The edge layout (ADR-0004): where drawers sit, and what each edit does. An
// edge holds its drawers in order with N+1 separators; the anchor picks the
// one that stretches.
TestCase {
    name: "Layout"

    function edge(anchor, items, separators) { return { anchor: anchor, items: items, separators: separators }; }
    function at(seg, id) { return [seg[id].pos, seg[id].len]; }
    // every edge, empty unless given
    function layout(edges) {
        const out = {};
        for (const e of Layout.EDGES) out[e] = edges[e] || edge("end", [], [24]);
        return out;
    }
    // room for everything: a 1000 px edge, every drawer 300 long
    function fit(size) {
        const m = size || 300;
        const f = { length: {}, sizes: {} };
        for (const e of Layout.EDGES) { f.length[e] = 1000; f.sizes[e] = { a: m, b: m, c: m }; }
        return f;
    }

    // ── place ──
    function test_anchor_decides_which_separator_stretches_data() {
        return [
            // sizes a 300, b 200; set separators 24 (outer) and 8 (between)
            { tag: "end: the first stretches", anchor: "end", a: [468, 300], b: [776, 200] },     // 1000-24-200 = 776, 776-8-300
            { tag: "start: the last stretches", anchor: "start", a: [24, 300], b: [332, 200] },
            { tag: "center: both outer ones, equally", anchor: "center", a: [246, 300], b: [554, 200] }, // (1000-508)/2
        ];
    }
    function test_anchor_decides_which_separator_stretches(data) {
        const seg = Layout.segments(edge(data.anchor, ["a", "b"], [24, 8, 24]), [300, 200], 1000);
        compare(at(seg, "a"), data.a);
        compare(at(seg, "b"), data.b);
    }

    // the value kept for the stretching separator plays no part
    function test_stretching_separator_value_is_ignored() {
        const one = Layout.segments(edge("end", ["a"], [24, 40]), [300], 1000);
        const two = Layout.segments(edge("end", ["a"], [500, 40]), [300], 1000);
        compare(at(two, "a"), at(one, "a"));
    }

    // a drawer that grows pushes away from the anchor, never toward it
    function test_growth_moves_only_drawers_beyond_it_data() {
        return [
            { tag: "end anchor", anchor: "end", fixed: "b" },
            { tag: "start anchor", anchor: "start", fixed: "a" },
        ];
    }
    function test_growth_moves_only_drawers_beyond_it(data) {
        const e = edge(data.anchor, ["a", "b"], [24, 8, 24]);
        const before = Layout.segments(e, [300, 200], 1000);
        const after = Layout.segments(e, data.fixed === "b" ? [450, 200] : [300, 350], 1000);
        compare(at(after, data.fixed), at(before, data.fixed));
    }

    function test_too_long_shrinks_separators_first_then_drawers_data() {
        return [
            // 300 + 200 + 24 + 8 = 532 on 520: set separators (32) give 12, by the same share
            { tag: "separators give", length: 520, a: [15, 300], b: [320, 200] },
            // 500 drawers on 400: no separators, drawers by the same share
            { tag: "drawers give", length: 400, a: [0, 240], b: [240, 160] },
        ];
    }
    function test_too_long_shrinks_separators_first_then_drawers(data) {
        const seg = Layout.segments(edge("start", ["a", "b"], [24, 8, 999]), [300, 200], data.length);
        compare(at(seg, "a"), data.a);
        compare(at(seg, "b"), data.b);
    }

    // ── normalize ──
    function test_normalize_data() {
        return [
            { tag: "a drawer on two edges stays on the first",
              stored: { right: edge("end", ["a"], [24, 24]), left: edge("end", ["a", "b"], [24, 8, 24]) },
              right: ["a"], left: ["b"] },
            { tag: "unknown drawers are dropped, missing ones are off",
              stored: { top: edge("start", ["gone", "b"], [8, 8, 8]) }, top: ["b"], right: [], left: [] },
            { tag: "nothing stored: every edge empty", stored: null, right: [], left: [] },
        ];
    }
    function test_normalize(data) {
        const out = Layout.normalize(data.stored, ["a", "b", "c"]);
        for (const e of ["top", "right", "left"]) if (data[e]) compare(out[e].items, data[e], e);
        for (const e of Layout.EDGES) compare(out[e].separators.length, out[e].items.length + 1, e);
        compare(Layout.edgeOf(out, "c"), "");
    }

    function test_normalize_repairs_what_a_hand_edit_breaks() {
        const out = Layout.normalize({ right: { anchor: "sideways", items: ["a", "b"], separators: [24, "x", -5] } }, ["a", "b"]);
        compare(out.right.anchor, "end");
        compare(out.right.separators, [24, 0, 0]);
    }

    // ── move a drawer: its two separators trade, nothing else moves ──
    function test_move_trades_neighbouring_separators() {
        const l = layout({ right: edge("end", ["a", "b", "c"], [24, 40, 40, 24]) });
        const out = Layout.move(l, "b", 16, fit(100));
        compare(out.right.separators, [24, 56, 24, 24]);
        const before = Layout.segments(l.right, [100, 100, 100], 1000), after = Layout.segments(out.right, [100, 100, 100], 1000);
        compare(at(after, "a"), at(before, "a"));
        compare(at(after, "c"), at(before, "c"));
        compare(after.b.pos, before.b.pos + 16);
    }

    function test_move_stops_at_a_neighbour() {
        const l = layout({ right: edge("end", ["a", "b", "c"], [24, 40, 10, 24]) });
        compare(Layout.move(l, "b", 50, fit(100)).right.separators, [24, 50, 0, 24]);
    }

    // next to the stretching separator only the other one changes
    function test_move_beside_the_stretching_separator() {
        const l = layout({ right: edge("end", ["a", "b"], [24, 8, 24]) });
        compare(Layout.move(l, "a", -30, fit(100)).right.separators, [24, 38, 24]);
    }

    // separators can't grow past what fits beside the drawers
    function test_move_is_limited_by_the_room_left() {
        // 300 each: 1000 - 600 = 400 for set separators; 8 + 300 set now
        // (the first one stretches)
        const l = layout({ right: edge("end", ["a", "b"], [24, 8, 300]) });
        compare(Layout.move(l, "a", -200, fit(300)).right.separators, [24, 100, 300]);
    }

    // ── resize a separator: the stretching one gives or takes ──
    function test_resize_data() {
        return [
            { tag: "grows", at: 1, by: 16, separators: [24, 24, 24] },
            { tag: "never below 0", at: 2, by: -100, separators: [24, 8, 0] },
            { tag: "limited by the room left", at: 2, by: 1000, separators: [24, 8, 392] }, // 1000 - 600 - 8
            { tag: "the stretching one can't be set", at: 0, by: 50, separators: [24, 8, 24] },
        ];
    }
    function test_resize(data) {
        const l = layout({ right: edge("end", ["a", "b"], [24, 8, 24]) });
        compare(Layout.resize(l, "right", data.at, data.by, fit(300)).right.separators, data.separators);
    }

    // ── swap with a neighbour ──
    function test_swap() {
        const l = layout({ left: edge("start", ["a", "b", "c"], [8, 16, 32, 0]) });
        const out = Layout.swap(l, "b", 1);
        compare(out.left.items, ["a", "c", "b"]);
        compare(out.left.separators, [8, 16, 32, 0]);
        compare(Layout.swap(l, "a", -1).left.items, ["a", "b", "c"]);
    }

    // ── send to another edge, or off ──
    function test_send_joins_the_end_away_from_the_anchor_data() {
        return [
            { tag: "end anchor: first", anchor: "end", items: ["c", "a"], separators: [24, 8, 24] },
            { tag: "start anchor: last", anchor: "start", items: ["a", "c"], separators: [24, 8, 24] },
            { tag: "center: last", anchor: "center", items: ["a", "c"], separators: [24, 8, 24] },
        ];
    }
    function test_send_joins_the_end_away_from_the_anchor(data) {
        const l = layout({ top: edge(data.anchor, ["a"], [24, 24]), right: edge("end", ["c"], [24, 24]) });
        const out = Layout.send(l, "c", "top", fit(100));
        compare(out.top.items, data.items);
        compare(out.top.separators, data.separators);
        compare(out.right.items, []);
        compare(Layout.edgeOf(out, "c"), "top");
    }

    // an empty edge's one separator becomes the distance from the anchor end
    function test_send_to_an_empty_edge() {
        const l = layout({ right: edge("end", ["a"], [24, 24]), bottom: edge("end", [], [40]) });
        const out = Layout.send(l, "a", "bottom", fit(100));
        compare(out.bottom.items, ["a"]);
        compare(Layout.segments(out.bottom, [100], 1000).a.pos, 860);  // 1000 - 40 - 100
    }

    // leaving an edge keeps the drawers on its anchor side where they were
    function test_leaving_an_edge_keeps_the_anchor_side_still_data() {
        return [
            { tag: "end anchor", anchor: "end", leaves: "a", still: "c" },
            { tag: "start anchor", anchor: "start", leaves: "c", still: "a" },
            { tag: "from the middle, end anchor", anchor: "end", leaves: "b", still: "c" },
        ];
    }
    function test_leaving_an_edge_keeps_the_anchor_side_still(data) {
        const l = layout({ right: edge(data.anchor, ["a", "b", "c"], [24, 8, 16, 24]) });
        const out = Layout.send(l, data.leaves, "", fit(100));
        compare(Layout.edgeOf(out, data.leaves), "");
        compare(out.right.separators.length, 3);
        const sizes = items => items.map(() => 100);
        compare(at(Layout.segments(out.right, sizes(out.right.items), 1000), data.still),
                at(Layout.segments(l.right, sizes(l.right.items), 1000), data.still));
    }

    // an edge left empty keeps its distance from the anchor end for the next
    function test_an_emptied_edge_keeps_its_distance_from_the_anchor() {
        const l = layout({ right: edge("end", ["a"], [24, 40]) });
        const out = Layout.send(Layout.send(l, "a", "", fit(100)), "a", "right", fit(100));
        compare(Layout.segments(out.right, [100], 1000).a.pos, 860);  // 1000 - 40 - 100
    }

    // a drawer arriving where there is no room gets no separator to spare
    function test_send_is_limited_by_the_room_left() {
        const l = layout({ right: edge("end", ["a", "b"], [24, 8, 300]), left: edge("end", ["c"], [24, 24]) });
        const out = Layout.send(l, "c", "right", fit(300));     // 900 of drawers, 308 set already
        compare(out.right.items, ["c", "a", "b"]);
        compare(out.right.separators, [24, 0, 8, 300]);
    }

    // a drawer sent to its own edge stays put
    function test_send_to_its_own_edge_changes_nothing() {
        const l = layout({ right: edge("end", ["a", "b"], [24, 8, 24]) });
        compare(Layout.send(l, "b", "right", fit(100)), l);
    }

    // ── edits never leave a drawer on two edges ──
    function test_every_edit_keeps_each_drawer_in_one_place() {
        let seed = 7;
        const rnd = n => { seed = (seed * 1103515245 + 12345) % 2147483648; return seed % n; };
        let l = Layout.normalize(null, ["a", "b", "c"]);
        const ids = ["a", "b", "c"], targets = Layout.EDGES.concat([""]);
        for (let i = 0; i < 400; i++) {
            const id = ids[rnd(3)];
            const e = Layout.edgeOf(l, id);
            switch (rnd(5)) {
            case 0: l = Layout.send(l, id, targets[rnd(5)], fit(250)); break;
            case 1: if (e) l = Layout.move(l, id, rnd(81) - 40, fit(250)); break;
            case 2: if (e) l = Layout.swap(l, id, rnd(2) ? 1 : -1); break;
            case 3: if (e) l = Layout.resize(l, e, rnd(l[e].separators.length), rnd(81) - 40, fit(250)); break;
            case 4: l = Layout.setAnchor(l, Layout.EDGES[rnd(4)], ["start", "center", "end"][rnd(3)]); break;
            }
            const seen = [];
            for (const x of Layout.EDGES) {
                compare(l[x].separators.length, l[x].items.length + 1, "step " + i);
                for (const g of l[x].separators) verify(g >= 0, "step " + i + ": negative separator");
                seen.push(...l[x].items);
            }
            compare(seen.length, new Set(seen).size, "step " + i + ": " + JSON.stringify(l));
        }
    }

    // ── the frame's rim ──
    // reserved: left, top, right, bottom, as Ryoku's Frame.qml adds it up:
    // the bar's size, or 1 px without one, plus the frame's thickness; just
    // 1 px where the bar is hidden
    function test_rim_data() {
        const bar = { enabled: true, top: [], center: ["clock"], bottom: [] };
        const none = { enabled: false, top: ["clock"], center: [], bottom: [] };
        const empty = { enabled: true, start: [], center: [], end: [] };
        return [
            { tag: "no bar, frame 1", reserved: [52, 2, 2, 2], rail: none, want: 2 },
            { tag: "a bar turned on with nothing in it", reserved: [52, 2, 2, 2], rail: empty, want: 2 },
            { tag: "no bar, frame at its thickest (24)", reserved: [76, 25, 25, 25], rail: none, want: 25 },
            { tag: "no bar, frame 0", reserved: [52, 1, 1, 1], rail: none, want: 1 },
            { tag: "no bar here, another edge's bar hidden", reserved: [1, 2, 2, 2], rail: none, want: 2 },
            { tag: "a bar", reserved: [2, 2, 52, 2], rail: bar, want: 0 },
            { tag: "a bar as thin as a frame", reserved: [2, 2, 14, 2], rail: bar, want: 0 },
            { tag: "a hidden bar keeps its pixel", reserved: [2, 2, 1, 2], rail: bar, want: 0 },
            { tag: "a dock on top of the frame", reserved: [52, 2, 22, 2], rail: none, want: 0 },
            { tag: "only docks and bars, no frame", reserved: [0, 42, 20, 0], rail: none, want: 0 },
            { tag: "nothing reserved", reserved: [0, 0, 0, 0], rail: none, want: 0 },
            { tag: "not known (niri)", reserved: undefined, rail: none, want: 0 },
            { tag: "no such rail", reserved: [2, 2, 2, 2], rail: undefined, want: 2 },
        ];
    }
    function test_rim(data) { compare(Layout.rim(data.reserved, "right", data.rail), data.want); }

    // ── where a dragged drawer is dropped (1920 x 1080) ──
    function test_drop_edge_data() {
        return [
            { tag: "by another edge", x: 900, y: 40, from: "right", want: "top" },
            { tag: "in the middle: off", x: 900, y: 500, from: "right", want: "" },
            { tag: "pushed into the corner: stays on its edge", x: 1900, y: 2, from: "right", want: "right" },
            { tag: "the same corner, from the top edge", x: 1918, y: 20, from: "top", want: "top" },
            { tag: "out of the corner along the other edge", x: 1820, y: 2, from: "right", want: "top" },
            { tag: "from the tray, the nearest", x: 1900, y: 2, from: "", want: "top" },
        ];
    }
    function test_drop_edge(data) { compare(Layout.dropEdge(data.x, data.y, 1920, 1080, data.from), data.want); }
}
