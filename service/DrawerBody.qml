import QtQuick

// What every drawer's content is made of: its own page, its settings and its
// keys. This moves between them, and passes on what the drawer's window
// (Drawer.qml) and the centred quick view need to know.
//
// `view` is the drawer's own page: an Item with `busy` (don't close on leave),
// `focusInput()`, `implicitHeight` (now), `restHeight` (what the layout uses)
// and `maxHeight`. `settings` and `help` are data; see SettingsView.qml and
// HelpView.qml.
FocusScope {
    id: body

    required property var ctl
    property bool live: false        // the drawer is showing
    required property Item view
    property var settings: []
    property var help: []

    readonly property bool busy: body.view.busy
    // settings and help are as tall as the page they replace, but at least as
    // tall as a todo list of five, and scroll inside that
    readonly property real pageHeight: Math.round(body.ctl.cfg.fontSize * 19) + 22
    implicitHeight: body.ctl.page === "main" ? body.view.implicitHeight : Math.max(body.view.implicitHeight, body.pageHeight)
    readonly property real restHeight: body.view.restHeight
    readonly property real maxHeight: Math.max(body.view.maxHeight, body.pageHeight)

    function focusInput() {
        if (body.ctl.page === "settings") settingsView.forceActiveFocus();
        else if (body.ctl.page === "help") helpView.forceActiveFocus();
        else body.view.focusInput();
    }
    function show(page) { body.ctl.page = body.ctl.page === page ? "main" : page; }
    Connections {
        target: body.ctl
        function onPageChanged() { focusPage.restart(); }
    }
    Timer { id: focusPage; interval: 0; onTriggered: body.focusInput() }

    // keys every drawer has; Escape on settings or help goes back
    Keys.onPressed: event => {
        const ctrl = (event.modifiers & Qt.ControlModifier) && !(event.modifiers & (Qt.AltModifier | Qt.ShiftModifier));
        if (event.key === Qt.Key_F1 || (ctrl && event.key === Qt.Key_Slash)) body.show("help");
        else if (ctrl && event.key === Qt.Key_Comma) body.show("settings");
        else if (event.key === Qt.Key_Escape && body.ctl.page !== "main") body.ctl.page = "main";
        else return;
        event.accepted = true;
    }

    Item {
        anchors.fill: parent
        visible: body.ctl.page === "main"
        data: [body.view]
    }
    SettingsView {
        id: settingsView
        anchors.fill: parent
        visible: body.ctl.page === "settings"
        ctl: body.ctl
        own: body.settings
    }
    HelpView {
        id: helpView
        anchors.fill: parent
        visible: body.ctl.page === "help"
        ctl: body.ctl
        own: body.help
    }
}
