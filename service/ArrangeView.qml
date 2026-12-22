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
    function lengthOf(edge) { return Layout.vertical(edge) ? view.height : view.width; }
    function apply(l) { if (l !== view.layout) view.svc.setLayout(l); }

    // a box `len` long at `pos` along `edge`, `size` deep from the screen edge
    function box(edge, pos, len, size) { return Layout.box(edge, pos, len, 0, size, view.width, view.height); }
    readonly property var segs: {
        const out = {};
        for (const e of Layout.EDGES) out[e] = view.svc.segmentsOn(e, view.lengthOf(e));
        return out;
    }
    // separator k of an edge: from the drawer before it to the one after
    function separatorSpan(edge, k) {
        const items = view.layout[edge].items, s = view.segs[edge];
        const from = k === 0 ? 0 : s[items[k - 1]].pos + s[items[k - 1]].len;
        const to = k === items.length ? view.lengthOf(edge) : s[items[k]].pos;
        return { pos: from, len: Math.max(0, to - from) };
    }
    function stretches(edge, k) { return Layout.stretching(view.layout[edge]).indexOf(k) >= 0; }

    // where the selected drawer is held, if that is not its edge's anchor
    function heldNote(s) {
        const e = view.layout[s.edge], end = Layout.holdsTo(e, s.id);
        if (end === e.anchor) return "";
        return "; held at the " + (Layout.vertical(s.edge) ? (end === "start" ? "top" : "bottom") : (end === "start" ? "left" : "right"));
    }

    // ── selection ──
    // every stop in Tab order: each edge's separators and drawers from its
    // start, then the drawers that are off. Kept by key: "d:<id>", "s:<edge>:<k>".
    readonly property var offIds: view.svc.drawers.map(d => d.drawerId).filter(id => Layout.edgeOf(view.layout, id) === "")
    readonly property var stops: {
        const out = [];
        for (const e of Layout.EDGES) {
            const items = view.layout[e].items;
            for (let k = 0; k <= items.length; k++) {
                out.push({ key: "s:" + e + ":" + k, kind: "separator", edge: e, k: k });
                if (k < items.length) out.push({ key: "d:" + items[k], kind: "drawer", edge: e, id: items[k] });
            }
        }
        for (const id of view.offIds) out.push({ key: "d:" + id, kind: "drawer", edge: "", id: id });
        return out;
    }
    property string selKey: ""
    readonly property var selected: view.stops.find(s => s.key === view.selKey) || view.stops.find(s => s.kind === "drawer") || view.stops[0]
    function step(d) {
        const i = view.stops.indexOf(view.selected);
        view.selKey = view.stops[(i + d + view.stops.length) % view.stops.length].key;
    }

    // ── keys ──
    readonly property var arrowEdge: ({ [Qt.Key_Left]: "left", [Qt.Key_Right]: "right", [Qt.Key_Up]: "top", [Qt.Key_Down]: "bottom" })
    function key(ev) {
        const s = view.selected;
        const shift = ev.modifiers & Qt.ShiftModifier, ctrl = ev.modifiers & Qt.ControlModifier, alt = ev.modifiers & Qt.AltModifier;
        const k = ev.key;
        const arrow = k in view.arrowEdge;
        const sign = k === Qt.Key_Right || k === Qt.Key_Down ? 1 : -1;
        // an arrow along the selected thing's edge
        const along = arrow && s.edge !== "" && Layout.vertical(s.edge) === (k === Qt.Key_Up || k === Qt.Key_Down);
        const px = ctrl ? 1 : 8;
        if (k === Qt.Key_Escape || k === Qt.Key_Return || k === Qt.Key_Enter) view.svc.endArrange();
        else if (k === Qt.Key_Tab) view.step(1);
        else if (k === Qt.Key_Backtab) view.step(-1);
        else if (arrow && alt && s.kind === "drawer") view.apply(Layout.send(view.layout, s.id, view.arrowEdge[k], view.fit));
        else if (along && s.kind === "drawer") view.apply(shift ? Layout.swap(view.layout, s.id, sign) : Layout.move(view.layout, s.id, sign * px, view.fit));
        else if (along && s.kind === "separator") view.apply(Layout.resize(view.layout, s.edge, s.k, sign * px, view.fit));
        else if ((k === Qt.Key_Plus || k === Qt.Key_Equal || k === Qt.Key_Minus) && s.kind === "separator")
            view.apply(Layout.resize(view.layout, s.edge, s.k, (k === Qt.Key_Minus ? -1 : 1) * px, view.fit));
        else if (k === Qt.Key_A && s.edge !== "") {
            const a = Layout.ANCHORS;
            view.apply(Layout.setAnchor(view.layout, s.edge, a[(a.indexOf(view.layout[s.edge].anchor) + 1) % a.length], view.fit));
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

    component Label: Text {
        color: Theme.bright
        font.family: Theme.font
        font.pixelSize: 12
    }

    // ── separators ──
    // above the drawers, so a 0 px separator can still be picked
    Repeater {
        model: Layout.EDGES
        delegate: Item {
            id: edgeSeparators
            z: 1
            required property string modelData
            anchors.fill: parent
            Repeater {
                // a count, so editing a separator doesn't rebuild the one being dragged
                model: view.layout[edgeSeparators.modelData].items.length + 1
                delegate: Rectangle {
                    id: sep
                    required property int index
                    readonly property string edge: edgeSeparators.modelData
                    readonly property string key: "s:" + sep.edge + ":" + sep.index
                    readonly property bool fills: view.stretches(sep.edge, sep.index)
                    readonly property var span: view.separatorSpan(sep.edge, sep.index)
                    // a separator at 0 px stays big enough to pick
                    readonly property var rect: view.box(sep.edge, sep.span.pos - Math.max(0, 8 - sep.span.len) / 2, Math.max(8, sep.span.len), 28)
                    x: sep.rect.x; y: sep.rect.y; width: sep.rect.w; height: sep.rect.h
                    color: view.selected.key === sep.key ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.35) : Qt.rgba(1, 1, 1, sep.fills ? 0.04 : 0.1)
                    border.width: view.selected.key === sep.key ? 2 : 1
                    border.color: view.selected.key === sep.key ? Theme.accent : Theme.hair
                    Label {
                        anchors.centerIn: parent
                        visible: sep.span.len > 40
                        rotation: Layout.vertical(sep.edge) ? -90 : 0
                        text: sep.fills ? "fills" : Math.round(view.layout[sep.edge].separators[sep.index]) + " px"
                        color: Theme.dim
                    }
                    TapHandler { onTapped: view.selKey = sep.key }
                    DragHandler {
                        target: null
                        enabled: !sep.fills
                        property var start: null
                        onActiveChanged: { view.selKey = sep.key; start = active ? view.layout : null; }
                        onTranslationChanged: if (start) view.apply(Layout.resize(start, sep.edge, sep.index,
                            Math.round(Layout.vertical(sep.edge) ? translation.y : translation.x), view.fit))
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
                    const s = view.selected;
                    if (!s) return "";
                    if (s.kind === "separator") return "Separator on the " + s.edge + " edge" + (view.stretches(s.edge, s.k) ? ": fills what is left (anchor " + view.layout[s.edge].anchor + ")" : "");
                    return view.svc.drawer(s.id).label + (s.edge ? " on the " + s.edge + " edge, anchor " + view.layout[s.edge].anchor + view.heldNote(s) : ": off");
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
            readonly property string drawerId: block.modelData.drawerId
            readonly property string key: "d:" + block.drawerId
            readonly property string edge: Layout.edgeOf(view.layout, block.drawerId)
            readonly property var rect: {
                if (block.edge === "") {
                    const i = view.offIds.indexOf(block.drawerId);
                    return { x: card.x + 20 + i * 132, y: card.y + card.height - 52, w: 120, h: 36 };
                }
                const s = view.segs[block.edge][block.drawerId];
                return view.box(block.edge, s.pos, s.len, Layout.BLOCK_DEPTH);
            }
            x: block.rect.x; y: block.rect.y; width: block.rect.w; height: block.rect.h
            radius: 6
            color: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, view.selected.key === block.key ? 0.9 : 0.55)
            border.width: view.selected.key === block.key ? 2 : 0
            border.color: Theme.bright
            Label {
                anchors.centerIn: parent
                rotation: block.edge !== "" && Layout.vertical(block.edge) ? -90 : 0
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
                    const from = start ? Layout.edgeOf(start, block.drawerId) : "";
                    const to = Layout.dropEdge(centroid.scenePosition.x, centroid.scenePosition.y, view.width, view.height, from);
                    if (start && to !== from) view.apply(Layout.send(start, block.drawerId, to, view.fit));
                    start = null;
                }
                onTranslationChanged: {
                    const e = start ? Layout.edgeOf(start, block.drawerId) : "";
                    if (e) view.apply(Layout.move(start, block.drawerId, Math.round(Layout.vertical(e) ? translation.y : translation.x), view.fit));
                }
            }
        }
    }
}
