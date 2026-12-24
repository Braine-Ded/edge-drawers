import QtQuick
import Quickshell.Io
import Quickshell.Services.SystemTray
import "tray.js" as Tray

// The apps in the system tray, and what can be done to them. The only file
// that touches Quickshell's tray: once loaded that can't be stopped, so
// Main.qml loads this only while the drawer is on.
Item {
    id: tray

    required property string dir
    property string notice: ""
    function dismissNotice() { tray.notice = ""; }

    // ── the apps ──
    // each app's icon when it last wanted nothing; only ever changed in place,
    // so nothing is worked out again because of it
    readonly property var usual: ({})
    readonly property var entries: {
        const seen = {};
        return Tray.sorted(SystemTray.items.values.map(item => {
            const name = Tray.name(item), identity = Tray.identity(item);
            const n = seen[identity] = (seen[identity] || 0) + 1;
            const attention = item.status === Status.NeedsAttention;
            if (!attention) tray.usual[identity] = item.icon;
            return {
                item: item, key: n > 1 ? identity + "#" + n : identity, identity: identity, name: name,
                note: Tray.note(item, name) || (attention ? "Needs attention" : ""), attention: attention,
                icon: Tray.sources(attention ? Tray.attentionIcon(item.icon, tray.usual[identity]) : item.icon, tray.found), menuOnly: item.onlyMenu, hasMenu: item.hasMenu,
                hidden: tray.hiddenOnes.indexOf(identity) >= 0
            };
        }));
    }
    readonly property var shown: tray.entries.filter(e => !e.hidden)
    function _of(key) { return tray.entries.find(e => e.key === key) || null; }

    function use(key) { const e = tray._of(key); if (e) e.item.activate(); }
    function useSecond(key) { const e = tray._of(key); if (e) e.item.secondaryActivate(); }
    function scroll(key, steps) { const e = tray._of(key); if (e) e.item.scroll(steps * 120, false); }
    // for TrayMenu
    function menuOf(key) { const e = tray._of(key); return e && e.hasMenu ? e.item.menu : null; }

    // ── hidden ones ──
    property var hiddenOnes: []
    // returns whether it was saved
    function setHidden(key, hide) {
        const e = tray._of(key);
        if (!e) return false;
        const next = tray.hiddenOnes.filter(i => i !== e.identity).concat(hide ? [e.identity] : []);
        if (!file.save(next)) return false;
        tray.hiddenOnes = next;
        return true;
    }
    JsonFile {
        id: file
        dir: tray.dir
        name: "tray"
        what: "list of hidden tray apps"
        value: tray.hiddenOnes
        read: text => {
            if (text.trim() === "") { tray.hiddenOnes = []; return { damaged: false }; }
            let data = null;
            try { data = JSON.parse(text); } catch (e) {}
            if (!Array.isArray(data)) return { damaged: true };
            tray.hiddenOnes = data.filter(i => typeof i === "string");
            return { damaged: tray.hiddenOnes.length !== data.length };
        }
        onProblem: text => tray.notice = text
    }

    // ── icons known only by name ──
    property var found: ({})
    readonly property var names: Array.from(new Set(SystemTray.items.values.map(i => Tray.icon(i.icon).theme).filter(n => n))).sort()
    readonly property string unknown: tray.names.filter(n => !(n in tray.found)).join("\n")
    onUnknownChanged: tray._look()
    // the theme may have changed since
    function refresh() { if (tray.names.length > 0 && !finder.running) finder.look(tray.names); }
    function _look() { if (tray.unknown !== "" && !finder.running) finder.look(tray.unknown.split("\n")); }
    Process {
        id: finder
        property var asked: []
        function look(names) { finder.asked = names; finder.command = ["ryoku-shell", "icons"].concat(names); finder.running = true; }
        stdout: StdioCollector {
            onStreamFinished: {
                const lines = this.text.split("\n"), next = Object.assign({}, tray.found);
                finder.asked.forEach((n, i) => next[n] = lines[i] || "");
                if (JSON.stringify(next) !== JSON.stringify(tray.found)) tray.found = next;
            }
        }
        onExited: Qt.callLater(tray._look)
    }
}
