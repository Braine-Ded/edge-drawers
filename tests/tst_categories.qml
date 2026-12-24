import QtQuick
import QtTest
import Quickshell.Io
import "../service"
import "../service/leader.js" as Leader
import "../service/categories.js" as Categories

// Categories of tasks, and the row of tabs and the menu both drawers share.
Item {
    id: stage
    width: 412; height: 500
    FakeCtl { id: fakeCtl; own: ({ maxRows: 8, sort: "open-first", hideDone: false, showDates: true, dateFormat: "relative", confirmClear: false }) }
    Component { id: stores; TaskStore { dir: "/s" } }
    Component { id: bodies; TodoBody { anchors.fill: parent; ctl: fakeCtl; live: true } }
    TestCase {
        id: t
        name: "Categories"
        when: windowShown
        property var store
        property var body: null
        function init() {
            Fake.reset(); fakeCtl.reset(); Leader.state.notice = ""; Leader.state.undo = [];
            Fake.files["/s/todos.json"] = JSON.stringify([{ id: "1", text: "old", done: false, created: 1 }]);
            begin();
        }
        function begin() { store = stores.createObject(stage); for (let i = 0; i < 3; i++) Fake.finishAll(); }
        function cleanup() { if (body) body.destroy(); body = null; wait(0); store.destroy(); wait(0); }
        function show() { body = bodies.createObject(stage, { todos: store }); body.focusInput(); wait(20); }
        function part(name) { const p = findChild(body, name); verify(p, name); return p; }
        function type(text) { for (const c of text) keyClick(c); }
        function texts() { return store.shown.map(i => i.text); }
        function make(...names) { for (const n of names) compare(store.addCategory(n), ""); }

        // ── the store ──
        function test_what_you_had_is_under_all() {
            make("Work"); compare(texts(), ["old"]);
            store.showCategory("Work"); compare(texts(), []);
        }
        function test_a_new_task_goes_where_you_are() {
            make("Work"); store.showCategory("Work"); store.add("report"); compare(texts(), ["report"]);
            store.showCategory(""); store.add("milk"); compare(texts(), ["milk", "report", "old"]);
            store.showCategory("Work"); compare(texts(), ["report"]);
        }
        function test_counts_and_clearing_are_about_the_tab() {
            make("Work"); store.toggle("1"); store.showCategory("Work"); store.add("a"); store.toggle(store.shown[0].id); store.add("b");
            compare([store.openCount, store.doneCount], [1, 1]);
            store.clearDone(); compare(store.items.length, 2); compare(store.items.filter(i => i.done).map(i => i.text), ["old"]);
            store.showCategory(""); compare([store.openCount, store.doneCount], [1, 1]);
        }
        function test_it_is_all_there_after_a_restart() {
            make("Work", "Home"); store.orderCategories(["Home", "Work"]); store.showCategory("Work"); store.add("report");
            store.destroy(); wait(0); begin();
            compare(store.categories, ["Home", "Work"]); compare(store.category, "Work"); compare(texts(), ["report"]);
        }
        function test_renaming_takes_the_tasks_along() {
            make("Work"); store.showCategory("Work"); store.add("report");
            compare(store.renameCategory("Work", " Office "), ""); compare(store.categories, ["Office"]); compare(store.category, "Office"); compare(texts(), ["report"]);
        }
        function test_deleting_one_deletes_no_task() {
            make("Work"); store.showCategory("Work"); store.add("report"); store.dropCategory("Work");
            compare(store.categories, []); compare(store.category, ""); compare(texts(), ["report", "old"]);
        }
        function test_undo_after_its_category_went() {
            make("Work", "Home"); store.showCategory("Work"); store.add("report"); store.remove(store.shown[0].id); store.dropCategory("Work");
            store.showCategory("Home"); store.undo();
            compare(store.categories, ["Home"]); compare(store.category, ""); compare(texts(), ["report", "old"]);
        }
        // the list of names is a file of its own, and may be lost
        function test_a_category_in_use_is_never_hidden() {
            make("Work"); store.place("1", "Work"); store.destroy(); wait(0); delete Fake.files["/s/todo-categories.json"]; begin();
            compare(store.categories, ["Work"]);
        }
        function test_names_data() {
            return [
                { tag: "empty", name: "  ", ok: false }, { tag: "taken, in other letters", name: "work", ok: false }, { tag: "all", name: "All", ok: false },
                { tag: "slash", name: "a/b", ok: false }, { tag: "dot", name: ".git", ok: false }, { tag: "fine", name: "Büro 2", ok: true },
            ];
        }
        function test_names(row) { make("Work"); compare(store.addCategory(row.name) === "", row.ok); compare(store.categories.length, row.ok ? 2 : 1); }
        function test_a_name_can_change_its_letters() { make("work"); compare(store.renameCategory("work", "Work"), ""); compare(store.categories, ["Work"]); }
        function test_moved() {
            const n = ["a", "b", "c"];
            compare([0, 1, 2, 3].map(at => Categories.moved(n, "a", at).join("")), ["abc", "abc", "bac", "bca"]);
            compare([0, 1, 2, 3].map(at => Categories.moved(n, "c", at).join("")), ["cab", "acb", "abc", "abc"]);
        }

        // ── the drawer ──
        function test_no_row_until_there_is_one() {
            show(); const before = body.implicitHeight;
            mouseClick(part("first-category")); wait(0); type("Work"); keyClick(Qt.Key_Return); wait(20);
            compare(store.categories, ["Work"]); compare(store.category, "Work"); compare(part("first-category").visible, false);
            verify(body.implicitHeight > before);
            type("report"); keyClick(Qt.Key_Return); compare(texts(), ["report"]);      // the keyboard is back
        }
        function test_escape_leaves_the_new_name() {
            show(); mouseClick(part("first-category")); wait(0); type("Wo"); keyClick(Qt.Key_Escape); wait(20);
            compare(store.categories, []); type("x"); keyClick(Qt.Key_Return); compare(texts(), ["x", "old"]);
        }
        function test_a_name_that_will_not_do_says_why() {
            make("Work"); show(); mouseClick(part("add-category")); wait(0); type("work"); keyClick(Qt.Key_Return);
            compare(part("category-problem").text, "There is already one"); type("shop"); keyClick(Qt.Key_Return); compare(store.categories, ["Work", "workshop"]);
        }
        function test_keys_switch() {
            make("Work", "Home"); show();
            keyClick(Qt.Key_PageDown, Qt.ControlModifier); compare(store.category, "Work");
            keyClick(Qt.Key_PageUp, Qt.ControlModifier); keyClick(Qt.Key_PageUp, Qt.ControlModifier); compare(store.category, "Home");
            keyClick(Qt.Key_2, Qt.ControlModifier); compare(store.category, "Work"); keyClick(Qt.Key_1, Qt.ControlModifier); compare(store.category, "");
            keyClick(Qt.Key_9, Qt.ControlModifier); compare(store.category, "");
        }
        function test_double_click_renames() {
            make("Work"); show(); const tab = part("category-Work"); mouseDoubleClickSequence(tab, 20, 10); wait(20);
            keyClick(Qt.Key_A, Qt.ControlModifier); type("Office"); keyClick(Qt.Key_Return); wait(20); compare(store.categories, ["Office"]);
        }
        function test_the_cross_asks_first() {
            make("Work"); show(); const tab = part("category-Work"); mouseMove(tab, 10, 10); wait(20);
            mouseClick(part("drop-Work")); compare(store.categories, ["Work"]); mouseClick(part("drop-Work")); compare(store.categories, []);
        }
        function test_dragging_reorders() {
            make("Aa", "Bb", "Cc"); show(); const a = part("category-Aa"), c = part("category-Cc");
            mousePress(a, 10, 10); for (let x = 10; x <= c.x + c.width - a.x; x += 5) mouseMove(a, x, 10, -1, Qt.LeftButton);
            mouseRelease(a, c.x + c.width - a.x, 10); compare(store.categories, ["Bb", "Cc", "Aa"]); compare(store.category, "");
        }
        function test_the_menu_moves_a_task_data() { return [{ tag: "right click", key: false }, { tag: "Ctrl+M", key: true }]; }
        function test_the_menu_moves_a_task(row) {
            make("Work"); show();
            if (row.key) { keyClick(Qt.Key_Down); keyClick(Qt.Key_M, Qt.ControlModifier); }
            else mouseClick(part("task-1"), 80, 10, Qt.RightButton);
            wait(20); verify(body.busy);
            keyClick(Qt.Key_Down); keyClick(Qt.Key_Return); wait(20);
            compare(store.items[0].category, "Work"); compare(texts(), ["old"]);
            type("y"); keyClick(Qt.Key_Return); compare(store.items.length, 2);
        }
        function test_the_menu_makes_a_new_one() {
            show(); mouseClick(part("task-1"), 80, 10, Qt.RightButton); wait(20); mouseClick(part("pick-New category…")); wait(20);
            type("Work"); keyClick(Qt.Key_Return); wait(20); compare(store.items[0].category, "Work"); compare(store.category, "");
        }
        function test_the_menu_closes_beside_it_or_with_escape() {
            show(); for (const how of ["click", "key"]) {
                mouseClick(part("task-1"), 80, 10, Qt.RightButton); wait(20); verify(part("menu").visible);
                if (how === "key") keyClick(Qt.Key_Escape); else mouseClick(body, 5, body.height - 5);
                compare(part("menu").visible, false);
            }
        }
    }
}
