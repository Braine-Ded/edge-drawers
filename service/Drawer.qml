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
// clickable. The window keeps out of space Ryoku's bar and dock reserve.
//
// The content is the drawer's `body` component. A body is an Item that takes
// `live` (the drawer is showing), and offers `busy` (don't close on leave),
// `focusInput()`, `implicitHeight` (now), `restHeight` (its list page, what
// the layout uses, so opening settings moves no other drawer) and `maxHeight`.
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
    Component.onCompleted: { win.reveal = win.shown ? 1 : 0; win.animate = true; }

    // ── which edge ──
    readonly property string edge: win.ctl.edge
    // stacked on the left and right edges, side by side on the top and bottom
    readonly property bool vertical: win.edge === "left" || win.edge === "right"
    // the screen edge is at the far end of its axis (right, bottom)
    readonly property bool far: win.edge === "right" || win.edge === "bottom"

    anchors { top: win.edge !== "bottom"; bottom: win.edge !== "top"; left: win.edge !== "right"; right: win.edge !== "left" }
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

    // ── geometry ──
    // heights go to the layout; every screen's copy reports the same numbers
    readonly property real liveH: body.item ? body.item.implicitHeight + 2 * win.pad : 120
    readonly property real restH: body.item ? body.item.restHeight + 2 * win.pad : 120
    readonly property real maxH: body.item ? body.item.maxHeight + 2 * win.pad : 120
    // reported after the change settles: the layout reads them back
    function report() { win.ctl.restH = win.restH; win.ctl.maxH = win.maxH; }
    onRestHChanged: Qt.callLater(win.report)
    onMaxHChanged: Qt.callLater(win.report)
    // the panel's size across the edge, and the window's
    readonly property real depth: win.vertical ? win.cfg.width : win.liveH
    readonly property real room: (win.vertical ? win.cfg.width : Math.max(win.liveH, win.maxH)) + win.cfg.gap + 24
    readonly property real length: win.vertical ? win.height : win.width
    readonly property var seg: {
        const s = win.svc.segments(win.edge, win.length)[win.ctl.drawerId];
        return s ? s : { pos: 0, len: win.ctl.length(win.edge) };
    }
    // the panel fills its segment; on a side edge a taller page (settings)
    // grows away from the anchor, over its neighbour, only while open
    readonly property var panelSpan: {
        const len = Math.min(win.seg.len + (win.vertical ? Math.max(0, win.liveH - win.restH) : 0), win.length);
        const k = win.ctl.anchor === "start" ? 0 : win.ctl.anchor === "center" ? 0.5 : 1;
        const pos = win.seg.pos + (win.seg.len - len) * k;
        return { pos: Math.max(0, Math.min(pos, win.length - len)), len: len };
    }
    // a box `len` long at `pos` along the edge, `size` deep at `from` px
    // off the screen edge
    function box(pos, len, from, size) {
        const at = win.far ? (win.vertical ? win.width : win.height) - from - size : from;
        return win.vertical ? { x: at, y: pos, w: size, h: len } : { x: pos, y: at, w: len, h: size };
    }

    // ── edge strip ──
    // the visible handle; while it is on, it is also the whole trigger zone
    readonly property bool strip: win.cfg.strip
    readonly property bool clickOnly: win.strip && win.cfg.stripClick
    readonly property real stripW: win.cfg.stripLabel ? Math.max(18, win.cfg.stripThickness) : win.cfg.stripThickness
    // "as long as the drawer": its segment, so strip and drawer line up
    readonly property var stripSpan: Layout.span(win.seg, win.ctl.anchor,
        win.cfg.stripMatch ? win.seg.len : win.cfg.stripLabel ? Math.max(56, win.cfg.stripLength) : win.cfg.stripLength)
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
    Timer { id: focusTimer; interval: 80; onTriggered: if (body.item) body.item.focusInput() }

    // edge hot zone; keeps its size while open, so a pointer resting on it
    // neither loses the drawer nor triggers it again
    Item {
        id: trigger
        readonly property var r: win.box(win.zone.pos, win.zone.len, 0, win.strip ? win.stripW : Math.max(1, win.cfg.hoverThickness))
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
        Rectangle {
            anchors.fill: parent
            visible: win.strip && win.reveal < 0.999
            opacity: (1 - win.reveal) * (trigHover.hovered ? 1 : win.cfg.stripOpacity / 100)
            Behavior on opacity { enabled: win.reveal === 0; NumberAnimation { duration: 120 } }
            // rounded on the side facing into the screen
            readonly property real r: Math.min(win.cfg.radius, win.stripW)
            topLeftRadius: win.edge === "right" || win.edge === "bottom" ? r : 0
            topRightRadius: win.edge === "left" || win.edge === "bottom" ? r : 0
            bottomLeftRadius: win.edge === "right" || win.edge === "top" ? r : 0
            bottomRightRadius: win.edge === "left" || win.edge === "top" ? r : 0
            color: Theme.accent
            Text {
                anchors.centerIn: parent
                visible: win.cfg.stripLabel
                rotation: win.vertical ? -90 : 0
                text: win.ctl.label
                color: Theme.cardTop
                font.family: Theme.font
                font.pixelSize: 11
                font.weight: Font.Bold
                font.letterSpacing: 1
            }
        }
    }

    // input area while open: the panel out to the screen edge
    Item {
        id: hold
        readonly property var r: win.box(win.panelSpan.pos, win.panelSpan.len, 0, win.cfg.gap + win.depth)
        x: hold.r.x; y: hold.r.y
        width: win.shown ? hold.r.w : 0
        height: win.shown ? hold.r.h : 0
        HoverHandler { id: holdHover }
    }

    Rectangle {
        id: panel
        // slides in from off the screen edge
        readonly property real hidden: -win.depth - 4
        readonly property var r: win.box(win.panelSpan.pos, win.panelSpan.len, panel.hidden + (win.cfg.gap - panel.hidden) * win.reveal, win.depth)
        x: panel.r.x; y: panel.r.y; width: panel.r.w; height: panel.r.h
        visible: win.reveal > 0.001
        clip: true
        radius: win.cfg.radius
        color: Qt.rgba(Theme.cardTop.r, Theme.cardTop.g, Theme.cardTop.b, win.cfg.opacity / 100)
        border.width: 1
        border.color: win.cfg.accentBorder ? Theme.accent : Theme.hair

        HoverHandler { id: panelHover }
        // a press anywhere inside keeps a hover-opened drawer open
        PointHandler {
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            onActiveChanged: if (active && win.cfg.pinOnClick && win.ctl.mode === "hover") win.ctl.mode = "pinned"
        }

        FocusScope {
            anchors.fill: parent
            anchors.margins: win.pad
            focus: true
            Keys.onEscapePressed: win.ctl.close()
            Loader {
                id: body
                anchors.fill: parent
                focus: true
                sourceComponent: win.ctl.body
                onLoaded: body.item.live = Qt.binding(() => win.shown)
            }
        }
    }
}
