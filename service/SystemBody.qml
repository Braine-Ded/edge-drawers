pragma ComponentBehavior: Bound
import QtQuick
import Quickshell.Io
import Ryoku.PluginKit.Singletons
import "sysinfo.js" as Sys
import "leader.js" as Leader

// The system drawer's content: the machine at a glance, or its settings.
// It reads only while showing (`live`), once a second, through
// bin/edge-drawers-sysinfo, which never wakes a sleeping NVIDIA GPU. Graphs
// keep the last 60 seconds and start empty each time the drawer opens.
FocusScope {
    id: body

    required property var ctl
    property bool live: false

    readonly property var cfg: body.ctl.cfg
    readonly property real fs: body.cfg.fontSize
    readonly property real rowH: Math.round(body.fs * 2.1)
    readonly property bool busy: false
    function focusInput() { body.forceActiveFocus(); }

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
        const next = body.shapeOf(s);
        if (JSON.stringify(next) === JSON.stringify(body.shape)) return;
        body.shape = next;
        Leader.state.sysShape = next;
    }
    Process {
        id: probe
        command: [body.script]
        running: body.shape === null
        stdout: StdioCollector { onStreamFinished: body.learn(Sys.parse(this.text)) }
    }

    readonly property string script: decodeURIComponent(Qt.resolvedUrl("../bin/edge-drawers-sysinfo").toString().replace(/^file:\/\//, ""))
    Process {
        id: reader
        command: [body.script]
        stdout: StdioCollector {
            onStreamFinished: {
                if (!body.live) return;
                const s = Sys.parse(this.text);
                body.rates = Sys.diff(body.prev, s);
                body.prev = s;
                body.snap = s;
                body.learn(s);
                if (body.rates.cpu !== null) {
                    body.cpuHist = body.push(body.cpuHist, body.rates.cpu);
                    body.gpuHist = body.push(body.gpuHist, s.gpu ? s.gpu.usage : null);
                    body.downHist = body.push(body.downHist, body.rates.down);
                    body.upHist = body.push(body.upHist, body.rates.up);
                }
            }
        }
    }
    Timer {
        interval: 1000
        repeat: true
        triggeredOnStart: true
        running: body.live
        onTriggered: if (!reader.running) reader.running = true
    }
    onLiveChanged: if (!body.live) {
        body.prev = null; body.snap = null;
        body.rates = { cpu: null, down: null, up: null, top: [] };
        body.cpuHist = []; body.gpuHist = []; body.downHist = []; body.upHist = [];
        body.ctl.page = "list";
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
    readonly property var s: body.snap
    readonly property var hw: body.shape || { gpu: false, battery: false, disks: 0, net: false }
    readonly property bool showGpu: body.cfg.showGpu && body.hw.gpu
    readonly property bool showBattery: body.cfg.showBattery && body.hw.battery
    readonly property bool showNet: body.cfg.showNet && body.hw.net
    // before the first reading, one empty row per known disk, so the drawer
    // opens at its final size instead of growing as readings arrive
    readonly property var disks: !body.cfg.showDisks ? [] : body.s ? body.s.disks : Array(body.hw.disks).fill(null)
    readonly property int diskRows: body.cfg.showDisks ? body.hw.disks : 0
    readonly property int rowCount: (body.cfg.showCpu ? 1 : 0) + (body.showGpu ? 1 : 0) + (body.cfg.showMem ? 1 : 0)
        + body.diskRows + (body.showNet ? 1 : 0) + (body.showBattery ? 1 : 0)
        + (body.cfg.showTop ? 4 : 0)

    // its height comes from the hardware it has and the rows switched on, not
    // from readings, so it is the same closed, opening and open
    readonly property real restHeight: header.height + Math.max(1, body.rowCount) * body.rowH
    readonly property real maxHeight: body.restHeight
    implicitHeight: body.ctl.page === "settings" ? Math.max(body.restHeight, header.height + 5 * body.rowH) : body.restHeight

    Keys.onPressed: event => {
        const ctrl = (event.modifiers & Qt.ControlModifier) && !(event.modifiers & (Qt.AltModifier | Qt.ShiftModifier));
        if (ctrl && event.key === Qt.Key_Comma) body.ctl.page = body.ctl.page === "settings" ? "list" : "settings";
        else if (event.key === Qt.Key_Escape && body.ctl.page !== "list") body.ctl.page = "list";
        else return;
        event.accepted = true;
    }
    Connections {
        target: body.ctl
        function onPageChanged() { focusPage.restart(); }
    }
    Timer { id: focusPage; interval: 0; onTriggered: body.ctl.page === "settings" ? settings.forceActiveFocus() : body.forceActiveFocus() }

    // ── pieces ──
    component Label: Text {
        color: Theme.dim
        font.family: Theme.font
        font.pixelSize: body.fs - 1
        elide: Text.ElideRight
    }
    component Value: Text {
        color: Theme.bright
        font.family: Theme.font
        font.pixelSize: body.fs - 1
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
        height: body.fs * 1.3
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
        radius: 2
        color: Theme.tileBg
        Rectangle {
            width: parent.width * Math.max(0, Math.min(1, parent.part))
            height: parent.height
            radius: 2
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
        height: body.rowH
        Label { anchors.left: parent.left; anchors.verticalCenter: parent.verticalCenter; width: parent.width * 0.26; text: r.label }
        Item { id: mid; x: parent.width * 0.28; anchors.verticalCenter: parent.verticalCenter; width: 72; height: body.fs * 1.3 }
        Value { id: valueText; anchors.right: extraText.left; anchors.rightMargin: r.extra === "" ? 0 : 8; anchors.verticalCenter: parent.verticalCenter; text: r.value }
        Value { id: extraText; anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter; text: r.extra; color: Theme.dim }
    }

    Column {
        id: listCol
        width: parent.width
        spacing: 0
        visible: body.ctl.page === "list"

        Item {
            id: header
            width: parent.width
            height: body.fs * 2 + 8
            Text {
                anchors.left: parent.left
                anchors.top: parent.top
                text: "System"
                color: Theme.bright
                font.family: Theme.font
                font.pixelSize: body.fs + 4
                font.weight: Font.DemiBold
            }
            Row {
                anchors.right: parent.right
                anchors.top: parent.top
                spacing: 12
                Repeater {
                    model: [["settings", () => body.ctl.page = "settings", false],
                            ["push_pin", () => body.ctl.mode = (body.ctl.mode === "hover" ? "pinned" : "hover"), true],
                            ["close", () => body.ctl.close(), false]]
                    delegate: Text {
                        id: ib
                        required property var modelData
                        readonly property bool on: ib.modelData[2] && (body.ctl.mode === "pinned" || body.ctl.mode === "key")
                        text: ib.modelData[0]
                        font.family: "Material Symbols Rounded"
                        font.pixelSize: body.fs + 5
                        color: ibMa.containsMouse || ib.on ? Theme.accent : Theme.dim
                        MouseArea { id: ibMa; anchors.fill: parent; anchors.margins: -4; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: ib.modelData[1]() }
                    }
                }
            }
        }

        ReadingRow {
            visible: body.cfg.showCpu
            label: "CPU"
            value: body.pct(body.rates.cpu)
            extra: body.s ? body.deg(body.s.cpuTemp) : ""
            Spark { values: body.cpuHist }
        }
        ReadingRow {
            visible: body.showGpu
            label: "GPU"
            value: !body.s || !body.s.gpu ? "" : body.s.gpu.state === "asleep" ? "asleep" : body.pct(body.s.gpu.usage)
            extra: body.s && body.s.gpu ? body.deg(body.s.gpu.temp) : ""
            Spark { values: body.gpuHist }
        }
        ReadingRow {
            visible: body.cfg.showMem
            label: "RAM"
            value: body.s && body.s.mem ? body.bytes(body.s.mem.total - body.s.mem.avail) + " / " + body.bytes(body.s.mem.total) : "–"
            Bar { anchors.verticalCenter: parent.verticalCenter; part: body.s && body.s.mem ? 1 - body.s.mem.avail / body.s.mem.total : 0 }
        }
        Repeater {
            model: body.disks
            delegate: ReadingRow {
                id: dr
                required property var modelData
                label: !dr.modelData ? "Disk" : dr.modelData.mount === "/" ? "Disk /" : dr.modelData.mount
                value: !dr.modelData ? "–" : body.bytes(dr.modelData.used) + " / " + body.bytes(dr.modelData.size)
                Bar { anchors.verticalCenter: parent.verticalCenter; part: dr.modelData ? dr.modelData.used / dr.modelData.size : 0 }
            }
        }
        ReadingRow {
            visible: body.showNet
            label: "Network"
            value: body.rates.down === null ? "–" : "↓ " + body.bytes(body.rates.down) + "/s"
            extra: body.rates.up === null ? "" : "↑ " + body.bytes(body.rates.up) + "/s"
            Spark { values: body.downHist; second: body.upHist; peak: 0 }
        }
        ReadingRow {
            id: bat
            visible: body.showBattery
            readonly property var b: body.s ? body.s.battery : null
            label: "Battery"
            value: !bat.b ? "" : body.pct(bat.b.charge) + (bat.b.watts > 0 ? " · " + bat.b.watts + " W" : "")
            extra: !bat.b ? "" : bat.b.minutesLeft !== null ? body.mins(bat.b.minutesLeft) + (bat.b.status === "Charging" ? " to full" : " left") : bat.b.status.toLowerCase()
            Bar { anchors.verticalCenter: parent.verticalCenter; part: bat.b && bat.b.charge !== null ? bat.b.charge / 100 : 0 }
        }
        Item {
            visible: body.cfg.showTop
            width: parent.width
            height: body.rowH
            Label { anchors.bottom: parent.bottom; anchors.bottomMargin: 2; text: "TOP PROCESSES"; color: Theme.accent; font.pixelSize: body.fs - 3; font.letterSpacing: 1; font.weight: Font.DemiBold }
        }
        Repeater {
            model: body.cfg.showTop ? 3 : 0
            delegate: Item {
                id: pr
                required property int index
                readonly property var p: body.rates.top.length > pr.index ? body.rates.top[pr.index] : null
                width: listCol.width
                height: body.rowH
                Label { anchors.left: parent.left; anchors.right: cpuText.left; anchors.rightMargin: 8; anchors.verticalCenter: parent.verticalCenter; text: pr.p ? pr.p.name : (pr.index === 0 ? "–" : ""); color: Theme.bright }
                Value { id: cpuText; anchors.right: memText.left; anchors.rightMargin: 12; anchors.verticalCenter: parent.verticalCenter; text: pr.p ? body.share(pr.p.cpu) : "" }
                Value { id: memText; anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter; width: body.fs * 5; text: pr.p ? body.bytes(pr.p.rss) : ""; color: Theme.dim }
            }
        }
    }

    SettingsView {
        id: settings
        anchors.fill: parent
        visible: body.ctl.page === "settings"
        ctl: body.ctl
        cfg: body.ctl.cfg
    }
}
