import QtQuick
import Quickshell
import qs
import qs.services
import qs.components

// The last two texts you copied, side by side ("compare" in search; services/Dev.qml,
// scripts/devcompare.py): what was copied first on the left, last on the right. Esc closes it.
Overlay {
    id: ov
    open: Ui.picker === "compare"
    dim: 0.45
    onCloseRequested: Ui.picker = ""
    onOpenChanged: if (open) lv.positionViewAtBeginning()
    onKeyPressed: (e) => {
        if (e.key === Qt.Key_Down) lv.flick(0, -900); else if (e.key === Qt.Key_Up) lv.flick(0, 900);
        else if (e.key === Qt.Key_PageDown) lv.flick(0, -2600); else if (e.key === Qt.Key_PageUp) lv.flick(0, 2600);
    }
    readonly property var d: Dev.compared
    readonly property color red: Theme.light ? "#c62a2f" : "#ff8a8d"
    readonly property color green: Theme.light ? "#18794e" : "#5fd49a"

    Glass {
        strong: true
        radius: Theme.r(28)
        width: Math.min(ov.width - 160, 1200)
        height: ov.d?.same ? 240 : Math.min(ov.height - 140, Math.max(260, 120 + lv.contentHeight))
        anchors.centerIn: parent
        MouseArea { anchors.fill: parent }          // clicks on the card don't close it

        Row {
            id: head
            x: 22; y: 18; spacing: 12
            Sym { icon: "difference"; size: 26; anchors.verticalCenter: parent.verticalCenter }
            Column {
                Txt { text: "The last two copies"; font.pixelSize: 17; font.weight: Font.DemiBold }
                Txt { font.pixelSize: 12; color: Theme.sub
                      text: !ov.d ? "" : [ov.d.same ? "" : ov.d.removed + (ov.d.removed === 1 ? " line" : " lines") + " out, " + ov.d.added + " in", ov.d.note].filter(x => x).join(" · ") }
            }
        }
        Row {
            anchors.right: parent.right; anchors.rightMargin: 18; y: 22; spacing: 8
            Rectangle {
                visible: !!ov.d && !ov.d.same
                width: cpT.implicitWidth + 28; height: 34; radius: Theme.r(17); color: cpM.containsMouse ? Theme.tileHover : Theme.tile
                Txt { id: cpT; anchors.centerIn: parent; text: "Copy as a patch"; font.pixelSize: 13; font.weight: Font.DemiBold }
                MouseArea { id: cpM; anchors.fill: parent; hoverEnabled: true
                            onClicked: { Quickshell.execDetached(["sh", "-c", 'python3 -I "$1" patch | wl-copy', "_", Dev.scripts + "devcompare.py"]); Ui.picker = ""; } }
            }
            Rectangle {
                width: 34; height: 34; radius: Theme.r(17); color: clM.containsMouse ? Theme.tileHover : Theme.tile
                Sym { anchors.centerIn: parent; icon: "close"; size: 17 }
                MouseArea { id: clM; anchors.fill: parent; hoverEnabled: true; onClicked: Ui.picker = "" }
            }
        }
        Column {
            visible: !!ov.d?.same
            anchors.centerIn: parent; anchors.verticalCenterOffset: 22; spacing: 8
            Sym { anchors.horizontalCenter: parent.horizontalCenter; icon: "check_circle"; size: 40; color: ov.green }
            Txt { text: "They're the same"; font.pixelSize: 16; font.weight: Font.Medium }
        }
        Row {
            id: names
            visible: !ov.d?.same
            x: 18; y: 72; width: parent.width - 36
            Txt { width: parent.width / 2; leftPadding: 52; text: "Copied first"; font.pixelSize: 12; color: Theme.sub }
            Txt { width: parent.width / 2; leftPadding: 52; text: "Copied last"; font.pixelSize: 12; color: Theme.sub }
        }
        ListView {
            id: lv
            visible: !ov.d?.same
            anchors { left: parent.left; right: parent.right; top: names.bottom; bottom: parent.bottom; margins: 18; topMargin: 6 }
            clip: true; boundsBehavior: Flickable.StopAtBounds
            model: ov.d?.rows ?? []
            component Side: Rectangle {
                id: sd
                property int n
                property string t
                property string mark              // "-" | "+" | ""
                color: mark === "" ? "transparent" : Qt.alpha(mark === "-" ? ov.red : ov.green, 0.14)
                height: parent.height
                Txt { x: 4; y: 2; width: 36; horizontalAlignment: Text.AlignRight; text: sd.n || ""; font.family: "monospace"; font.pixelSize: 12; color: Theme.sub }
                Txt { id: body; x: 52; y: 2; width: sd.width - 60; text: sd.t; textFormat: Text.StyledText; wrapMode: Text.WrapAnywhere; elide: Text.ElideNone
                      font.family: "monospace"; font.pixelSize: 13; color: sd.mark === "-" ? ov.red : sd.mark === "+" ? ov.green : Theme.text }
                property real need: body.implicitHeight + 4
            }
            delegate: Item {
                id: row
                required property var modelData
                readonly property string k: modelData.k
                width: ListView.view.width
                height: k === "skip" ? 26 : Math.max(l.need, r.need, 21)
                Rectangle { visible: row.k === "skip"; anchors.fill: parent; anchors.topMargin: 2; anchors.bottomMargin: 2; radius: 6; color: Theme.ink(0.06)
                            Txt { anchors.centerIn: parent; text: row.modelData.at + " lines the same"; font.pixelSize: 11; color: Theme.sub } }
                Side { id: l; visible: row.k !== "skip"; width: parent.width / 2 - 2; n: row.modelData.a; t: row.k === "skip" ? "" : row.modelData.at; mark: row.k === "del" || row.k === "change" ? "-" : "" }
                Side { id: r; visible: row.k !== "skip"; x: parent.width / 2 + 2; width: parent.width / 2 - 2; n: row.modelData.b; t: row.modelData.bt; mark: row.k === "add" || row.k === "change" ? "+" : "" }
            }
        }
    }
}
