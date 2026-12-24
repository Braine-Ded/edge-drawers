pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Wayland
import Ryoku.PluginKit.Singletons
import "layout.js" as Layout
import "drag.js" as Drag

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

    // ── strips ──
    // a drawer's strip within its segment, or null without one to show
    function stripOf(d, edge) {
        const seg = edge === "" ? null : view.segs[edge][d.drawerId];
        if (!seg || !d.cfg.strip) return null;
        const s = Layout.span(seg, d.anchor, Layout.stripLength(d.cfg, d.stripLeast, seg.len));
        return { pos: s.pos - seg.pos, len: s.len, seg: seg.len };
    }
    // its length now, and changing it
    function growStrip(id, by) {
        const d = view.svc.drawer(id), s = view.stripOf(d, Layout.edgeOf(view.layout, id));
        if (s) d.sizeStrip(s.len + by, s.seg);
    }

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

    // ── dragging a drawer (drag.js) ──
    property var drag: null      // while there is one
    property point pointer       // where
    // how the dragged one is drawn: it turns, and comes off or clicks on, smoothly,
    // but never lags behind the pointer
    component Turn: NumberAnimation { duration: 200; easing.type: Easing.OutCubic }
    QtObject {
        id: hand
        property bool smooth: false
        property real w; property real h
        property real gx; property real gy
        property real loose          // 0 on its edge .. 1 in the hand
        Behavior on w { enabled: hand.smooth; Turn {} }
        Behavior on h { enabled: hand.smooth; Turn {} }
        Behavior on gx { enabled: hand.smooth; Turn {} }
        Behavior on gy { enabled: hand.smooth; Turn {} }
        Behavior on loose { enabled: hand.smooth; Turn { duration: 120 } }
        function take(d) {
            const size = Drag.size(d), grip = Drag.grip(d);
            hand.w = size.w; hand.h = size.h;
            hand.gx = grip.x; hand.gy = grip.y;
            hand.loose = d.on ? 0 : 1;
        }
    }
    // (once let go, where it was: bindings may still ask while they catch up)
    readonly property var dragRect: {
        if (!view.drag) return settle.from;
        const p = Drag.corner(view.drag, view.pointer.x, view.pointer.y, hand.w, hand.h, hand.gx, hand.gy, hand.loose);
        return { x: p.x, y: p.y, width: hand.w, height: hand.h };
    }
    function beginDrag(id, press, box, inHand) {
        view.selKey = "d:" + id;
        // caught on its way from the last drag, it stays where it is
        const caught = settle.id === id && settle.away > 0.02;
        settle.finish();
        view.pointer = press;
        const d = Drag.begin(view.layout, id, press.x, press.y, box, view.width, view.height, view.fit, inHand, caught);
        hand.smooth = false;
        hand.take(d);
        if (caught) { hand.w = box.width; hand.h = box.height; }
        hand.smooth = true;
        view.drag = d;
    }
    function dragTo(p) {
        if (!view.drag) return;
        const d = Drag.move(view.drag, p.x, p.y, view.overCard(p), view.fit);
        // from one edge straight onto the next, as in a corner
        if (d.on && view.drag.on && d.on !== view.drag.on) { hand.smooth = false; hand.loose = 1; hand.smooth = true; }
        view.pointer = p;
        hand.take(d);
        view.drag = d;
        view.apply(d.layout);
    }
    // let go: it glides from the hand to its place
    function endDrag() {
        if (!view.drag) return;
        settle.id = view.drag.id;
        settle.from = view.dragRect;
        settle.away = 1;
        const to = landing.r || view.trayRect(settle.id);
        // longer for a longer way, so it is seen to go there
        glide.duration = Math.min(400, 220 + 0.2 * Math.hypot(to.x - settle.from.x, to.y - settle.from.y));
        view.drag = null;
        glide.restart();
    }
    function cancelDrag() {
        if (!view.drag) return;
        view.apply(view.drag.start);
        view.endDrag();
    }
    QtObject {
        id: settle
        property string id: ""
        property var from: ({ x: 0, y: 0, width: 0, height: 0 })
        property real away: 0        // of the way, 1 .. 0
        function finish() { glide.stop(); settle.away = 0; settle.id = ""; }
    }
    NumberAnimation {
        id: glide
        target: settle; property: "away"
        from: 1; to: 0
        easing.type: Easing.OutCubic
        onFinished: settle.id = ""
    }
    // the others slide while one is dragged or landing
    readonly property bool moving: view.drag !== null || settle.id !== ""
    component Slide: NumberAnimation {
        duration: 200
        easing.type: Easing.BezierSpline
        easing.bezierCurve: [0.2, 0, 0, 1, 1, 1]
    }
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
        if (view.drag) { if (k === Qt.Key_Escape) view.cancelDrag(); }
        else if (k === Qt.Key_Escape || k === Qt.Key_Return || k === Qt.Key_Enter) view.svc.endArrange();
        else if (k === Qt.Key_Tab) view.step(1);
        else if (k === Qt.Key_Backtab) view.step(-1);
        else if (arrow && alt && s.kind === "drawer") view.apply(Layout.send(view.layout, s.id, view.arrowEdge[k], view.fit));
        else if (along && s.kind === "drawer") view.apply(shift ? Layout.swap(view.layout, s.id, sign) : Layout.move(view.layout, s.id, sign * px, view.fit));
        else if (along && s.kind === "separator") view.apply(Layout.resize(view.layout, s.edge, s.k, sign * px, view.fit));
        else if ((k === Qt.Key_Plus || k === Qt.Key_Equal || k === Qt.Key_Minus) && s.kind === "separator")
            view.apply(Layout.resize(view.layout, s.edge, s.k, (k === Qt.Key_Minus ? -1 : 1) * px, view.fit));
        else if ((k === Qt.Key_Plus || k === Qt.Key_Equal || k === Qt.Key_Minus) && s.kind === "drawer")
            view.growStrip(s.id, (k === Qt.Key_Minus ? -1 : 1) * px);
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
                    // in the way while a drawer is dragged
                    opacity: view.moving ? 0 : 1
                    Behavior on opacity { NumberAnimation { duration: 120 } }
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
        readonly property bool wanted: view.drag !== null && view.drag.target === ""
        border.width: card.wanted ? 2 : 1
        border.color: card.wanted ? Theme.accent : Theme.hair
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
                    const d = view.svc.drawer(s.id), strip = view.stripOf(d, s.edge);
                    return d.label + (s.edge ? " on the " + s.edge + " edge, anchor " + view.layout[s.edge].anchor + view.heldNote(s) : ": off")
                        + (strip ? "; strip " + (d.cfg.stripMatch ? "as long as the drawer" : Math.round(strip.len) + " px") : "");
                }
            }
            Item { width: 1; height: 4 }
            Label { width: parent.width; wrapMode: Text.WordWrap; text: "Tab  next      Arrows along the edge  move a drawer or resize a separator (Ctrl: 1 px)" }
            Label { width: parent.width; wrapMode: Text.WordWrap; text: "Shift+Arrow  swap with a neighbour      Alt+Arrow  send to that edge" }
            Label { width: parent.width; wrapMode: Text.WordWrap; text: "A  anchor: start, center, end      X or Delete  turn off      + / -  the strip's length      Enter or Esc  done" }
            Label { width: parent.width; wrapMode: Text.WordWrap; color: Theme.dim; text: "Mouse: drag a drawer along its edge, or pull it off and drop it anywhere: it goes to the closest edge, or off if dropped here. Esc puts it back. Drag a separator, or the end of a strip, to resize it." }
        }
        Item { id: tray; anchors.bottom: parent.bottom; width: parent.width; height: view.offIds.length > 0 ? 64 : 0 }
    }

    // where a drawer that is off lies in the tray
    function trayRect(id) {
        return { x: card.x + 20 + view.offIds.indexOf(id) * 132, y: card.y + card.height - 52, w: Drag.CHIP.w, h: Drag.CHIP.h };
    }

    // where the dragged drawer lands
    Rectangle {
        id: landing
        objectName: "landing"
        readonly property var r: {
            if (!view.drag || view.drag.target === "") return null;
            const s = view.segs[view.drag.target][view.drag.id];
            return s ? view.box(view.drag.target, s.pos, s.len, Drag.DEPTH) : null;
        }
        // not under the drawer itself
        visible: landing.r !== null && (view.drag.on === ""
            || Math.abs(landing.r.x - view.dragRect.x) > 2 || Math.abs(landing.r.y - view.dragRect.y) > 2)
        x: landing.r ? landing.r.x : 0; y: landing.r ? landing.r.y : 0
        width: landing.r ? landing.r.w : 0; height: landing.r ? landing.r.h : 0
        radius: 6
        color: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.15)
        border.width: 2
        border.color: Theme.accent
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
            objectName: "drawer:" + block.drawerId
            // its place, and the way there while others are dragged past it
            readonly property var rect: {
                const s = block.edge === "" ? null : view.segs[block.edge][block.drawerId];
                return s ? view.box(block.edge, s.pos, s.len, Drag.DEPTH) : view.trayRect(block.drawerId);
            }
            property real px: block.rect.x
            property real py: block.rect.y
            readonly property bool slides: view.moving && !block.dragged && settle.id !== block.drawerId
            Behavior on px { enabled: block.slides; Slide {} }
            Behavior on py { enabled: block.slides; Slide {} }
            // from the hand to its place
            readonly property real away: settle.id === block.drawerId ? settle.away : 0
            function between(to, from) { return block.away > 0 ? to + (settle.from[from] - to) * block.away : to; }
            x: block.dragged ? view.dragRect.x : block.between(block.px, "x")
            y: block.dragged ? view.dragRect.y : block.between(block.py, "y")
            width: block.dragged ? view.dragRect.width : block.between(block.rect.w, "width")
            height: block.dragged ? view.dragRect.height : block.between(block.rect.h, "height")
            z: block.dragged ? 3 : block.away > 0 ? 2 : 0
            scale: block.dragged ? 1.02 : 1
            Behavior on scale { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
            opacity: block.dragged ? 0.9 : 1
            // a soft shadow while it is up
            Repeater {
                model: block.dragged ? 4 : 0
                Rectangle {
                    required property int index
                    z: -1
                    anchors.fill: parent
                    anchors.margins: -3 * (index + 1)
                    anchors.topMargin: -3 * index
                    radius: 6 + 3 * (index + 1)
                    color: Qt.rgba(0, 0, 0, 0.09)
                }
            }
            radius: 6
            // the strip is the brighter part; in the hand it is one piece
            readonly property var strip: view.moving ? null : view.stripOf(block.modelData, block.edge)
            readonly property bool whole: block.strip === null || block.strip.len >= block.strip.seg - 0.5
            readonly property color tint: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, view.selected.key === block.key ? 0.9 : 0.55)
            color: block.whole ? block.tint : Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.2)
            border.width: view.selected.key === block.key ? 2 : 0
            border.color: Theme.bright
            Rectangle {
                id: stripBox
                objectName: "strip"
                readonly property var r: block.whole ? { x: 0, y: 0, w: block.width, h: block.height }
                    : Layout.box(block.edge, block.strip.pos, block.strip.len, 0, Drag.DEPTH, block.width, block.height)
                x: stripBox.r.x; y: stripBox.r.y; width: stripBox.r.w; height: stripBox.r.h
                radius: 6
                color: block.whole ? "transparent" : block.tint
            }
            Label {
                anchors.centerIn: stripBox
                readonly property string side: block.dragged ? view.drag.shape : block.edge
                rotation: side !== "" && Layout.vertical(side) ? -90 : 0
                Behavior on rotation { enabled: view.moving; Turn {} }
                text: block.modelData.label
                color: Theme.cardTop
                font.weight: Font.Bold
            }
            // not a DragHandler: that lets go when a second button is pressed
            MouseArea {
                anchors.fill: parent
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                preventStealing: true
                cursorShape: view.drag ? Qt.ClosedHandCursor : Qt.OpenHandCursor
                property point from
                property int button: Qt.NoButton    // the one that began it, and ends it
                property bool dragging: false
                onPressed: mouse => {
                    if (button !== Qt.NoButton) return;
                    button = mouse.button;
                    from = mapToItem(null, mouse.x, mouse.y);
                    view.selKey = block.key;
                }
                onPositionChanged: mouse => {
                    if (button === Qt.NoButton) return;
                    const p = mapToItem(null, mouse.x, mouse.y);
                    if (!dragging) {
                        if (Math.hypot(p.x - from.x, p.y - from.y) < 4) return;
                        dragging = true;
                        // the right one takes it off its edge at once
                        view.beginDrag(block.drawerId, from, { x: block.x, y: block.y, width: block.width, height: block.height }, button === Qt.RightButton);
                    }
                    view.dragTo(p);
                }
                onReleased: mouse => {
                    if (mouse.button !== button) return;
                    if (dragging) view.endDrag();
                    button = Qt.NoButton;
                    dragging = false;
                }
                onCanceled: {
                    if (dragging) view.cancelDrag();
                    button = Qt.NoButton;
                    dragging = false;
                }
            }
            // the ends of the strip that are free: all but the one at the anchor
            Repeater {
                model: 2
                delegate: MouseArea {
                    id: end
                    required property int index
                    readonly property int side: end.index === 0 ? -1 : 1
                    objectName: end.index === 0 ? "strip-start" : "strip-end"
                    visible: block.strip !== null && block.modelData.anchor !== (end.index === 0 ? "start" : "end")
                    readonly property bool upright: Layout.vertical(block.edge)
                    readonly property var r: Layout.box(block.edge, end.side < 0 ? 0 : (end.upright ? stripBox.height : stripBox.width) - 12, 12, 0, Drag.DEPTH, stripBox.width, stripBox.height)
                    x: stripBox.x + end.r.x; y: stripBox.y + end.r.y; width: end.r.w; height: end.r.h
                    preventStealing: true
                    cursorShape: end.upright ? Qt.SizeVerCursor : Qt.SizeHorCursor
                    property var from: null     // where it was taken, and the strip then
                    function along(mouse) { const p = end.mapToItem(null, mouse.x, mouse.y); return end.upright ? p.y : p.x; }
                    onPressed: mouse => { view.selKey = block.key; end.from = { at: end.along(mouse), len: block.strip.len }; }
                    onPositionChanged: mouse => {
                        if (!end.from) return;
                        // centred, it grows on both sides
                        const by = (end.along(mouse) - end.from.at) * end.side * (block.modelData.anchor === "center" ? 2 : 1);
                        block.modelData.sizeStrip(end.from.len + by, block.strip.seg);
                    }
                    onReleased: end.from = null
                    onCanceled: end.from = null
                    Rectangle {
                        anchors.centerIn: parent
                        width: end.upright ? 20 : 3
                        height: end.upright ? 3 : 20
                        radius: 1.5
                        color: Theme.cardTop
                    }
                }
            }
        }
    }
}
