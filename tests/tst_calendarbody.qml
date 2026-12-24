import QtQuick
import QtTest
import Quickshell.Io
import "../service"
import "../service/leader.js" as Leader

// The calendar as it is used: keys and clicks in, the chosen day and the
// events out.
Item {
    id: stage
    width: 360; height: 600

    FakeCtl { id: ctl; own: ({ weekStart: "monday", timeFormat: "HH:mm", stripLines: "one", maxRows: 3 }) }
    EventStore { id: list; dir: "/s" }
    CalendarBody {
        id: body
        anchors.fill: parent
        ctl: ctl
        events: list
        now: new Date(2026, 11, 23, 14, 5)
        live: true
        Keys.onEscapePressed: ctl.close()   // as Drawer.qml does
    }

    TestCase {
        name: "CalendarBody"
        when: windowShown

        function init() {
            Fake.finishAll();
            list.events = [];
            Leader.state.undoEvents = [];
            ctl.reset();
            body.now = new Date(2026, 11, 23, 14, 5);
            body.live = false; body.live = true;
            body.focusInput();
            if (body.busy) keyClick(Qt.Key_Escape);
            wait(0);
        }
        function type(text) { for (const c of text) keyClick(c); }

        function test_opens_on_today() { compare(body.view.day, "2026-12-23"); }
        function test_arrows_move_by_day_and_week() {
            keyClick(Qt.Key_Right); compare(body.view.day, "2026-12-24");
            keyClick(Qt.Key_Down); compare(body.view.day, "2026-12-31");
            keyClick(Qt.Key_Left); keyClick(Qt.Key_Up); compare(body.view.day, "2026-12-23");
        }
        function test_page_keys_change_month_and_home_returns() {
            keyClick(Qt.Key_PageDown); compare(body.view.day, "2027-01-23");
            keyClick(Qt.Key_PageUp); keyClick(Qt.Key_PageUp); compare(body.view.day, "2026-11-23");
            keyClick(Qt.Key_Home); compare(body.view.day, "2026-12-23");
        }
        function test_arrows_edit_the_text_once_something_is_typed() {
            type("ab"); keyClick(Qt.Key_Left);
            compare(body.view.day, "2026-12-23");
            verify(body.busy);
        }
        function test_typing_adds_an_event_to_the_chosen_day() {
            keyClick(Qt.Key_Right);
            type("9:30 dentist"); keyClick(Qt.Key_Return);
            const got = list.forDate("2026-12-24");
            compare(got.length, 1);
            compare(got[0].time, "09:30");
            compare(got[0].text, "dentist");
            verify(!body.busy);
        }
        function test_blank_line_adds_nothing() {
            type("  "); keyClick(Qt.Key_Return);
            compare(list.events.length, 0);
        }
        function test_removing_an_event_can_be_undone() {
            type("lunch"); keyClick(Qt.Key_Return);
            type("8:00 run"); keyClick(Qt.Key_Return);
            // all-day first, then by time
            compare(list.forDate("2026-12-23").map(e => e.text), ["lunch", "run"]);
            keyClick(Qt.Key_J, Qt.ControlModifier); keyClick(Qt.Key_J, Qt.ControlModifier);
            keyClick(Qt.Key_D, Qt.ControlModifier);
            compare(list.forDate("2026-12-23").map(e => e.text), ["lunch"]);
            keyClick(Qt.Key_Z, Qt.ControlModifier);
            compare(list.forDate("2026-12-23").map(e => e.text), ["lunch", "run"]);
            // and it is all in the file
            compare(JSON.parse(Fake.files["/s/events.json"]).length, 2);
        }
        function test_escape_clears_the_text_then_closes() {
            type("x"); keyClick(Qt.Key_Escape);
            verify(!body.busy); compare(ctl.calls.length, 0);
            keyClick(Qt.Key_Escape); compare(ctl.calls.length, 1);
        }
        function test_clicking_a_day_chooses_it() {
            const cell = findChild(body, "day-2027-01-02");
            mouseClick(cell);
            compare(body.view.day, "2027-01-02");
            // its month is now shown, so it has moved up
            verify(findChild(body, "day-2027-01-31") !== null);
        }
        function test_reopening_starts_at_today_again() {
            keyClick(Qt.Key_PageDown);
            body.live = false; body.live = true;
            compare(body.view.day, "2026-12-23");
        }
        function test_midnight_moves_today_along() {
            body.live = false;
            body.now = new Date(2026, 11, 24, 0, 0);
            body.live = true;
            compare(body.view.day, "2026-12-24");
        }
        function test_midnight_does_not_move_a_day_you_chose() {
            keyClick(Qt.Key_Right); keyClick(Qt.Key_Right);
            body.now = new Date(2026, 11, 24, 0, 0);
            compare(body.view.day, "2026-12-25");
        }
        function test_height_does_not_change_with_the_day() {
            const h = body.implicitHeight;
            for (let i = 0; i < 6; i++) { type("e" + i); keyClick(Qt.Key_Return); }
            compare(body.implicitHeight, h);
            keyClick(Qt.Key_PageDown);
            compare(body.implicitHeight, h);
        }
        function test_undo_goes_to_the_day_of_the_event() {
            type("lunch"); keyClick(Qt.Key_Return);
            keyClick(Qt.Key_J, Qt.ControlModifier); keyClick(Qt.Key_D, Qt.ControlModifier);
            keyClick(Qt.Key_PageDown); keyClick(Qt.Key_Z, Qt.ControlModifier);
            compare(body.view.day, "2026-12-23");
            compare(list.events.length, 1);
        }
        function test_a_file_with_something_odd_in_it_keeps_the_rest() {
            const r = list.clean({ text: "x", date: "2026-02-30" });
            compare(r, null);
            compare(list.clean({ text: "x", date: "2026-02-28", colour: "red" }).colour, "red");
        }
    }
}
