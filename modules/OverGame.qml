import QtQuick
import Quickshell
import Quickshell.Wayland
import qs
import qs.services
import qs.components

// The island is under a fullscreen game. A suggestion that can't wait (`over: true`, memory running
// out) shows over it, in a window of its own that only exists for as long as it's there. Nothing
// else shows over a game, and it never takes the keyboard.
Variants {
    model: Quickshell.screens
    PanelWindow {
        id: win
        required property var modelData
        screen: modelData
        readonly property var tip: Suggest.current?.over === true ? Suggest.current : null
        visible: !!win.tip && !Ui.locked && Hypr.clients.some(c => (c.fullscreen ?? 0) > 1 && c.workspace?.id === Hypr.wsOn(win.modelData))
        anchors.top: true
        margins.top: 8
        implicitWidth: 520; implicitHeight: Math.max(52, words.implicitHeight + 20)
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "daimler-overgame"
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
        color: "transparent"

        Rectangle {
            anchors.fill: parent
            radius: Math.min(height / 2, 26); color: "#000000"
            border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.12)
            HoverHandler { onHoveredChanged: Suggest.hovered = hovered }
            Rectangle {
                id: ic
                width: 32; height: 32; radius: 16; color: Qt.rgba(Theme.islandAccent.r, Theme.islandAccent.g, Theme.islandAccent.b, 0.25)
                anchors.left: parent.left; anchors.leftMargin: 10; anchors.verticalCenter: parent.verticalCenter
                Sym { anchors.centerIn: parent; icon: win.tip?.icon ?? "lightbulb"; size: 19; fill: true; color: Theme.islandAccent }
            }
            Column {
                id: words
                anchors.left: ic.right; anchors.leftMargin: 11; anchors.right: go.left; anchors.rightMargin: 10
                anchors.verticalCenter: parent.verticalCenter
                Txt { width: parent.width; text: win.tip?.title ?? ""; elide: Text.ElideRight; font.pixelSize: 14; font.weight: Font.DemiBold; color: "#ffffff" }
                Txt { width: parent.width; text: win.tip?.sub ?? ""; wrapMode: Text.Wrap; maximumLineCount: 3; elide: Text.ElideRight; font.pixelSize: 12; color: Qt.rgba(1, 1, 1, 0.66) }
            }
            Rectangle {
                id: go
                width: goT.implicitWidth + 26; height: 30; radius: Theme.r(15)
                anchors.right: no.left; anchors.rightMargin: 6; anchors.verticalCenter: parent.verticalCenter
                color: gm.pressed ? Qt.darker(Theme.islandAccent, 1.2) : Theme.islandAccent
                Txt { id: goT; anchors.centerIn: parent; text: win.tip?.action ?? ""; font.pixelSize: 13; font.weight: Font.DemiBold; color: Theme.onAccent }
                MouseArea { id: gm; anchors.fill: parent; onClicked: Suggest.accept() }
            }
            Rectangle {
                id: no
                width: 30; height: 30; radius: 15
                anchors.right: parent.right; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter
                color: nm.containsMouse ? Qt.rgba(1, 1, 1, 0.2) : Qt.rgba(1, 1, 1, 0.1)
                Sym { anchors.centerIn: parent; icon: "close"; size: 16; color: Qt.rgba(1, 1, 1, 0.8) }
                MouseArea { id: nm; anchors.fill: parent; hoverEnabled: true; onClicked: Suggest.next() }
            }
        }
        onVisibleChanged: if (!visible) Suggest.hovered = false
    }
}
