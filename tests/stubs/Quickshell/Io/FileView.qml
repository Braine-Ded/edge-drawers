import QtQuick
QtObject {
    id: view
    property string path
    property bool watchChanges
    property bool atomicWrites
    property bool printErrors
    signal loaded()
    signal loadFailed(int error)
    signal saveFailed(int error)
    signal fileChanged()
    function text() { return Fake.files[view.path] || ""; }
    function reload() { if (view.path in Fake.files) view.loaded(); }
    function setText(t) { Fake.files[view.path] = t; }
    Component.onCompleted: { Fake.views.push(view); view.reload(); }
}
