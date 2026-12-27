import QtQuick
import Quickshell
import qs
import qs.services
import qs.components

// A QR code to scan with a phone (services/Qr.qml). Esc or a click outside closes it.
Overlay {
    id: ov
    open: Ui.picker === "qr"
    onCloseRequested: Qr.close()

    Glass {
        strong: true
        anchors.centerIn: parent
        width: 400; height: col.implicitHeight + 48
        radius: Theme.r(30)
        MouseArea { anchors.fill: parent; z: -1 }
        Column {
            id: col
            anchors { left: parent.left; right: parent.right; top: parent.top; margins: 24 }
            spacing: 14
            Txt { width: parent.width; horizontalAlignment: Text.AlignHCenter; text: Qr.title; font.pixelSize: 20; font.weight: Font.DemiBold; elide: Text.ElideRight }
            Rectangle {
                anchors.horizontalCenter: parent.horizontalCenter
                width: 300; height: 300; radius: Theme.r(18); color: "white"
                Image {
                    anchors.fill: parent; anchors.margins: 14
                    source: ov.open ? "file://" + Qr.png + "?" + Qr.stamp : ""
                    cache: false; smooth: false; fillMode: Image.PreserveAspectFit
                }
            }
            Txt { width: parent.width; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.WrapAnywhere; maximumLineCount: 3; elide: Text.ElideRight
                  text: Qr.sub; font.pixelSize: 13; color: Theme.sub }
            Row {
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: 10
                Rectangle {
                    visible: Qr.text !== ""
                    width: cpT.implicitWidth + 36; height: 38; radius: Theme.r(19)
                    color: cpM.pressed ? Theme.tileHover : Theme.tile
                    Txt { id: cpT; anchors.centerIn: parent; text: "Copy the text"; font.pixelSize: 14 }
                    MouseArea { id: cpM; anchors.fill: parent; onClicked: Quickshell.execDetached(["wl-copy", Qr.text]) }
                }
                Rectangle {
                    width: okT.implicitWidth + 36; height: 38; radius: Theme.r(19)
                    color: om.pressed ? Qt.darker(Theme.fill, 1.15) : Theme.fill
                    Txt { id: okT; anchors.centerIn: parent; text: "Done"; font.pixelSize: 14; font.weight: Font.DemiBold; color: Theme.inverse }
                    MouseArea { id: om; anchors.fill: parent; onClicked: Qr.close() }
                }
            }
        }
    }
}
