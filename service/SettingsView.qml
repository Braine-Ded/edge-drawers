pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import Ryoku.PluginKit.Singletons

// A drawer's settings page. Every control goes through the drawer's DrawerCtl,
// which writes plugins.json with ryoku-plugins-place. The Placement rows are the
// same fields Ryoku Settings > Add-ons > Edge drawers shows.
FocusScope {
    id: root

    required property var ctl
    required property var cfg
    readonly property real fs: root.cfg.fontSize
    // which drawer-specific sections apply: decided by the settings it has
    readonly property bool isTodo: "sort" in root.cfg
    readonly property bool isSystem: "showCpu" in root.cfg

    function resetAll() { root.ctl.resetSettings(); }

    implicitHeight: head.height + 8 + body.implicitHeight

    // ── keyboard ──
    // Up/Down or Tab move between the visible settings, Left/Right change
    // one, Enter or Space flips a switch or steps a choice
    property Item current: null
    function controls() { return body.children.filter(c => c.kbd === true && c.visible); }
    function moveBy(d) {
        const list = root.controls();
        if (list.length === 0) return;
        const at = list.indexOf(root.current);
        root.current = list[at < 0 ? (d > 0 ? 0 : list.length - 1) : Math.max(0, Math.min(list.length - 1, at + d))];
        // keep it in view
        const y = root.current.y, h = root.current.height;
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
    component Heading: Text {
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
        property string label: ""
        property int value: 0
        property int from: 0
        property int to: 100
        property int step: 1
        property string suffix: ""
        signal pick(int v)
        readonly property bool kbd: true
        function nudge(d) { st.pick(Math.max(st.from, Math.min(st.to, st.value + d * st.step))); }
        function activate() { st.nudge(1); }
        width: parent ? parent.width : 0
        height: root.fs * 2.4
        Mark { visible: root.current === st }
        RowLabel { anchors.left: parent.left; anchors.leftMargin: 6; anchors.verticalCenter: parent.verticalCenter; text: st.label; width: parent.width - ctl.width - 14 }
        Row {
            id: ctl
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
                        text: cell.index === 1 ? (st.value + st.suffix) : cell.modelData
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
                        onClicked: {
                            const d = cell.index === 0 ? -st.step : st.step;
                            st.pick(Math.max(st.from, Math.min(st.to, st.value + d)));
                        }
                    }
                }
            }
        }
    }
    component Choice: Item {
        id: ch
        property string label: ""
        property string value: ""
        property var options: []   // [[value, label], ...]
        signal pick(string v)
        readonly property bool kbd: true
        readonly property int at: ch.options.findIndex(o => o[0] === ch.value)
        function nudge(d) { const i = Math.max(0, Math.min(ch.options.length - 1, ch.at + d)); if (i !== ch.at) ch.pick(ch.options[i][0]); }
        function activate() { ch.pick(ch.options[(ch.at + 1) % ch.options.length][0]); }
        width: parent ? parent.width : 0
        height: root.fs * 2.4 + (wrap ? root.fs * 2.2 : 0)
        readonly property bool wrap: chips.implicitWidth > ch.width * 0.62
        Mark { visible: root.current === ch }
        RowLabel { anchors.left: parent.left; anchors.leftMargin: 6; y: (root.fs * 2.4 - height) / 2; text: ch.label }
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
    component Toggle: Item {
        id: tg
        property string label: ""
        property bool value: false
        signal pick(bool v)
        readonly property bool kbd: true
        function nudge(d) { if ((d > 0) !== tg.value) tg.pick(d > 0); }
        function activate() { tg.pick(!tg.value); }
        width: parent ? parent.width : 0
        height: root.fs * 2.4
        Mark { visible: root.current === tg }
        RowLabel { anchors.left: parent.left; anchors.leftMargin: 6; anchors.verticalCenter: parent.verticalCenter; text: tg.label; width: parent.width - sw.width - 14 }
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

    // ── header ──
    Item {
        id: head
        width: parent.width
        height: root.fs * 2
        Row {
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            spacing: 8
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: "arrow_back"
                color: backMa.containsMouse ? Theme.accent : Theme.dim
                font.family: "Material Symbols Rounded"
                font.pixelSize: root.fs + 5
                MouseArea { id: backMa; anchors.fill: parent; anchors.margins: -4; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.ctl.page = "list" }
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: "Settings"
                color: Theme.bright
                font.family: Theme.font
                font.pixelSize: root.fs + 4
                font.weight: Font.DemiBold
            }
        }
        Text {
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            text: "Reset"
            color: resetMa.containsMouse ? Theme.accent : Theme.dim
            font.family: Theme.font
            font.pixelSize: root.fs - 1
            MouseArea { id: resetMa; anchors.fill: parent; anchors.margins: -4; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.resetAll() }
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

            Heading { text: "Placement" }
            Choice { label: "Edge"; value: root.ctl.place.edge; options: [["left", "Left"], ["right", "Right"]]; onPick: v => root.ctl.setPlace("edge", v) }
            Stepper { label: "Order on the edge"; value: root.ctl.place.order; from: 1; to: 9; step: 1; onPick: v => root.ctl.setPlace("order", v) }
            Choice { label: "Edge anchor"; value: root.ctl.place.anchor; options: [["top", "Top"], ["center", "Center"], ["bottom", "Bottom"]]; onPick: v => root.ctl.setPlace("anchor", v) }
            Stepper { label: "Distance from end"; value: root.ctl.place.offset; from: 0; to: 400; step: 8; suffix: " px"; onPick: v => root.ctl.setPlace("offset", v) }
            Stepper { label: "Space between drawers"; value: root.ctl.place.spacing; from: 0; to: 48; step: 2; suffix: " px"; onPick: v => root.ctl.setPlace("spacing", v) }
            Stepper { label: "Gap from edge"; value: root.cfg.gap; from: 0; to: 48; step: 2; suffix: " px"; onPick: v => root.ctl.set("gap", v) }

            Heading { text: "Look" }
            Stepper { label: "Width"; value: root.cfg.width; from: 260; to: 720; step: 20; suffix: " px"; onPick: v => root.ctl.set("width", v) }
            Stepper { visible: "maxRows" in root.cfg; label: "Visible rows"; value: root.cfg.maxRows || 0; from: 3; to: 30; step: 1; onPick: v => root.ctl.set("maxRows", v) }
            Stepper { label: "Corner roundness"; value: root.cfg.radius; from: 0; to: 40; step: 2; suffix: " px"; onPick: v => root.ctl.set("radius", v) }
            Stepper { label: "Opacity"; value: root.cfg.opacity; from: 40; to: 100; step: 5; suffix: "%"; onPick: v => root.ctl.set("opacity", v) }
            Stepper { label: "Text size"; value: root.cfg.fontSize; from: 10; to: 20; step: 1; suffix: " px"; onPick: v => root.ctl.set("fontSize", v) }
            Toggle { label: "Accent border"; value: root.cfg.accentBorder; onPick: v => root.ctl.set("accentBorder", v) }

            Heading { text: "Edge strip" }
            Toggle { label: "Show a strip at the edge"; value: root.cfg.strip; onPick: v => root.ctl.set("strip", v) }
            Toggle { visible: root.cfg.strip; label: "Open on click, not hover"; value: root.cfg.stripClick; onPick: v => root.ctl.set("stripClick", v) }
            Toggle { visible: root.cfg.strip; label: "Show " + root.ctl.label + " on the strip"; value: root.cfg.stripLabel; onPick: v => root.ctl.set("stripLabel", v) }
            Stepper { visible: root.cfg.strip; label: "Strip thickness"; value: root.cfg.stripThickness; from: 2; to: 32; step: 1; suffix: " px"; onPick: v => root.ctl.set("stripThickness", v) }
            Toggle { visible: root.cfg.strip; label: "Strip as long as the drawer"; value: root.cfg.stripMatch; onPick: v => root.ctl.set("stripMatch", v) }
            Stepper { visible: root.cfg.strip && !root.cfg.stripMatch; label: "Strip length"; value: root.cfg.stripLength; from: 40; to: 400; step: 20; suffix: " px"; onPick: v => root.ctl.set("stripLength", v) }
            Stepper { visible: root.cfg.strip; label: "Strip opacity"; value: root.cfg.stripOpacity; from: 10; to: 100; step: 10; suffix: "%"; onPick: v => root.ctl.set("stripOpacity", v) }

            Heading { text: "Behaviour" }
            Stepper { label: "Hover zone depth"; value: root.cfg.hoverThickness; from: 1; to: 40; step: 1; suffix: " px"; onPick: v => root.ctl.set("hoverThickness", v) }
            Choice { label: "Hover zone length"; value: root.cfg.hoverLength; options: [["drawer", "Drawer height"], ["edge", "Whole edge (alone)"]]; onPick: v => root.ctl.set("hoverLength", v) }
            Stepper { label: "Open delay"; value: root.cfg.openDelay; from: 0; to: 1000; step: 50; suffix: " ms"; onPick: v => root.ctl.set("openDelay", v) }
            Toggle { label: "Keep open after a click"; value: root.cfg.pinOnClick; onPick: v => root.ctl.set("pinOnClick", v) }
            Toggle { label: "Close when the mouse leaves"; value: root.cfg.closeOnLeave; onPick: v => root.ctl.set("closeOnLeave", v) }
            Stepper { label: "Close delay"; value: root.cfg.closeDelay; from: 0; to: 3000; step: 100; suffix: " ms"; onPick: v => root.ctl.set("closeDelay", v) }

            Heading { visible: root.isTodo; text: "Tasks" }
            Choice { visible: root.isTodo; label: "Order"; value: root.isTodo ? root.cfg.sort : ""; options: [["open-first", "Open first"], ["newest", "Newest"], ["oldest", "Oldest"]]; onPick: v => root.ctl.set("sort", v) }
            Toggle { visible: root.isTodo; label: "Hide done tasks"; value: root.isTodo ? root.cfg.hideDone : false; onPick: v => root.ctl.set("hideDone", v) }
            Toggle { visible: root.isTodo; label: "Show when added"; value: root.isTodo ? root.cfg.showDates : false; onPick: v => root.ctl.set("showDates", v) }
            Choice { visible: root.isTodo; label: "Date format"; value: root.isTodo ? root.cfg.dateFormat : ""; options: [["relative", "2h"], ["d MMM", "14 Dec"], ["dd/MM", "14/12"], ["ddd d MMM", "Mon 14 Dec"]]; onPick: v => root.ctl.set("dateFormat", v) }
            Toggle { visible: root.isTodo; label: "Confirm before clearing done"; value: root.isTodo ? root.cfg.confirmClear : false; onPick: v => root.ctl.set("confirmClear", v) }

            Heading { visible: root.isSystem; text: "Rows" }
            Toggle { visible: root.isSystem; label: "CPU"; value: !!root.cfg.showCpu; onPick: v => root.ctl.set("showCpu", v) }
            Toggle { visible: root.isSystem; label: "GPU (when there is one)"; value: !!root.cfg.showGpu; onPick: v => root.ctl.set("showGpu", v) }
            Toggle { visible: root.isSystem; label: "Memory"; value: !!root.cfg.showMem; onPick: v => root.ctl.set("showMem", v) }
            Toggle { visible: root.isSystem; label: "Disks"; value: !!root.cfg.showDisks; onPick: v => root.ctl.set("showDisks", v) }
            Toggle { visible: root.isSystem; label: "Network"; value: !!root.cfg.showNet; onPick: v => root.ctl.set("showNet", v) }
            Toggle { visible: root.isSystem; label: "Battery (when there is one)"; value: !!root.cfg.showBattery; onPick: v => root.ctl.set("showBattery", v) }
            Toggle { visible: root.isSystem; label: "Top processes"; value: !!root.cfg.showTop; onPick: v => root.ctl.set("showTop", v) }

            Item { width: 1; height: 8 }
        }
    }
}
