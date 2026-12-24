import QtQuick

// The todo drawer's content. The edge drawer (Drawer.qml) and the centred quick
// view both show it.
DrawerBody {
    id: body

    required property var todos

    view: TodoView {
        anchors.fill: parent
        ctl: body.ctl
        todos: body.todos
        live: body.live
    }
    settings: [
        { heading: "Tasks" },
        { type: "step", key: "maxRows", label: "Visible rows", from: 3, to: 30, step: 1, hidden: body.ctl.cfg.height > 0 },
        { type: "choice", key: "sort", label: "Order", options: [["open-first", "Open first"], ["newest", "Newest"], ["oldest", "Oldest"]] },
        { type: "toggle", key: "hideDone", label: "Hide done tasks" },
        { type: "toggle", key: "showDates", label: "Show when added" },
        { type: "choice", key: "dateFormat", label: "Date format", options: [["relative", "2h"], ["d MMM", "14 Dec"], ["dd/MM", "14/12"], ["ddd d MMM", "Mon 14 Dec"]] },
        { type: "toggle", key: "confirmClear", label: "Confirm before clearing done" }
    ]
    help: [
        ["Tasks", [
            ["Up / Down, Ctrl+K / Ctrl+J", "select a task"],
            ["Enter", "add what you typed, or tick the selected task"],
            ["Ctrl+E", "edit the selected task"],
            ["Ctrl+D", "delete the selected task"],
            ["Ctrl+Shift+D", "clear done tasks"],
            ["Ctrl+Z", "undo the last delete or clear"]
        ]],
        body.categoryHelp
    ]
}
