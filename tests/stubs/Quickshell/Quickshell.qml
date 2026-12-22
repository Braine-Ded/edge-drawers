pragma Singleton
import QtQuick
QtObject {
    property var screens: [{ name: "TEST-1" }]
    function env(name) { return name === "HOME" ? "/home/test" : ""; }
}
