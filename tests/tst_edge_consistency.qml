import QtQuick
import QtTest
import "../service/layout.js" as Layout
import "../service/settings.js" as Settings

// What a user sees on one edge, computed the way Drawer.qml computes it:
// each drawer's segment from Layout.place, its panel and strip from
// Layout.span (strip "as long as the drawer" = the panel's live height).
TestCase {
    name: "EdgeConsistency"
    readonly property real screenH: 1080

    function seen(edge, drawers) {
        const seg = Layout.place(edge, drawers, screenH);
        return drawers.map(d => ({ id: d.id, panel: Layout.span(seg[d.id], edge.anchor, d.live), strip: Layout.span(seg[d.id], edge.anchor, d.live) }))
            .sort((a, b) => a.panel.y - b.panel.y);
    }
    // the live todo and system drawers: todo shows 4 of 10 rows
    readonly property var todo: ({ id: "todo", rank: 1, live: 262 })
    readonly property var system: ({ id: "system", rank: 0, live: 357 })

    function test_space_between_drawers_is_what_the_setting_says_data() {
        return [{ tag: "bottom", anchor: "bottom" }, { tag: "top", anchor: "top" }, { tag: "center", anchor: "center" }];
    }
    function test_space_between_drawers_is_what_the_setting_says(data) {
        const v = seen({ anchor: data.anchor, offset: 16, spacing: 8, margin: 8 }, [todo, system]);
        compare(v[1].panel.y - (v[0].panel.y + v[0].panel.h), 8, "visible gap between the two drawers");
    }

    // every step moves the drawers, until the stack reaches the far end of
    // the screen (block 627 px: 16 + 627 + 400 > 1080 - 8 would not fit)
    function test_distance_from_end_moves_the_drawers_data() {
        return [{ tag: "16 -> 216", from: 16, to: 216 }, { tag: "16 -> 400", from: 16, to: 400 }];
    }
    function test_distance_from_end_moves_the_drawers(data) {
        const a = seen({ anchor: "bottom", offset: data.from, spacing: 8, margin: 8 }, [todo, system]);
        const b = seen({ anchor: "bottom", offset: data.to, spacing: 8, margin: 8 }, [todo, system]);
        compare(a[1].panel.y - b[1].panel.y, data.to - data.from, "the drawer at the anchor moves by the change");
    }

    // whatever the stored order says, every drawer gets its own position
    function test_two_drawers_cannot_share_an_order_position() {
        for (const list of ["", "todo,todo", "system,system,todo", "x,y"]) {
            const ranks = Layout.order(list, ["todo", "system"]);
            compare(ranks.length, 2, list);
            verify(ranks[0] !== ranks[1], list);
        }
    }
}
