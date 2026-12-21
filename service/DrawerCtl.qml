import QtQuick
import "leader.js" as Leader

// One drawer's state and settings, as its window and views see them. Main.qml
// owns one per drawer.
QtObject {
    id: ctl

    required property var svc
    required property string drawerId
    required property string label       // on the edge strip
    required property Component body     // the drawer's content (see Drawer.qml)

    readonly property var cfg: ctl.svc.cfg[ctl.drawerId]
    // where it sits: its edge ("" = off), that edge's anchor, and how many
    // drawers share the edge
    readonly property string edge: ctl.svc.edgeOf(ctl.drawerId)
    readonly property bool enabled: ctl.edge !== ""
    readonly property string anchor: ctl.enabled ? ctl.svc.layout[ctl.edge].anchor : "end"
    readonly property int count: ctl.enabled ? ctl.svc.layout[ctl.edge].items.length : 0
    function arrange() { ctl.svc.arrange(); }
    function set(key, value) { ctl.svc.set(ctl.drawerId + "/" + key, value); }
    function resetSettings() {
        const d = ctl.svc.defaults.drawers[ctl.drawerId];
        for (const k in d) ctl.set(k, d[k]);
    }
    function commit() { ctl.svc.commit(); }

    // its height at rest (its list, not its settings page) and at its
    // largest, as its window reports them
    property real restH: 200
    property real maxH: 200
    // its length along an edge: its height on the left and right, its width
    // on the top and bottom
    function length(edge) { return edge === "left" || edge === "right" ? ctl.restH : ctl.cfg.width; }
    function maxLength(edge) { return edge === "left" || edge === "right" ? ctl.maxH : ctl.cfg.width; }

    // "" closed | hover | pinned | key
    property string mode: Leader.drawer(ctl.drawerId).mode
    property string page: Leader.drawer(ctl.drawerId).page   // list | settings
    property string openScreen: Leader.drawer(ctl.drawerId).openScreen
    // save on closing and on leaving settings, never while being built: the
    // bindings above settle during construction, before Ryoku sets pluginApi
    property string lastMode: ""
    property string lastPage: ""
    onModeChanged: {
        const was = ctl.lastMode; ctl.lastMode = ctl.mode;
        Leader.drawer(ctl.drawerId).mode = ctl.mode;
        if (was !== "" && ctl.mode === "") ctl.commit();
    }
    onPageChanged: {
        const was = ctl.lastPage; ctl.lastPage = ctl.page;
        Leader.drawer(ctl.drawerId).page = ctl.page;
        if (was === "settings" && ctl.page !== "settings") ctl.commit();
    }
    onOpenScreenChanged: Leader.drawer(ctl.drawerId).openScreen = ctl.openScreen
    readonly property bool isOpen: ctl.mode !== ""

    function open(screenName, how) {
        // one drawer at a time takes the keyboard
        if (how === "key") ctl.svc.closeKeyed(ctl.drawerId);
        ctl.openScreen = screenName;
        if (ctl.mode === "" || how !== "hover") ctl.mode = how;
    }
    function close() {
        ctl.mode = "";
        ctl.page = "list";
    }
    function toggle() {
        if (ctl.isOpen) ctl.close();
        else ctl.open(ctl.svc.focusedScreenName(), "key");
    }
}
