pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io
import Ryoku.PluginKit.Singletons
import "../service"

// The centred quick view (`ryoku-shell plugin edge-drawers`): the todo
// drawer's list and settings, over the same task file.
Item {
    id: root

    property var pluginApi
    property var screen
    property bool active: false
    property string density: "full"
    property real s: 1
    property real widthBudget: 0
    property bool open: false
    property real reveal: 0
    property bool tabActive: false
    signal requestClose()

    readonly property var service: pluginApi ? pluginApi.mainInstance : null
    readonly property var todo: root.service ? root.service.drawer("todo") : null

    // what the todo views drive here: a page switch and a close
    QtObject {
        id: shim
        readonly property string drawerId: "todo"
        property string mode: "key"
        property string page: "list"
        onPageChanged: if (page !== "settings" && root.service) root.service.commit()
        function close() { closer.running = true; }
        readonly property var cfg: root.todo ? root.todo.cfg : ({})
        readonly property var place: root.todo ? root.todo.place : ({})
        readonly property string label: "TODO"
        function set(k, v) { if (root.todo) root.todo.set(k, v); }
        function setEdge(e) { if (root.todo) root.todo.setEdge(e); }
        function moveTo(r) { if (root.todo) root.todo.moveTo(r); }
        function resetSettings() { if (root.todo) root.todo.resetSettings(); }
    }
    Process { id: closer; command: ["ryoku-shell", "plugin", "edge-drawers"] }

    readonly property bool ready: root.todo !== null && root.todo.cfg !== undefined
    implicitWidth: root.ready ? root.todo.cfg.width : 360
    implicitHeight: !root.ready ? 200 : Math.min(560, views.item ? views.item.implicitHeight : 200)

    onActiveChanged: {
        if (active) { shim.page = "list"; focusTimer.restart(); }
        else if (root.service) root.service.commit();
    }
    Timer { id: focusTimer; interval: 80; onTriggered: if (views.item) views.item.focusInput() }

    Loader {
        id: views
        anchors.fill: parent
        active: root.ready
        focus: true
        sourceComponent: Component {
            TodoBody {
                ctl: shim
                todos: root.service.todos
                live: root.active
            }
        }
    }
}
