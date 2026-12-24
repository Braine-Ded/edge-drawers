import QtQuick
import QtTest
import Quickshell.Io
import "../service"
import "../service/leader.js" as Leader

// What every drawer of the plugin has in common, whichever it is.
Item {
    id: stage
    width: 420; height: 900
    Component { id: service; Main {} }
    Component { id: api; QtObject { property var pluginSettings: ({}) } }
    Component { id: strips; Strip { showLabel: true; thickness: 12; hovered: false; restOpacity: 1; width: 200; height: 200 } }
    Loader { id: slot; focus: true; width: 332; height: item ? item.implicitHeight : 0; onLoaded: item.live = true }

    TestCase {
        name: "Drawers"
        when: windowShown
        property var svc
        function init() {
            Fake.reset(); Leader.owner = null;
            Object.assign(Leader.state, { drawers: {}, pending: {}, arrangeScreen: "" });
            svc = service.createObject(stage);
            const ids = svc.drawers.map(d => d.drawerId), layout = { top: { anchor: "start", items: ids, separators: ids.concat([""]).map(() => 8) } };
            const a = api.createObject(svc); a.pluginSettings = { layout: layout }; svc.pluginApi = a;
            for (let i = 0; i < 6; i++) Fake.finishAll();
        }
        function cleanup() { slot.sourceComponent = undefined; wait(0); svc.destroy(); wait(0); }
        function each_data() { return ["system", "todo", "calendar", "notes"].map(id => ({ tag: id })); }
        function show(id) {
            const d = svc.drawer(id);
            slot.sourceComponent = d.body; d.open("TEST-1", "key"); wait(50);
            slot.item.focusInput();
            return d;
        }
        function part(name) { const p = findChild(slot.item, name); verify(p, name); return p; }

        function test_the_test_knows_every_drawer() { compare(svc.drawers.map(d => d.drawerId), each_data().map(r => r.tag)); }
        function test_new_drawers_start_off() {
            svc.pluginApi.pluginSettings = {};
            compare(svc.drawers.filter(d => d.isOn).map(d => d.drawerId), ["system", "todo"]);
        }
        // side by side on an edge, strips of different depths look like a mistake
        function test_every_strip_is_as_deep_as_the_others_data() {
            const out = [];
            for (const style of ["tab", "cyber", "bracket"]) for (const edge of ["top", "right", "bottom", "left"]) out.push({ tag: style + " " + edge, style: style, edge: edge });
            return out;
        }
        function test_every_strip_is_as_deep_as_the_others(row) {
            const depths = svc.drawers.map(d => {
                const s = createTemporaryObject(strips, stage, { style: row.style, edge: row.edge, label: d.label, face: d.face });
                wait(20); const depth = s.depth; s.destroy(); return depth;
            });
            compare(depths, depths.map(() => depths[0]));
        }
        function test_the_header_has_the_same_buttons_data() { return each_data(); }
        function test_the_header_has_the_same_buttons(row) {
            const d = show(row.tag);
            mouseClick(part("pin")); compare(d.mode, "pinned");
            mouseClick(part("pin")); compare(d.mode, "used");
            mouseClick(part("help")); compare(d.page, "help"); wait(20);
            keyClick(Qt.Key_Escape); compare(d.page, "main"); wait(20);
            mouseClick(part("settings")); compare(d.page, "settings"); wait(20);
            keyClick(Qt.Key_F1); compare(d.page, "help"); wait(20);
            keyClick(Qt.Key_F1); compare(d.page, "main"); wait(20);
            mouseClick(part("close")); compare(d.isOpen, false);
        }
        // every setting on the page is one the drawer has, and the other way round
        function test_every_setting_can_be_changed_data() { return each_data(); }
        function test_every_setting_can_be_changed(row) {
            const d = show(row.tag); d.page = "settings"; wait(20);
            const page = part("set-gap").parent.parent.parent.parent;
            const keys = page.rows.filter(r => r.key).map(r => r.key).sort();
            compare(keys, Object.keys(svc.defaults.drawers[row.tag]).sort());
            for (const key in svc.defaults.shared) verify(keys.indexOf(key) < 0, key + " is the Hub's");
        }
        function test_changes_reset_and_save() {
            const d = show("notes"); d.page = "settings"; wait(20);
            keyClick(Qt.Key_Down); keyClick(Qt.Key_Down); keyClick(Qt.Key_Down);    // past the two actions, the gap
            keyClick(Qt.Key_Right); compare(d.cfg.gap, 10);
            compare(svc.drawer("todo").cfg.gap, 8);
            mouseClick(part("reset")); compare(d.cfg.gap, 8);
            keyClick(Qt.Key_Right); keyClick(Qt.Key_Escape);
            const saved = Fake.ran("ryoku-plugins-place").filter(c => c[2] === "settings").map(c => JSON.parse(c[3]));
            compare(saved[0].notes.gap, 10); compare(saved[0].todo, undefined);
        }
        function test_a_text_setting() {
            const d = show("notes"); d.page = "settings"; wait(20);
            const field = part("set-folder"), page = field.parent.parent.parent.parent;
            page.current = field.item; keyClick(Qt.Key_Return); wait(0);
            for (const c of "notes") keyClick(c);
            keyClick(Qt.Key_Return); compare(d.cfg.folder, "");             // refused, and told why
            compare(field.item.problem, "A folder starts with / or ~/");
            keyClick(Qt.Key_Home); keyClick("/"); keyClick(Qt.Key_Return); compare(d.cfg.folder, "/notes");
            keyClick(Qt.Key_Return); keyClick("x"); keyClick(Qt.Key_Escape); compare(d.cfg.folder, "/notes"); compare(d.page, "settings");
        }
        // a style says how things look, never where they are
        function test_a_style_moves_nothing_data() {
            const out = [];
            for (const row of each_data()) for (const style of ["cyber", "line", "bracket"]) out.push({ tag: row.tag + " " + style, id: row.tag, style: style });
            return out;
        }
        function test_a_style_moves_nothing(row) {
            const d = show(row.id), rest = slot.item.restHeight, layout = svc.pluginApi.pluginSettings.layout;
            svc.pluginApi.pluginSettings = { stripStyle: row.style, layout: layout }; wait(20);
            compare(d.cfg.stripStyle, row.style);
            fuzzyCompare(slot.item.restHeight, rest, 3);
            for (const page of ["settings", "help"]) { d.page = page; wait(20); }
        }
        // the layout goes by the height at rest, so settings may not change it
        function test_settings_and_help_move_no_other_drawer_data() { return each_data(); }
        function test_settings_and_help_move_no_other_drawer(row) {
            const d = show(row.tag), rest = slot.item.restHeight;
            for (const page of ["settings", "help"]) {
                d.page = page; wait(20);
                compare(slot.item.restHeight, rest); verify(slot.item.implicitHeight <= slot.item.maxHeight + 1); verify(slot.item.implicitHeight >= 260);
            }
        }
        function test_closed_drawers_start_nothing() {
            // no notes folder is made while the notes are off
            svc.destroy(); wait(0); Fake.reset(); Leader.owner = null;
            svc = service.createObject(stage); svc.pluginApi = api.createObject(svc); Fake.finishAll();
            verify(!Fake.ran("mkdir").some(c => c.join(" ").indexOf("/notes") >= 0));
        }
    }
}
