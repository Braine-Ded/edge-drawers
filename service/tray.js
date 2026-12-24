.pragma library
// The tray drawer's rules, with no I/O, so they can be tested on their own.

// a tooltip may hold simple HTML; we show one plain line
function plain(text) {
    return String(text || "").replace(/<[^>]*>/g, " ")
        .replace(/&lt;/g, "<").replace(/&gt;/g, ">").replace(/&quot;/g, "\"").replace(/&nbsp;/g, " ").replace(/&amp;/g, "&")
        .replace(/\s+/g, " ").trim();
}
function name(item) { return plain(item.title) || plain(item.tooltipTitle) || String(item.id || "?"); }
// what to say beside the name, unless it only repeats it
function note(item, title) {
    return [plain(item.tooltipDescription), plain(item.tooltipTitle)].find(t => t !== "" && t !== title) || "";
}
// what a hidden app is remembered by. Every Electron app has the same kind of
// id, numbered as they start, so for those the tooltip counts.
function identity(item) {
    const id = String(item.id || "");
    return /^chrome_status_icon_\d+$/.test(id) ? "electron:" + name(item) : id || name(item);
}
function sorted(items) { return items.slice().sort((a, b) => a.name.localeCompare(b.name) || (a.key < b.key ? -1 : 1)); }

// An item's `icon`: { source } when it can be shown as it is, or { theme, folder }
// for a name to look up. Ryoku never loads image://icon/, which has crashed the
// shell, and which shows a square for a name it does not know.
function icon(url) {
    const s = String(url || "");
    if (s === "") return {};
    if (s.indexOf("image://icon/") !== 0) return { source: s };
    const [path, query] = s.slice(13).split("?");
    const theme = decodeURIComponent(path);
    if (theme[0] === "/") return { source: "file://" + theme };
    const at = (query || "").split("&").find(q => q.indexOf("path=") === 0);
    return { theme: theme, folder: at ? decodeURIComponent(at.slice(5)) : "" };
}
// An app that asks for attention may have no icon for that. Quickshell then
// gives an address with nothing but a square behind it, so one that has gone by
// name until now keeps its `usual` icon.
function attentionIcon(url, usual) { return !icon(url).theme && usual && icon(usual).theme ? usual : url; }
// the files to try for it in turn; `found` is where the theme has each name
function sources(url, found) {
    const i = icon(url);
    if (i.source) return [i.source];
    if (!i.theme) return [];
    return (i.folder ? [i.folder + "/" + i.theme + ".svg", i.folder + "/" + i.theme + ".png"] : [])
        .concat(found[i.theme] ? [found[i.theme]] : []).map(f => "file://" + f);
}

// the symbol before a menu entry that can be ticked
function mark(radio, on) {
    return radio ? (on ? "radio_button_checked" : "radio_button_unchecked") : on ? "check_box" : "check_box_outline_blank";
}

// Rows are what the list shows; one that is `off` can't be selected.
// The next one from `at`, or `at` if there is none; -1 is "nothing selected".
function step(rows, at, delta) {
    for (let i = at < 0 && delta < 0 ? rows.length - 1 : at + delta; i >= 0 && i < rows.length; i += delta)
        if (!rows[i].off) return i;
    return at;
}
// the row that starts with what was typed; one letter again goes to the next
function find(rows, typed, at) {
    const t = typed.toLowerCase(), again = t.split("").every(c => c === t[0]);
    const want = again ? t[0] : t, from = again ? at + 1 : Math.max(0, at);
    for (let n = 0; n < rows.length; n++) {
        const i = (from + n) % rows.length;
        if (!rows[i].off && !rows[i].back && rows[i].name.toLowerCase().indexOf(want) === 0) return i;
    }
    return at;
}
