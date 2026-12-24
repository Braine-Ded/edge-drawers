import QtQuick
import QtTest
import Quickshell.Io
import Quickshell.Hyprland
import Ryoku.PluginKit.Singletons
import "../service"
import "../service/leader.js" as Leader
import "../service/layout.js" as Layout

// What the service does with settings made in Ryoku Hub, which it only sees
// as a changed plugins.json.
Item {
    id: top
    Component { id: service; Main {} }
    Component { id: api; QtObject { property var pluginSettings: ({}) } }

    TestCase {
        name: "Main"
        property var svc: null

        function init() {
            Fake.reset();
            Leader.owner = null;
            Object.assign(Leader.state, { drawers: {}, pending: {}, arrangeScreen: "" });
        }
        function cleanup() { if (svc) svc.destroy(); svc = null; wait(0); }
        // as Ryoku does it: built first, its settings handed over after
        function start(settings) {
            svc = service.createObject(top);
            // assigned, not passed to createObject, which would turn arrays
            // into something Array.isArray says no to
            const a = api.createObject(svc);
            a.pluginSettings = settings;
            svc.pluginApi = a;
        }
        function saved() {
            return Fake.ran("ryoku-plugins-place").filter(c => c[2] === "settings").map(c => JSON.parse(c[3]));
        }

        // ── the Hub's Arrange switch ──
        function test_button_opens_the_arrange_view() {
            start({ arrangeNow: true });
            tryCompare(svc, "arrangeScreen", "TEST-1");
            // cleared at once: a shell restart now must not open it again
            compare(saved(), [{ arrangeNow: false }]);
        }
        // the Hub's button for a choice acts only when another option is picked
        function test_every_choice_in_the_hub_has_another_option() {
            const x = new XMLHttpRequest(); x.open("GET", Qt.resolvedUrl("../manifest.json"), false); x.send();
            for (const f of JSON.parse(x.responseText).metadata.settings)
                if (f.type === "choice") { verify(f.options.length > 1, f.key); verify(f.options.some(o => o.value === f.default), f.key); }
        }
        function test_button_pressed_while_running() {
            start({});
            compare(svc.arrangeScreen, "");
            svc.pluginApi.pluginSettings = { arrangeNow: true };
            tryCompare(svc, "arrangeScreen", "TEST-1");
        }
        // plugins.json can reload, and the service be rebuilt, before the
        // press has been cleared
        function test_leaving_does_not_reopen_it() {
            start({ arrangeNow: true });
            tryCompare(svc, "arrangeScreen", "TEST-1");
            svc.endArrange();
            svc.pluginApi.pluginSettings = { arrangeNow: true, stripOpacity: 50 };
            wait(20);
            compare(svc.arrangeScreen, "");
            cleanup();
            start({ arrangeNow: true });
            wait(20);
            compare(svc.arrangeScreen, "");
        }
        function test_button_works_again() {
            start({ arrangeNow: true });
            tryCompare(svc, "arrangeScreen", "TEST-1");
            svc.endArrange();
            svc.pluginApi.pluginSettings = { arrangeNow: false };
            svc.pluginApi.pluginSettings = { arrangeNow: true };
            tryCompare(svc, "arrangeScreen", "TEST-1");
        }
        // a copy on another monitor leaves it to the one that draws
        function test_only_the_leader_opens_it() {
            start({});
            const other = service.createObject(top);
            other.pluginApi = api.createObject(other, { pluginSettings: { arrangeNow: true } });
            wait(20);
            compare(other.arrangeScreen, "");
            other.destroy();
        }

        // a drawer opened by a key holds the keyboard, which the Hub needs
        function test_opening_the_hub_closes_the_drawer() {
            start({});
            const d = svc.drawer("todo");
            d.open("TEST-1", "key");
            d.openHub();
            compare(d.mode, "");
            compare(Fake.ran("ryoku-shell"), [["ryoku-shell", "hub", "open", "addons"]]);
        }

        // ── settings changed in the Hub ──
        // Ryoku's centred host hands the settings over once, at the start, and
        // never again, so its copy stays as it was in all of these.
        function hubWrites(settings) {
            Fake.output["bash"] = JSON.stringify([{ id: "edge-drawers", placement: { settings: settings, framePopout: { edge: "center" } } }]);
        }
        function front(app) { Hyprland.rawEvent({ name: "activewindow", data: app + ",A title" }); }
        function test_a_hub_change_shows_while_the_hub_is_in_front() {
            start({ stripThickness: 6 }); Fake.finishAll();
            front("ryoku-hub"); Fake.finishAll();
            hubWrites({ stripThickness: 18, stripStyle: "line" });
            tryVerify(() => { Fake.finishAll(); return svc.cfg.shared.stripThickness === 18; }, 3000);
            compare(svc.cfg.shared.stripStyle, "line");
        }
        function test_the_last_change_is_seen_when_the_hub_is_left() {
            start({ openDelay: 120 }); Fake.finishAll();
            front("ryoku-hub"); Fake.finishAll();
            hubWrites({ openDelay: 20 });
            front("kitty"); Fake.finishAll();
            compare(svc.cfg.shared.openDelay, 20);
        }
        function test_nothing_is_asked_while_the_hub_is_not_in_front() {
            start({}); front("ryoku-hub"); front("kitty");
            // let what was already asked for finish
            for (let i = 0; i < 4; i++) { Fake.finishAll(); wait(5); }
            const before = Fake.ran("bash").length;
            wait(1500); compare(Fake.ran("bash").length, before);
        }
        function test_the_hubs_arrange_button_works() {
            start({ arrangeNow: false }); Fake.finishAll();
            front("ryoku-hub"); hubWrites({ arrangeNow: true });
            tryVerify(() => { Fake.finishAll(); return svc.arrangeScreen === "TEST-1"; }, 3000);
        }
        // a drawer's own edit is kept, and not saved over the Hub's
        function test_a_drawers_edit_and_the_hubs_both_stay() {
            start({ openDelay: 120, todo: { width: 360 } }); Fake.finishAll();
            hubWrites({ openDelay: 20, todo: { width: 360 } });
            svc.set("todo/width", 400); svc.commit();
            for (let i = 0; i < 3; i++) Fake.finishAll();
            compare(svc.cfg.shared.openDelay, 20); compare(svc.cfg.todo.width, 400);
            compare(saved(), [{ todo: { width: 400 } }]);
        }

        // ── the quick view ──
        function placed(edge) {
            Fake.output["bash"] = JSON.stringify([{ id: "edge-drawers", placement: { framePopout: { edge: edge } } }]);
        }
        function moves() { return Fake.ran("ryoku-plugins-place").filter(c => c[2] === "framePopout"); }
        function test_quick_view_goes_back_to_the_centre() {
            placed("center");
            start({});
            Fake.finishAll();
            compare(moves().length, 0);
            placed("bottom");
            svc.pluginApi.pluginSettings = {};     // plugins.json reloaded
            Fake.finishAll();
            compare(moves(), [["ryoku-plugins-place", "edge-drawers", "framePopout", "center", "center"]]);
        }
        function test_quick_view_found_moved_at_start() {
            placed("top");
            start({});
            Fake.finishAll();
            compare(moves().length, 1);
        }

        // ── arranging ──
        // the tray's strip gets longer and shorter with its icons
        function test_a_drawer_moved_to_the_end_stays_there() {
            start({ layout: { right: { anchor: "end", items: ["system", "todo"], separators: [13, 72, 183] } }, system: { stripLength: 360 }, todo: { stripLength: 296 } });
            svc.setLayout(Layout.move(svc.layout, "system", -1000, svc.fit(1920, 1076)));
            const at = id => Math.round(svc.segmentsOn("right", 1076)[id].pos);
            compare([at("system"), at("todo")], [0, 1076 - 183 - 296]);
            svc.drawer("todo").stripLeast = 461; compare(at("system"), 0); verify(at("todo") >= 360 && at("todo") + 461 <= 1076);
            svc.drawer("todo").stripLeast = 40; compare([at("system"), at("todo")], [0, 1076 - 183 - 296]);
        }
        // how large the drawers are plays no part
        function test_a_drawers_size_moves_no_strip() {
            start({}); const before = JSON.stringify(svc.segmentsOn("right", 1000));
            svc.set("todo/height", 900); svc.set("todo/width", 700); compare(JSON.stringify(svc.segmentsOn("right", 1000)), before);
        }

        // ── open drawers that overlap ──
        function put(id, y, how, screen) { const d = svc.drawer(id); d.open(screen || "TEST-1", how); d.place = { x: 0, y: y, w: 100, h: 100 }; wait(0); return d; }
        function test_the_newest_lies_over_a_pinned_one() {
            start({}); const a = put("todo", 0, "pinned"), b = put("system", 50, "hover");
            compare([a.covered, a.covers, b.covered, b.covers], [true, false, false, true]); compare(a.mode, "pinned");
            b.close(); compare(a.covered, false);
        }
        function test_one_only_peeked_at_closes_when_covered() {
            start({}); const a = put("todo", 0, "hover"), b = put("system", 50, "hover");
            tryCompare(a, "mode", ""); compare(b.mode, "hover"); compare(b.covers, false);
        }
        function test_one_in_use_stays_under_a_peek() {
            start({}); const a = put("todo", 0, "used"); put("system", 50, "hover"); wait(20);
            compare(a.mode, "used"); compare(a.covered, true);
        }
        function test_side_by_side_or_on_another_screen_they_do_not_cover() {
            start({}); const a = put("todo", 0, "pinned"); put("system", 100, "pinned"); put("notes", 0, "pinned", "TEST-2");
            compare(svc.drawers.filter(d => d.covered || d.covers).length, 0);
        }
        function test_a_click_elsewhere_closes_all_in_use() {
            start({}); const a = put("todo", 0, "used"), b = put("system", 200, "key"), c = put("notes", 400, "pinned");
            svc.closeInUse("todo"); compare([a.mode, b.mode, c.mode], ["used", "", "pinned"]);
            svc.closeInUse(""); compare([a.mode, c.mode], ["", "pinned"]);
        }
        function test_clicked_it_comes_back_to_the_front() {
            start({}); const a = put("todo", 0, "pinned"), b = put("system", 50, "pinned");
            a.toFront(); compare([a.covered, b.covered], [false, true]);
        }

        // ── the frame's rim ──
        function test_rim_follows_the_frame_and_the_bars() {
            Hyprland.reserved = [2, 2, 2, 2];
            Config.normalizedFrameBars = { rails: {} };
            start({});
            compare(svc.rimOn({}, "right"), 2);
            Config.normalizedFrameBars = { rails: { right: { enabled: true, center: ["clock"] } } };
            compare(svc.rimOn({}, "right"), 0);
        }
        // a bar or the frame can change size without any window coming or going
        function test_reserved_space_is_asked_for_again_data() {
            return [
                { tag: "a window opens", act: () => Hyprland.rawEvent({ name: "openlayer", data: "x" }) },
                { tag: "a bar is moved or resized", act: () => Config.normalizedFrameBars = { rails: {} } },
                { tag: "a drawer's edge got longer or shorter", act: () => svc.askReserved() },
            ];
        }
        function test_reserved_space_is_asked_for_again(data) {
            start({}); wait(700);
            const before = Hyprland.refreshes;
            data.act();
            tryVerify(() => Hyprland.refreshes > before, 1500);
        }
        function test_frame_opening_is_noticed() {
            start({});
            const before = svc.frameOpened;
            Hyprland.rawEvent({ name: "openlayer", data: "some-window" });
            compare(svc.frameOpened, before);
            Hyprland.rawEvent({ name: "openlayer", data: "ryoku-frame" });
            compare(svc.frameOpened, before + 1);
        }

        // ── the Hub's fields ──
        // Ryoku seeds them from the manifest, the service falls back to its own
        function test_manifest_and_service_agree_on_defaults() {
            const xhr = new XMLHttpRequest();
            xhr.open("GET", Qt.resolvedUrl("../manifest.json"), false);
            xhr.send();
            start({});
            const fields = JSON.parse(xhr.responseText).metadata.settings;
            const got = {};
            for (const f of fields) got[f.key] = f.default;
            compare(got, svc.defaults.shared);
        }
    }
}
