import QtQuick
import QtTest
import "../service/settings.js" as Settings

// How stored settings (plugins.json), unsaved edits and defaults combine, and
// what gets written back. Organising settings are flat keys; each drawer's own
// settings are one object stored under the drawer's id.
TestCase {
    name: "Settings"

    readonly property var defaults: ({
        org: { todoEdge: "right", rightOffset: 24 },
        drawers: { todo: { width: 360, strip: false, dateFormat: "relative" }, system: { width: 320 } }
    })

    function test_resolve_data() {
        return [
            { tag: "nothing stored gives defaults", stored: {}, pending: {}, part: "todo", key: "width", want: 360 },
            { tag: "a stored 0 stays 0", stored: { rightOffset: 0 }, pending: {}, part: "org", key: "rightOffset", want: 0 },
            { tag: "a hand-edited number string is a number", stored: { todo: { width: "400" } }, pending: {}, part: "todo", key: "width", want: 400 },
            { tag: "a broken number falls back", stored: { todo: { width: "wide" } }, pending: {}, part: "todo", key: "width", want: 360 },
            { tag: "an empty number falls back", stored: { rightOffset: "" }, pending: {}, part: "org", key: "rightOffset", want: 24 },
            { tag: "null falls back", stored: { todo: { strip: null } }, pending: {}, part: "todo", key: "strip", want: false },
            { tag: "a partial drawer object keeps its other defaults", stored: { todo: { strip: true } }, pending: {}, part: "todo", key: "width", want: 360 },
            { tag: "one drawer's setting stays out of another", stored: { todo: { width: 500 } }, pending: {}, part: "system", key: "width", want: 320 },
            { tag: "a flat key never reaches a drawer", stored: { width: 999 }, pending: {}, part: "todo", key: "width", want: 360 },
            { tag: "an unsaved edit wins over stored", stored: { todo: { width: 400 } }, pending: { "todo/width": 440 }, part: "todo", key: "width", want: 440 },
            { tag: "an unsaved organising edit wins", stored: { todoEdge: "right" }, pending: { todoEdge: "left" }, part: "org", key: "todoEdge", want: "left" },
        ];
    }
    function test_resolve(data) {
        const cfg = Settings.resolve(defaults, data.stored, data.pending);
        compare(cfg[data.part][data.key], data.want);
    }

    function test_resolve_drops_keys_no_version_knows() {
        const cfg = Settings.resolve(defaults, { oldKey: 1, todo: { oldKey: 2 } }, { "todo/gone": 3 });
        verify(!("oldKey" in cfg.org));
        verify(!("oldKey" in cfg.todo) && !("gone" in cfg.todo));
    }

    // the writer replaces a drawer's whole object, so one edit must carry the
    // drawer's other stored settings with it
    function test_one_edit_keeps_the_drawers_other_settings() {
        const out = Settings.changes({ todo: { width: 400, strip: true } }, { "todo/width": 440 });
        compare(JSON.stringify(out), JSON.stringify({ todo: { width: 440, strip: true } }));
    }

    function test_edits_of_both_kinds_go_to_their_own_places() {
        const out = Settings.changes({ todoEdge: "right", system: { width: 320 } },
                                     { todoEdge: "left", "todo/strip": true });
        compare(JSON.stringify(out), JSON.stringify({ todoEdge: "left", todo: { strip: true } }));
    }

    // every write rebuilds the plugin's service, so nothing is written when
    // the edits say what is already stored
    function test_nothing_to_write_data() {
        return [
            { tag: "no edits", stored: { todo: { width: 400 } }, pending: {} },
            { tag: "edit equal to stored", stored: { todo: { width: 400 } }, pending: { "todo/width": 400 } },
            { tag: "number and its string", stored: { rightOffset: "24" }, pending: { rightOffset: 24 } },
        ];
    }
    function test_nothing_to_write(data) {
        compare(JSON.stringify(Settings.changes(data.stored, data.pending)), "{}");
    }

    // after a save, plugins.json reloads; edits it now carries are dropped,
    // edits made since are kept
    function test_settle_keeps_only_edits_not_yet_stored() {
        const left = Settings.settle({ rightOffset: 0, todo: { width: 440 } },
                                     { rightOffset: 0, "todo/width": 440, "todo/strip": true, todoEdge: "left" });
        compare(JSON.stringify(left), JSON.stringify({ "todo/strip": true, todoEdge: "left" }));
    }
}
