pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import "leader.js" as Leader
import "settings.js" as Settings
import "layout.js" as Layout

// The plugin's logic: every drawer's settings and state, and the layout of each
// screen edge. Ryoku's frame-popout host cannot keep an edge popout open under
// the pointer, so the drawers are drawn here, once per shell (the first service
// instance to load wins; see leader.js), on every screen.
//
// Settings live in plugins.json like every plugin's. The organising ones (which
// drawers, which edge, the order, each edge's anchor) are declared in the
// manifest, so Ryoku Settings > Add-ons shows them; each drawer's own settings
// are one object under its id, edited in the drawer.
Item {
    id: svc

    property var pluginApi

    // ── drawers ──
    // To add a drawer: a DrawerCtl here, its defaults below, and its organising
    // settings (<id>On, <id>Edge, <id>Order) in the manifest.
    DrawerCtl {
        id: todoCtl
        svc: svc
        drawerId: "todo"
        label: "TODO"
        body: Component { TodoBody { ctl: todoCtl; todos: store } }
    }
    DrawerCtl {
        id: systemCtl
        svc: svc
        drawerId: "system"
        label: "SYSTEM"
        body: Component { SystemBody { ctl: systemCtl } }
    }
    readonly property var drawers: [systemCtl, todoCtl]

    // ── settings ──
    readonly property var defaults: ({
        org: {
            todoOn: true, todoEdge: "right",
            systemOn: true, systemEdge: "right",
            rightOrder: "system,todo", rightAnchor: "bottom", rightOffset: 24, rightSpacing: 8,
            leftOrder: "system,todo", leftAnchor: "bottom", leftOffset: 24, leftSpacing: 8
        },
        drawers: {
            todo: {
                gap: 8, width: 360, maxRows: 10, radius: 16, opacity: 96, fontSize: 13, accentBorder: false,
                hoverThickness: 6, hoverLength: "drawer", openDelay: 120, closeOnLeave: true,
                closeDelay: 500, pinOnClick: true,
                strip: false, stripClick: true, stripLabel: true, stripThickness: 6,
                stripMatch: true, stripLength: 120, stripOpacity: 70,
                sort: "open-first", hideDone: false, showDates: true, dateFormat: "relative", confirmClear: false
            },
            system: {
                gap: 8, width: 340, radius: 16, opacity: 96, fontSize: 13, accentBorder: false,
                hoverThickness: 6, hoverLength: "drawer", openDelay: 120, closeOnLeave: true,
                closeDelay: 500, pinOnClick: true,
                strip: true, stripClick: false, stripLabel: true, stripThickness: 6,
                stripMatch: true, stripLength: 120, stripOpacity: 70,
                showCpu: true, showGpu: true, showMem: true, showDisks: true, showNet: true, showBattery: true, showTop: true
            }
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
        // no settings (being built, or torn down): a write now would replace
        // each edited drawer's object with just the edits. Installs are seeded
        // with defaults, so a live service always has some.
        if (Object.keys(svc.stored).length === 0) return;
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
    // the segment of one edge each enabled drawer on it owns, on a screen of
    // height screenH
    function enabledOn(edge) { return svc.drawers.filter(d => d.enabled && svc.cfg.org[d.drawerId + "Edge"] === edge); }
    // the enabled drawers on an edge, top to bottom, in the edge's one order
    function idsOn(edge) { return Layout.order(svc.cfg.org[edge + "Order"], svc.enabledOn(edge).map(d => d.drawerId)); }
    function moveDrawer(id, rank) {
        const edge = svc.cfg.org[id + "Edge"];
        svc.set(edge + "Order", Layout.move(svc.cfg.org[edge + "Order"], svc.idsOn(edge), id, rank));
    }
    function layoutFor(edge, screenH) {
        const ids = svc.idsOn(edge);
        if (ids.length === 0) return {};
        const o = svc.cfg.org;
        return Layout.place({ anchor: o[edge + "Anchor"], offset: o[edge + "Offset"], spacing: o[edge + "Spacing"], margin: 8 },
            ids.map((id, i) => ({ id: id, rank: i, live: svc.drawer(id).live })), screenH);
    }

    // ── tasks ──
    Store { id: store; lead: svc.isLeader }
    readonly property alias todos: store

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
                Repeater {
                    model: svc.drawers.filter(d => d.enabled)
                    delegate: Item {
                        id: slot
                        required property var modelData
                        Variants {
                            model: Quickshell.screens
                            Drawer {
                                ctl: slot.modelData
                                svc: svc
                            }
                        }
                    }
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
                }
            }
        }
    }
}
