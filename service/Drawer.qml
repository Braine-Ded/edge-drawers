pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Wayland
import Ryoku.PluginKit.Singletons

// One drawer surface per screen. Input reaches it only through the edge hot
// zone and, while open, the drawer's own rectangle (plus the gap to the edge),
// so the rest of the screen stays clickable.
PanelWindow {
    id: win

    required property var modelData
    required property var ctl
    required property var cfg
    required property var todos

    screen: modelData
    readonly property string screenName: win.modelData ? win.modelData.name : ""
    readonly property bool right: win.cfg.edge !== "left"
    readonly property bool shown: win.ctl.isOpen && win.ctl.openScreen === win.screenName
    readonly property real pad: 14

    // set, not bound, so a drawer rebuilt while open appears in place
    property real reveal: 0
    property bool animate: false
    Behavior on reveal { enabled: win.animate; NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }
    Component.onCompleted: { win.reveal = win.shown ? 1 : 0; win.animate = true; }

    anchors { top: true; bottom: true; left: !win.right; right: win.right }
    implicitWidth: win.cfg.width + win.cfg.gap + 24
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.namespace: "todo-drawer"
    WlrLayershell.keyboardFocus: !win.shown ? WlrKeyboardFocus.None
        : (win.ctl.mode === "key" ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.OnDemand)

    mask: Region {
        item: trigger
        Region { item: hold }
    }

    // ── geometry ──
    readonly property real maxH: Math.max(120, win.height - 2 * win.cfg.gap)
    readonly property real panelH: Math.min(win.maxH, content.implicitHeight + 2 * win.pad)
    readonly property real targetY: {
        const p = win.cfg.position;
        let y = p === "top" ? win.cfg.offset
            : p === "center" ? (win.height - win.panelH) / 2
            : win.height - win.cfg.offset - win.panelH;
        return Math.max(win.cfg.gap, Math.min(y, win.height - win.cfg.gap - win.panelH));
    }
    readonly property real restX: win.right ? win.width - win.cfg.gap - win.cfg.width : win.cfg.gap
    readonly property real hideX: win.right ? win.width + 4 : -win.cfg.width - 4

    // ── edge strip ──
    // the visible handle; while it is on, it is also the whole trigger zone
    readonly property bool strip: win.cfg.strip
    readonly property bool clickOnly: win.strip && win.cfg.stripClick
    readonly property real stripW: win.cfg.stripLabel ? Math.max(18, win.cfg.stripThickness) : win.cfg.stripThickness
    // kept inside the drawer's own extent, at the same end it is anchored to
    readonly property real stripH: Math.min(win.panelH, win.cfg.stripLabel ? Math.max(56, win.cfg.stripLength) : win.cfg.stripLength)
    readonly property real stripY: win.targetY + (win.panelH - win.stripH)
        * (win.cfg.position === "top" ? 0 : win.cfg.position === "center" ? 0.5 : 1)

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
            if (!win.pointerIn && win.ctl.mode === "hover" && !list.busy)
                win.ctl.close();
        }
    }
    Timer { id: focusTimer; interval: 80; onTriggered: list.focusInput() }

    // edge hot zone; keeps its size while open, so a pointer resting on it
    // neither loses the drawer nor triggers it again
    Item {
        id: trigger
        width: win.strip ? win.stripW : Math.max(1, win.cfg.hoverThickness)
        x: win.right ? win.width - width : 0
        y: win.strip ? win.stripY : win.cfg.hoverLength === "edge" ? 0 : win.targetY
        height: win.strip ? win.stripH : win.cfg.hoverLength === "edge" ? win.height : win.panelH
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
                text: "TODO"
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
        y: win.targetY
        width: win.shown ? win.cfg.width + win.cfg.gap : 0
        height: win.shown ? win.panelH : 0
        HoverHandler { id: holdHover }
    }

    Rectangle {
        id: panel
        width: win.cfg.width
        height: win.panelH
        y: win.targetY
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
            id: content
            anchors.fill: parent
            anchors.margins: win.pad
            focus: true
            implicitHeight: win.ctl.page === "settings" ? settings.implicitHeight : list.implicitHeight
            Keys.onEscapePressed: win.ctl.close()

            TodoView {
                id: list
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                height: parent.height
                visible: win.ctl.page === "list"
                ctl: win.ctl
                cfg: win.cfg
                todos: win.todos
                live: win.shown
            }
            SettingsView {
                id: settings
                anchors.fill: parent
                visible: win.ctl.page === "settings"
                ctl: win.ctl
                cfg: win.cfg
            }
        }
    }
}
