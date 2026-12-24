import QtQuick
import QtTest
import "../service"
import "../service/notes.js" as Notes

Item {
    Component { id: disks; FakeFiles {} }
    Component { id: stores; NoteStore { home: "/h"; stateDir: "/s" } }
    TestCase {
        id: t
        name: "NoteStore"
        property var disk
        property var store
        function start() { store = createTemporaryObject(stores, t, { files: disk }); }
        function cleanup() { if (store) store.destroy(); wait(0); }
        function init() { disk = createTemporaryObject(disks, t); start(); }
        function type(text) { store.edit(store.current, text); }
        // the drawers stop, killed or not, and start again
        function restart() { store.destroy(); wait(0); start(); }
        function drafts() { return Object.keys(disk.disk).filter(p => p.startsWith("/s/drafts/")); }
        function saved(text) { type(text); verify(store.save()); return store.note.path; }

        function test_typing_goes_to_a_draft_and_not_to_the_file() {
            const p = saved("Shopping\nmilk");
            compare(p, "/s/notes/Shopping.md");
            type("oops");
            tryVerify(() => drafts().length === 1, 1500);
            compare(disk.disk[p], "Shopping\nmilk");
            verify(store.note.unsaved);
        }
        function test_nonstop_typing_is_in_a_draft_within_two_seconds() {
            const end = Date.now() + 2300;
            for (let i = 0; Date.now() < end; i++) { type("word " + i); wait(100); }
            compare(drafts().length, 1);
        }
        function test_saving_drops_the_draft() {
            type("a"); store.writeDrafts();
            compare(drafts().length, 1);
            store.save();
            compare(drafts().length, 0);
            verify(!store.note.unsaved);
        }
        function test_unsaved_text_survives_a_kill() {
            const p = saved("one");
            type("one two"); store.writeDrafts();
            restart();
            compare(store.note.text, "one two");
            compare(store.note.path, p);
            verify(store.note.unsaved);
            store.save();
            compare(disk.disk[p], "one two");
        }
        function test_killed_between_saving_and_dropping_the_draft() {
            const p = saved("one");
            type("two"); store.writeDrafts();
            disk.disk[p] = "two";
            restart();
            compare(store.note.text, "two");
            verify(!store.note.unsaved);
            compare(drafts().length, 0);
        }
        function test_a_broken_draft_or_state_does_not_stop_the_rest() {
            disk.disk["/s/drafts/x.json"] = "{\"text\": \"cut o";
            disk.disk["/s/drafts/y.json"] = JSON.stringify({ text: "kept" });
            disk.disk["/s/notes.json"] = "";
            restart();
            compare(store.note.text, "kept");
        }
        function test_a_failed_save_keeps_the_draft_and_the_file() {
            const p = saved("one");
            type("two"); store.writeDrafts();
            disk.full = true;
            verify(!store.save());
            compare(disk.disk[p], "one");
            compare(drafts().length, 1);
            verify(store.note.unsaved);
        }
        function test_a_full_disk_is_told_while_typing() {
            disk.full = true;
            type("a"); store.writeDrafts();
            verify(/disk full/.test(store.message));
        }
        function test_a_file_changed_elsewhere_is_not_written_over() {
            const p = saved("Plan");
            type("Plan mine");
            disk.disk[p] = "Plan theirs"; disk.changed(p);
            compare(store.note.text, "Plan mine");
            store.save();
            compare(disk.disk[p], "Plan theirs");
            compare(disk.disk["/s/notes/Plan (mine).md"], "Plan mine");
        }
        function test_a_change_while_we_were_not_running_is_noticed_too() {
            const p = saved("Plan");
            type("Plan mine"); store.writeDrafts();
            disk.disk[p] = "Plan theirs";
            restart();
            store.save();
            compare(disk.disk[p], "Plan theirs");
        }
        function test_a_note_you_did_not_touch_follows_its_file() {
            const p = saved("one");
            disk.disk[p] = "two"; disk.changed(p);
            compare(store.note.text, "two");
            verify(!store.note.unsaved);
        }
        function test_a_note_whose_file_vanished_can_be_saved_again() {
            const p = saved("one");
            delete disk.disk[p]; disk.changed(p);
            compare(store.note.text, "one");
            verify(store.note.unsaved);
            store.save();
            compare(disk.disk[p], "one");
        }
        function test_same_first_line_never_overwrites() {
            saved("List"); store.create();
            compare(saved("List"), "/s/notes/List 2.md");
        }
        function test_the_file_keeps_its_name() {
            const p = saved("Old title");
            type("New title"); store.save();
            compare(store.note.path, p);
            compare(store.titleOf(store.note), "New title");
        }
        function test_moving_a_note() {
            const p = saved("Idea");
            verify(store.saveTo("~/Obsidian/"));
            compare(disk.disk["/h/Obsidian/Idea.md"], "Idea");
            compare(disk.trashed.map(x => x[0]), [p]);
            store.refresh();
            compare(store.entries.map(e => e.path), ["/h/Obsidian/Idea.md"]);
        }
        function test_moving_never_replaces_a_file() {
            saved("Idea");
            disk.disk["/h/there.md"] = "x";
            verify(!store.saveTo("~/there"));
            compare(disk.disk["/h/there.md"], "x");
        }
        function test_only_notes_can_be_a_target() {
            saved("Idea");
            verify(!store.saveTo("~/.config/app.json"));
            verify(!store.saveTo("notes/x"));
        }
        function test_closing_a_tab_keeps_unsaved_text() {
            type("half a thought");
            const uid = store.current;
            store.closeTab(uid);
            store.refresh();
            compare(store.entries[0].title, "half a thought");
            store.openEntry(store.entries[0]);
            compare(store.note.text, "half a thought");
        }
        function test_tabs_come_back() {
            saved("one"); store.create(); saved("two"); store.create(); saved("three");
            store.step(1);
            restart();
            compare(store.tabs.count, 3);
            compare(store.note.text, "one");
        }
        function test_deleting_and_bringing_back() {
            const p = saved("one");
            type("one more");
            store.remove();
            verify(!disk.exists(p));
            // both the saved note and the newer text can be found in the trash
            compare(disk.trashed.map(x => x[1]), ["one", "one more"]);
            store.undoDelete();
            compare(disk.disk[p], "one");
            compare(store.note.text, "one more");
        }
        function test_a_note_that_cannot_be_trashed_stays() {
            const p = saved("one");
            disk.trashWorks = false;
            store.remove();
            verify(disk.exists(p));
            compare(store.note.text, "one");
        }
        function test_windows_line_ends_are_kept() {
            disk.disk["/h/w.txt"] = "a\r\nb";
            verify(store.open("/h/w.txt"));
            compare(store.note.text, "a\nb");
            verify(!store.note.unsaved);
            type("a\nb\nc"); store.save();
            compare(disk.disk["/h/w.txt"], "a\r\nb\r\nc");
        }
        function test_a_binary_file_is_refused() {
            disk.disk["/h/b.txt"] = "a\u0000b";
            verify(!store.open("/h/b.txt"));
        }
        function test_revert() {
            saved("one"); type("two"); store.writeDrafts();
            store.revert();
            compare(store.note.text, "one");
            compare(drafts().length, 0);
        }
        function test_titles_data() {
            return [
                { tag: "heading", text: "\n\n# Big plan\nx", title: "Big plan", file: "Big plan" },
                { tag: "task", text: "- [ ] call mum", title: "call mum", file: "call mum" },
                { tag: "unsafe", text: "a/b: c?", title: "a/b: c?", file: "a b c" },
                { tag: "dots", text: "../../etc", title: "../../etc", file: "etc" },
                { tag: "nothing", text: " \n--\n", title: "", file: "Note" }
            ];
        }
        function test_titles(row) { compare(Notes.title(row.text), row.title); compare(Notes.fileName(row.text), row.file); }
        function test_reading_mode_loads_nothing() {
            compare(Notes.readable("![x](http://a/b.png) <img src='http://a'>"), "[x](http://a/b.png) &lt;img src='http://a'>");
        }
        function test_nothing_happens_while_it_is_off() {
            store.destroy(); disk.disk = {};
            store = createTemporaryObject(stores, t, { files: disk, on: false });
            compare(store.ready, false); compare(Object.keys(disk.disk), []);
            store.on = true; compare(store.ready, true);
        }
        function test_another_folder_keeps_the_old_notes_in_the_list() {
            store.edit(store.current, "old"); store.save();
            store.chosen = "~/Obsidian/";
            compare(store.folder, "/h/Obsidian");
            compare(store.entries.map(e => e.path), ["/s/notes/old.md"]);
            store.create(); store.edit(store.current, "fresh"); store.save();
            compare(disk.disk["/h/Obsidian/fresh.md"], "fresh");
        }
        // Ryoku rebuilds the service when a setting is saved
        function test_a_folder_changed_while_it_was_away_is_noticed() {
            store.edit(store.current, "old"); store.save(); store.destroy(); wait(0);
            store = createTemporaryObject(stores, t, { files: disk, chosen: "/h/Obsidian" });
            store.refresh();
            compare(store.entries.map(e => e.path), ["/s/notes/old.md"]);
        }
        function test_being_rebuilt_loses_no_typing() {
            store.edit(store.current, "half a tho"); store.destroy(); wait(0);
            start(); compare(store.note.text, "half a tho");
        }
        function test_a_folder_that_cannot_be_used_is_told() {
            store.chosen = "/locked/x"; verify(store.message.indexOf("/locked/x") > 0);
        }
    }
}
