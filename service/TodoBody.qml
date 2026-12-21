import QtQuick

// The todo drawer's content: the list, its settings, or the key help. The
// edge drawer (Drawer.qml) and the centred quick view both show it; they set
// `live` (it is showing) and read the rest.
FocusScope {
    id: body

    required property var ctl
    property bool live: false
    required property var todos

    readonly property bool busy: list.busy
    function focusInput() { list.focusInput(); }
    // the list's height now, and at its tallest. Settings and help keep the
    // list's height, but at least 5 rows, and scroll inside it.
    implicitHeight: body.ctl.page === "list" ? list.implicitHeight : Math.max(list.implicitHeight, list.minPageHeight)
    readonly property real restHeight: list.implicitHeight
    readonly property real maxHeight: list.maxHeight

    function show(page) { body.ctl.page = body.ctl.page === page ? "list" : page; }
    Connections {
        target: body.ctl
        function onPageChanged() { focusPage.restart(); }
    }
    Timer {
        id: focusPage
        interval: 0
        onTriggered: body.ctl.page === "settings" ? settings.forceActiveFocus()
            : body.ctl.page === "help" ? help.forceActiveFocus() : list.focusInput()
    }

    // keys every page shares; Escape on settings or help goes back to the list
    Keys.onPressed: event => {
        const ctrl = (event.modifiers & Qt.ControlModifier) && !(event.modifiers & (Qt.AltModifier | Qt.ShiftModifier));
        if (event.key === Qt.Key_F1 || (ctrl && event.key === Qt.Key_Slash)) body.show("help");
        else if (ctrl && event.key === Qt.Key_Comma) body.show("settings");
        else if (event.key === Qt.Key_Escape && body.ctl.page !== "list") body.ctl.page = "list";
        else return;
        event.accepted = true;
    }

    TodoView {
        id: list
        anchors.fill: parent
        visible: body.ctl.page === "list"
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
    HelpView {
        id: help
        anchors.fill: parent
        visible: body.ctl.page === "help"
        ctl: body.ctl
        cfg: body.ctl.cfg
    }
}
