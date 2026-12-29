import QtQuick
import Quickshell.Widgets
import qs

// Whose browser window (services/Browsers.qml): the profile's picture in a ring of its colour, or its letter.
Item {
    id: b
    property var profile: null
    property real size: 20
    // black or white, whichever reads better on the profile's colour
    function inkOn(c) { const q = Qt.color(c); return 0.299 * q.r + 0.587 * q.g + 0.114 * q.b > 0.62 ? "#16161a" : "#ffffff"; }
    visible: profile !== null
    width: size; height: size
    Rectangle { anchors.fill: parent; radius: width / 2; color: b.profile?.color ?? "transparent"
                border.width: Math.max(1, b.size * 0.07); border.color: Theme.light ? "#ffffff" : "#1b1c21" }
    Txt {
        visible: pic.status !== Image.Ready
        anchors.centerIn: parent
        text: b.profile?.letter ?? ""
        color: b.inkOn(b.profile?.color ?? "#000000")
        font.pixelSize: Math.round(b.size * (text.length > 1 ? 0.46 : 0.58)); font.weight: Font.Bold
    }
    ClippingRectangle {
        visible: pic.status === Image.Ready
        anchors.fill: parent; anchors.margins: Math.max(2, b.size * 0.13); radius: width / 2; color: "transparent"
        Image { id: pic; anchors.fill: parent; source: b.profile?.pic ? "file://" + b.profile.pic : ""; sourceSize: Qt.size(96, 96)
                fillMode: Image.PreserveAspectCrop; asynchronous: true }
    }
}
