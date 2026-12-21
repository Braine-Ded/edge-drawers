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
        const out = Layout.place(edge(data.anchor), [{ id: "todo", rank: 0, live: 300 }], screenH);
        compare(out.todo.y, data.y);
        compare(out.todo.h, 300);
    }

    // drawers sharing an edge stack at their real height, exactly `spacing`
    // apart, in the edge's order (system above todo)
    function test_shared_edge_stacks_by_real_height_data() {
        return [
            // block = 300 + 8 + 200 = 508
            { tag: "bottom", anchor: "bottom", system: 548, todo: 856 },  // todo 1080-24-200, system 856-8-300
            { tag: "top", anchor: "top", system: 24, todo: 332 },         // 24 + 300 + 8
            { tag: "center", anchor: "center", system: 286, todo: 594 },  // (1080-508)/2 = 286
        ];
    }
    function test_shared_edge_stacks_by_real_height(data) {
        const out = Layout.place(edge(data.anchor), [
            { id: "todo", rank: 1, live: 200 },
            { id: "system", rank: 0, live: 300 },
        ], screenH);
        compare(out.system.y, data.system);
        compare(out.system.h, 300);
        compare(out.todo.y, data.todo);
        compare(out.todo.h, 200);
    }

    // ── the order of drawers on an edge: one list per edge ──
    function test_order_data() {
        return [
            { tag: "as listed", list: "system,todo", ids: ["todo", "system"], want: "system,todo" },
            { tag: "a drawer the list doesn't name goes last", list: "system,todo", ids: ["commands", "todo", "system"], want: "system,todo,commands" },
            { tag: "a name listed twice counts once", list: "todo,todo,system", ids: ["system", "todo"], want: "todo,system" },
            { tag: "empty list: by name", list: "", ids: ["todo", "system"], want: "system,todo" },
        ];
    }
    function test_order(data) {
        compare(Layout.order(data.list, data.ids).join(","), data.want);
    }

    // moving a drawer reorders only among the drawers on its edge; drawers on
    // the other edge keep their place in the list
    function test_move_data() {
        return [
            { tag: "to the top", list: "system,todo", ids: ["system", "todo"], id: "todo", to: 0, want: "todo,system" },
            { tag: "to the bottom", list: "system,todo", ids: ["system", "todo"], id: "system", to: 1, want: "todo,system" },
            { tag: "past a drawer on another edge", list: "a,b,c", ids: ["a", "c"], id: "c", to: 0, want: "c,b,a" },   // b keeps its slot
            { tag: "out of range is clamped", list: "system,todo", ids: ["system", "todo"], id: "system", to: 5, want: "todo,system" },
        ];
    }
    function test_move(data) {
        compare(Layout.move(data.list, data.ids, data.id, data.to), data.want);
    }

    function test_alone_and_taller_than_the_screen_is_cut_to_fit() {
        const out = Layout.place(edge("bottom"), [{ id: "todo", rank: 0, live: 2000 }], screenH);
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
                ds.push({ id: "d" + i, rank: i, live: 40 + rnd(900) });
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
