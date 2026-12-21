pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Wayland
import Ryoku.PluginKit.Singletons
import "layout.js" as Layout

// The Arrange view (ADR-0004): every edge's drawers and separators drawn at
// their real places, and the drawers that are off. Edits go through layout.js
// and show at once in the drawers; leaving saves.
PanelWindow {
    id: view

    required property var modelData
    required property var svc

    screen: view.modelData
    anchors { top: true; bottom: true; left: true; right: true }
    exclusionMode: ExclusionMode.Normal
    exclusiveZone: 0
    color: Qt.rgba(0, 0, 0, 0.5)
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "edge-drawers-arrange"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive

    readonly property var layout: view.svc.layout
    readonly property var fit: view.svc.fit(view.width, view.height)
    function lengthOf(edge) { return edge === "top" || edge === "bottom" ? view.width : view.height; }
    function vertical(edge) { return edge === "left" || edge === "right"; }
    function apply(l) { if (l !== view.layout) view.svc.setLayout(l); }

    // a box `len` long at `pos` along `edge`, `size` deep from the screen edge
    function box(edge, pos, len, size) {
        if (edge === "left") return { x: 0, y: pos, w: size, h: len };
        if (edge === "right") return { x: view.width - size, y: pos, w: size, h: len };
        if (edge === "top") return { x: pos, y: 0, w: len, h: size };
        return { x: pos, y: view.height - size, w: len, h: size };
    }
    readonly property var segs: {
        const out = {};
        for (const e of Layout.EDGES) out[e] = view.svc.segments(e, view.lengthOf(e));
        return out;
    }
    // separator k of an edge: from the drawer before it to the one after
    function gapSpan(edge, k) {
        const items = view.layout[edge].items, s = view.segs[edge];
        const from = k === 0 ? 0 : s[items[k - 1]].pos + s[items[k - 1]].len;
        const to = k === items.length ? view.lengthOf(edge) : s[items[k]].pos;
        return { pos: from, len: Math.max(0, to - from) };
    }
    function stretches(edge, k) { return Layout.stretching(view.layout[edge].anchor, view.layout[edge].items.length).indexOf(k) >= 0; }

    // ── selection ──
    // every stop in Tab order: each edge's separators and drawers from its
    // start, then the drawers that are off. Kept by key: "d:<id>", "g:<edge>:<k>".
    readonly property var offIds: view.svc.drawers.map(d => d.drawerId).filter(id => Layout.edgeOf(view.layout, id) === "")
    readonly property var stops: {
        const out = [];
        for (const e of Layout.EDGES) {
            const items = view.layout[e].items;
            for (let k = 0; k <= items.length; k++) {
                out.push({ key: "g:" + e + ":" + k, kind: "gap", edge: e, k: k });
                if (k < items.length) out.push({ key: "d:" + items[k], kind: "drawer", edge: e, id: items[k] });
            }
        }
        for (const id of view.offIds) out.push({ key: "d:" + id, kind: "drawer", edge: "", id: id });
        return out;
    }
    property string selKey: ""
    readonly property var cur: view.stops.find(s => s.key === view.selKey) || view.stops.find(s => s.kind === "drawer") || view.stops[0]
    function step(d) {
        const i = view.stops.indexOf(view.cur);
        view.selKey = view.stops[(i + d + view.stops.length) % view.stops.length].key;
    }

    // ── keys ──
    readonly property var arrowEdge: ({ [Qt.Key_Left]: "left", [Qt.Key_Right]: "right", [Qt.Key_Up]: "top", [Qt.Key_Down]: "bottom" })
    function key(ev) {
        const s = view.cur;
        const shift = ev.modifiers & Qt.ShiftModifier, ctrl = ev.modifiers & Qt.ControlModifier, alt = ev.modifiers & Qt.AltModifier;
        const k = ev.key;
        const arrow = k in view.arrowEdge;
        const sign = k === Qt.Key_Right || k === Qt.Key_Down ? 1 : -1;
        // an arrow along the selected thing's edge
        const along = arrow && s.edge !== "" && view.vertical(s.edge) === (k === Qt.Key_Up || k === Qt.Key_Down);
        const px = ctrl ? 1 : 8;
        if (k === Qt.Key_Escape || k === Qt.Key_Return || k === Qt.Key_Enter) view.svc.endArrange();
        else if (k === Qt.Key_Tab) view.step(1);
        else if (k === Qt.Key_Backtab) view.step(-1);
        else if (arrow && alt && s.kind === "drawer") view.apply(Layout.send(view.layout, s.id, view.arrowEdge[k], view.fit));
        else if (along && s.kind === "drawer") view.apply(shift ? Layout.swap(view.layout, s.id, sign) : Layout.move(view.layout, s.id, sign * px, view.fit));
        else if (along && s.kind === "gap") view.apply(Layout.resize(view.layout, s.edge, s.k, sign * px, view.fit));
        else if ((k === Qt.Key_Plus || k === Qt.Key_Equal || k === Qt.Key_Minus) && s.kind === "gap")
            view.apply(Layout.resize(view.layout, s.edge, s.k, (k === Qt.Key_Minus ? -1 : 1) * px, view.fit));
        else if (k === Qt.Key_A && s.edge !== "") {
            const a = Layout.ANCHORS;
            view.apply(Layout.setAnchor(view.layout, s.edge, a[(a.indexOf(view.layout[s.edge].anchor) + 1) % a.length]));
        }
        else if ((k === Qt.Key_Delete || k === Qt.Key_Backspace || k === Qt.Key_X) && s.kind === "drawer")
            view.apply(Layout.send(view.layout, s.id, "", view.fit));
        else return;
        ev.accepted = true;
    }
    Item {
        anchors.fill: parent
        focus: true
        Keys.onPressed: ev => view.key(ev)
    }

    // the screen edge nearest a point, or "" in the middle (off)
    function edgeNear(p) {
        const d = { left: p.x, right: view.width - p.x, top: p.y, bottom: view.height - p.y };
        let best = "";
        for (const e of Layout.EDGES) if (d[e] < 160 && (best === "" || d[e] < d[best])) best = e;
        return best;
    }

    component Label: Text {
        color: Theme.bright
        font.family: Theme.font
        font.pixelSize: 12
    }

    // ── separators ──
    Repeater {
        model: Layout.EDGES
        delegate: Item {
            id: edgeGaps
            required property string modelData
            anchors.fill: parent
            Repeater {
                // a count, so editing a separator doesn't rebuild the one being dragged
                model: view.layout[edgeGaps.modelData].items.length + 1
                delegate: Rectangle {
                    id: gap
                    required property int index
                    readonly property string edge: edgeGaps.modelData
                    readonly property string key: "g:" + gap.edge + ":" + gap.index
                    readonly property bool fills: view.stretches(gap.edge, gap.index)
                    readonly property var span: view.gapSpan(gap.edge, gap.index)
                    // a separator at 0 px stays big enough to pick
                    readonly property var r: view.box(gap.edge, gap.span.pos - Math.max(0, 8 - gap.span.len) / 2, Math.max(8, gap.span.len), 28)
                    x: gap.r.x; y: gap.r.y; width: gap.r.w; height: gap.r.h
                    color: view.cur.key === gap.key ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.35) : Qt.rgba(1, 1, 1, gap.fills ? 0.04 : 0.1)
                    border.width: view.cur.key === gap.key ? 2 : 1
                    border.color: view.cur.key === gap.key ? Theme.accent : Theme.hair
                    Label {
                        anchors.centerIn: parent
                        visible: gap.span.len > 40
                        rotation: view.vertical(gap.edge) ? -90 : 0
                        text: gap.fills ? "fills" : Math.round(view.layout[gap.edge].gaps[gap.index]) + " px"
                        color: Theme.dim
                    }
                    TapHandler { onTapped: view.selKey = gap.key }
                    DragHandler {
                        target: null
                        enabled: !gap.fills
                        property var start: null
                        onActiveChanged: { view.selKey = gap.key; start = active ? view.layout : null; }
                        onTranslationChanged: if (start) view.apply(Layout.resize(start, gap.edge, gap.index,
                            Math.round(view.vertical(gap.edge) ? translation.y : translation.x), view.fit))
                    }
                }
            }
        }
    }

    // ── the middle: the drawers that are off, and the keys ──
    Rectangle {
        id: card
        anchors.centerIn: parent
        width: 520
        height: help.implicitHeight + 40 + tray.height
        radius: 16
        color: Theme.cardTop
        border.width: 1
        border.color: Theme.hair
        Column {
            id: help
            x: 20; y: 20
            width: card.width - 40
            spacing: 6
            Label { text: "Arrange drawers"; font.pixelSize: 16; font.weight: Font.Bold }
            Label {
                width: parent.width
                wrapMode: Text.WordWrap
                color: Theme.dim
                text: {
                    const s = view.cur;
                    if (!s) return "";
                    if (s.kind === "gap") return "Separator on the " + s.edge + " edge" + (view.stretches(s.edge, s.k) ? ": fills what is left (anchor " + view.layout[s.edge].anchor + ")" : "");
                    return view.svc.drawer(s.id).label + (s.edge ? " on the " + s.edge + " edge, anchor " + view.layout[s.edge].anchor : ": off");
                }
            }
            Item { width: 1; height: 4 }
            Label { width: parent.width; wrapMode: Text.WordWrap; text: "Tab  next      Arrows along the edge  move a drawer or resize a separator (Ctrl: 1 px)" }
            Label { width: parent.width; wrapMode: Text.WordWrap; text: "Shift+Arrow  swap with a neighbour      Alt+Arrow  send to that edge" }
            Label { width: parent.width; wrapMode: Text.WordWrap; text: "A  anchor: start, center, end      X or Delete  turn off      Enter or Esc  done" }
            Label { width: parent.width; wrapMode: Text.WordWrap; color: Theme.dim; text: "Or drag: a drawer along its edge or to another, a separator to resize it. Drop a drawer here to turn it off." }
        }
        Item { id: tray; anchors.bottom: parent.bottom; width: parent.width; height: view.offIds.length > 0 ? 64 : 0 }
    }

    // ── drawers ──
    // every drawer, on its edge or in the tray in the middle
    Repeater {
        model: view.svc.drawers
        delegate: Rectangle {
            id: block
            required property var modelData
            readonly property string id_: block.modelData.drawerId
            readonly property string key: "d:" + block.id_
            readonly property string edge: Layout.edgeOf(view.layout, block.id_)
            readonly property var r: {
                if (block.edge === "") {
                    const i = view.offIds.indexOf(block.id_);
                    return { x: card.x + 20 + i * 132, y: card.y + card.height - 52, w: 120, h: 36 };
                }
                const s = view.segs[block.edge][block.id_];
                return view.box(block.edge, s.pos, s.len, 56);
            }
            x: block.r.x; y: block.r.y; width: block.r.w; height: block.r.h
            radius: 6
            color: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, view.cur.key === block.key ? 0.9 : 0.55)
            border.width: view.cur.key === block.key ? 2 : 0
            border.color: Theme.bright
            Label {
                anchors.centerIn: parent
                rotation: block.edge !== "" && view.vertical(block.edge) ? -90 : 0
                text: block.modelData.label
                color: Theme.cardTop
                font.weight: Font.Bold
            }
            TapHandler { onTapped: view.selKey = block.key }
            DragHandler {
                target: null
                property var start: null
                onActiveChanged: {
                    view.selKey = block.key;
                    if (active) { start = view.layout; return; }
                    // dropped by another edge, or in the middle: it goes there
                    const to = view.edgeNear(centroid.scenePosition);
                    if (start && to !== Layout.edgeOf(start, block.id_)) view.apply(Layout.send(start, block.id_, to, view.fit));
                    start = null;
                }
                onTranslationChanged: {
                    const e = start ? Layout.edgeOf(start, block.id_) : "";
                    if (e) view.apply(Layout.move(start, block.id_, Math.round(view.vertical(e) ? translation.y : translation.x), view.fit));
                }
            }
        }
    }
}
