import QtQuick

// The todo drawer's content: the list, or its settings. Drawer.qml sets
// `live` and reads the rest.
FocusScope {
    id: body

    required property var ctl
    property bool live: false
    required property var todos

    readonly property bool busy: list.busy
    function focusInput() { list.focusInput(); }
    // the height it has now, and at its tallest (the list full to maxRows)
    implicitHeight: body.ctl.page === "settings" ? settings.implicitHeight : list.implicitHeight
    readonly property real fullHeight: list.fullHeight

    TodoView {
        id: list
        anchors.fill: parent
        visible: body.ctl.page === "list"
        focus: visible
        ctl: body.ctl
        cfg: body.ctl.cfg
        todos: body.todos
        live: body.live
    }
    SettingsView {
        id: settings
        anchors.fill: parent
        visible: body.ctl.page === "settings"
        ctl: body.ctl
        cfg: body.ctl.cfg
    }
}
