import QtQuick
import QtTest
import "../service"

// One drawer's window: what opens it and what closes it, whatever the edge and
// strip style. How a style looks is not tested here.
Item {
    id: top
    width: 100; height: 100

    readonly property var settings: ({
        width: 300, gap: 8, opacity: 96,
        hoverThickness: 6, hoverLength: "drawer", openDelay: 0, closeOnLeave: true, closeDelay: 0, pinOnClick: true,
        strip: true, stripStyle: "tab", stripClick: false, stripLabel: true, stripThickness: 6,
        stripMatch: true, stripLength: 120, stripOpacity: 70
    })
    // the drawer's stretch of a 1000 px edge
    readonly property var segment: ({ pos: 400, len: 200 })

    QtObject {
        id: fakeSvc
        property var rims: ({})
        property int frameOpened: 0
        property int asked: 0
        function askReserved() { fakeSvc.asked++; }
        function rimOn(screen, edge) { return fakeSvc.rims[edge] || 0; }
        function segmentsOn() { return { todo: top.segment }; }
    }
    QtObject {
        id: fakeCtl
        property var cfg: top.settings
        property string edge: "right"
        property string anchor: "end"
        property int count: 1
        property Component face: null
        property string drawerId: "todo"
        property string label: "TODO"
        property real restH
        property real stripLeast
        property string mode: ""
        property string openScreen: ""
        readonly property bool isOpen: mode !== ""
        function open(s, how) { openScreen = s; mode = how; }
        function close() { mode = ""; }
        function length() { return 200; }
        property Component body: Component {
            Item {
                property bool live: false
                property bool busy: false
                property real restHeight: 172
                property real maxHeight: 172
                implicitHeight: 172
                function focusInput() {}
                // keeps presses to itself, as buttons and fields do
                MouseArea { width: parent.width; height: 60; hoverEnabled: true }
            }
        }
    }
    // a live face, 40 px long, as a drawer may have
    Component {
        id: clock
        Item {
            id: face
            property string style
            property color ink
            property bool outlined
            property bool vertical
            implicitWidth: face.vertical ? 16 : 40
            implicitHeight: face.vertical ? 40 : 16
        }
    }
    Component { id: drawer; Drawer { ctl: fakeCtl; svc: fakeSvc; modelData: ({ name: "TEST-1" }) } }

    TestCase {
        name: "Drawer"
        when: windowShown
        property var win: null

        function start(edge, cfg) {
            fakeCtl.mode = "";
            fakeCtl.face = null;
            fakeCtl.edge = edge;
            fakeCtl.cfg = Object.assign({}, top.settings, cfg);
            win = drawer.createObject(null);
            waitForRendering(win.contentItem);
            mouseMove(win.contentItem, win.width / 2, win.height / 2);
        }
        function cleanup() { fakeSvc.rims = {}; if (win) win.destroy(); win = null; }

        // the point `along` the edge, `off` px in from it
        function at(edge, along, off) {
            if (edge === "left") return Qt.point(off, along);
            if (edge === "right") return Qt.point(win.width - 1 - off, along);
            if (edge === "top") return Qt.point(along, off);
            return Qt.point(along, win.height - 1 - off);
        }
        function point(edge, along, off) { const p = at(edge, along, off); mouseMove(win.contentItem, p.x, p.y); }

        function test_hovering_anywhere_along_the_drawer_opens_it_data() {
            const out = [];
            for (const style of ["tab", "cyber", "line", "bracket"])
                for (const edge of ["top", "right", "bottom", "left"])
                    for (const along of [402, 500, 598])
                        out.push({ tag: style + " " + edge + " " + along, style: style, edge: edge, along: along });
            return out;
        }
        function test_hovering_anywhere_along_the_drawer_opens_it(data) {
            start(data.edge, { stripStyle: data.style });
            compare(fakeCtl.mode, "");
            point(data.edge, data.along, 1);
            tryCompare(fakeCtl, "mode", "hover", 1000);
        }

        // Ryoku's frame reserves a thin rim on every edge. A pointer pushed
        // against the screen edge is on it, so the window reaches over it; a
        // real bar is left alone.
        function test_window_reaches_the_screen_edge_over_a_thin_rim_data() {
            return [
                { tag: "right", edge: "right", margins: [0, 0, -2, 0] },
                { tag: "top", edge: "top", margins: [0, -2, 0, 0] },
                { tag: "bottom", edge: "bottom", margins: [0, 0, 0, -2] },
                { tag: "left, where a bar is", edge: "left", margins: [0, 0, 0, 0] },
            ];
        }
        function test_window_reaches_the_screen_edge_over_a_thin_rim(data) {
            fakeSvc.rims = { top: 2, right: 2, bottom: 2 };
            start(data.edge, { stripLabel: false, stripThickness: 6 });
            const m = win.margins;
            compare([m.left, m.top, m.right, m.bottom], data.margins);
            point(data.edge, 500, 0);
            tryCompare(fakeCtl, "mode", "hover", 1000);
        }
        // the strip starts past the rim, and all of it still reacts
        function test_strip_keeps_its_depth_past_the_rim() {
            fakeSvc.rims = { right: 2 };
            start("right", { stripLabel: false, stripThickness: 6 });
            point("right", 500, 9); wait(60);
            compare(fakeCtl.mode, "");
            point("right", 500, 7);
            tryCompare(fakeCtl, "mode", "hover", 1000);
        }

        // A frame that opens later lies on top and takes the edge's last
        // pixels, so the window is opened again, above it.
        SignalSpy { id: remaps; signalName: "visibleChanged" }
        function test_window_goes_back_above_a_frame_that_opened_later_data() {
            return [
                { tag: "on an edge with a rim", rims: { right: 2 }, open: false, want: 2 },
                { tag: "no rim: menus stay on top", rims: {}, open: false, want: 0 },
                { tag: "not while the drawer is out", rims: { right: 2 }, open: true, want: 0 },
            ];
        }
        function test_window_goes_back_above_a_frame_that_opened_later(data) {
            fakeSvc.rims = data.rims;
            start("right", {});
            if (data.open) { fakeCtl.open("TEST-1", "key"); wait(300); }
            remaps.target = win; remaps.clear();
            fakeSvc.frameOpened++;
            wait(100);
            compare(remaps.count, data.want);
            compare(win.visible, true);
            if (data.open) { fakeCtl.close(); tryCompare(remaps, "count", 2, 1500); }
            remaps.target = null;
        }

        // Saving a setting makes Ryoku rebuild the plugin, open drawers and
        // all. The new window never sees the pointer leave.
        function test_rebuilt_while_open_data() {
            return [
                { tag: "pointer gone: closes", mode: "hover", cfg: {}, want: "" },
                { tag: "pinned: stays", mode: "pinned", cfg: {}, want: "pinned" },
                { tag: "told to stay", mode: "hover", cfg: { closeOnLeave: false }, want: "hover" },
            ];
        }
        function test_rebuilt_while_open(data) {
            start("right", data.cfg);
            win.destroy(); wait(20);
            fakeCtl.openScreen = "TEST-1"; fakeCtl.mode = data.mode;
            win = drawer.createObject(null);
            wait(1500);
            compare(fakeCtl.mode, data.want);
        }
        function test_rebuilt_under_the_pointer_stays_open() {
            start("right", {});
            win.destroy(); wait(20);
            fakeCtl.openScreen = "TEST-1"; fakeCtl.mode = "hover";
            win = drawer.createObject(null);
            waitForRendering(win.contentItem);
            point("right", 500, 100);
            wait(1500);
            compare(fakeCtl.mode, "hover");
        }

        // the default thickness must not be the same as any thinner one
        function test_thickness_counts_with_names_on() {
            start("right", { stripThickness: 2 });
            point("right", 500, 16); wait(60);
            compare(fakeCtl.mode, "");
            cleanup();
            start("right", { stripThickness: 6 });
            point("right", 500, 16);
            tryCompare(fakeCtl, "mode", "hover", 1000);
        }

        function test_hovering_beside_the_drawer_does_nothing_data() {
            return ["tab", "cyber", "line", "bracket"].map(s => ({ tag: s, style: s }));
        }
        function test_hovering_beside_the_drawer_does_nothing(data) {
            start("right", { stripStyle: data.style });
            point("right", 390, 1); wait(60);
            compare(fakeCtl.mode, "");
            point("right", 610, 1); wait(60);
            compare(fakeCtl.mode, "");
        }

        // a thin strip is still easy to hit
        function test_every_style_reaches_at_least_6px_in_data() { return test_hovering_beside_the_drawer_does_nothing_data(); }
        function test_every_style_reaches_at_least_6px_in(data) {
            start("right", { stripStyle: data.style, stripLabel: false, stripThickness: 6 });
            point("right", 500, 5);
            tryCompare(fakeCtl, "mode", "hover", 1000);
        }

        // all of what a style draws takes the pointer, and no more
        function test_zone_is_as_deep_as_the_style_data() {
            return [
                { tag: "cyber: out to its circuit line", style: "cyber", inside: 21, outside: 26 },
                { tag: "line: thin, though names are on", style: "line", inside: 7, outside: 12 },
            ];
        }
        function test_zone_is_as_deep_as_the_style(data) {
            start("right", { stripStyle: data.style, stripLabel: true, stripThickness: 6 });
            point("right", 500, data.outside); wait(60);
            compare(fakeCtl.mode, "");
            point("right", 500, data.inside);
            tryCompare(fakeCtl, "mode", "hover", 1000);
        }

        // names need 56 px, but Line never shows them
        function test_short_line_strip_keeps_its_length() {
            start("right", { stripStyle: "line", stripLabel: true, stripMatch: false, stripLength: 40 });
            point("right", 552, 1); wait(60);
            compare(fakeCtl.mode, "");
            point("right", 565, 1);
            tryCompare(fakeCtl, "mode", "hover", 1000);
        }

        function test_open_on_click_waits_for_the_click_data() { return test_hovering_beside_the_drawer_does_nothing_data(); }
        function test_open_on_click_waits_for_the_click(data) {
            start("right", { stripStyle: data.style, stripClick: true });
            point("right", 402, 1); wait(60);
            compare(fakeCtl.mode, "");
            const p = at("right", 402, 1);
            mouseClick(win.contentItem, p.x, p.y);
            compare(fakeCtl.mode, "hover");
        }

        function test_open_delay() {
            start("right", { openDelay: 200 });
            point("right", 500, 1); wait(60);
            compare(fakeCtl.mode, "");
            tryCompare(fakeCtl, "mode", "hover", 1000);
        }
        function test_leaving_closes_after_the_delay_data() {
            return [
                { tag: "cyber closes", cfg: { closeDelay: 200, stripStyle: "cyber" }, want: "" },
                { tag: "line closes", cfg: { closeDelay: 200, stripStyle: "line" }, want: "" },
                { tag: "bracket closes", cfg: { closeDelay: 200, stripStyle: "bracket" }, want: "" },
                { tag: "closes", cfg: { closeDelay: 200 }, want: "" },
                { tag: "stays when told to", cfg: { closeDelay: 0, closeOnLeave: false }, want: "hover" },
            ];
        }
        function test_leaving_closes_after_the_delay(data) {
            start("right", data.cfg);
            point("right", 500, 1);
            tryCompare(fakeCtl, "mode", "hover", 1000);
            point("right", 100, 200); wait(60);
            compare(fakeCtl.mode, "hover");
            wait(300);
            compare(fakeCtl.mode, data.want);
        }
        function test_no_strip_leaves_the_hover_zone() {
            start("right", { strip: false, hoverThickness: 6 });
            point("right", 500, 10); wait(60);
            compare(fakeCtl.mode, "");
            point("right", 500, 3);
            tryCompare(fakeCtl, "mode", "hover", 1000);
        }

        // ── using a drawer, and leaving it ──
        function click(edge, along, off) { const p = at(edge, along, off); mouseClick(win.contentItem, p.x, p.y); }
        // `off` 20 is on the content, which keeps the press; 100 is beside it
        function test_a_click_inside_keeps_it_until_a_click_elsewhere_data() {
            const out = [];
            for (const edge of ["top", "right", "bottom", "left"]) for (const off of [60, 150]) out.push({ tag: edge + " " + off, edge: edge, off: off });
            return out;
        }
        function test_a_click_inside_keeps_it_until_a_click_elsewhere(data) {
            start(data.edge, {});
            point(data.edge, 500, 1);
            tryCompare(fakeCtl, "mode", "hover", 1000);
            wait(300);
            compare(win.away.visible, false);
            click(data.edge, 450, data.off);
            compare(fakeCtl.mode, "used");
            point(data.edge, 100, 0); wait(60);
            compare(fakeCtl.mode, "used");
            tryCompare(win.away, "visible", true);
            // the unseen window leaves the drawer free
            const h = win.away.hole;
            compare(Math.round(win.vertical ? h.height : h.width), 200);
            verify(win.away.width > 0);
            mouseClick(win.away.contentItem, 5, 5);
            compare(fakeCtl.mode, "");
            tryCompare(win.away, "visible", false);
        }
        function test_a_click_elsewhere_data() {
            return [{ tag: "opened by a key", mode: "key", away: true }, { tag: "pinned", mode: "pinned", away: false }, { tag: "only hovered", mode: "hover", away: false }];
        }
        function test_a_click_elsewhere(data) {
            start("right", { closeOnLeave: false });
            fakeCtl.open("TEST-1", data.mode); wait(50);
            compare(win.away.visible, data.away);
        }
        function test_told_not_to_keep_it_a_click_changes_nothing() {
            start("right", { pinOnClick: false });
            point("right", 500, 1);
            tryCompare(fakeCtl, "mode", "hover", 1000);
            wait(300); click("right", 450, 150);
            compare(fakeCtl.mode, "hover");
        }

        // ── live faces ──
        function test_a_live_face_makes_a_short_strip_long_enough() {
            start("right", { stripMatch: false, stripLength: 40, stripStyle: "line" });
            fakeCtl.face = clock; wait(30);
            // held to the end of 400 to 600: its 40 px and 16 px on either side
            point("right", 520, 1); wait(60);
            compare(fakeCtl.mode, "");
            point("right", 532, 1);
            tryCompare(fakeCtl, "mode", "hover", 1000);
        }
    }
}
