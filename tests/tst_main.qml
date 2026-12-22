import QtQuick
import QtTest
import Quickshell.Io
import Quickshell.Hyprland
import Ryoku.PluginKit.Singletons
import "../service"
import "../service/leader.js" as Leader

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
            svc.pluginApi = api.createObject(svc, { pluginSettings: settings });
        }
        function saved() {
            return Fake.ran("ryoku-plugins-place").filter(c => c[2] === "settings").map(c => JSON.parse(c[3]));
        }

        // ── the Arrange button ──
        function test_button_opens_the_arrange_view() {
            start({ arrangeNow: "open" });
            tryCompare(svc, "arrangeScreen", "TEST-1");
            // cleared at once: a shell restart now must not open it again
            compare(saved(), [{ arrangeNow: "" }]);
        }
        function test_button_pressed_while_running() {
            start({});
            compare(svc.arrangeScreen, "");
            svc.pluginApi.pluginSettings = { arrangeNow: "open" };
            tryCompare(svc, "arrangeScreen", "TEST-1");
        }
        // plugins.json can reload, and the service be rebuilt, before the
        // press has been cleared
        function test_leaving_does_not_reopen_it() {
            start({ arrangeNow: "open" });
            tryCompare(svc, "arrangeScreen", "TEST-1");
            svc.endArrange();
            svc.pluginApi.pluginSettings = { arrangeNow: "open", stripOpacity: 50 };
            wait(20);
            compare(svc.arrangeScreen, "");
            cleanup();
            start({ arrangeNow: "open" });
            wait(20);
            compare(svc.arrangeScreen, "");
        }
        function test_button_works_again() {
            start({ arrangeNow: "open" });
            tryCompare(svc, "arrangeScreen", "TEST-1");
            svc.endArrange();
            svc.pluginApi.pluginSettings = { arrangeNow: "" };
            svc.pluginApi.pluginSettings = { arrangeNow: "open" };
            tryCompare(svc, "arrangeScreen", "TEST-1");
        }
        // a copy on another monitor leaves it to the one that draws
        function test_only_the_leader_opens_it() {
            start({});
            const other = service.createObject(top);
            other.pluginApi = api.createObject(other, { pluginSettings: { arrangeNow: "open" } });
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
