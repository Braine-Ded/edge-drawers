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
            compare(store.titleOf(store.note), "Old title");
        }

        // ── names ──
        function e(n) { return n || { uid: store.note.uid, path: store.note.path }; }
        function test_the_first_line_is_only_the_name_until_there_is_one() {
            type("call mum"); compare(store.titleOf(store.note), "call mum");
            compare(store.renameNote(e(), "Family"), ""); compare(store.titleOf(store.note), "Family");
            type("call dad"); compare(store.titleOf(store.note), "Family");
            compare(Object.keys(disk.disk).filter(p => p.startsWith("/s/notes/")), []);
            store.save(); compare(store.note.path, "/s/notes/Family.md");
        }
        function test_a_name_given_before_saving_survives_a_restart() {
            type("call mum"); store.renameNote(e(), "Family"); restart(); compare(store.titleOf(store.note), "Family"); compare(store.note.text, "call mum");
        }
        function test_renaming_moves_the_file_and_saves_nothing() {
            disk.disk["/h/x.txt"] = "one"; store.open("/h/x.txt"); type("one two");
            compare(store.renameNote(e(), "a/b: c?"), "");
            compare(disk.disk["/h/a b c.txt"], "one"); compare(disk.disk["/h/x.txt"], undefined); compare(disk.trashed, []);
            compare(store.note.path, "/h/a b c.txt"); verify(store.note.unsaved); verify(!store.note.lost);
            restart(); compare(store.note.path, "/h/a b c.txt"); compare(store.note.text, "one two");
            store.refresh(); compare(store.entries.map(x => x.path), ["/h/a b c.txt"]);
            store.save(); compare(disk.disk["/h/a b c.txt"], "one two");
        }
        function test_renaming_never_replaces_a_note() {
            saved("a"); store.create(); const p = saved("b");
            verify(store.renameNote(e(), "a") !== ""); compare(store.note.path, p); compare(disk.disk["/s/notes/a.md"], "a");
            verify(store.renameNote(e(), " .. ") !== ""); compare(store.renameNote(e(), "b"), "");
        }
        function test_renaming_one_that_is_not_open() {
            saved("a"); store.closeTab(store.current); store.refresh();
            compare(store.renameNote(store.entries[0], "z"), ""); compare(store.entries.map(x => x.title), ["z"]); compare(store.tabs.count, 1);
        }
        function test_a_move_that_fails_changes_nothing() {
            const p = saved("a"); disk.stuck = true; store.renameNote(e(), "z");
            compare(store.note.path, p); verify(/[Cc]ould not/.test(store.message)); type("b"); verify(store.save()); compare(disk.disk[p], "b");
        }
        function test_nothing_is_saved_while_its_file_moves() {
            const p = saved("a"); type("b"); disk.slow = true; store.renameNote(e(), "z");
            verify(!store.save()); disk.finishMoves(); compare(disk.disk[p], undefined); verify(store.save()); compare(disk.disk["/s/notes/z.md"], "b");
        }

        // ── categories, which are folders ──
        function folders(...names) { for (const n of names) compare(store.addCategory(n), ""); }
        function test_every_folder_is_one_but_not_hidden_or_deeper() {
            Object.assign(disk.disk, { "/s/notes/Work/a.md": "a", "/s/notes/Work/deep/b.md": "b", "/s/notes/.obsidian/c.md": "c", "/s/notes/d.md": "d" });
            disk.dirs = disk.dirs.concat(["/s/notes/Empty"]); store.refresh();
            compare(store.categories, ["Empty", "Work"]); compare(store.entries.map(x => x.title).sort(), ["a", "d"]);
            store.showCategory("Work"); compare(store.entries.map(x => x.title), ["a"]);
        }
        function test_a_new_note_goes_in_the_one_shown() {
            folders("Work"); store.showCategory("Work"); compare(saved("report"), "/s/notes/Work/report.md");
        }
        function test_never_saved_it_remembers_where_it_goes() {
            folders("Work"); store.showCategory("Work"); type("report"); restart();
            compare(store.category, "Work"); compare(store.note.text, "report"); store.save(); compare(store.note.path, "/s/notes/Work/report.md");
        }
        function test_the_tabs_are_those_of_the_one_shown() {
            saved("loose"); folders("Work"); store.showCategory("Work"); saved("report"); store.create(); saved("plan");
            const names = () => store.shownTabs.map(u => store.titleOf(store.byUid(u)));
            compare(names(), ["report", "plan"]); store.step(1); compare(store.note.text, "report"); store.step(1); compare(store.note.text, "plan");
            store.showCategory(""); compare(names(), ["loose", "report", "plan"]); compare(store.note.text, "loose");
            store.showCategory("Work"); compare(store.note.text, "plan");
        }
        function test_an_empty_one_leaves_no_blank_tabs_behind() {
            saved("loose"); folders("A", "B"); for (const c of ["A", "B", "A", ""]) store.showCategory(c);
            compare(store.tabs.count, 1); compare(store.note.text, "loose");
        }
        function test_closing_the_last_tab_of_one_stays_there() {
            saved("loose"); folders("Work"); store.showCategory("Work"); saved("report"); store.closeTab(store.current);
            compare(store.category, "Work"); compare(store.note.text, ""); compare(saved("next"), "/s/notes/Work/next.md");
        }
        function test_opening_one_from_elsewhere_shows_it() {
            folders("Work"); store.showCategory("Work"); disk.disk["/h/x.md"] = "x"; store.open("/h/x.md"); compare(store.category, ""); compare(store.note.text, "x");
        }
        function test_moving_a_note_moves_its_file() {
            const p = saved("report"); folders("Work"); type("report 2"); store.place(e(), "Work");
            compare(disk.disk["/s/notes/Work/report.md"], "report"); compare(disk.disk[p], undefined); verify(store.note.unsaved); verify(!store.note.lost);
            compare(store.categoryOf(store.note), "Work"); store.place(e(), ""); compare(store.note.path, p); compare(disk.disk[p], "report");
        }
        function test_a_taken_name_gets_a_number() {
            disk.disk["/s/notes/Work/a.txt"] = "theirs"; disk.disk["/s/notes/a.txt"] = "mine"; store.refresh(); store.open("/s/notes/a.txt");
            store.place(e(), "Work"); compare(disk.disk["/s/notes/Work/a 2.txt"], "mine"); compare(disk.disk["/s/notes/Work/a.txt"], "theirs");
        }
        function test_one_kept_elsewhere_moves_in() {
            disk.disk["/h/x.md"] = "x"; store.open("/h/x.md"); folders("Work"); store.place(e(), "Work"); store.refresh();
            compare(store.entries.map(x => x.path), ["/s/notes/Work/x.md"]); compare(store.outside, []);
        }
        function test_moving_one_out_of_sight_shows_another() {
            folders("A", "B"); store.showCategory("A"); saved("one"); store.create(); saved("two"); store.place(e(), "B");
            compare(store.category, "A"); compare(store.note.text, "one"); store.place(e(), "B"); compare(store.note.text, ""); compare(store.shownTabs.length, 1);
        }
        function test_renaming_one_keeps_what_is_open() {
            folders("Work"); store.showCategory("Work"); saved("report"); type("report 2"); store.writeDrafts(); store.create(); type("loose"); store.step(1);
            compare(store.renameCategory("Work", "Office"), ""); compare(store.categories, ["Office"]); compare(store.category, "Office");
            compare(disk.disk["/s/notes/Office/report.md"], "report"); compare(store.note.path, "/s/notes/Office/report.md"); verify(store.note.unsaved); verify(!store.note.lost);
            restart(); compare(store.category, "Office"); compare(store.shownTabs.length, 2); store.save(); compare(disk.disk["/s/notes/Office/report.md"], "report 2");
        }
        function test_deleting_one_keeps_every_note() {
            disk.disk["/s/notes/a.md"] = "loose"; folders("Work"); store.showCategory("Work"); saved("a"); store.create(); saved("b"); store.create(); type("draft");
            store.dropCategory("Work"); compare(store.categories, []); compare(store.category, "");
            compare([disk.disk["/s/notes/a.md"], disk.disk["/s/notes/a 2.md"], disk.disk["/s/notes/b.md"]], ["loose", "a", "b"]); compare(disk.trashed, []);
            compare(store.note.text, "draft"); store.save(); compare(store.note.path, "/s/notes/draft.md");
        }
        function test_a_folder_with_other_things_stays() {
            folders("Work"); store.showCategory("Work"); saved("a"); disk.disk["/s/notes/Work/photo.png"] = "p"; disk.disk["/s/notes/Work/.x"] = "h";
            store.dropCategory("Work"); compare(store.categories, ["Work"]); compare(disk.disk["/s/notes/a.md"], "a"); compare(disk.disk["/s/notes/Work/photo.png"], "p");
            verify(store.message.indexOf("photo.png") >= 0, store.message);
        }
        function test_a_folder_that_went_is_no_longer_shown() {
            folders("Work"); store.showCategory("Work"); disk.dirs = disk.dirs.filter(d => d !== "/s/notes/Work"); store.refresh();
            compare(store.categories, []); compare(store.category, "");
        }
        function test_another_folder_keeps_the_old_categories_notes() {
            folders("Work"); store.showCategory("Work"); saved("report"); store.chosen = "/h/new"; store.refresh();
            compare(store.categories, []); compare(store.entries.map(x => x.path), ["/s/notes/Work/report.md"]);
        }
        function test_order_is_kept() { folders("A", "B"); store.orderCategories(["B", "A"]); restart(); compare(store.categories, ["B", "A"]); }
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
