pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import "leader.js" as Leader

// The plugin's logic. It keeps the task list, the settings, and the drawer's
// open state. Ryoku's frame-popout host cannot keep an edge popout open under
// the pointer, so the slide-out drawer is drawn here, once per shell (the first
// service instance to load wins; see leader.js), on every screen.
//
// Settings live in plugins.json like every plugin's: Ryoku Settings > Add-ons
// renders and writes them, and the drawer's own settings page writes the same
// fields through ryoku-plugins-place, the store's one writer.
Item {
    id: svc

    property var pluginApi

    // ── settings ──
    readonly property var defaults: ({
        edge: "right", position: "bottom", offset: 24, gap: 8,
        width: 360, maxRows: 10, radius: 16, opacity: 96, fontSize: 13, accentBorder: false,
        hoverThickness: 6, hoverLength: "drawer", openDelay: 120, closeOnLeave: true,
        closeDelay: 500, pinOnClick: true,
        strip: false, stripClick: true, stripLabel: true, stripThickness: 6, stripLength: 120, stripOpacity: 70,
        sort: "open-first", hideDone: false, showDates: true, dateFormat: "relative", confirmClear: false
    })
    readonly property var stored: (svc.pluginApi && svc.pluginApi.pluginSettings) ? svc.pluginApi.pluginSettings : ({})
    // a change made here shows at once; the stored copy catches up when
    // plugins.json reloads, which clears the local echo
    property var pending: Leader.state.pending
    onPendingChanged: Leader.state.pending = svc.pending
    onStoredChanged: {
        // drop local echoes the stored copy now carries
        const p = {};
        for (const k in svc.pending)
            if (String(svc.stored[k]) !== String(svc.pending[k])) p[k] = svc.pending[k];
        if (Object.keys(p).length !== Object.keys(svc.pending).length) svc.pending = p;
    }
    readonly property var cfg: {
        const out = Object.assign({}, svc.defaults);
        for (const k in svc.stored)
            if (k in out && svc.stored[k] !== undefined && svc.stored[k] !== null) out[k] = svc.stored[k];
        for (const k in svc.pending) out[k] = svc.pending[k];
        // numbers can arrive as strings from a hand edit
        for (const k in out)
            if (typeof svc.defaults[k] === "number") out[k] = (out[k] === "" || !isFinite(Number(out[k]))) ? svc.defaults[k] : Number(out[k]);
        return out;
    }

    // Edits apply live through `pending` and are saved by commit(), when the
    // settings page is left or the drawer closes: saving rewrites plugins.json,
    // which makes Ryoku rebuild this service.
    function set(key, value) {
        const p = Object.assign({}, svc.pending); p[key] = value; svc.pending = p;
    }
    function resetSettings() {
        svc.pending = Object.assign({}, svc.defaults);
    }
    function commit() {
        const out = {};
        for (const k in svc.pending)
            if (String(svc.stored[k]) !== String(svc.pending[k])) out[k] = svc.pending[k];
        if (Object.keys(out).length === 0 || writer.running) return;
        writer.command = ["ryoku-plugins-place", "todo-drawer", "settings", JSON.stringify(out)];
        writer.running = true;
    }
    Process { id: writer }

    // ── tasks ──
    Store { id: store; lead: svc.isLeader }
    readonly property alias todos: store

    // ── drawer state ──
    property string openScreen: Leader.state.openScreen
    property string mode: Leader.state.mode     // "" closed | hover | pinned | key
    property string page: Leader.state.page     // list | settings
    onOpenScreenChanged: Leader.state.openScreen = svc.openScreen
    onModeChanged: { Leader.state.mode = svc.mode; if (svc.mode === "") svc.commit(); }
    onPageChanged: { Leader.state.page = svc.page; if (svc.page !== "settings") svc.commit(); }
    readonly property bool isOpen: svc.mode !== ""

    function focusedScreenName() {
        const m = Hyprland.focusedMonitor;
        if (m && m.name) return m.name;
        const s = Quickshell.screens;
        return s.length > 0 ? s[0].name : "";
    }
    function open(screenName, how) {
        svc.openScreen = screenName;
        if (svc.mode === "" || how !== "hover") svc.mode = how;
    }
    function close() {
        svc.mode = "";
        svc.page = "list";
    }
    function toggle() {
        if (svc.isOpen) svc.close();
        else svc.open(svc.focusedScreenName(), "key");
    }

    // ── one drawer per shell ──
    property bool isLeader: false
    Component.onCompleted: svc.isLeader = Leader.claim(svc)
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
                Variants {
                    model: Quickshell.screens
                    Drawer {
                        ctl: svc
                        cfg: svc.cfg
                        todos: store
                    }
                }
                IpcHandler {
                    target: "todoDrawer"
                    function toggle(): void { svc.toggle(); }
                    function open(): void { svc.open(svc.focusedScreenName(), "key"); }
                    function close(): void { svc.close(); }
                    function settings(): void { svc.page = "settings"; svc.open(svc.focusedScreenName(), "key"); }
                    function state(): string { return svc.mode === "" ? "closed" : svc.mode; }
                }
            }
        }
    }
}
