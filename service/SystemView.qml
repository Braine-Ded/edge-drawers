pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import Quickshell.Io
import Ryoku.PluginKit.Singletons
import "sysinfo.js" as Sys
import "leader.js" as Leader
import "look.js" as Look

// The system drawer's page: the machine at a glance, in compact rows.
// It reads only while showing (`live`), once a second, through
// bin/edge-drawers-sysinfo, which never wakes a sleeping NVIDIA GPU. Graphs
// keep the last 60 seconds and start empty each time the drawer opens.
FocusScope {
    id: root

    required property var ctl
    property bool live: false

    readonly property var cfg: root.ctl.cfg
    readonly property real fs: root.cfg.fontSize
    readonly property real rowH: Math.round(root.fs * 2.1)
    readonly property bool busy: false
    function focusInput() { root.forceActiveFocus(); }

    // ── reading ──
    property var prev: null
    property var snap: null
    property var rates: ({ cpu: null, down: null, up: null, top: [] })
    property var cpuHist: []
    property var gpuHist: []
    property var downHist: []
    property var upHist: []
    function push(list, v) { return list.concat([v === null ? 0 : v]).slice(-60); }

    // which hardware there is, so the drawer's tallest height (its segment on
    // a shared edge) is known before any reading and does not change as
    // readings arrive. Learnt once per shell with one script run at load,
    // then kept up to date by live readings.
    property var shape: Leader.state.sysShape || null
    function shapeOf(s) { return { gpu: s.gpu !== null, battery: s.battery !== null, disks: s.disks.length, net: s.net !== null }; }
    function learn(s) {
        const next = root.shapeOf(s);
        if (JSON.stringify(next) === JSON.stringify(root.shape)) return;
        root.shape = next;
        Leader.state.sysShape = next;
    }
    Process {
        id: probe
        command: [root.script]
        running: root.shape === null
        stdout: StdioCollector { onStreamFinished: root.learn(Sys.parse(this.text)) }
    }

    readonly property string script: decodeURIComponent(Qt.resolvedUrl("../bin/edge-drawers-sysinfo").toString().replace(/^file:\/\//, ""))
    Process {
        id: reader
        command: [root.script]
        stdout: StdioCollector {
            onStreamFinished: {
                if (!root.live) return;
                const s = Sys.parse(this.text);
                root.rates = Sys.diff(root.prev, s);
                root.prev = s;
                root.snap = s;
                root.learn(s);
                if (root.rates.cpu !== null) {
                    root.cpuHist = root.push(root.cpuHist, root.rates.cpu);
                    root.gpuHist = root.push(root.gpuHist, s.gpu ? s.gpu.usage : null);
                    root.downHist = root.push(root.downHist, root.rates.down);
                    root.upHist = root.push(root.upHist, root.rates.up);
                }
            }
        }
    }
    Timer {
        interval: 1000
        repeat: true
        triggeredOnStart: true
        running: root.live
        onTriggered: if (!reader.running) reader.running = true
    }
    onLiveChanged: if (!root.live) {
        root.prev = null; root.snap = null;
        root.rates = { cpu: null, down: null, up: null, top: [] };
        root.cpuHist = []; root.gpuHist = []; root.downHist = []; root.upHist = [];
    }

    // ── formatting ──
    function bytes(n) {
        if (n === null || n === undefined) return "–";
        const u = ["B", "KB", "MB", "GB", "TB"];
        let i = 0;
        while (n >= 1024 && i < u.length - 1) { n /= 1024; i++; }
        return (n >= 100 || i === 0 ? Math.round(n) : n.toFixed(1)) + " " + u[i];
    }
    function pct(v) { return v === null || v === undefined ? "–" : Math.round(v) + "%"; }
    // small shares keep a decimal, so an idle machine is not all 0%
    function share(v) { return v === null || v === undefined ? "" : (v < 10 ? v.toFixed(1) : Math.round(v)) + "%"; }
    function deg(v) { return v === null || v === undefined ? "" : Math.round(v) + "°C"; }
    function mins(m) { return m === null ? "" : (m >= 60 ? Math.floor(m / 60) + "h " : "") + (m % 60) + "m"; }

    // which rows show: switched on, and with hardware behind them
    readonly property var s: root.snap
    readonly property var hw: root.shape || { gpu: false, battery: false, disks: 0, net: false }
    readonly property bool showGpu: root.cfg.showGpu && root.hw.gpu
    readonly property bool showBattery: root.cfg.showBattery && root.hw.battery
    readonly property bool showNet: root.cfg.showNet && root.hw.net
    // before the first reading, one empty row per known disk, so the drawer
    // opens at its final size instead of growing as readings arrive
    readonly property var disks: !root.cfg.showDisks ? [] : root.s ? root.s.disks : Array(root.hw.disks).fill(null)
    readonly property int diskRows: root.cfg.showDisks ? root.hw.disks : 0
    readonly property int rowCount: (root.cfg.showCpu ? 1 : 0) + (root.showGpu ? 1 : 0) + (root.cfg.showMem ? 1 : 0)
        + root.diskRows + (root.showNet ? 1 : 0) + (root.showBattery ? 1 : 0)
        + (root.cfg.showTop ? 4 : 0)

    // its height comes from the hardware it has and the rows switched on, not
    // from readings, so it is the same closed, opening and open
    readonly property real restHeight: header.height + 8 + Math.max(1, root.rowCount) * root.rowH
    readonly property real maxHeight: root.restHeight
    readonly property real minHeight: header.height + 8 + 3 * root.rowH
    implicitHeight: root.restHeight

    // ── pieces ──
    component Label: PlainLabel {
        cfg: root.cfg
        fs: root.fs - 1
        color: Theme.dim
    }
    component Value: PlainLabel {
        cfg: root.cfg
        fs: root.fs - 1
        font.features: { "tnum": 1 }
        horizontalAlignment: Text.AlignRight
    }
    // a small line graph of the last 60 seconds; `peak` is the value at full
    // height (0 means the largest value shown)
    component Spark: Canvas {
        id: sp
        property var values: []
        property var second: []
        property real peak: 100
        width: 72
        height: root.fs * 1.3
        onValuesChanged: requestPaint()
        onPaint: {
            const g = getContext("2d");
            g.reset();
            const all = sp.values.concat(sp.second);
            const max = sp.peak > 0 ? sp.peak : Math.max(1, ...all);
            const line = (vals, fill) => {
                if (vals.length < 2) return;
                const dx = sp.width / 59;
                const x0 = sp.width - (vals.length - 1) * dx;
                g.beginPath();
                vals.forEach((v, i) => {
                    const y = sp.height - 1 - Math.min(1, v / max) * (sp.height - 2);
                    if (i === 0) g.moveTo(x0, y); else g.lineTo(x0 + i * dx, y);
                });
                if (fill) {
                    g.lineTo(sp.width, sp.height); g.lineTo(x0, sp.height); g.closePath();
                    g.fillStyle = Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.25); g.fill();
                } else {
                    g.strokeStyle = Theme.accent; g.lineWidth = 1.2; g.stroke();
                }
            };
            line(sp.values, true);
            line(sp.values, false);
            if (sp.second.length > 1) { g.save(); g.globalAlpha = 0.6; line(sp.second, false); g.restore(); }
        }
    }
    // a thin used/total bar
    component Bar: Rectangle {
        property real part: 0
        width: 72
        height: 4
        radius: Math.min(2, Look.of(root.cfg.stripStyle).inner)
        color: Theme.tileBg
        Rectangle {
            width: parent.width * Math.max(0, Math.min(1, parent.part))
            height: parent.height
            radius: Math.min(2, Look.of(root.cfg.stripStyle).inner)
            color: parent.part > 0.9 ? Theme.bright : Theme.accent
        }
    }
    // a reading: label, a graph or bar in the middle, value and extra on the right
    component ReadingRow: Item {
        id: r
        property string label: ""
        property string value: ""
        property string extra: ""
        default property alias middle: mid.data
        width: listCol.width
        height: root.rowH
        Label { anchors.left: parent.left; anchors.verticalCenter: parent.verticalCenter; width: parent.width * 0.26; text: r.label }
        Item { id: mid; x: parent.width * 0.28; anchors.verticalCenter: parent.verticalCenter; width: 72; height: root.fs * 1.3 }
        Value { id: valueText; anchors.right: extraText.left; anchors.rightMargin: r.extra === "" ? 0 : 8; anchors.verticalCenter: parent.verticalCenter; text: r.value }
        Value { id: extraText; anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter; text: r.extra; color: Theme.dim }
    }

    DrawerHeader { id: header; ctl: root.ctl; title: "System" }

    // a drawer set shorter than its rows scrolls
    Keys.onPressed: event => {
        if (event.key !== Qt.Key_Down && event.key !== Qt.Key_Up) return;
        const to = flick.contentY + (event.key === Qt.Key_Down ? root.rowH : -root.rowH);
        flick.contentY = Math.max(0, Math.min(flick.contentHeight - flick.height, to));
        event.accepted = true;
    }
    Flickable {
        id: flick
        objectName: "rows"
        anchors.top: header.bottom
        anchors.topMargin: 8
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        contentHeight: listCol.height
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        ScrollBar.vertical: ScrollBar { policy: flick.contentHeight > flick.height ? ScrollBar.AsNeeded : ScrollBar.AlwaysOff }

        Column {
            id: listCol
            width: flick.width

            ReadingRow {
                visible: root.cfg.showCpu
                label: "CPU"
                value: root.pct(root.rates.cpu)
                extra: root.s ? root.deg(root.s.cpuTemp) : ""
                Spark { values: root.cpuHist }
            }
            ReadingRow {
                visible: root.showGpu
                label: "GPU"
                value: !root.s || !root.s.gpu ? "" : root.s.gpu.state === "asleep" ? "asleep" : root.pct(root.s.gpu.usage)
                extra: root.s && root.s.gpu ? root.deg(root.s.gpu.temp) : ""
                Spark { values: root.gpuHist }
            }
            ReadingRow {
                visible: root.cfg.showMem
                label: "RAM"
                value: root.s && root.s.mem ? root.bytes(root.s.mem.total - root.s.mem.avail) + " / " + root.bytes(root.s.mem.total) : "–"
                Bar { anchors.verticalCenter: parent.verticalCenter; part: root.s && root.s.mem ? 1 - root.s.mem.avail / root.s.mem.total : 0 }
            }
            Repeater {
                model: root.disks
                delegate: ReadingRow {
                    id: dr
                    required property var modelData
                    label: !dr.modelData ? "Disk" : dr.modelData.mount === "/" ? "Disk /" : dr.modelData.mount
                    value: !dr.modelData ? "–" : root.bytes(dr.modelData.used) + " / " + root.bytes(dr.modelData.size)
                    Bar { anchors.verticalCenter: parent.verticalCenter; part: dr.modelData ? dr.modelData.used / dr.modelData.size : 0 }
                }
            }
            ReadingRow {
                visible: root.showNet
                label: "Network"
                value: root.rates.down === null ? "–" : "↓ " + root.bytes(root.rates.down) + "/s"
                extra: root.rates.up === null ? "" : "↑ " + root.bytes(root.rates.up) + "/s"
                Spark { values: root.downHist; second: root.upHist; peak: 0 }
            }
            ReadingRow {
                id: bat
                visible: root.showBattery
                readonly property var b: root.s ? root.s.battery : null
                label: "Battery"
                value: !bat.b ? "" : root.pct(bat.b.charge) + (bat.b.watts > 0 ? " · " + bat.b.watts + " W" : "")
                extra: !bat.b ? "" : bat.b.minutesLeft !== null ? root.mins(bat.b.minutesLeft) + (bat.b.status === "Charging" ? " to full" : " left") : bat.b.status.toLowerCase()
                Bar { anchors.verticalCenter: parent.verticalCenter; part: bat.b && bat.b.charge !== null ? bat.b.charge / 100 : 0 }
            }
            Item {
                visible: root.cfg.showTop
                width: flick.width
                height: root.rowH
                SectionLabel { cfg: root.cfg; fs: root.fs - 3; anchors.bottom: parent.bottom; anchors.bottomMargin: 2; text: "Top processes" }
            }
            Repeater {
                model: root.cfg.showTop ? 3 : 0
                delegate: Item {
                    id: pr
                    required property int index
                    readonly property var p: root.rates.top.length > pr.index ? root.rates.top[pr.index] : null
                    width: listCol.width
                    height: root.rowH
                    Label { anchors.left: parent.left; anchors.right: cpuText.left; anchors.rightMargin: 8; anchors.verticalCenter: parent.verticalCenter; text: pr.p ? pr.p.name : (pr.index === 0 ? "–" : ""); color: Theme.bright }
                    Value { id: cpuText; anchors.right: memText.left; anchors.rightMargin: 12; anchors.verticalCenter: parent.verticalCenter; text: pr.p ? root.share(pr.p.cpu) : "" }
                    Value { id: memText; anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter; width: root.fs * 5; text: pr.p ? root.bytes(pr.p.rss) : ""; color: Theme.dim }
                }
            }
        }
    }
}
