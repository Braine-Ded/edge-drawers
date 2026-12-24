import QtQuick

// One note: its text as typed, and what its file held when last read or saved.
QtObject {
    property string uid
    property string path: ""         // "" until first saved
    property string text: ""
    property string base: ""         // the file's text
    property string sum: ""          // of the file as it was then; "" if there was none
    property bool crlf: false        // its lines end as on Windows; kept so
    property bool lost: false        // its file has gone
    property real touched: 0
    readonly property bool unsaved: lost || text !== base
}
