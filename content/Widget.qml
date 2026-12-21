pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io
import Ryoku.PluginKit.Singletons
import "../service"

// The centred quick view (`ryoku-shell plugin todo-drawer`): the same list and
// settings as the edge drawer, over the shared task file.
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

    // what the list and settings views drive here: a page switch and a close
    QtObject {
        id: shim
        property string mode: "key"
        property string page: "list"
        onPageChanged: if (page !== "settings" && root.service) root.service.commit()
        function close() { closer.running = true; }
        function set(k, v) { if (root.service) root.service.set(k, v); }
        function resetSettings() { if (root.service) root.service.resetSettings(); }
    }
    Process { id: closer; command: ["ryoku-shell", "plugin", "todo-drawer"] }

    readonly property bool ready: root.service !== null && root.service.cfg !== undefined
    implicitWidth: root.ready ? root.service.cfg.width : 360
    implicitHeight: !root.ready ? 200
        : (shim.page === "settings" ? Math.min(560, views.item ? views.item.settingsHeight : 400)
                                    : (views.item ? views.item.listHeight : 200))

    onActiveChanged: {
        if (active) { shim.page = "list"; focusTimer.restart(); }
        else if (root.service) root.service.commit();
    }
    Timer { id: focusTimer; interval: 80; onTriggered: if (views.item) views.item.focusInput() }

    Loader {
        id: views
        anchors.fill: parent
        active: root.ready
        sourceComponent: Component {
            Item {
                readonly property real listHeight: list.implicitHeight
                readonly property real settingsHeight: settings.implicitHeight
                function focusInput() { list.focusInput(); }
                TodoView {
                    id: list
                    anchors.fill: parent
                    visible: shim.page === "list"
                    ctl: shim
                    cfg: root.service.cfg
                    todos: root.service.todos
                    live: root.active
                }
                SettingsView {
                    id: settings
                    anchors.fill: parent
                    visible: shim.page === "settings"
                    ctl: shim
                    cfg: root.service.cfg
                }
            }
        }
    }
}
