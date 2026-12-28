import QtQuick
import Quickshell.Widgets
import qs

// An app's icon in the dock and the app library. Settings › Style › App icon shape: as the app
// made it, or every icon on the same tile (circle, squircle, rounded square) so they all match.
Item {
    id: a
    property string source: ""
    property real implicitSize: 48
    implicitWidth: implicitSize
    implicitHeight: implicitSize
    readonly property bool tiled: Theme.iconShape !== "asis"
    Rectangle {
        visible: a.tiled
        anchors.fill: parent
        radius: Theme.iconShape === "circle" ? width / 2 : Theme.iconShape === "squircle" ? width * 0.3 : width * 0.2
        color: Theme.light ? "#fbfbfc" : "#2c2f36"
        border.width: 1
        border.color: Theme.light ? Qt.rgba(0, 0, 0, 0.08) : Qt.rgba(1, 1, 1, 0.09)
    }
    IconImage {
        anchors.centerIn: parent
        implicitSize: a.tiled ? Math.round(Math.min(a.width, a.height) * (Theme.iconShape === "circle" ? 0.62 : 0.68)) : Math.min(a.width, a.height)
        source: a.source
    }
}
