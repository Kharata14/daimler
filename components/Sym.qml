import QtQuick
import qs

// A Material Symbols icon by name, e.g. Sym { icon: "wifi" }.
Text {
    property string icon: ""
    property real size: 20
    property bool fill: false
    text: icon
    font.family: Theme.icons
    font.pixelSize: size
    font.variableAxes: ({ "FILL": fill ? 1 : 0, "wght": 500 })
    color: Theme.text
    verticalAlignment: Text.AlignVCenter
    horizontalAlignment: Text.AlignHCenter
}
