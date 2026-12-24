pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import Ryoku.PluginKit.Singletons

// A drawer's settings page. Every control goes through the drawer's DrawerCtl,
// which writes plugins.json with ryoku-plugins-place. Where the drawer sits is
// set in the Arrange view, and what all drawers share in Ryoku Hub.
//
// A page is a list of rows, the ones every drawer has and then its `own`:
//   { heading }
//   { key, label, type, ... }   changes the drawer's setting `key`
//     step     from, to, step, suffix
//     choice   options: [[value, label], ...]
//     toggle
//     text     placeholder; check(text) says what is wrong with it, or ""
//   { label, type: "action", run }
// Any row can be `hidden` and have a `note`. Rows are kept by number, so hide
// one rather than leave it out.
FocusScope {
    id: root

    required property var ctl
    property var own: []
    readonly property var cfg: root.ctl.cfg
    readonly property real fs: root.cfg.fontSize

    readonly property var common: [
        { heading: "All drawers" },
        { type: "action", label: "Arrange drawers…", run: () => root.ctl.arrange() },
        { type: "action", label: "Strip style, opening and closing…", run: () => root.ctl.openHub() },

        { heading: "Look" },
        { type: "step", key: "gap", label: "Gap from screen edge", from: 0, to: 48, step: 2, suffix: " px" },
        { type: "step", key: "width", label: "Width", from: 260, to: 720, step: 20, suffix: " px" },
        { type: "step", key: "radius", label: "Corner roundness", from: 0, to: 40, step: 2, suffix: " px" },
        { type: "step", key: "opacity", label: "Opacity", from: 40, to: 100, step: 5, suffix: "%" },
        { type: "step", key: "fontSize", label: "Text size", from: 10, to: 20, step: 1, suffix: " px" },
        { type: "toggle", key: "accentBorder", label: "Accent border" },

        { heading: root.cfg.strip ? "Edge strip" : "Hover zone" },
        { type: "toggle", key: "stripMatch", label: "Strip as long as the drawer", hidden: !root.cfg.strip },
        { type: "step", key: "stripLength", label: "Strip length", from: 40, to: 400, step: 20, suffix: " px", hidden: !root.cfg.strip || root.cfg.stripMatch },
        { type: "step", key: "hoverThickness", label: "Hover zone depth", from: 1, to: 40, step: 1, suffix: " px", hidden: root.cfg.strip },
        { type: "choice", key: "hoverLength", label: "Hover zone length", options: [["drawer", "Drawer length"], ["edge", "Whole edge (alone)"]], hidden: root.cfg.strip }
    ]
    readonly property var rows: root.common.concat(root.own)

    implicitHeight: head.height + 8 + body.implicitHeight

    // ── keyboard ──
    // Up/Down or Tab move between the visible settings, Left/Right change
    // one, Enter or Space flips a switch, steps a choice or types in a text
    property Item current: null
    function controls() {
        const out = [];
        for (let i = 0; i < list.count; i++) {
            const slot = list.itemAt(i);
            if (slot && slot.visible && slot.item.kbd === true) out.push(slot.item);
        }
        return out;
    }
    function moveBy(d) {
        const list = root.controls();
        if (list.length === 0) return;
        const at = list.indexOf(root.current);
        root.current = list[at < 0 ? (d > 0 ? 0 : list.length - 1) : Math.max(0, Math.min(list.length - 1, at + d))];
        // keep it in view
        const slot = root.current.parent.parent, y = slot.y, h = slot.height;
        if (y < flick.contentY) flick.contentY = y;
        else if (y + h > flick.contentY + flick.height) flick.contentY = y + h - flick.height;
    }
    onVisibleChanged: if (!root.visible) { root.current = null; flick.contentY = 0; }
    Keys.onPressed: event => {
        const ctrl = (event.modifiers & Qt.ControlModifier) && !(event.modifiers & (Qt.AltModifier | Qt.ShiftModifier));
        const k = event.key;
        if (k === Qt.Key_Down || k === Qt.Key_Tab || (ctrl && k === Qt.Key_J)) root.moveBy(1);
        else if (k === Qt.Key_Up || k === Qt.Key_Backtab || (ctrl && k === Qt.Key_K)) root.moveBy(-1);
        else if (root.current && (k === Qt.Key_Left || k === Qt.Key_Right)) root.current.nudge(k === Qt.Key_Right ? 1 : -1);
        else if (root.current && (k === Qt.Key_Return || k === Qt.Key_Enter || k === Qt.Key_Space)) root.current.activate();
        else return;
        event.accepted = true;
    }
    component Mark: Rectangle {
        anchors.fill: parent
        radius: 6
        color: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.12)
        border.width: 1
        border.color: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.5)
    }

    // ── controls ──
    // each takes its `row`; those that change a setting show its `value`
    component Heading: Text {
        required property var row
        text: row.heading
        topPadding: 10
        color: Theme.accent
        font.family: Theme.font
        font.pixelSize: root.fs - 2
        font.weight: Font.DemiBold
        font.capitalization: Font.AllUppercase
        font.letterSpacing: 1
    }
    component RowLabel: Text {
        color: Theme.bright
        font.family: Theme.font
        font.pixelSize: root.fs
        elide: Text.ElideRight
    }
    component Stepper: Item {
        id: st
        required property var row
        readonly property real value: root.valueOf(st.row)
        readonly property bool kbd: true
        function nudge(d) { root.ctl.set(st.row.key, Math.max(st.row.from, Math.min(st.row.to, st.value + d * st.row.step))); }
        function activate() { st.nudge(1); }
        width: parent ? parent.width : 0
        height: root.fs * 2.4
        Mark { visible: root.current === st }
        RowLabel { anchors.left: parent.left; anchors.leftMargin: 6; anchors.verticalCenter: parent.verticalCenter; text: st.row.label; width: parent.width - cells.width - 14 }
        Row {
            id: cells
            anchors.right: parent.right
            anchors.rightMargin: 4
            anchors.verticalCenter: parent.verticalCenter
            spacing: 4
            Repeater {
                model: ["remove", "", "add"]
                delegate: Rectangle {
                    id: cell
                    required property string modelData
                    required property int index
                    width: cell.index === 1 ? root.fs * 5 : root.fs * 2
                    height: root.fs * 1.9
                    radius: Math.min(root.cfg.radius, height / 2)
                    color: cell.index === 1 ? "transparent" : (cma.containsMouse ? Theme.sheen : Theme.tileBg)
                    border.width: cell.index === 1 ? 0 : 1
                    border.color: Theme.hair
                    Text {
                        anchors.centerIn: parent
                        text: cell.index === 1 ? (st.value + (st.row.suffix || "")) : cell.modelData
                        color: cell.index === 1 ? Theme.bright : Theme.dim
                        font.family: cell.index === 1 ? Theme.font : "Material Symbols Rounded"
                        font.pixelSize: cell.index === 1 ? root.fs : root.fs + 3
                    }
                    MouseArea {
                        id: cma
                        anchors.fill: parent
                        enabled: cell.index !== 1
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: st.nudge(cell.index === 0 ? -1 : 1)
                    }
                }
            }
        }
    }
    component Choice: Item {
        id: ch
        required property var row
        readonly property var value: root.valueOf(ch.row)
        readonly property var options: ch.row.options
        readonly property bool kbd: true
        readonly property int at: ch.options.findIndex(o => o[0] === ch.value)
        function pick(v) { root.ctl.set(ch.row.key, v); }
        function nudge(d) { const i = Math.max(0, Math.min(ch.options.length - 1, ch.at + d)); if (i !== ch.at) ch.pick(ch.options[i][0]); }
        function activate() { ch.pick(ch.options[(ch.at + 1) % ch.options.length][0]); }
        width: parent ? parent.width : 0
        height: root.fs * 2.4 + (wrap ? root.fs * 2.2 : 0)
        readonly property bool wrap: chips.implicitWidth > ch.width * 0.62
        Mark { visible: root.current === ch }
        RowLabel { anchors.left: parent.left; anchors.leftMargin: 6; y: (root.fs * 2.4 - height) / 2; text: ch.row.label }
        Row {
            id: chips
            anchors.right: parent.right
            anchors.rightMargin: 4
            y: ch.wrap ? root.fs * 2.2 : (root.fs * 2.4 - height) / 2
            spacing: 4
            Repeater {
                model: ch.options
                delegate: Rectangle {
                    id: chip
                    required property var modelData
                    readonly property bool sel: ch.value === chip.modelData[0]
                    width: chipText.implicitWidth + root.fs * 1.4
                    height: root.fs * 1.9
                    radius: Math.min(root.cfg.radius, height / 2)
                    color: chip.sel ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.22) : (chma.containsMouse ? Theme.sheen : Theme.tileBg)
                    border.width: 1
                    border.color: chip.sel ? Theme.accent : Theme.hair
                    Text {
                        id: chipText
                        anchors.centerIn: parent
                        text: chip.modelData[1]
                        color: chip.sel ? Theme.bright : Theme.dim
                        font.family: Theme.font
                        font.pixelSize: root.fs - 1
                    }
                    MouseArea {
                        id: chma
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: ch.pick(chip.modelData[0])
                    }
                }
            }
        }
    }
    // a row that does something: Enter, Space or a click
    component Action: Item {
        id: ac
        required property var row
        readonly property bool kbd: true
        function nudge(d) {}
        function activate() { ac.row.run(); }
        width: parent ? parent.width : 0
        height: root.fs * 2.4
        Mark { visible: root.current === ac }
        RowLabel { anchors.left: parent.left; anchors.leftMargin: 6; anchors.verticalCenter: parent.verticalCenter; text: ac.row.label; color: Theme.accent }
        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: ac.activate() }
    }

    component Toggle: Item {
        id: tg
        required property var row
        readonly property bool value: root.valueOf(tg.row) === true
        function pick(v) { root.ctl.set(tg.row.key, v); }
        readonly property bool kbd: true
        function nudge(d) { if ((d > 0) !== tg.value) tg.pick(d > 0); }
        function activate() { tg.pick(!tg.value); }
        width: parent ? parent.width : 0
        height: root.fs * 2.4
        Mark { visible: root.current === tg }
        RowLabel { anchors.left: parent.left; anchors.leftMargin: 6; anchors.verticalCenter: parent.verticalCenter; text: tg.row.label; width: parent.width - sw.width - 14 }
        Rectangle {
            id: sw
            anchors.right: parent.right
            anchors.rightMargin: 4
            anchors.verticalCenter: parent.verticalCenter
            width: root.fs * 3.2
            height: root.fs * 1.7
            radius: height / 2
            color: tg.value ? Theme.accent : Theme.tileBg
            border.width: 1
            border.color: tg.value ? Theme.accent : Theme.hair
            Rectangle {
                width: parent.height - 6
                height: width
                radius: width / 2
                y: 3
                x: tg.value ? parent.width - width - 3 : 3
                color: tg.value ? Theme.cardTop : Theme.dim
                Behavior on x { NumberAnimation { duration: 120 } }
            }
            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: tg.pick(!tg.value)
            }
        }
    }

    // Enter keeps what is typed, unless the row's check refuses it; leaving the
    // field any other way brings back what was there
    component Entry: Item {
        id: en
        required property var row
        readonly property string value: root.valueOf(en.row)
        property string problem: ""
        readonly property bool kbd: true
        function nudge(d) {}
        function activate() { field.take(); field.selectAll(); }
        onValueChanged: field.text = en.value
        width: parent ? parent.width : 0
        height: root.fs * 5.1 + (wrong.visible ? wrong.height : 0)
        Mark { visible: root.current === en }
        RowLabel { x: 6; y: (root.fs * 2.4 - height) / 2; text: en.row.label }
        Field {
            id: field
            x: 6; y: root.fs * 2.2
            width: parent.width - 12
            cfg: root.cfg
            text: en.value
            placeholder: en.row.placeholder || ""
            onAccepted: {
                const typed = field.text.trim();
                en.problem = en.row.check ? en.row.check(typed) : "";
                if (en.problem !== "") return;
                root.ctl.set(en.row.key, typed);
                root.forceActiveFocus();
            }
            onActiveChanged: if (!field.active) { field.text = en.value; en.problem = ""; }
            onKey: event => { if (event.key === Qt.Key_Escape) { root.forceActiveFocus(); event.accepted = true; } }
        }
        RowLabel {
            id: wrong
            x: 6; y: root.fs * 5
            visible: en.problem !== ""
            text: en.problem
            color: Theme.accent
            font.pixelSize: root.fs - 2
        }
    }
    function valueOf(row) { return root.cfg[row.key]; }

    PageHeader {
        id: head
        ctl: root.ctl
        title: "Settings"
        Text {
            objectName: "reset"
            text: "Reset"
            color: resetMa.containsMouse ? Theme.accent : Theme.dim
            font.family: Theme.font
            font.pixelSize: root.fs - 1
            MouseArea { id: resetMa; anchors.fill: parent; anchors.margins: -4; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.ctl.resetSettings() }
        }
    }

    Flickable {
        id: flick
        anchors.top: head.bottom
        anchors.topMargin: 8
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        contentHeight: body.implicitHeight
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        ScrollBar.vertical: ScrollBar { policy: flick.contentHeight > flick.height ? ScrollBar.AsNeeded : ScrollBar.AlwaysOff }

        Column {
            id: body
            width: flick.width - 6

            Repeater {
                id: list
                model: root.rows.length
                delegate: Column {
                    id: slot
                    required property int index
                    readonly property var row: root.rows[slot.index]
                    readonly property Item item: loader.item
                    objectName: "set-" + (slot.row.key || slot.row.label || slot.row.heading)
                    visible: !slot.row.hidden
                    width: body.width
                    Loader {
                        id: loader
                        width: parent.width
                        sourceComponent: slot.row.heading ? heading
                            : ({ action: action, step: step, choice: choice, toggle: toggle, text: text })[slot.row.type]
                    }
                    Component { id: heading; Heading { row: slot.row } }
                    Component { id: action; Action { row: slot.row } }
                    Component { id: step; Stepper { row: slot.row } }
                    Component { id: choice; Choice { row: slot.row } }
                    Component { id: toggle; Toggle { row: slot.row } }
                    Component { id: text; Entry { row: slot.row } }
                    RowLabel {
                        leftPadding: 6
                        bottomPadding: 4
                        width: parent.width
                        visible: !!slot.row.note
                        text: slot.row.note || ""
                        wrapMode: Text.Wrap
                        color: Theme.faint
                        font.pixelSize: root.fs - 2
                    }
                }
            }

            Item { width: 1; height: 8 }
        }
    }
}
