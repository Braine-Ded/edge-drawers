import QtQuick
import QtTest
import "../service/layout.js" as Layout

// Where drawers go on one edge of a 1080 px tall screen. Expected numbers are
// worked out by hand from the rules in .scratch/edge-drawers-layout/spec.md.
TestCase {
    name: "Layout"

    readonly property real screenH: 1080
    function edge(anchor) { return { anchor: anchor, offset: 24, spacing: 8, margin: 8 }; }

    function test_alone_follows_live_height_data() {
        return [
            { tag: "bottom", anchor: "bottom", y: 756 },   // 1080 - 24 - 300
            { tag: "top", anchor: "top", y: 24 },
            { tag: "center", anchor: "center", y: 390 },   // (1080 - 300) / 2
        ];
    }
    function test_alone_follows_live_height(data) {
        const out = Layout.place(edge(data.anchor), [{ id: "todo", order: 1, live: 300, full: 500 }], screenH);
        compare(out.todo.y, data.y);
        compare(out.todo.h, 300);
    }

    // system (order 1) sits above todo (order 2), each in a segment as tall as
    // its tallest self, so neither moves as tasks come and go
    function test_shared_edge_stacks_fixed_segments_data() {
        return [
            // block = 400 + 8 + 500 = 908
            { tag: "bottom", anchor: "bottom", system: 148, todo: 556 },  // todo 1080-24-500, system 556-8-400
            { tag: "top", anchor: "top", system: 24, todo: 432 },         // 24 + 400 + 8
            { tag: "center", anchor: "center", system: 86, todo: 494 },   // (1080-908)/2 = 86
        ];
    }
    function test_shared_edge_stacks_fixed_segments(data) {
        for (const live of [[60, 90], [400, 500]]) {
            const out = Layout.place(edge(data.anchor), [
                { id: "todo", order: 2, live: live[1], full: 500 },
                { id: "system", order: 1, live: live[0], full: 400 },
            ], screenH);
            compare(out.system.y, data.system, "system, live " + live);
            compare(out.system.h, 400);
            compare(out.todo.y, data.todo, "todo, live " + live);
            compare(out.todo.h, 500);
        }
    }

    // equal order must not let the stacking depend on the input order, or two
    // screens could disagree about which drawer is on top
    function test_equal_order_is_decided_the_same_way_every_time() {
        const a = { id: "todo", order: 1, live: 100, full: 300 };
        const b = { id: "system", order: 1, live: 100, full: 200 };
        const one = Layout.place(edge("top"), [a, b], screenH);
        const two = Layout.place(edge("top"), [b, a], screenH);
        compare(one.todo.y, two.todo.y);
        compare(one.system.y, two.system.y);
    }

    function test_alone_and_taller_than_the_screen_is_cut_to_fit() {
        const out = Layout.place(edge("bottom"), [{ id: "todo", order: 1, live: 2000, full: 2000 }], screenH);
        compare(out.todo.y, 8);
        compare(out.todo.h, 1064);   // 1080 - 2 * margin
    }

    // whatever the settings and heights, segments stay on screen, keep their
    // order, and never overlap
    function test_segments_never_overlap_or_leave_the_screen() {
        let seed = 7;
        function rnd(n) { seed = (seed * 1103515245 + 12345) % 2147483648; return seed % n; }
        for (let run = 0; run < 500; run++) {
            const e = { anchor: ["top", "center", "bottom"][rnd(3)], offset: rnd(600), spacing: rnd(40), margin: 8 };
            const ds = [];
            for (let i = 0, n = 1 + rnd(4); i < n; i++)
                ds.push({ id: "d" + i, order: rnd(3), live: 40 + rnd(900), full: 40 + rnd(1200) });
            const out = Layout.place(e, ds, screenH);
            const segs = ds.map(d => out[d.id]).sort((a, b) => a.y - b.y);
            const why = JSON.stringify(e) + " " + JSON.stringify(ds);
            verify(segs[0].y >= 8, "top off screen: " + why);
            verify(segs[segs.length - 1].y + segs[segs.length - 1].h <= screenH - 8 + 1e-9, "bottom off screen: " + why);
            for (let i = 1; i < segs.length; i++)
                verify(segs[i].y >= segs[i - 1].y + segs[i - 1].h - 1e-9, "overlap: " + why);
            for (const s of segs) verify(s.h > 0, "empty segment: " + why);
        }
    }

    // a panel or strip shorter than its segment hugs the anchor end; a longer
    // one is cut to the segment, so it can never reach a neighbour
    function test_span_inside_a_segment_data() {
        return [
            { tag: "bottom", anchor: "bottom", len: 120, y: 380, h: 120 },  // 100 + 400 - 120
            { tag: "top", anchor: "top", len: 120, y: 100, h: 120 },
            { tag: "center", anchor: "center", len: 120, y: 240, h: 120 },  // 100 + (400 - 120) / 2
            { tag: "too long", anchor: "bottom", len: 900, y: 100, h: 400 },
        ];
    }
    function test_span_inside_a_segment(data) {
        const span = Layout.span({ y: 100, h: 400 }, data.anchor, data.len);
        compare(span.y, data.y);
        compare(span.h, data.h);
    }
}
