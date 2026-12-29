import QtQuick
import qs

// A browser profile's name on its colour.
Rectangle {
    id: p
    property var profile: null
    property real maxWidth: 120
    property real textSize: 12
    visible: profile !== null
    width: Math.min(maxWidth, t.implicitWidth + 16); height: textSize + 8; radius: height / 2
    color: profile?.color ?? "transparent"
    Txt { id: t; anchors.centerIn: parent; width: Math.min(implicitWidth, p.maxWidth - 16); text: p.profile?.name ?? ""
          font.pixelSize: p.textSize; font.weight: Font.DemiBold
          color: { const q = Qt.color(p.profile?.color ?? "#000000"); return 0.299 * q.r + 0.587 * q.g + 0.114 * q.b > 0.62 ? "#16161a" : "#ffffff"; } }
}
