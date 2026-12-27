import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Widgets
import qs
import qs.services
import qs.components

// Time Machine: earlier versions of a file or folder (and, for a folder, what was deleted from
// it), from the Btrfs snapshots taken every hour. Restoring moves the current one to the Trash
// first, so even a restore can be undone. From Dolphin's right-click menu, Quick Look, or:
//   qs -c daimler ipc call timemachine open <path>
Overlay {
    id: tm
    open: Ui.versionsOf !== ""
    dim: 0.45
    onCloseRequested: Ui.versionsOf = ""
    property var data: null
    property var gone: null
    property string tab: "versions"      // versions | deleted (folders)
    property string msg: ""
    property string busy: ""
    property string armed: ""            // a folder's Restore asks once more (it replaces everything in it)
    IpcHandler { target: "timemachine"; function open(path: string): void { Ui.closeAll(); Ui.quickLook = ""; Ui.versionsOf = path; } }
    Connections { target: Ui; function onVersionsOfChanged() {
        if (!Ui.versionsOf) return;
        tm.data = null; tm.gone = null; tm.msg = ""; tm.tab = "versions"; tm.armed = "";
        verP.running = true;
    } }
    Process { id: verP; command: ["python3", "-I", Quickshell.shellDir + "/scripts/timemachine.py", "versions", Ui.versionsOf]
              stdout: StdioCollector { onStreamFinished: { try { tm.data = JSON.parse(text); if (tm.data.dir) delP.running = true; } catch (e) {} } } }
    Process { id: delP; command: ["python3", "-I", Quickshell.shellDir + "/scripts/timemachine.py", "deleted", Ui.versionsOf]
              stdout: StdioCollector { onStreamFinished: { try { tm.gone = JSON.parse(text); } catch (e) {} } } }
    Process { id: resP
              stdout: StdioCollector { onStreamFinished: { try { const r = JSON.parse(text);
                  tm.msg = r.ok ? (tm.busy === "copy" ? "Saved as “" + r.path.split("/").pop() + "”" : "Put back. The one from before is in the Trash")
                                : "That didn't work: " + (r.error || "unknown problem");
                  if (r.ok) { verP.running = true; if (tm.data?.dir) delP.running = true; } } catch (e) {} tm.busy = ""; } } }
    function restore(src, dest, mode) { tm.busy = mode; tm.msg = ""; resP.command = ["python3", "-I", Quickshell.shellDir + "/scripts/timemachine.py", "restore", src, dest, mode]; resP.running = true; }

    component Act: Rectangle {
        property string icon; property string label; property bool primary: false
        signal clicked()
        width: ar.implicitWidth + (label ? 24 : 18); height: 32; radius: Theme.r(16)
        color: primary ? Theme.fill : am.containsMouse ? Theme.tileHover : Theme.tile
        Row { id: ar; anchors.centerIn: parent; spacing: 6
            Sym { icon: parent.parent.icon; size: 16; color: parent.parent.primary ? Theme.inverse : Theme.text; anchors.verticalCenter: parent.verticalCenter }
            Txt { visible: text !== ""; text: parent.parent.label; font.pixelSize: 12; font.weight: Font.DemiBold; color: parent.parent.primary ? Theme.inverse : Theme.text; anchors.verticalCenter: parent.verticalCenter } }
        MouseArea { id: am; anchors.fill: parent; hoverEnabled: true; onClicked: parent.clicked() }
    }

    Glass {
        id: card
        strong: true
        radius: Theme.r(28)
        width: Math.min(tm.width - 160, 760)
        height: Math.min(tm.height - 140, 640)
        x: (tm.width - width) / 2; y: (tm.height - height) / 2
        MouseArea { anchors.fill: parent }

        Row {
            id: head
            x: 22; y: 20; spacing: 12
            width: parent.width - 44 - closeA.width
            Rectangle { width: 40; height: 40; radius: Theme.r(12); color: Theme.accent; anchors.verticalCenter: parent.verticalCenter
                Sym { anchors.centerIn: parent; icon: "history"; size: 24; color: Theme.onAccent } }
            Column {
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width - 52
                Txt { width: parent.width; text: tm.data ? "Earlier versions of “" + tm.data.name + "”" : "Looking back in time…"; font.pixelSize: 17; font.weight: Font.DemiBold; elide: Text.ElideMiddle }
                Txt { width: parent.width; elide: Text.ElideRight; font.pixelSize: 12; color: Theme.sub
                      text: !tm.data ? "" : (tm.data.exists ? "Now: " + (tm.data.current.size ? tm.data.current.size + " · " : "") + "changed " + tm.data.current.saved : "It's not there now")
                            + " · " + tm.data.snapshots + " snapshots, one every hour" }
            }
        }
        Act { id: closeA; icon: "close"; label: ""; anchors.right: parent.right; anchors.rightMargin: 18; y: 24; onClicked: Ui.versionsOf = "" }

        // folders: versions of the folder, or what was deleted from it
        Row {
            id: tabs
            visible: !!tm.data?.dir
            x: 22; anchors.top: head.bottom; anchors.topMargin: 14; spacing: 6
            Repeater {
                model: [["versions", "Earlier versions"], ["deleted", "Deleted from here" + (tm.gone ? " · " + tm.gone.items.length : "")]]
                Rectangle {
                    required property var modelData
                    width: tl.implicitWidth + 24; height: 30; radius: Theme.r(15)
                    color: tm.tab === modelData[0] ? Theme.fill : tmh.containsMouse ? Theme.tileHover : Theme.tile
                    Txt { id: tl; anchors.centerIn: parent; text: parent.modelData[1]; font.pixelSize: 12; font.weight: Font.DemiBold; color: tm.tab === parent.modelData[0] ? Theme.inverse : Theme.text }
                    MouseArea { id: tmh; anchors.fill: parent; hoverEnabled: true; onClicked: tm.tab = parent.modelData[0] }
                }
            }
        }

        Txt {
            id: note
            x: 22; width: parent.width - 44
            anchors.bottom: parent.bottom; anchors.bottomMargin: 16
            text: tm.busy ? "Working…" : tm.msg || "Restore puts the current one in the Trash first, so nothing is ever lost"
            font.pixelSize: 12; color: tm.msg.startsWith("That didn't") ? "#ff453a" : Theme.sub; wrapMode: Text.WordWrap
        }

        ListView {
            id: list
            anchors { left: parent.left; right: parent.right; top: tabs.visible ? tabs.bottom : head.bottom; bottom: note.top; margins: 14; topMargin: 14; bottomMargin: 10 }
            clip: true; spacing: 4
            boundsBehavior: Flickable.StopAtBounds
            model: tm.tab === "deleted" ? (tm.gone?.items ?? []) : (tm.data?.versions ?? [])
            delegate: Rectangle {
                id: vr
                required property var modelData
                required property int index
                width: ListView.view.width; height: 56; radius: Theme.r(14)
                color: vh.containsMouse ? Theme.ink(0.07) : "transparent"
                readonly property bool del: tm.tab === "deleted"
                readonly property string dest: del ? tm.data.path + "/" + modelData.name : tm.data.path
                MouseArea { id: vh; anchors.fill: parent; hoverEnabled: true; onDoubleClicked: Ui.quickLook = vr.modelData.path }
                Sym { x: 12; anchors.verticalCenter: parent.verticalCenter; icon: vr.modelData.dir ? "folder" : vr.del ? "draft" : "schedule"; size: 22; color: Theme.sub }
                Column {
                    x: 46; anchors.verticalCenter: parent.verticalCenter
                    width: parent.width - 46 - vacts.width - 16
                    Txt { width: parent.width; elide: Text.ElideMiddle; font.pixelSize: 14
                          text: vr.del ? vr.modelData.name : "Saved " + vr.modelData.saved }
                    Txt { width: parent.width; elide: Text.ElideRight; font.pixelSize: 12; color: Theme.sub
                          text: vr.del ? "Last seen " + vr.modelData.lastSeen + (vr.modelData.size ? " · " + vr.modelData.size : "")
                                       : (vr.modelData.size ? vr.modelData.size + " · " : "") + "from the snapshot of " + vr.modelData.taken }
                }
                Row {
                    id: vacts
                    anchors.right: parent.right; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter
                    spacing: 6
                    Act { icon: "visibility"; label: ""; onClicked: Ui.quickLook = vr.modelData.path }
                    Act { icon: "content_copy"; label: "Save a copy"; visible: !vr.del && tm.data.exists; onClicked: tm.restore(vr.modelData.path, vr.dest, "copy") }
                    Act { icon: "settings_backup_restore"; primary: true
                          label: vr.del ? "Put back" : tm.armed === vr.modelData.path ? "Replace all — sure?" : "Restore"
                          onClicked: {
                              if (!vr.del && vr.modelData.dir && tm.armed !== vr.modelData.path) { tm.armed = vr.modelData.path; return; }
                              tm.armed = ""; tm.restore(vr.modelData.path, vr.dest, "replace");
                          } }
                }
            }
            Txt {
                anchors.centerIn: parent; width: parent.width - 60; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.WordWrap
                visible: !!tm.data && list.count === 0
                text: tm.tab === "deleted" ? (tm.gone ? "Nothing was deleted from this folder recently" : "Looking…")
                                           : "No other versions: what is there now is the same as in all " + (tm.data?.snapshots ?? 0) + " snapshots"
                color: Theme.sub; font.pixelSize: 13
            }
            WheelHandler { onWheel: (e) => list.contentY = Math.max(0, Math.min(Math.max(0, list.contentHeight - list.height), list.contentY - (e.pixelDelta.y || e.angleDelta.y / 120 * 80))) }
        }
    }
}
