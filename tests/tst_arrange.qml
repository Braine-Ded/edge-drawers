import QtQuick
import QtTest
import "../service"
import "../service/layout.js" as Layout

// The Arrange view driven with the mouse: a drawer slid along its edge, and one
// pulled off it and carried to another. 1920 x 1080; every drawer 100 long on
// the side edges and 200 on the top and bottom ones.
Item {
    id: root
    width: 10; height: 10

    component FakeDrawer: QtObject {
        id: fake
        required property string drawerId
        readonly property string label: fake.drawerId.toUpperCase()
        readonly property real stripLeast: 0
        property var strip: ({})            // its strip settings, when changed
        readonly property var cfg: Object.assign({ strip: true, stripMatch: true, stripLength: 120 }, fake.strip)
        readonly property string anchor: {
            const e = fakeSvc.layout ? Layout.edgeOf(fakeSvc.layout, fake.drawerId) : "";
            return e ? Layout.holdsTo(fakeSvc.layout[e], fake.drawerId) : "end";
        }
        function sizeStrip(px, len) { fake.strip = Object.assign({}, fake.strip, Layout.stripSettings(px, 0, len)); }
    }
    FakeDrawer { id: drawerA; drawerId: "a" }
    FakeDrawer { id: drawerB; drawerId: "b" }
    FakeDrawer { id: drawerC; drawerId: "c" }
    QtObject {
        id: fakeSvc
        property var layout
        property var sizes: ({ side: 100, flat: 200 })
        readonly property var drawers: [drawerA, drawerB, drawerC]
        function drawer(id) { return fakeSvc.drawers.find(d => d.drawerId === id); }
        function setLayout(l) { fakeSvc.layout = Layout.normalize(l, ["a", "b", "c"]); }
        function size(edge) { return Layout.vertical(edge) ? fakeSvc.sizes.side : fakeSvc.sizes.flat; }
        function segmentsOn(edge, length) {
            const e = fakeSvc.layout[edge];
            return Layout.segments(e, e.items.map(() => fakeSvc.size(edge)), length);
        }
        function fit(w, h) {
            const f = { length: {}, sizes: {} };
            for (const e of Layout.EDGES) {
                f.length[e] = Layout.vertical(e) ? h : w;
                f.sizes[e] = { a: fakeSvc.size(e), b: fakeSvc.size(e), c: fakeSvc.size(e) };
            }
            return f;
        }
        property int ended: 0
        function endArrange() { fakeSvc.ended++; }
    }
    Component { id: viewC; ArrangeView { svc: fakeSvc; modelData: ({ name: "TEST-1" }); width: 1920; height: 1080 } }

    TestCase {
        name: "Arrange"
        when: windowShown
        property var win: null
        function edge(anchor, items, separators) { return { anchor: anchor, items: items, separators: separators }; }
        function start(edges) {
            fakeSvc.ended = 0;
            for (const d of fakeSvc.drawers) d.strip = {};
            fakeSvc.sizes = { side: 100, flat: 200 };
            fakeSvc.setLayout(edges);
            win = viewC.createObject(null);
            win.visible = true;
            waitForRendering(win.contentItem);
        }
        // by its very end, which with strips on is for changing their length
        function noStrips() { for (const d of fakeSvc.drawers) d.strip = { strip: false }; wait(0); }
        function cleanup() { if (win) win.destroy(); win = null; wait(0); }
        function at(e) {
            const s = fakeSvc.segmentsOn(e, Layout.vertical(e) ? 1080 : 1920);
            return fakeSvc.layout[e].items.map(id => id + Math.round(s[id].pos)).join(" ");
        }
        function press(x, y, button) { mousePress(win.contentItem, x, y, button); }
        function go(x, y, x2, y2, button) {
            for (let i = 1; i <= 12; i++) mouseMove(win.contentItem, x + (x2 - x) * i / 12, y + (y2 - y) * i / 12, -1, button);
        }
        function drag(x, y, x2, y2, button) {
            press(x, y, button); go(x, y, x2, y2, button); mouseRelease(win.contentItem, x2, y2, button);
        }
        function rect(id) { const r = findChild(win.contentItem, "drawer:" + id); return [r.x, r.y, r.width, r.height].map(Math.round); }
        function release(x, y, button) { mouseRelease(win.contentItem, x, y, button === undefined ? Qt.LeftButton : button); }
        // a 400-500, b 600-700, c 800-900 on the right edge
        readonly property var three: ({ right: edge("end", ["a", "b", "c"], [24, 100, 100, 180]) })

        // ── a strip's length ──
        function strip(id) { const r = findChild(findChild(win.contentItem, "drawer:" + id), "strip"); return [r.x, r.y, r.width, r.height].map(Math.round); }
        function test_the_free_end_of_a_strip_can_be_dragged_data() {
            // a 200 long drawer; taken at the end that is not at the anchor
            return [
                { tag: "end", edge: "right", anchor: "end", x: 1890, y: 5, by: 60, len: 140, box: [0, 60, 56, 140] },
                { tag: "start", edge: "right", anchor: "start", x: 1890, y: 195, by: -60, len: 140, box: [0, 0, 56, 140] },
                { tag: "center, both ways", edge: "right", anchor: "center", x: 1890, y: 5, by: 30, len: 140, box: [0, 30, 56, 140] },
                { tag: "along the top", edge: "top", anchor: "end", x: 5, y: 20, by: 60, len: 140, box: [60, 0, 140, 56] },
                { tag: "not shorter than 40", edge: "right", anchor: "end", x: 1890, y: 5, by: 190, len: 40, box: [0, 160, 56, 40] },
            ];
        }
        function test_the_free_end_of_a_strip_can_be_dragged(data) {
            const layout = {}; layout[data.edge] = edge(data.anchor, ["a"], [100, 100]); start(layout);
            fakeSvc.sizes = { side: 200, flat: 200 }; wait(20);
            const r = rect("a"), flat = data.edge === "top", x = flat ? r[0] + data.x : data.x, y = flat ? data.y : r[1] + data.y, before = at(data.edge);
            drag(x, y, flat ? x + data.by : x, flat ? y : y + data.by, Qt.LeftButton);
            compare(drawerA.strip, { stripMatch: false, stripLength: data.len }); compare(strip("a"), data.box);
            compare(at(data.edge), before);    // the drawer itself stays
        }
        function test_a_strip_dragged_as_long_as_its_drawer_follows_it_again() {
            start({ right: edge("end", ["a"], [100, 100]) });
            drawerA.strip = { stripMatch: false, stripLength: 50 }; wait(20);
            const r = rect("a"); compare(strip("a"), [0, 50, 56, 50]);
            drag(1890, r[1] + 55, 1890, r[1] - 40, Qt.LeftButton);
            compare(drawerA.cfg.stripMatch, true);
        }
        function test_plus_and_minus_change_the_selected_strip() {
            start({ right: edge("end", ["a"], [100, 100]) });
            keyClick(Qt.Key_Minus); compare(drawerA.cfg.stripLength, 92);
            keyClick(Qt.Key_Minus, Qt.ControlModifier); compare(drawerA.cfg.stripLength, 91);
            keyClick(Qt.Key_Plus); compare(drawerA.cfg.stripLength, 99);
        }
        function test_without_strips_there_are_no_ends() {
            start({ right: edge("end", ["a"], [100, 100]) });
            drawerA.strip = { strip: false }; wait(20);
            verify(!findChild(findChild(win.contentItem, "drawer:a"), "strip-start").visible);
        }

        // ── along its edge, like a browser tab ──
        function test_along_the_edge_data() {
            return [
                { tag: "into free space", from: 650, to: 680, at: "a400 b630 c800" },
                { tag: "stops short of a neighbour it covers less than half", from: 650, to: 790, at: "a400 b700 c800" },
                // c steps back by b's length and 8 px, b lands where it is
                { tag: "past one: its front edge is over the middle", from: 650, to: 860, at: "a400 c692 b810" },
                { tag: "past one, upward", from: 650, to: 440, at: "b390 a508 c800" },
                { tag: "past several at once", from: 850, to: 430, at: "c380 a508 b708" },
                { tag: "all the way to the top", from: 850, to: 0, at: "c0 a508 b708" },
                { tag: "all the way to the bottom", from: 450, to: 1079, at: "b492 c692 a980" },
                { tag: "a little off its edge", from: 650, to: 680, x2: 1870, at: "a400 b630 c800" },
            ];
        }
        function test_along_the_edge(data) {
            start(three);
            drag(1890, data.from, data.x2 || 1890, data.to, Qt.LeftButton);
            compare(at("right"), data.at);
        }
        // wherever it is grabbed, the drawer decides, not the pointer
        function test_swap_does_not_depend_on_where_it_is_grabbed() {
            for (const grab of [5, 50, 95]) {
                start(three); noStrips();
                drag(1890, 600 + grab, 1890, 600 + grab + 150, Qt.LeftButton);
                compare(at("right"), "a400 b700 c800");
                cleanup();
                start(three); noStrips();
                drag(1890, 600 + grab, 1890, 600 + grab + 160, Qt.LeftButton);
                compare(fakeSvc.layout.right.items, ["a", "c", "b"]);
                cleanup();
            }
        }
        function test_it_follows_the_pointer_over_its_neighbour() {
            start(three);
            press(1890, 650, Qt.LeftButton);
            for (const y of [660, 700, 745, 780, 850, 1000]) {
                mouseMove(win.contentItem, 1890, y, -1, Qt.LeftButton);
                compare(rect("b"), [1864, y - 50, 56, 100]);
            }
            release(1890, 1000);
        }
        function test_shaking_at_the_swap_changes_nothing() {
            start(three);
            press(1890, 650, Qt.LeftButton);
            go(1890, 650, 1890, 810, Qt.LeftButton);
            const order = JSON.stringify(fakeSvc.layout.right.items);
            for (const y of [807, 811, 806, 810]) {
                mouseMove(win.contentItem, 1890, y, -1, Qt.LeftButton);
                compare(JSON.stringify(fakeSvc.layout.right.items), order);
            }
            go(1890, 806, 1890, 650, Qt.LeftButton);
            compare(at("right"), "a400 b600 c800");     // back where it was, all of it
            release(1890, 650);
        }
        function test_into_a_corner_stays_on_the_edge() {
            start(three);
            drag(1890, 450, 1900, 1, Qt.LeftButton);
            compare(at("right"), "a0 b600 c800");
            compare(at("top"), "");
        }

        // ── off its edge, in the hand ──
        readonly property var both: ({
            right: edge("end", ["c"], [24, 480]),                // c 500-600
            top: edge("end", ["a", "b"], [24, 400, 300])          // a 820-1020, b 1420-1620
        })
        function test_a_short_pull_takes_it_off_data() {
            return [
                { tag: "20 px: still on", dx: 20, button: Qt.LeftButton, x: 1864 },
                { tag: "30 px: in the hand", dx: 30, button: Qt.LeftButton, x: 1834 },
                { tag: "right button: at once", dx: 10, button: Qt.RightButton, x: 1854 },
            ];
        }
        function test_a_short_pull_takes_it_off(data) {
            start(both);
            press(1890, 550, data.button);
            mouseMove(win.contentItem, 1890 - data.dx, 550, -1, data.button);
            wait(300);
            compare(rect("c"), [data.x, 500, 56, 100]);
            release(1890 - data.dx, 550, data.button);
        }
        function test_in_the_hand_it_follows_everywhere_and_keeps_its_shape() {
            start(both);
            press(1890, 550, Qt.LeftButton);
            go(1890, 550, 1500, 700, Qt.LeftButton); wait(300);
            for (const p of [[1500, 700], [600, 800], [400, 300], [700, 200]]) {
                mouseMove(win.contentItem, p[0], p[1], -1, Qt.LeftButton);
                compare(rect("c"), [p[0] - 26, p[1] - 50, 56, 100]);
            }
            release(700, 200);
        }
        function test_near_an_edge_it_turns_and_clicks_on() {
            start(both);
            press(1890, 550, Qt.LeftButton);
            go(1890, 550, 1200, 30, Qt.LeftButton); wait(300);
            compare(rect("c"), [1100, 0, 200, 56]);
            compare(findChild(win.contentItem, "landing").visible, false);       // it is where it lands
            // and there it slides like on its own edge
            mouseMove(win.contentItem, 1210, 40, -1, Qt.LeftButton);
            compare(rect("c"), [1110, 0, 200, 56]);
            release(1210, 40);
            compare(at("top"), "a820 c1110 b1420");
        }
        function test_let_go_it_snaps_to_the_closest_edge_data() {
            return [
                { tag: "top, before the others", x: 400, y: 200, top: "c300 a820 b1420" },
                { tag: "top, between them", x: 1200, y: 200, top: "a820 c1100 b1420" },
                { tag: "top, after them", x: 1800, y: 20, top: "a820 b1420 c1700" },
                { tag: "bottom", x: 300, y: 1000, bottom: "c200" },
                { tag: "left", x: 200, y: 700, left: "c650" },
                { tag: "back to its own", x: 1600, y: 400, right: "c350" },
            ];
        }
        function test_let_go_it_snaps_to_the_closest_edge(data) {
            start(both);
            press(1890, 550, Qt.LeftButton);
            go(1890, 550, 1400, 760, Qt.LeftButton);
            go(1400, 760, data.x, data.y, Qt.LeftButton);
            wait(300);
            const l = findChild(win.contentItem, "landing"), e = ["top", "bottom", "left", "right"].find(e => data[e]);
            if (data.y !== 20) verify(l.visible);
            const shown = [l.x, l.y, l.width, l.height].map(Math.round);
            release(data.x, data.y);
            compare(at(e), data[e]);
            // it was shown where it lands, and glides there
            wait(500);
            compare(rect("c"), shown);
        }
        function test_the_others_keep_their_places_when_it_leaves() {
            start(three);
            drag(1890, 650, 300, 1000, Qt.LeftButton);
            compare(at("right"), "a400 c800");
            compare(at("bottom"), "b200");
        }
        function test_a_tight_spot_makes_room() {
            start({ right: edge("end", ["c"], [24, 480]), top: edge("end", ["a", "b"], [24, 20, 300]) });  // a 1200, b 1420
            drag(1890, 550, 1410, 20, Qt.LeftButton);
            compare(at("top"), "a1102 c1310 b1518");
        }
        function test_a_quick_flick_counts() {
            start(both);
            press(1890, 550, Qt.LeftButton);
            mouseMove(win.contentItem, 300, 1070, -1, Qt.LeftButton);
            release(300, 1070);
            compare(at("bottom"), "c200");
        }
        function test_with_any_anchor_data() {
            const held = Object.assign(edge("end", ["a", "b"], [0, 0, 300]), { stretches: 1 });   // a 0, b 1420
            const heldEnd = Object.assign(edge("start", ["a", "b"], [300, 0, 0]), { stretches: 1 }); // a 300, b 1720
            const start = edge("start", ["a", "b"], [300, 400, 24]);                                 // a 300, b 900
            const center = edge("center", ["a", "b"], [24, 400, 24]);                                // a 560, b 1160
            return [
                { tag: "start, before", top: start, x: 150, at: "c50 a300 b900" },
                { tag: "start, between", top: start, x: 700, at: "a300 c600 b900" },
                { tag: "start, to the end", top: start, x: 1850, at: "a300 b900 c1720" },
                { tag: "held at the start, after it", top: held, x: 700, at: "a0 c600 b1420" },
                { tag: "held at the end, before it", top: heldEnd, x: 1200, at: "a300 c1100 b1720" },
                { tag: "center, between", top: center, x: 960, at: "a560 c860 b1160" },
                { tag: "center, before: the rest balances it", top: center, x: 300, at: "c200 a920 b1520" },
                { tag: "a lone drawer, held at the far end", top: edge("end", [], [24]), x: 60, at: "c0" },
            ];
        }
        function test_with_any_anchor(data) {
            start({ right: edge("end", ["c"], [24, 480]), top: data.top });
            drag(1890, 550, data.x, 10, Qt.LeftButton);
            compare(at("top"), data.at);
        }
        // what is held at an end stays held when another drawer is dragged
        function test_held_drawers_stay_held() {
            start({ right: Object.assign(edge("end", ["a", "b"], [0, 0, 300]), { stretches: 1 }) });   // a 0, b 680
            drag(1890, 730, 1890, 700, Qt.LeftButton);
            compare(at("right"), "a0 b650");
            fakeSvc.sizes = { side: 80, flat: 200 };
            compare(at("right"), "a0 b670");
            fakeSvc.sizes = { side: 100, flat: 200 };
        }
        function test_pushed_to_the_far_end_it_is_held() {
            start(three);
            drag(1890, 450, 1890, 5, Qt.LeftButton);
            fakeSvc.sizes = { side: 80, flat: 200 };
            compare(at("right").split(" ")[0], "a0");
            fakeSvc.sizes = { side: 100, flat: 200 };
        }

        // ── found in review ──
        // brought from another edge it reaches both ends, past what is there
        function test_from_another_edge_to_the_very_end_data() {
            return [
                { tag: "end, neighbour near it", b: 24, x: 1910, at: ["b", "c"], c: 1720 },
                { tag: "end, neighbour at it", b: 0, x: 1910, at: ["b", "c"], c: 1720 },
                { tag: "start, neighbour at it", b: 1720, x: 5, at: ["c", "b"], c: 0 },
                { tag: "end, grabbed by its first px", b: 0, x: 1910, at: ["b", "c"], c: 1720, grab: 502 },
                { tag: "start, grabbed by its last px", b: 1720, x: 5, at: ["c", "b"], c: 0, grab: 598 },
            ];
        }
        function test_from_another_edge_to_the_very_end(data) {
            start({ right: edge("end", ["c"], [24, 480]), top: edge("end", ["b"], [24, data.b]) });
            noStrips();
            const y = data.grab || 550;
            press(1890, y, Qt.LeftButton);
            go(1890, y, 960, 200, Qt.LeftButton);
            go(960, 200, data.x, 5, Qt.LeftButton);
            release(data.x, 5);
            compare(fakeSvc.layout.top.items, data.at);
            const s = fakeSvc.segmentsOn("top", 1920);
            compare(Math.round(s.c.pos), data.c);
        }
        // clicked onto another edge, neighbours step aside by the same rule
        function test_swaps_alike_on_another_edge() {
            start({ right: edge("end", ["c"], [24, 480]), top: edge("end", ["b"], [24, 300]) });    // b 1420-1620
            press(1890, 550, Qt.LeftButton);
            go(1890, 550, 1000, 300, Qt.LeftButton);
            go(1000, 300, 1000, 20, Qt.LeftButton);
            go(1000, 20, 1420, 20, Qt.LeftButton);          // front edge at 1520, b's middle
            compare(fakeSvc.layout.top.items, ["c", "b"]);
            go(1420, 20, 1430, 20, Qt.LeftButton);
            compare(fakeSvc.layout.top.items, ["b", "c"]);
            for (const x of [1426, 1431, 1424]) {           // no flicker
                mouseMove(win.contentItem, x, 20, -1, Qt.LeftButton);
                compare(fakeSvc.layout.top.items, ["b", "c"]);
            }
            go(1424, 20, 1000, 20, Qt.LeftButton);
            compare(at("top"), "c900 b1420");
            release(1000, 20);
        }
        function test_caught_while_it_glides_it_stays_in_the_hand() {
            start(both);
            press(1890, 550, Qt.LeftButton);
            go(1890, 550, 1300, 800, Qt.LeftButton); wait(300);
            keyClick(Qt.Key_Escape);
            release(1300, 800);
            const r = findChild(win.contentItem, "drawer:c");
            const x = r.x + r.width / 2, y = r.y + r.height / 2;
            verify(x < 1800);
            press(x, y, Qt.LeftButton);
            mouseMove(win.contentItem, x + 6, y, -1, Qt.LeftButton);
            verify(Math.abs(r.x + r.width / 2 - x) < 120, "jumped to " + r.x);
            release(x + 6, y);
        }
        function test_the_other_button_does_not_drop_it_data() {
            return [{ tag: "left first", a: Qt.LeftButton, b: Qt.RightButton }, { tag: "right first", a: Qt.RightButton, b: Qt.LeftButton }];
        }
        function test_the_other_button_does_not_drop_it(data) {
            start(both);
            press(1890, 550, data.a);
            go(1890, 550, 1200, 700, data.a);
            mousePress(win.contentItem, 1200, 700, data.b);
            verify(win.drag !== null);
            // letting go of the second one can't be played here: QtTest reports
            // every button up
            go(1200, 700, 300, 1000, data.a | data.b);
            release(300, 1000, data.a);
            verify(win.drag === null);
            compare(at("bottom"), "c200");
        }
        function test_a_drawer_that_grows_while_dragged() {
            start(three);
            press(1890, 850, Qt.LeftButton);
            go(1890, 850, 1890, 1000, Qt.LeftButton);
            fakeSvc.sizes = { side: 90, flat: 200 };
            go(1890, 1000, 1890, 1079, Qt.LeftButton); wait(300);
            compare(rect("c"), [1864, 990, 56, 90]);
            compare(at("right").split(" ")[2], "c990");
            release(1890, 1079);
            fakeSvc.sizes = { side: 100, flat: 200 };
        }

        // ── the card in the middle ──
        function test_the_card_turns_it_off_and_it_comes_back() {
            start(both);
            drag(1890, 550, 960, 540, Qt.LeftButton);
            compare(Layout.edgeOf(fakeSvc.layout, "c"), "");
            wait(500);
            const r = win.trayRect("c");
            drag(r.x + r.w / 2, r.y + r.h / 2, 10, 300, Qt.LeftButton);
            compare(at("left"), "c250");
        }

        // ── Escape ──
        function test_escape_puts_it_back_and_stays() {
            start(both);
            const before = JSON.stringify(fakeSvc.layout);
            press(1890, 550, Qt.LeftButton);
            go(1890, 550, 300, 900, Qt.LeftButton);
            keyClick(Qt.Key_Escape);
            compare(JSON.stringify(fakeSvc.layout), before);
            compare(fakeSvc.ended, 0);
            go(300, 900, 400, 1000, Qt.LeftButton);     // the button is still down
            release(400, 1000);
            compare(JSON.stringify(fakeSvc.layout), before);
            wait(500);
            compare(rect("c"), [1864, 500, 56, 100]);
            keyClick(Qt.Key_Escape);
            compare(fakeSvc.ended, 1);
        }
    }
}
