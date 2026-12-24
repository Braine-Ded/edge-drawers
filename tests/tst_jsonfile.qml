import QtQuick
import QtTest
import Quickshell.Io
import "../service"
import "../service/leader.js" as Leader

// The task file, through the store that keeps it: what is written when, and what
// happens to one that is damaged. Events use the same JsonFile.
Item {
    id: top
    Component { id: stores; TaskStore { dir: "/s" } }
    TestCase {
        name: "JsonFile"
        readonly property string path: "/s/todos.json"
        property var store
        function init() { Fake.reset(); Leader.state.notice = ""; Leader.state.undo = []; }
        function start(text) {
            if (text !== undefined) Fake.files[path] = text;
            store = createTemporaryObject(stores, top);
        }
        function test_nothing_is_written_before_the_file_is_read() {
            start('[{"id":"1","text":"old"}]');
            compare(store.add("new"), false);
            Fake.finishAll();
            compare(store.items.map(t => t.text), ["old"]);
            compare(store.add("new"), true);
            compare(JSON.parse(Fake.files[path]).map(t => t.text), ["new", "old"]);
        }
        function test_a_first_start_can_save() { start(); Fake.finishAll(); verify(store.add("a")); }
        function test_another_programs_change_shows() {
            start("[]"); Fake.finishAll();
            Fake.write(path, '[{"id":"1","text":"from elsewhere","done":true}]');
            compare(store.items.length, 1); compare(store.doneCount, 1);
        }
        function test_a_damaged_file_is_copied_before_it_is_replaced() {
            start('[{"id":"1","text":"good"},7]'); Fake.finishAll();
            compare(store.add("x"), false);
            tryVerify(() => Fake.ran("cp").length === 1, 2000);
            compare(JSON.parse(Fake.files[path]).length, 2);       // not touched yet
            Fake.finishAll();
            compare(Fake.ran("cp")[0][2], path);
            verify(Fake.ran("cp")[0][3].indexOf("/todos.corrupt-") > 0);
            compare(JSON.parse(Fake.files[path]).map(t => t.text), ["good"]);
            verify(store.notice.indexOf("The task file was damaged") === 0);
            verify(store.add("x"));
        }
        function test_undo_puts_tasks_back_where_they_were() {
            start('[{"id":"1","text":"a","done":true},{"id":"2","text":"b"},{"id":"3","text":"c","done":true}]'); Fake.finishAll();
            store.clearDone(); compare(store.items.map(t => t.text), ["b"]);
            store.undo(); compare(store.items.map(t => t.text), ["a", "b", "c"]);
        }
    }
}
