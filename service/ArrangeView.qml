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
        // the drawers as `segs` has them: while the layout changes, bindings
        // can run before `segs` has caught up with it
        const s = view.segs[edge], items = Object.keys(s);
        if (k > items.length) return { pos: 0, len: 0 };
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

    // ── dragging a drawer ──
    // Along its edge with the left button, to any edge or off with the right
    // one. Every step starts from the layout the drag began with, so going
    // back undoes it.
    property var drag: null      // { id, start, grab } while one is dragged
    property point pointer       // where it is held now
    function beginDrag(id, press) {
        const e = Layout.edgeOf(view.layout, id);
        view.selKey = "d:" + id;
        view.pointer = press;
        let grab = 0.5;
        if (e) { const s = view.segs[e][id]; grab = (view.along(e, press) - s.pos) / s.len; }
        view.drag = { id: id, start: view.layout, grab: Math.max(0, Math.min(1, grab)) };
    }
    function dragTo(p, anyEdge) {
        if (!view.drag) return;
        view.pointer = p;
        const id = view.drag.id;
        let to = Layout.edgeOf(view.drag.start, id);
        // one that is off has no edge to slide along: either button takes it out
        if (anyEdge || !to) to = view.overCard(p) ? "" : Layout.nearestEdge(p.x, p.y, view.width, view.height, Layout.edgeOf(view.layout, id));
        view.apply(to ? Layout.place(view.drag.start, id, to, view.along(to, p), view.drag.grab, view.fit)
                      : Layout.send(view.drag.start, id, "", view.fit));
    }
    function along(edge, p) { return Layout.vertical(edge) ? p.y : p.x; }
    function overCard(p) { return p.x >= card.x && p.x < card.x + card.width && p.y >= card.y && p.y < card.y + card.height; }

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
                        text: sep.fills ? "fills" : Math.round(view.layout[sep.edge].separators[sep.index] || 0) + " px"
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
            Label { width: parent.width; wrapMode: Text.WordWrap; color: Theme.dim; text: "Mouse: drag a drawer along its edge, past others to reorder. Drag it with the right button to another edge, or here to turn it off. Drag a separator to resize it." }
        }
        Item { id: tray; anchors.bottom: parent.bottom; width: parent.width; height: view.offIds.length > 0 ? 64 : 0 }
    }

    // where a drawer that is off lies in the tray, or under the pointer
    function trayRect(id) {
        if (view.drag && view.drag.id === id) return { x: view.pointer.x - 60, y: view.pointer.y - 18, w: 120, h: 36 };
        return { x: card.x + 20 + view.offIds.indexOf(id) * 132, y: card.y + card.height - 52, w: 120, h: 36 };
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
            readonly property string edge: Layout.EDGES.find(e => block.drawerId in view.segs[e]) || ""
            readonly property bool dragged: view.drag !== null && view.drag.id === block.drawerId
            readonly property var rect: {
                if (block.edge === "") return view.trayRect(block.drawerId);
                const s = view.segs[block.edge][block.drawerId];
                return view.box(block.edge, s.pos, s.len, 56);
            }
            z: block.dragged ? 2 : 0
            // the others slide out of the way; the dragged one keeps up
            Behavior on x { enabled: view.drag !== null && !block.dragged; NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
            Behavior on y { enabled: view.drag !== null && !block.dragged; NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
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
            component Drag: DragHandler {
                target: null
                dragThreshold: 4
                readonly property bool anyEdge: acceptedButtons === Qt.RightButton
                onActiveChanged: {
                    if (!active) { view.drag = null; return; }
                    view.beginDrag(block.drawerId, centroid.scenePressPosition);
                    view.dragTo(centroid.scenePosition, anyEdge);
                }
                onCentroidChanged: if (active) view.dragTo(centroid.scenePosition, anyEdge)
            }
            Drag { acceptedButtons: Qt.LeftButton }
            Drag { acceptedButtons: Qt.RightButton }
        }
    }
}
