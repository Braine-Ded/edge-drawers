import QtQuick
// A drawer's DrawerCtl, as far as its content sees it.
QtObject {
    id: ctl
    property var own: ({})               // this drawer's settings, beside those all have
    property var changed: ({})
    readonly property var cfg: Object.assign({
        gap: 8, width: 360, radius: 16, opacity: 96, fontSize: 13, accentBorder: false,
        hoverThickness: 6, hoverLength: "drawer", stripMatch: true, stripLength: 120, strip: true
    }, ctl.own, ctl.changed)
    property string mode: "key"
    property string page: "main"
    property var calls: []               // what was asked of it, by name
    function set(key, value) { ctl.changed = Object.assign({}, ctl.changed, { [key]: value }); }
    function resetSettings() { ctl.changed = {}; }
    function close() { ctl.calls = ctl.calls.concat(["close"]); }
    function arrange() { ctl.calls = ctl.calls.concat(["arrange"]); }
    function openHub() { ctl.calls = ctl.calls.concat(["openHub"]); }
    function reset() { ctl.changed = {}; ctl.calls = []; ctl.page = "main"; ctl.mode = "key"; }
}
