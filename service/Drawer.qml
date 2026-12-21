pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Wayland
import Ryoku.PluginKit.Singletons
import "layout.js" as Layout

// One drawer on one screen. Its place on the edge is the segment the edge
// layout gives it (layout.js), so drawers sharing an edge never overlap. Input
// reaches it only through its hot zone and, while open, its own rectangle
// (plus the gap to the edge), so the rest of the screen stays clickable.
//
// The content is the drawer's `body` component. A body is an Item that takes
// `live` (the drawer is showing), and offers `busy` (don't close on leave),
// `focusInput()`, `implicitHeight` (now) and `restHeight` (its list page:
// what the edge layout uses, so opening settings moves no other drawer).
PanelWindow {
    id: win

    required property var modelData
    required property var ctl
    required property var svc

    readonly property var cfg: win.ctl.cfg
    screen: modelData
    readonly property string screenName: win.modelData ? win.modelData.name : ""
    readonly property bool right: win.ctl.place.edge !== "left"
    readonly property bool shown: win.ctl.isOpen && win.ctl.openScreen === win.screenName
    readonly property real pad: 14

    // set, not bound, so a drawer rebuilt while open appears in place
    property real reveal: 0
    property bool animate: false
    Behavior on reveal { enabled: win.animate; NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }
    Component.onCompleted: { win.reveal = win.shown ? 1 : 0; win.animate = true; win.ctl.live = win.restH; }

    anchors { top: true; bottom: true; left: !win.right; right: win.right }
    implicitWidth: win.cfg.width + win.cfg.gap + 24
    exclusionMode: ExclusionMode.Ignore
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
    // its height at rest goes to the layout (every screen's copy reports the
    // same number); its span is where the layout puts it, its strip and hover
    // zone fill that span
    readonly property real liveH: body.item ? body.item.implicitHeight + 2 * win.pad : 120
    readonly property real restH: body.item ? body.item.restHeight + 2 * win.pad : 120
    onRestHChanged: win.ctl.live = win.restH
    readonly property bool shared: win.ctl.place.count > 1
    readonly property var seg: {
        const s = win.svc.layoutFor(win.ctl.place.edge, win.height)[win.ctl.drawerId];
        return s ? s : { y: 0, h: win.restH };
    }
    // the panel is its span; a taller page (settings) grows away from the
    // anchor over its neighbour while open, kept on screen
    readonly property var panelSpan: {
        const h = Math.min(Math.max(win.liveH, win.seg.h), win.height - 16);
        const a = win.ctl.place.anchor;
        const y = a === "top" ? win.seg.y : a === "center" ? win.seg.y + (win.seg.h - h) / 2 : win.seg.y + win.seg.h - h;
        return { y: Math.max(8, Math.min(y, win.height - 8 - h)), h: h };
    }
    readonly property real restX: win.right ? win.width - win.cfg.gap - win.cfg.width : win.cfg.gap
    readonly property real hideX: win.right ? win.width + 4 : -win.cfg.width - 4

    // ── edge strip ──
    // the visible handle; while it is on, it is also the whole trigger zone
    readonly property bool strip: win.cfg.strip
    readonly property bool clickOnly: win.strip && win.cfg.stripClick
    readonly property real stripW: win.cfg.stripLabel ? Math.max(18, win.cfg.stripThickness) : win.cfg.stripThickness
    // "as long as the drawer": the drawer's span, so strip and drawer line up
    readonly property var stripSpan: Layout.span(win.seg, win.ctl.place.anchor,
        win.cfg.stripMatch ? win.seg.h : win.cfg.stripLabel ? Math.max(56, win.cfg.stripLength) : win.cfg.stripLength)
    // without a strip, the hot zone is the drawer's span, or the whole edge
    // when the drawer has the edge to itself and asks for it
    readonly property bool wholeEdge: !win.shared && win.cfg.hoverLength === "edge"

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
        width: win.strip ? win.stripW : Math.max(1, win.cfg.hoverThickness)
        x: win.right ? win.width - width : 0
        y: win.strip ? win.stripSpan.y : win.wholeEdge ? 0 : win.seg.y
        height: win.strip ? win.stripSpan.h : win.wholeEdge ? win.height : win.seg.h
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
            readonly property real r: Math.min(win.cfg.radius, width)
            topLeftRadius: win.right ? r : 0
            bottomLeftRadius: win.right ? r : 0
            topRightRadius: win.right ? 0 : r
            bottomRightRadius: win.right ? 0 : r
            color: Theme.accent
            Text {
                anchors.centerIn: parent
                visible: win.cfg.stripLabel
                rotation: -90
                text: win.ctl.label
                color: Theme.cardTop
                font.family: Theme.font
                font.pixelSize: 11
                font.weight: Font.Bold
                font.letterSpacing: 1
            }
        }
    }

    // input area while open: the resting drawer rect out to the screen edge
    Item {
        id: hold
        x: win.right ? win.restX : 0
        y: win.panelSpan.y
        width: win.shown ? win.cfg.width + win.cfg.gap : 0
        height: win.shown ? win.panelSpan.h : 0
        HoverHandler { id: holdHover }
    }

    Rectangle {
        id: panel
        width: win.cfg.width
        height: win.panelSpan.h
        y: win.panelSpan.y
        x: win.hideX + (win.restX - win.hideX) * win.reveal
        visible: win.reveal > 0.001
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
