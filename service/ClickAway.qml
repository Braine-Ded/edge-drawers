import QtQuick
import Quickshell
import Quickshell.Wayland

// An unseen window around an open drawer, which takes a click anywhere else.
// (Hyprland's own focus grab ends whenever it looks at the focus again, as when
// a notification comes, and the drawer would close with it.)
PanelWindow {
    id: away

    required property var drawer     // the drawer's window
    required property Item area      // its open drawer, in that window
    readonly property alias hole: hole
    signal clicked()

    screen: away.drawer.screen
    anchors { top: true; bottom: true; left: true; right: true }
    exclusionMode: ExclusionMode.Normal
    exclusiveZone: 0
    color: "transparent"
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.namespace: "edge-drawers-away"
    mask: Region { item: all; Region { item: hole; intersection: Intersection.Subtract } }

    MouseArea {
        id: all
        anchors.fill: parent
        acceptedButtons: Qt.AllButtons
        onReleased: away.clicked()
    }
    // Where the drawer is. Its window lies along its edge, past this one by the
    // frame's rim.
    Item {
        id: hole
        readonly property real rim: away.drawer.rim
        readonly property string edge: away.drawer.edge
        x: away.area.x + (hole.edge === "right" ? away.width - away.drawer.width + hole.rim : hole.edge === "left" ? -hole.rim : 0)
        y: away.area.y + (hole.edge === "bottom" ? away.height - away.drawer.height + hole.rim : hole.edge === "top" ? -hole.rim : 0)
        width: away.area.width
        height: away.area.height
    }
}
