pragma Singleton
import QtQuick
QtObject {
    property var focusedMonitor: ({ name: "TEST-1" })
    signal rawEvent(var event)
    function monitorFor(screen) { return null; }
    function refreshMonitors() {}
}
