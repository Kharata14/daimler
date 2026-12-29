import QtQuick
import Quickshell
import qs
import qs.services
import qs.components

// Covering private things in a screenshot (services/Redact.qml). What was found is covered already:
// click a box to show it again, drag over anything else to cover it too. Enter copies the result.
Overlay {
    id: ov
    open: Ui.picker === "redact"
    dim: 0.5
    onCloseRequested: Redact.close()
    onKeyPressed: (e) => { if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter) Redact.done(); }

    Glass {
        strong: true
        radius: Theme.r(28)
        anchors.centerIn: parent
        width: Math.max(560, area.width + 44)
        height: area.height + 148
        MouseArea { anchors.fill: parent }          // clicks on the card don't close it

        Column {
            x: 24; y: 18; width: parent.width - 48
            Txt { text: "Hide private things"; font.pixelSize: 17; font.weight: Font.DemiBold }
            Txt { width: parent.width; elide: Text.ElideRight; font.pixelSize: 12; color: Theme.sub
                  readonly property int n: Redact.covered
                  text: Redact.error ? Redact.error : Redact.looking ? "Looking for e-mails, phone numbers and keys…"
                      : (n ? n + (n === 1 ? " place covered" : " places covered") : "Nothing found") + " · check it yourself, it can miss some · drag over anything else to cover it" }
        }

        Item {
            id: area
            readonly property real k: pic.sourceSize.width > 0 ? Math.min(1, (ov.width - 260) / pic.sourceSize.width, (ov.height - 320) / pic.sourceSize.height) : 1
            anchors.horizontalCenter: parent.horizontalCenter; y: 72
            width: Math.max(1, (pic.sourceSize.width || 500) * k); height: Math.max(1, (pic.sourceSize.height || 260) * k)
            Image { id: pic; anchors.fill: parent; source: ov.open && Redact.path ? "file://" + Redact.path : ""; asynchronous: true; cache: false; mipmap: true }
            MouseArea {   // drag a box over something it missed
                id: dm
                anchors.fill: parent; cursorShape: Qt.CrossCursor
                property real sx: 0; property real sy: 0; property bool on: false
                readonly property real x0: Math.max(0, Math.min(sx, mouseX)); readonly property real y0: Math.max(0, Math.min(sy, mouseY))
                readonly property real x1: Math.min(width, Math.max(sx, mouseX)); readonly property real y1: Math.min(height, Math.max(sy, mouseY))
                onPressed: (m) => { sx = m.x; sy = m.y; on = true; }
                onCanceled: on = false
                onReleased: { on = false; if (x1 - x0 > 5 && y1 - y0 > 5) Redact.add(x0 / area.k, y0 / area.k, (x1 - x0) / area.k, (y1 - y0) / area.k); }
            }
            Repeater {
                model: Redact.boxes
                Rectangle {
                    required property var modelData
                    required property int index
                    x: modelData.x * area.k; y: modelData.y * area.k; width: modelData.w * area.k; height: modelData.h * area.k
                    color: modelData.on ? "#18181c" : "transparent"
                    border.width: 2; border.color: modelData.on ? (bm.containsMouse ? Theme.accent : Qt.rgba(1, 1, 1, 0.35)) : Theme.accent
                    MouseArea { id: bm; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: Redact.toggle(parent.index) }
                }
            }
            Rectangle { visible: dm.on; x: dm.x0; y: dm.y0; width: dm.x1 - dm.x0; height: dm.y1 - dm.y0; color: Qt.rgba(0.1, 0.1, 0.12, 0.7); border.width: 2; border.color: Theme.accent }
        }

        Row {
            anchors { right: parent.right; rightMargin: 22; bottom: parent.bottom; bottomMargin: 18 }
            spacing: 10
            Rectangle {
                width: cT.implicitWidth + 36; height: 38; radius: Theme.r(19); color: cM.containsMouse ? Theme.tileHover : Theme.tile
                Txt { id: cT; anchors.centerIn: parent; text: "Cancel"; font.pixelSize: 14 }
                MouseArea { id: cM; anchors.fill: parent; hoverEnabled: true; onClicked: Redact.close() }
            }
            Rectangle {
                opacity: Redact.covered && !Redact.looking ? 1 : 0.45
                width: oT.implicitWidth + 36; height: 38; radius: Theme.r(19); color: oM.pressed ? Qt.darker(Theme.fill, 1.15) : Theme.fill
                Txt { id: oT; anchors.centerIn: parent; text: "Copy without them"; font.pixelSize: 14; font.weight: Font.DemiBold; color: Theme.inverse }
                MouseArea { id: oM; anchors.fill: parent; onClicked: Redact.done() }
            }
        }
    }
}
