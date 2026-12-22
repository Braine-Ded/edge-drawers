import QtQuick
import QtTest
import "../service"
import "../service/layout.js" as Layout

// The Arrange view driven with the mouse: a drag along an edge, and one to
// another edge with the right button. 1920 x 1080; every drawer 100 long on
// the side edges and 200 on the top and bottom ones.
Item {
    id: root
    width: 10; height: 10

    QtObject {
        id: fakeSvc
        property var layout
        property var sizes: ({ side: 100, flat: 200 })
        readonly property var drawers: ["a", "b", "c"].map(id => ({ drawerId: id, label: id.toUpperCase() }))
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
        function endArrange() {}
    }
    Component { id: viewC; ArrangeView { svc: fakeSvc; modelData: ({ name: "TEST-1" }); width: 1920; height: 1080 } }

    TestCase {
        name: "Arrange"
        when: windowShown
        property var win: null
        function edge(anchor, items, separators) { return { anchor: anchor, items: items, separators: separators }; }
        function start(edges) {
            fakeSvc.setLayout(edges);
            win = viewC.createObject(null);
            win.visible = true;
            waitForRendering(win.contentItem);
        }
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
        // a 400-500, b 600-700, c 800-900 on the right edge
        readonly property var three: ({ right: edge("end", ["a", "b", "c"], [24, 100, 100, 180]) })

        // ── left button: along the edge ──
        function test_left_drag_data() {
            return [
                { tag: "into free space", from: 650, to: 680, at: "a400 b630 c800" },
                { tag: "stops at a neighbour until the pointer is over its middle", from: 650, to: 840, at: "a400 b700 c800" },
                { tag: "past one drawer", from: 650, to: 860, at: "a400 c600 b810" },
                { tag: "past one drawer, upward", from: 650, to: 440, at: "b390 a600 c800" },
                { tag: "past several at once", from: 850, to: 430, at: "c380 a600 b800" },
                { tag: "all the way to the top", from: 850, to: 0, at: "c0 a600 b800" },
                { tag: "far from its edge: still only along it", from: 650, to: 680, x2: 900, at: "a400 b630 c800" },
            ];
        }
        function test_left_drag(data) {
            start(three);
            drag(1890, data.from, data.x2 || 1890, data.to, Qt.LeftButton);
            compare(at("right"), data.at);
        }
        function test_left_drag_into_a_corner_stays_on_the_edge() {
            start(three);
            drag(1890, 450, 1900, 1, Qt.LeftButton);
            compare(at("right"), "a0 b600 c800");
            compare(at("top"), "");
        }
        function test_crossing_back_undoes_it() {
            start(three);
            press(1890, 650, Qt.LeftButton);
            go(1890, 650, 1890, 430, Qt.LeftButton);
            compare(at("right"), "b380 a600 c800");
            go(1890, 430, 1890, 650, Qt.LeftButton);
            compare(at("right"), "a400 b600 c800");
            mouseRelease(win.contentItem, 1890, 650, Qt.LeftButton);
        }

        // ── right button: to another edge, where the pointer is ──
        readonly property var both: ({
            right: edge("end", ["c"], [24, 480]),                // c 500-600
            top: edge("end", ["a", "b"], [24, 400, 300])          // a 820-1020, b 1420-1620
        })
        function test_right_drag_data() {
            return [
                // grabbed in the middle, so its middle lands under the pointer
                { tag: "before the others", x: 400, y: 20, top: "c300 a820 b1420" },
                { tag: "between them", x: 1200, y: 20, top: "a820 c1100 b1420" },
                { tag: "after them", x: 1800, y: 20, top: "a820 b1420 c1700" },
                { tag: "at the very end", x: 1900, y: 1, top: "a820 b1420 c1720" },
                { tag: "an empty edge", x: 300, y: 1070, bottom: "c200" },
                { tag: "an empty side edge", x: 10, y: 700, left: "c650" },
                { tag: "its own edge", x: 1890, y: 300, right: "c250" },
            ];
        }
        function test_right_drag(data) {
            start(both);
            drag(1890, 550, data.x, data.y, Qt.RightButton);
            for (const e of ["top", "bottom", "left", "right"]) if (data[e]) compare(at(e), data[e]);
        }
        // whatever the anchor, and beside a drawer that is held
        function test_right_drag_with_any_anchor_data() {
            const held = Object.assign(edge("end", ["a", "b"], [0, 0, 300]), { stretches: 1 });   // a 0, b 1420
            const heldEnd = Object.assign(edge("start", ["a", "b"], [300, 0, 0]), { stretches: 1 }); // a 300, b 1720
            const start = edge("start", ["a", "b"], [300, 400, 24]);                                 // a 300, b 900
            const center = edge("center", ["a", "b"], [24, 400, 24]);                                // a 560, b 1160
            return [
                { tag: "start, before", top: start, x: 150, at: "c50 a300 b900" },
                { tag: "start, between", top: start, x: 700, at: "a300 c600 b900" },
                { tag: "start, after", top: start, x: 1500, at: "a300 b900 c1400" },
                { tag: "start, to the end", top: start, x: 1880, at: "a300 b900 c1720" },
                { tag: "held at the start, after it", top: held, x: 700, at: "a0 c600 b1420" },
                { tag: "held at the end, before it", top: heldEnd, x: 1200, at: "a300 c1100 b1720" },
                { tag: "center, between", top: center, x: 960, at: "a560 c860 b1160" },
                { tag: "a lone drawer, held at the far end", top: edge("end", [], [24]), x: 5, at: "c0" },
            ];
        }
        function test_right_drag_with_any_anchor(data) {
            start({ right: edge("end", ["c"], [24, 480]), top: data.top });
            drag(1890, 550, data.x, 10, Qt.RightButton);
            compare(at("top"), data.at);
        }
        // it follows the pointer though the rest of the edge moves the other way
        function test_left_drag_with_a_center_anchor() {
            start({ right: edge("center", ["a", "b"], [24, 100, 24]) });   // a 390, b 590
            drag(1890, 440, 1890, 400, Qt.LeftButton);
            compare(at("right"), "a350 b630");
        }
        function test_a_quick_flick_counts() {
            start(both);
            press(1890, 550, Qt.RightButton);
            mouseMove(win.contentItem, 300, 1070, -1, Qt.RightButton);
            mouseRelease(win.contentItem, 300, 1070, Qt.RightButton);
            compare(at("bottom"), "c200");
        }
        function test_right_drag_shows_where_it_will_land() {
            start(both);
            press(1890, 550, Qt.RightButton);
            go(1890, 550, 1200, 20, Qt.RightButton);
            compare(at("top"), "a820 c1100 b1420");
            go(1200, 20, 300, 1070, Qt.RightButton);
            compare(at("top"), "a820 b1420");
            compare(at("bottom"), "c200");
            mouseRelease(win.contentItem, 300, 1070, Qt.RightButton);
        }
        function test_dropped_where_it_barely_fits_makes_room() {
            start({ right: edge("end", ["c"], [24, 480]), top: edge("end", ["a", "b"], [24, 20, 300]) });  // a 1200, b 1420
            drag(1890, 550, 1410, 20, Qt.RightButton);
            compare(fakeSvc.layout.top.items, ["a", "c", "b"]);
            compare(at("top"), "a1004 c1212 b1420");
        }
        function test_middle_turns_it_off_and_either_button_brings_it_back_data() {
            return [{ tag: "right", button: Qt.RightButton }, { tag: "left", button: Qt.LeftButton }];
        }
        function test_middle_turns_it_off_and_either_button_brings_it_back(data) {
            start(both);
            drag(1890, 550, 960, 540, Qt.RightButton);
            compare(Layout.edgeOf(fakeSvc.layout, "c"), "");
            wait(50);
            const r = win.trayRect("c");
            drag(r.x + r.w / 2, r.y + r.h / 2, 10, 300, data.button);
            compare(at("left"), "c250");
        }
    }
}
