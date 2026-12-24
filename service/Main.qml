pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import Ryoku.PluginKit.Singletons
import "leader.js" as Leader
import "settings.js" as Settings
import "layout.js" as Layout

// The plugin's logic: every drawer's settings and state, and the layout of each
// screen edge. Ryoku's frame-popout host cannot keep an edge popout open under
// the pointer, so the drawers are drawn here, once per shell (the first service
// instance to load wins; see leader.js), on every screen.
//
// Settings live in plugins.json like every plugin's: the layout of the four
// edges (layout.js, ADR-0004), edited in the Arrange view; what every drawer
// shares (its strip, how it opens and closes), edited in Ryoku Hub > Add-ons;
// and each drawer's own settings, one object under its id, edited in the
// drawer.
Item {
    id: svc

    property var pluginApi

    // ── drawers ──
    // To add a drawer: a DrawerCtl here and its defaults below. It starts off;
    // the user places it in the Arrange view.
    DrawerCtl {
        id: todoCtl
        svc: svc
        drawerId: "todo"
        label: "TODO"
        body: Component { TodoBody { ctl: todoCtl; todos: tasks } }
    }
    DrawerCtl {
        id: systemCtl
        svc: svc
        drawerId: "system"
        label: "SYSTEM"
        body: Component { SystemBody { ctl: systemCtl } }
    }
    DrawerCtl {
        id: calendarCtl
        svc: svc
        drawerId: "calendar"
        label: "CALENDAR"
        face: Component { DateFace { now: clock.date; timeFormat: calendarCtl.cfg.timeFormat; stacked: calendarCtl.cfg.stripLines === "stacked" } }
        body: Component { CalendarBody { ctl: calendarCtl; events: calendarEvents; now: clock.date } }
    }
    DrawerCtl {
        id: notesCtl
        svc: svc
        drawerId: "notes"
        label: "NOTES"
        body: Component { NotesBody { ctl: notesCtl; store: notes } }
    }
    readonly property var drawers: [systemCtl, todoCtl, calendarCtl, notesCtl]

    // ── settings ──
    // what every drawer has of its own
    readonly property var look: ({
        gap: 8, width: 360, height: 0, opacity: 96, fontSize: 13,
        hoverThickness: 6, hoverLength: "drawer", stripMatch: true, stripLength: 120
    })
    readonly property var defaults: ({
        // the first layout. A drawer added later stays out of it, so it
        // starts off for everyone.
        layout: { right: { anchor: "end", items: ["system", "todo"], separators: [24, 8, 24] } },
        // the Hub's fields; the manifest's metadata.settings says the same
        shared: {
            strip: true, stripStyle: "tab", stripLabel: true, stripThickness: 6, stripOpacity: 70, stripClick: false,
            openDelay: 120, closeOnLeave: true, closeDelay: 500, pinOnClick: true,
            arrangeNow: ""
        },
        drawers: {
            todo: Object.assign({}, svc.look, {
                maxRows: 10, sort: "open-first", hideDone: false, showDates: true, dateFormat: "relative", confirmClear: false
            }),
            system: Object.assign({}, svc.look, {
                width: 340,
                showCpu: true, showGpu: true, showMem: true, showDisks: true, showNet: true, showBattery: true, showTop: true
            }),
            calendar: Object.assign({}, svc.look, { weekStart: "auto", timeFormat: "HH:mm", stripLines: "one", maxRows: 3 }),
            notes: Object.assign({}, svc.look, { width: 420, folder: "", vim: false, vimEscape: "" })
        }
    })
    readonly property var stored: (svc.pluginApi && svc.pluginApi.pluginSettings) ? svc.pluginApi.pluginSettings : ({})
    // an edit shows at once; the stored copy catches up when plugins.json
    // reloads, which drops the edits it now carries
    property var pending: Leader.state.pending
    onPendingChanged: Leader.state.pending = svc.pending
    // Ryoku loads one service per monitor; only the leader keeps the unsaved
    // edits, so a copy that is not drawing can't write a stale set back
    onStoredChanged: {
        if (!svc.isLeader) return;
        svc.checkQuickView();
        const left = Settings.settle(svc.stored, svc.pending);
        if (Object.keys(left).length !== Object.keys(svc.pending).length) svc.pending = left;
    }
    readonly property var cfg: Settings.resolve(svc.defaults, svc.stored, svc.pending)

    // Edits apply live and are saved by commit(), when a settings page is left
    // or a drawer closes: saving rewrites plugins.json, which makes Ryoku
    // rebuild this service.
    // The quick view may talk to any monitor's copy: edits and saves go to
    // the leader's.
    function set(key, value) {
        if (!svc.isLeader && Leader.owner) { Leader.owner.set(key, value); return; }
        const p = Object.assign({}, svc.pending); p[key] = value; svc.pending = p;
    }
    function commit() {
        if (!svc.isLeader && Leader.owner) { Leader.owner.commit(); return; }
        // no pluginApi yet (being built): the stored copy is not known, and a
        // write now would replace each edited drawer's object with just the
        // edits. The Arrange view saves once, when it is left.
        if (!svc.pluginApi || svc.arrangeScreen !== "") return;
        if (writer.running) { svc.again = true; return; }
        const out = Settings.changes(svc.stored, svc.pending);
        if (Object.keys(out).length === 0) return;
        writer.command = ["ryoku-plugins-place", "edge-drawers", "settings", JSON.stringify(out)];
        writer.running = true;
    }
    // a save asked for while one is being written runs after it
    property bool again: false
    Process {
        id: writer
        onExited: if (svc.again) { svc.again = false; svc.commit(); }
    }

    // ── layout ──
    readonly property var layout: Layout.normalize(svc.cfg.layout, svc.drawers.map(d => d.drawerId))
    function edgeOf(id) { return Layout.edgeOf(svc.layout, id); }
    function setLayout(l) { svc.set("layout", l); }
    // each drawer's segment on `edge`, `length` px long
    function segmentsOn(edge, length) {
        const e = svc.layout[edge];
        return Layout.segments(e, e.items.map(id => svc.drawer(id).length(edge)), length);
    }
    // how far edits may go on a screen of the given size (see layout.js)
    function fit(w, h) {
        const f = { length: {}, sizes: {} };
        for (const e of Layout.EDGES) {
            f.length[e] = Layout.vertical(e) ? h : w;
            f.sizes[e] = {};
            for (const d of svc.drawers) f.sizes[e][d.drawerId] = d.length(e);
        }
        return f;
    }

    // ── the frame's rim ──
    // how far a drawer on `edge` reaches over reserved space (layout.js). Only
    // Hyprland tells what is reserved; on other compositors this is 0.
    function rimOn(screen, edge) {
        const m = Hyprland.monitorFor(screen);
        const rails = Config.normalizedFrameBars ? Config.normalizedFrameBars.rails : null;
        return Layout.rim(m && m.lastIpcObject ? m.lastIpcObject.reserved : null, edge, rails ? rails[edge] : null);
    }
    // Hyprland doesn't say when reserved space changes, so it is asked after
    // anything that may have: a layer opened or closed, the bars were edited,
    // or a drawer's edge changed length (Drawer.qml). Ryoku slides the change
    // in over 250 ms, hence the wait.
    function askReserved() { askTimer.restart(); }
    Timer { id: askTimer; interval: 500; running: svc.isLeader; onTriggered: Hyprland.refreshMonitors() }
    Connections {
        target: Config
        function onNormalizedFrameBarsChanged() { svc.askReserved(); }
    }
    // counts the times the frame's window opened: on a new monitor, or when
    // the bar style changes. It then lies above the drawers (Drawer.qml).
    property int frameOpened: 0
    Connections {
        target: Hyprland
        enabled: svc.isLeader
        function onRawEvent(event) {
            if (["openlayer", "closelayer", "configreloaded"].indexOf(event.name) < 0) return;
            svc.askReserved();
            if (event.name === "openlayer" && event.data === "ryoku-frame") svc.frameOpened++;
        }
    }

    // ── the Arrange view ──
    // shown on one screen; leaving it saves
    property string arrangeScreen: Leader.state.arrangeScreen || ""
    onArrangeScreenChanged: Leader.state.arrangeScreen = svc.arrangeScreen
    function arrange() {
        for (const d of svc.drawers) d.close();
        svc.arrangeScreen = svc.focusedScreenName();
    }
    function endArrange() {
        svc.arrangeScreen = "";
        svc.commit();
    }

    // The Hub's button for it is a choice with one option: each press stores
    // "open". It is cleared at once, before the view holds back saves, so a
    // restart doesn't open the view again; until the stored copy catches up,
    // the unsaved edit keeps a reload or a rebuild from doing so.
    readonly property bool arrangeAsked: svc.isLeader && svc.cfg.shared.arrangeNow === "open"
    onArrangeAskedChanged: Qt.callLater(svc.answerButton)
    function answerButton() {
        if (!svc.arrangeAsked) return;
        svc.set("arrangeNow", "");
        svc.commit();
        svc.arrange();
    }

    // the settings every drawer shares are in the Hub
    function openHub() { hub.running = true; }
    Process { id: hub; command: ["ryoku-shell", "hub", "open", "addons"] }

    // ── the quick view's place ──
    // Ryoku shows a placement map for every popout plugin, but here only the
    // quick view would move, onto a hover zone of its own. It belongs in the
    // centre, so it is put back there whenever plugins.json changes.
    function checkQuickView() { if (!placement.running && !centre.running) placement.running = true; }
    Process {
        id: placement
        readonly property string root: Quickshell.env("RYOKU_SHELL_DIR") || Quickshell.env("XDG_CONFIG_HOME") || (Quickshell.env("HOME") + "/.config")
        command: ["bash", placement.root + "/quickshell/plugins/discover.sh"]
        stdout: StdioCollector {
            onStreamFinished: if (Settings.quickViewMoved(this.text)) centre.running = true
        }
    }
    Process {
        id: centre
        command: ["ryoku-plugins-place", "edge-drawers", "framePopout", "center", "center"]
    }

    // ── what the drawers keep ──
    readonly property string stateDir: (Quickshell.env("XDG_STATE_HOME") || (Quickshell.env("HOME") + "/.local/state")) + "/ryoku/plugins/edge-drawers"
    TaskStore { id: tasks; dir: svc.stateDir; lead: svc.isLeader }
    readonly property alias todos: tasks
    EventStore { id: calendarEvents; dir: svc.stateDir; lead: svc.isLeader }
    NoteFiles { id: noteFiles }
    NoteStore {
        id: notes
        on: svc.isLeader && notesCtl.isOn
        files: noteFiles
        home: Quickshell.env("HOME")
        stateDir: svc.stateDir
        chosen: notesCtl.cfg.folder
    }
    SystemClock { id: clock; precision: SystemClock.Minutes; enabled: calendarCtl.isOn }

    // ── open state ──
    function drawer(name) { return svc.drawers.find(d => d.drawerId === name) || null; }
    function closeKeyed(except) {
        for (const d of svc.drawers) if (d.drawerId !== except && d.mode === "key") d.close();
    }
    function focusedScreenName() {
        const m = Hyprland.focusedMonitor;
        if (m && m.name) return m.name;
        const s = Quickshell.screens;
        return s.length > 0 ? s[0].name : "";
    }

    // ── one set of drawers per shell ──
    property bool isLeader: false
    Component.onCompleted: svc.isLeader = Leader.claim(svc)
    onIsLeaderChanged: if (svc.isLeader && svc.pluginApi) svc.checkQuickView()
    Component.onDestruction: Leader.release(svc)
    Timer {
        interval: 300
        repeat: true
        running: !svc.isLeader
        onTriggered: svc.isLeader = Leader.claim(svc)
    }

    Loader {
        active: svc.isLeader
        sourceComponent: Component {
            Item {
                // every drawer, loaded while it is on an edge; a layout edit
                // moves a drawer's windows, it does not rebuild them
                Repeater {
                    model: svc.drawers
                    delegate: Loader {
                        id: slot
                        required property var modelData
                        active: slot.modelData.isOn
                        sourceComponent: Component {
                            Variants {
                                model: Quickshell.screens
                                Drawer {
                                    ctl: slot.modelData
                                    svc: svc
                                }
                            }
                        }
                    }
                }
                Variants {
                    model: Quickshell.screens.filter(s => s.name === svc.arrangeScreen)
                    ArrangeView { svc: svc }
                }
                IpcHandler {
                    target: "edgeDrawers"
                    function toggle(name: string): void { const d = svc.drawer(name); if (d) d.toggle(); }
                    function open(name: string): void { const d = svc.drawer(name); if (d) d.open(svc.focusedScreenName(), "key"); }
                    function close(name: string): void { const d = svc.drawer(name); if (d) d.close(); }
                    function settings(name: string): void {
                        const d = svc.drawer(name);
                        if (d) { d.page = "settings"; d.open(svc.focusedScreenName(), "key"); }
                    }
                    function state(name: string): string { const d = svc.drawer(name); return !d ? "unknown" : d.mode === "" ? "closed" : d.mode; }
                    function arrange(): void { if (svc.arrangeScreen) svc.endArrange(); else svc.arrange(); }
                }
            }
        }
    }
}
