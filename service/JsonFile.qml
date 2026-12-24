import QtQuick
import Quickshell.Io

// One JSON file in the plugin's own folder (R8), watched, so every instance and
// view sees the same. Nothing is written until it has been read, and a damaged
// one is copied aside before it is replaced.
//
// `read(text)` takes what the file holds, "" if there is none yet, and returns
// an object whose `damaged` says whether something in it could not be kept.
// `save(value)` returns whether it was saved, so a view can keep unsaved text.
Item {
    id: file

    required property string dir
    required property string name       // without the .json
    required property string what       // as in "The task file is damaged"
    required property var read
    required property var value         // what to write again after a repair
    // only the leading service instance repairs a damaged file
    property bool lead: true
    signal problem(string text)

    readonly property string path: file.dir + "/" + file.name + ".json"
    property bool ready: false
    property bool writable: false
    property bool damaged: false
    property bool rechecked: false

    function save(value) {
        if (!file.writable) return false;
        view.setText(JSON.stringify(value, null, 2));
        return true;
    }

    function _loaded(raw) {
        const r = file.read(raw);
        file.damaged = r.damaged;
        file.writable = !r.damaged;
        if (r.damaged) file._repair();
        else file.rechecked = false;
    }
    // another program may be halfway through writing, so look twice first
    function _repair() {
        if (!file.lead || !file.damaged || backup.running) return;
        if (!file.rechecked) { recheck.restart(); return; }
        file.rechecked = false;
        backup.name = file.name + ".corrupt-" + Qt.formatDateTime(new Date(), "yyyy-MM-dd-HHmmss") + ".json";
        backup.command = ["cp", "--", file.path, file.dir + "/" + backup.name];
        backup.running = true;
    }
    onLeadChanged: file._repair()
    Timer { id: recheck; interval: 500; onTriggered: { file.rechecked = true; view.reload(); } }
    Process {
        id: backup
        property string name: ""
        onExited: code => {
            if (code !== 0) {
                file.problem("The " + file.what + " is damaged and could not be backed up, so changes are not being saved: " + file.path);
                return;
            }
            file.damaged = false;
            file.writable = true;
            file.save(file.value);
            file.problem("The " + file.what + " was damaged. The original is saved as " + file.dir + "/" + backup.name);
        }
    }

    Process {
        command: ["mkdir", "-p", file.dir]
        running: true
        onExited: file.ready = true
    }
    FileView {
        id: view
        path: file.ready ? file.path : ""
        watchChanges: true
        atomicWrites: true
        printErrors: false
        onLoaded: file._loaded(view.text())
        onLoadFailed: error => {
            if (!file.ready) return;
            if (error === FileViewError.FileNotFound) { file.read(""); file.damaged = false; file.writable = true; return; }
            file.writable = false;
            file.problem("The " + file.what + " can't be read, so changes are not being saved: " + file.path);
        }
        onSaveFailed: file.problem("The last change could not be saved to " + file.path)
        onFileChanged: reload()
    }
}
