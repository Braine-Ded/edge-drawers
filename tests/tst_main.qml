import QtQuick
import QtTest
import Quickshell.Io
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

        // ── the Arrange switch ──
        function test_switch_opens_the_arrange_view_and_goes_back_off() {
            start({ arrangeNow: true });
            tryCompare(svc, "arrangeScreen", "TEST-1");
            svc.endArrange();
            compare(svc.arrangeScreen, "");
            compare(saved(), [{ arrangeNow: false }]);
        }
        function test_switch_flipped_while_running() {
            start({});
            compare(svc.arrangeScreen, "");
            svc.pluginApi.pluginSettings = { arrangeNow: true };
            tryCompare(svc, "arrangeScreen", "TEST-1");
        }
        // plugins.json can reload, and the service be rebuilt, before the
        // switch going off has been saved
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
        function test_switch_works_again_after_it_went_off() {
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
