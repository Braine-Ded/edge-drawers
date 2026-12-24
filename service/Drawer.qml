pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Wayland
import Ryoku.PluginKit.Singletons
import "layout.js" as Layout

// One drawer on one screen, on any of the four edges. Its place along the
// edge is the segment the edge layout gives it (layout.js); it slides in from
// the edge. Input reaches it only through its hot zone and, while open, its
// own rectangle (plus the gap to the edge), so the rest of the screen stays
// clickable. The window keeps out of space Ryoku's bar and dock reserve,
// but reaches over a thin rim to the edge of the screen (`rim`).
//
// The content is the drawer's `body` component, a DrawerBody.
PanelWindow {
    id: win

    required property var modelData
    required property var ctl
    required property var svc

    readonly property var cfg: win.ctl.cfg
    screen: modelData
    readonly property string screenName: win.modelData ? win.modelData.name : ""
    readonly property bool shown: win.ctl.isOpen && win.ctl.openScreen === win.screenName
    readonly property real pad: 14

    // set, not bound, so a drawer rebuilt while open appears in place
    property real reveal: 0
    property bool animate: false
    Behavior on reveal { enabled: win.animate; NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }
    Component.onCompleted: {
        win.reveal = win.shown ? 1 : 0;
        win.animate = true;
        if (win.shown) rebuiltTimer.start();
    }

    // ── which edge ──
    readonly property string edge: win.ctl.edge
    readonly property bool vertical: Layout.vertical(win.edge)

    anchors { top: win.edge !== "bottom"; bottom: win.edge !== "top"; left: win.edge !== "right"; right: win.edge !== "left" }
    // reach over the frame's thin rim, to the very edge of the screen
    readonly property real rim: win.svc.rimOn(win.modelData, win.edge)
    margins {
        top: win.edge === "top" ? -win.rim : 0
        bottom: win.edge === "bottom" ? -win.rim : 0
        left: win.edge === "left" ? -win.rim : 0
        right: win.edge === "right" ? -win.rim : 0
    }
    implicitWidth: win.vertical ? win.room : 1
    implicitHeight: win.vertical ? 1 : win.room
    exclusionMode: ExclusionMode.Normal
    exclusiveZone: 0
    color: "transparent"
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.namespace: "edge-drawers-" + win.ctl.drawerId
    WlrLayershell.keyboardFocus: !win.shown ? WlrKeyboardFocus.None
        : (win.ctl.mode === "key" ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.OnDemand)

    mask: Region {
        item: trigger
        Region { item: hold }
    }

    // The frame's window can open after this one, on a new monitor say. It then
    // lies above and takes the rim's pixels, so this one is opened again.
    readonly property int frameOpened: win.svc.frameOpened
    property bool below: false
    onFrameOpenedChanged: { win.below = true; win.raise(); }
    onRimChanged: win.raise()
    onRevealChanged: win.raise()
    function raise() {
        if (!win.below || win.rim === 0 || win.shown || win.reveal > 0) return;
        win.below = false;
        win.visible = false;
        Qt.callLater(() => win.visible = true);
    }

    // ── geometry ──
    // heights go to the layout; every screen's copy reports the same numbers
    readonly property real liveH: body.item ? body.item.implicitHeight + 2 * win.pad : 120
    readonly property real restH: body.item ? body.item.restHeight + 2 * win.pad : 120
    readonly property real maxH: body.item ? body.item.maxHeight + 2 * win.pad : 120
    // reported after the change settles: the layout reads them back
    function report() { win.ctl.restH = win.restH; }
    onRestHChanged: Qt.callLater(win.report)
    // the panel's size across the edge, and the window's
    readonly property real depth: win.vertical ? win.cfg.width : win.liveH
    readonly property real room: (win.vertical ? win.cfg.width : Math.max(win.liveH, win.maxH)) + win.cfg.gap + win.rim + 24
    readonly property real length: win.vertical ? win.height : win.width
    onLengthChanged: win.svc.askReserved()
    readonly property var seg: {
        const s = win.svc.segmentsOn(win.edge, win.length)[win.ctl.drawerId];
        return s ? s : { pos: 0, len: win.ctl.length(win.edge) };
    }
    // the panel fills its segment; on a side edge a taller page (settings)
    // grows away from the anchor, over its neighbour, only while open
    readonly property var panelSpan: {
        const len = Math.min(win.seg.len + (win.vertical ? Math.max(0, win.liveH - win.restH) : 0), win.length);
        const pos = win.seg.pos + (win.seg.len - len) * Layout.anchorShare(win.ctl.anchor);
        return { pos: Math.max(0, Math.min(pos, win.length - len)), len: len };
    }
    function box(pos, len, from, size) { return Layout.box(win.edge, pos, len, from, size, win.width, win.height); }

    // ── edge strip ──
    // the visible handle (Strip.qml); while it is on, it is also the whole trigger zone
    readonly property bool strip: win.cfg.strip
    readonly property bool clickOnly: win.strip && win.cfg.stripClick
    // "as long as the drawer": its segment, so strip and drawer line up
    readonly property var stripSpan: Layout.span(win.seg, win.ctl.anchor,
        win.cfg.stripMatch ? win.seg.len : Math.max(stripView.least, win.cfg.stripLength))
    // without a strip, the hot zone is the drawer's segment, or the whole
    // edge when the drawer has the edge to itself and asks for it
    readonly property bool wholeEdge: win.ctl.count === 1 && win.cfg.hoverLength === "edge"
    readonly property var zone: win.strip ? win.stripSpan : win.wholeEdge ? { pos: 0, len: win.length } : win.seg

    // ── open / close ──
    // every part of the input mask counts as inside: a spot that takes the
    // pointer but doesn't count would close the drawer and reopen it in a loop
    readonly property bool pointerIn: panelHover.hovered || trigHover.hovered || holdHover.hovered
    onPointerInChanged: {
        if (win.pointerIn) closeTimer.stop();
        else if (win.shown && win.ctl.mode === "hover" && win.cfg.closeOnLeave) closeTimer.restart();
    }
    // A click inside keeps a drawer opened by hover until a click elsewhere,
    // as one opened by a key is from the start. Not before the press that began
    // it is over.
    readonly property bool leaving: win.shown && (win.ctl.mode === "key" || (win.ctl.mode === "used" && !press.active))
    readonly property alias away: away
    ClickAway {
        id: away
        drawer: win
        area: hold
        visible: win.leaving
        onClicked: win.ctl.close()
    }
    onShownChanged: {
        win.reveal = win.shown ? 1 : 0;
        if (win.shown && win.ctl.mode === "key") focusTimer.restart();
        if (!win.shown) closeTimer.stop();
    }
    Timer {
        id: openTimer
        interval: Math.max(0, win.cfg.openDelay)
        onTriggered: if (trigHover.hovered && !win.clickOnly) win.ctl.open(win.screenName, "hover")
    }
    Timer {
        id: closeTimer
        interval: Math.max(0, win.cfg.closeDelay)
        onTriggered: {
            if (!win.pointerIn && win.ctl.mode === "hover" && !(body.item && body.item.busy))
                win.ctl.close();
        }
    }
    // Rebuilt while open: if the pointer has left meanwhile, this window never
    // sees it leave. One still inside is reported well within this time.
    Timer {
        id: rebuiltTimer
        interval: 600
        onTriggered: if (!win.pointerIn && win.cfg.closeOnLeave) closeTimer.restart()
    }
    Timer { id: focusTimer; interval: 80; onTriggered: if (body.item) body.item.focusInput() }

    // edge hot zone; keeps its size while open, so a pointer resting on it
    // neither loses the drawer nor triggers it again
    Item {
        id: trigger
        readonly property var r: win.box(win.zone.pos, win.zone.len, 0, win.rim + (win.strip ? stripView.depth : Math.max(1, win.cfg.hoverThickness)))
        x: trigger.r.x; y: trigger.r.y; width: trigger.r.w; height: trigger.r.h
        HoverHandler {
            id: trigHover
            cursorShape: win.clickOnly && !win.shown ? Qt.PointingHandCursor : Qt.ArrowCursor
            onHoveredChanged: hovered && !win.clickOnly ? openTimer.restart() : openTimer.stop()
        }
        TapHandler {
            enabled: win.strip && !win.shown
            onTapped: win.ctl.open(win.screenName, "hover")
        }
        Strip {
            id: stripView
            // past the rim, on the screen side of it
            readonly property var r: Layout.box(win.edge, 0, win.zone.len, win.rim, stripView.depth, trigger.width, trigger.height)
            x: stripView.r.x; y: stripView.r.y; width: stripView.r.w; height: stripView.r.h
            visible: win.strip && win.reveal < 0.999
            fade: 1 - win.reveal
            style: win.cfg.stripStyle
            edge: win.edge
            label: win.ctl.label
            showLabel: win.cfg.stripLabel
            face: win.ctl.face
            thickness: win.cfg.stripThickness
            radius: win.cfg.radius
            hovered: trigHover.hovered
            restOpacity: win.cfg.stripOpacity / 100
        }
    }

    // input area while open: the panel out to the screen edge
    Item {
        id: hold
        readonly property var r: win.box(win.panelSpan.pos, win.panelSpan.len, 0, win.rim + win.cfg.gap + win.depth)
        x: hold.r.x; y: hold.r.y
        width: win.shown ? hold.r.w : 0
        height: win.shown ? hold.r.h : 0
        HoverHandler { id: holdHover }
    }

    Rectangle {
        id: panel
        // slides in from off the screen edge
        readonly property real hidden: -win.depth - 4
        readonly property var r: win.box(win.panelSpan.pos, win.panelSpan.len, panel.hidden + (win.rim + win.cfg.gap - panel.hidden) * win.reveal, win.depth)
        x: panel.r.x; y: panel.r.y; width: panel.r.w; height: panel.r.h
        visible: win.reveal > 0.001
        clip: true
        radius: win.cfg.radius
        color: Qt.rgba(Theme.cardTop.r, Theme.cardTop.g, Theme.cardTop.b, win.cfg.opacity / 100)
        border.width: 1
        border.color: win.cfg.accentBorder ? Theme.accent : Theme.hair

        HoverHandler { id: panelHover }
        FocusScope {
            anchors.fill: parent
            anchors.margins: win.pad
            focus: true
            Keys.onEscapePressed: win.ctl.close()
            // a body squeezed by a full edge scrolls
            Flickable {
                id: scroller
                anchors.fill: parent
                contentHeight: body.height
                interactive: body.height > scroller.height
                boundsBehavior: Flickable.StopAtBounds
                clip: true
            Loader {
                id: body
                width: scroller.width
                height: Math.max(scroller.height, body.item ? body.item.implicitHeight : 0)
                focus: true
                sourceComponent: win.ctl.body
                onLoaded: body.item.live = Qt.binding(() => win.shown)
            }
            }
        }
        // A press anywhere inside keeps a hover-opened drawer open. In front of
        // the content, which keeps presses to itself; this lets them through.
        Item {
            anchors.fill: parent
            PointHandler {
                id: press
                acceptedButtons: Qt.AllButtons
                onActiveChanged: if (active && win.cfg.pinOnClick && win.ctl.mode === "hover") win.ctl.mode = "used"
            }
        }
    }
}
