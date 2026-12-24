import QtQuick
import QtTest
import "../service"

// The notes drawer as it is used.
Item {
    id: stage
    width: 392; height: 440
    FakeCtl { id: fakeCtl; own: ({ folder: "", vim: false, vimEscape: "" }) }
    TextEdit { id: clip; visible: false; wrapMode: TextEdit.NoWrap }
    Component { id: disks; FakeFiles {} }
    Component { id: stores; NoteStore { home: "/h"; stateDir: "/s" } }
    Component { id: bodies; NotesBody { anchors.fill: parent; ctl: fakeCtl; live: true; Keys.onEscapePressed: fakeCtl.close() } }
    TestCase {
        id: t
        name: "NotesBody"
        when: windowShown
        property var disk
        property var store
        property var body
        function init() {
            fakeCtl.reset();
            disk = createTemporaryObject(disks, stage);
            disk.disk = { "/h/Obsidian/a.md": "alpha", "/h/Obsidian/ab.txt": "beta", "/h/Obsidian/conf.json": "{}" };
            store = createTemporaryObject(stores, stage, { files: disk });
            body = createTemporaryObject(bodies, stage, { store: store });
            body.focusInput(); wait(0);
        }
        // what uses a thing goes before it
        function cleanup() { body.destroy(); wait(0); store.destroy(); wait(0); }
        function type(text) { for (const c of text) keyClick(c); }
        function ctrl(key) { keyClick(key, Qt.ControlModifier); wait(0); }
        function both(key) { keyClick(key, Qt.ControlModifier | Qt.ShiftModifier); wait(0); }
        function path() { return findChild(body, "path"); }
        function typePath(text) { path().text = text; path().edited(); }

        function test_write_and_save() {
            type("milk"); compare(disk.disk["/s/notes/milk.md"], undefined);
            verify(findChild(body, "unsaved").visible);
            ctrl(Qt.Key_S);
            compare(disk.disk["/s/notes/milk.md"], "milk");
            verify(!findChild(body, "unsaved").visible);
        }
        function test_undo_is_the_editors_own_and_per_tab() {
            type("one"); ctrl(Qt.Key_N); type("two");
            ctrl(Qt.Key_Tab); compare(store.note.text, "one");
            ctrl(Qt.Key_Z); compare(store.note.text, "");
            both(Qt.Key_Z); compare(store.note.text, "one");
            ctrl(Qt.Key_Tab); compare(store.note.text, "two");
        }
        function test_delete_then_undo() {
            type("gone"); ctrl(Qt.Key_S); both(Qt.Key_D);
            compare(store.note.text, "");
            ctrl(Qt.Key_Z);
            compare(store.note.text, "gone");
        }
        function test_undo_is_the_editors_again_once_you_type() {
            type("gone"); ctrl(Qt.Key_S); both(Qt.Key_D);
            type("x"); ctrl(Qt.Key_Z);
            compare(store.note.text, "");
        }
        function test_open_completes_paths() {
            ctrl(Qt.Key_O); typePath("~/Obsidian/a");
            compare(findChild(body, "path-box").matches.map(m => m.name), ["a.md", "ab.txt"]);
            typePath("~/Obsidian/ab"); keyClick(Qt.Key_Tab);
            compare(path().text, "~/Obsidian/ab.txt");
            keyClick(Qt.Key_Return); wait(0);
            compare(store.note.text, "beta");
            compare(body.view.page, "note");
        }
        function test_config_files_cannot_be_opened() {
            ctrl(Qt.Key_O); typePath("~/Obsidian/conf.json"); keyClick(Qt.Key_Return);
            compare(body.view.page, "path");
        }
        function test_a_large_file_warns_then_opens() {
            disk.disk["/h/Obsidian/big.md"] = "x".repeat(1200000);
            ctrl(Qt.Key_O); typePath("~/Obsidian/big.md"); keyClick(Qt.Key_Return);
            compare(body.view.page, "path");
            verify(/1\.2 MB/.test(store.message));
            keyClick(Qt.Key_Return); wait(0);
            compare(store.note.path, "/h/Obsidian/big.md");
        }
        function test_a_huge_run_without_spaces_does_not_freeze_it() {
            disk.disk["/h/Obsidian/key.txt"] = "x".repeat(300000);
            verify(store.open("/h/Obsidian/key.txt")); wait(0);
            const from = Date.now();
            type("abc");
            verify(Date.now() - from < 1000, "took " + (Date.now() - from) + " ms");
            compare(store.note.text.length, 300003);
            store.closeTab(store.current); wait(0);
            verify(Date.now() - from < 1500, "closing took " + (Date.now() - from) + " ms");
        }
        function test_pasting_a_huge_run_does_not_freeze_it() {
            clip.text = "y".repeat(300000); clip.selectAll(); clip.copy();
            const from = Date.now();
            ctrl(Qt.Key_V);
            compare(store.note.text.length, 300000);
            verify(Date.now() - from < 1000, "took " + (Date.now() - from) + " ms");
        }
        function test_save_elsewhere() {
            type("Idea"); both(Qt.Key_S); typePath("~/Obsidian/"); keyClick(Qt.Key_Return); wait(0);
            compare(disk.disk["/h/Obsidian/Idea.md"], "Idea");
            compare(body.view.page, "note");
        }
        function test_the_list_opens_a_closed_note() {
            type("first"); ctrl(Qt.Key_S); ctrl(Qt.Key_W);
            compare(store.note.text, "");
            ctrl(Qt.Key_L); keyClick(Qt.Key_Return); wait(0);
            compare(store.note.text, "first");
        }
        function titles() { return store.entries.map(e => e.title); }
        function test_deleting_from_the_list() {
            type("first"); ctrl(Qt.Key_S); ctrl(Qt.Key_W);
            type("second"); ctrl(Qt.Key_S);
            ctrl(Qt.Key_L); compare(titles().sort(), ["first", "second"]);
            // one that is not open, with its button
            const b = findChild(body, "delete-first"); mouseMove(b.parent, 20, 10); mouseClick(b); wait(0);
            compare(titles(), ["second"]); compare(disk.disk["/s/notes/first.md"], undefined); compare(body.view.page, "list");
            ctrl(Qt.Key_Z); compare(titles().sort(), ["first", "second"]);
            compare(disk.disk["/s/notes/first.md"], "first"); compare(store.tabs.count, 1); compare(store.note.text, "second");
            // the open one, with the key
            while (store.entries[findListIndex()].title !== "second") keyClick(Qt.Key_Down);
            keyClick(Qt.Key_Delete); wait(0);
            compare(titles(), ["first"]); compare(store.note.text, "");
            ctrl(Qt.Key_Z); compare(store.note.text, "second");
        }
        function findListIndex() { return findChild(body, "notes").currentIndex; }
        function test_deleting_a_closed_unsaved_note_from_the_list() {
            type("draft only"); ctrl(Qt.Key_W); ctrl(Qt.Key_L);
            compare(store.entries[0].uid !== undefined, true);
            keyClick(Qt.Key_Delete); wait(0); compare(titles(), []); compare(store.notes.length, 1);
            ctrl(Qt.Key_Z); compare(titles(), ["draft only"]);
        }
        function test_reading_mode() {
            type("# Hi"); ctrl(Qt.Key_R);
            verify(findChild(body, "rendered").visible);
            type("x"); compare(store.note.text, "# Hi");
            ctrl(Qt.Key_R); type("!"); compare(store.note.text, "# Hi!");
        }
        function test_vim_is_off_until_its_button_is_clicked() {
            type("dd"); compare(store.note.text, "dd"); verify(!findChild(body, "mode").visible);
            mouseClick(findChild(body, "vim")); wait(0);
            compare(findChild(body, "mode").text, "NORMAL");
            type("dd"); compare(store.note.text, "");
            mouseClick(findChild(body, "vim")); wait(0);
            type("dd"); compare(store.note.text, "dd");
        }
        function vimOn() { fakeCtl.set("vim", true); fakeCtl.set("vimEscape", "jk"); wait(0); }
        function test_vim_escape_closes_only_from_normal_mode() {
            type("a"); vimOn();
            type("i"); keyClick(Qt.Key_Escape); compare(fakeCtl.calls.length, 0); compare(body.view.vim.mode, "normal");
            keyClick(Qt.Key_Escape); compare(fakeCtl.calls.length, 1);
        }
        function test_vim_starting_modes() {
            vimOn(); compare(body.view.vim.mode, "insert");          // empty
            store.open("/h/Obsidian/a.md"); wait(0); compare(body.view.vim.mode, "normal");
            ctrl(Qt.Key_N); compare(body.view.vim.mode, "insert");
        }
        function test_vim_commands() {
            vimOn(); type("milk"); type("jk"); type(":w"); compare(findChild(body, "mode").text.slice(0, 2), ":w");
            keyClick(Qt.Key_Return); compare(disk.disk["/s/notes/milk.md"], "milk");
            type("x:wq"); keyClick(Qt.Key_Return); wait(0);
            compare(disk.disk["/s/notes/milk.md"], "mil"); compare(store.note.text, "");
            keyClick(Qt.Key_Escape); type(":set escape=qq"); keyClick(Qt.Key_Return); compare(fakeCtl.cfg.vimEscape, "qq");
            type(":set escape=q"); keyClick(Qt.Key_Return); compare(fakeCtl.cfg.vimEscape, "qq");
            type(":nope"); keyClick(Qt.Key_Return); compare(store.message, "There is no :nope");
        }
        function test_vim_leaves_the_ctrl_keys() {
            vimOn(); type("one"); type("jk"); ctrl(Qt.Key_S); compare(disk.disk["/s/notes/one.md"], "one");
            type("x"); ctrl(Qt.Key_Z); compare(store.note.text, "one");
        }
        function test_vim_copies_between_notes() {
            type("one"); ctrl(Qt.Key_N); type("two"); vimOn();
            type("yy"); ctrl(Qt.Key_Tab); type("p"); compare(store.note.text, "one\ntwo");
        }
        // ── names and categories ──
        function part(name) { const p = findChild(body, name); verify(p, name); return p; }
        function test_double_click_or_F2_names_a_note() {
            type("milk"); mouseDoubleClickSequence(part("tab-" + store.current), 20, 10); wait(20); verify(body.busy);
            type("Shopping"); keyClick(Qt.Key_Return); wait(20); ctrl(Qt.Key_S); compare(store.note.path, "/s/notes/Shopping.md");
            type("!"); compare(store.note.text, "milk!");             // the keyboard is back
            keyClick(Qt.Key_F2); wait(20); type("List"); keyClick(Qt.Key_Escape); wait(20); compare(store.note.path, "/s/notes/Shopping.md");
            keyClick(Qt.Key_F2); wait(20); type("List"); keyClick(Qt.Key_Return); wait(20); compare(store.note.path, "/s/notes/List.md");
        }
        function test_F2_in_the_list() {
            type("first"); ctrl(Qt.Key_S); ctrl(Qt.Key_W); ctrl(Qt.Key_L); keyClick(Qt.Key_F2); wait(20); type("Other"); keyClick(Qt.Key_Return); wait(20);
            compare(titles(), ["Other"]); compare(body.view.page, "list"); keyClick(Qt.Key_Return); wait(20); compare(store.note.text, "first");
        }
        function test_the_menu_on_a_tab() {
            type("report"); ctrl(Qt.Key_S); mouseClick(part("tab-" + store.current), 20, 10, Qt.RightButton); wait(20);
            mouseClick(part("pick-New category…")); wait(20); type("Work"); keyClick(Qt.Key_Return); wait(20);
            compare(store.note.path, "/s/notes/Work/report.md"); compare(store.categories, ["Work"]);
            ctrl(Qt.Key_M); mouseClick(part("pick-Rename")); wait(20); type("Plan"); keyClick(Qt.Key_Return); wait(20); compare(store.note.path, "/s/notes/Work/Plan.md");
        }
        function test_one_with_closed_notes_shows_them() {
            disk.disk["/s/notes/Work/report.md"] = "r"; store.refresh(); wait(0);
            keyClick(Qt.Key_2, Qt.ControlModifier); wait(20); compare(store.category, "Work"); compare(body.view.page, "list"); compare(titles(), ["report"]);
            keyClick(Qt.Key_Return); wait(20); compare(store.note.text, "r");
            keyClick(Qt.Key_PageUp, Qt.ControlModifier); wait(20); compare(store.category, ""); compare(body.view.page, "note");
        }
        function test_a_folder_made_elsewhere_shows_when_it_opens() {
            body.live = false; disk.disk["/s/notes/Home/a.md"] = "a"; body.live = true; wait(20); verify(part("category-Home").visible);
        }
        function test_escape_steps_back_then_closes() {
            ctrl(Qt.Key_L); keyClick(Qt.Key_Escape); wait(0);
            compare(body.view.page, "note"); compare(fakeCtl.calls.length, 0);
            keyClick(Qt.Key_Escape); compare(fakeCtl.calls.length, 1);
        }
        function test_closing_the_drawer_writes_the_draft_at_once() {
            type("quick"); body.live = false;
            compare(Object.keys(disk.disk).filter(p => p.startsWith("/s/drafts/")).length, 1);
        }
        // the note changes under the settings page when a folder is chosen
        function test_the_settings_keep_the_keyboard() {
            fakeCtl.page = "settings"; wait(20);
            store.create(); store.addTab(store.make({ text: "x" })); wait(20);
            type("abc"); compare(store.note.text, "x");
        }
    }
}
