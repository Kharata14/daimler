import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Widgets
import qs
import qs.services
import qs.components

// Quick Look: a big preview of a file without opening an app. Pictures, PDFs (first pages),
// videos and music (play right here), text and code, folders. Space or Esc closes it.
// From the shelf, the app library's files, Dolphin's right-click menu, or:
//   qs -c daimler ipc call quicklook open <path>
Overlay {
    id: ov
    open: Ui.quickLook !== ""
    dim: 0.45
    onCloseRequested: Ui.quickLook = ""
    onKeyPressed: (e) => { if (e.key === Qt.Key_Space) { Ui.quickLook = ""; e.accepted = true; } else if (e.key === Qt.Key_Return) open_(); }
    property var info: null
    function open_() { if (info) { Quickshell.execDetached(["xdg-open", info.path]); Ui.quickLook = ""; } }
    IpcHandler { target: "quicklook"; function open(path: string): void { Ui.closeAll(); Ui.quickLook = path; } }
    Connections { target: Ui; function onQuickLookChanged() { if (Ui.quickLook) { ov.info = null; proc.running = true; } } }
    Process {
        id: proc
        command: ["python3", "-I", Quickshell.shellDir + "/scripts/quicklook.py", Ui.quickLook]
        stdout: StdioCollector { onStreamFinished: { try { ov.info = JSON.parse(text); } catch (e) {} } }
    }
    readonly property string kind: info?.kind ?? ""

    Glass {
        id: card
        strong: true
        radius: Theme.r(28)
        width: Math.min(ov.width - 160, 1000)
        height: Math.min(ov.height - 140, 740)
        x: (ov.width - width) / 2; y: (ov.height - height) / 2
        MouseArea { anchors.fill: parent }   // clicks on the card don't close it

        // ---- top: what it is, and what you can do with it
        Row {
            id: head
            x: 22; y: 18; spacing: 12
            width: parent.width - 44 - acts.width
            IconImage { implicitSize: 36; anchors.verticalCenter: parent.verticalCenter
                        source: Quickshell.iconPath(ov.kind === "folder" ? "folder" : ov.kind === "pdf" ? "application-pdf" : ov.kind === "image" ? "image-x-generic"
                                : ov.kind === "video" ? "video-x-generic" : ov.kind === "audio" ? "audio-x-generic" : ov.kind === "text" ? "text-x-generic" : "unknown", "unknown") }
            Column {
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width - 50
                Txt { width: parent.width; text: ov.info?.name ?? "…"; font.pixelSize: 17; font.weight: Font.DemiBold; elide: Text.ElideMiddle }
                Txt { text: ov.info ? (ov.info.size ?? "") + (ov.info.modified ? "  ·  " + ov.info.modified : "") : ""; font.pixelSize: 12; color: Theme.sub }
            }
        }
        Row {
            id: acts
            anchors.right: parent.right; anchors.rightMargin: 18; y: 22; spacing: 8
            component Act: Rectangle {
                property string icon; property string label; property bool primary: false
                signal clicked()
                width: ar.implicitWidth + 24; height: 34; radius: Theme.r(17)
                color: primary ? Theme.fill : am.containsMouse ? Theme.tileHover : Theme.tile
                Row { id: ar; anchors.centerIn: parent; spacing: 6
                    Sym { icon: parent.parent.icon; size: 17; color: parent.parent.primary ? Theme.inverse : Theme.text; anchors.verticalCenter: parent.verticalCenter }
                    Txt { text: parent.parent.label; font.pixelSize: 13; font.weight: Font.DemiBold; color: parent.parent.primary ? Theme.inverse : Theme.text; anchors.verticalCenter: parent.verticalCenter } }
                MouseArea { id: am; anchors.fill: parent; hoverEnabled: true; onClicked: parent.clicked() }
            }
            Act { icon: "inventory_2"; label: "Keep"; visible: !!ov.info && ov.kind !== "missing"; onClicked: Shelf.addPath(ov.info.path) }
            Act { icon: "folder_open"; label: "Show in folder"; visible: !!ov.info && ov.kind !== "missing"
                  onClicked: { Quickshell.execDetached(["dbus-send", "--session", "--type=method_call", "--dest=org.freedesktop.FileManager1", "/org/freedesktop/FileManager1",
                                                         "org.freedesktop.FileManager1.ShowItems", "array:string:file://" + ov.info.path, "string:"]); Ui.quickLook = ""; } }
            Act { icon: "history"; label: "Earlier versions"; visible: !!ov.info && !String(ov.info.path).includes("/.snapshots/")
                  onClicked: { const p = ov.info?.path ?? Ui.quickLook; Ui.quickLook = ""; Ui.versionsOf = p; } }
            Act { icon: "open_in_new"; label: "Open"; primary: true; visible: !!ov.info && ov.kind !== "missing"; onClicked: ov.open_() }
            Act { icon: "close"; label: ""; width: 34; onClicked: Ui.quickLook = "" }
        }

        // ---- the preview
        Item {
            id: body
            anchors { left: parent.left; right: parent.right; top: head.bottom; bottom: parent.bottom; margins: 18; topMargin: 16 }
            clip: true
            Sym { visible: !ov.info; anchors.centerIn: parent; icon: "progress_activity"; size: 32; color: Theme.sub
                  RotationAnimator on rotation { running: !ov.info && ov.open; from: 0; to: 360; duration: 900; loops: Animation.Infinite } }

            Image {
                visible: ov.kind === "image"
                anchors.fill: parent
                source: ov.kind === "image" ? "file://" + ov.info.path : ""
                fillMode: Image.PreserveAspectFit; asynchronous: true; smooth: true; mipmap: true
                sourceSize: Qt.size(2000, 2000)
            }
            Flickable {   // PDF: the first pages, one under the other
                visible: ov.kind === "pdf"
                anchors.fill: parent
                contentHeight: pages.implicitHeight; clip: true; boundsBehavior: Flickable.StopAtBounds
                Column {
                    id: pages
                    width: parent.width; spacing: 14
                    Repeater {
                        model: ov.kind === "pdf" ? ov.info.pages : []
                        Image { required property string modelData; anchors.horizontalCenter: parent.horizontalCenter
                                width: Math.min(pages.width, 760); fillMode: Image.PreserveAspectFit; source: "file://" + modelData; asynchronous: true; smooth: true }
                    }
                    Txt { visible: ov.kind === "pdf" && (ov.info.pages?.length ?? 0) >= 6; anchors.horizontalCenter: parent.horizontalCenter
                          text: "Open it to read the rest"; color: Theme.sub; font.pixelSize: 13; bottomPadding: 10 }
                }
            }
            Flickable {   // text and code
                visible: ov.kind === "text"
                anchors.fill: parent
                contentHeight: tx.implicitHeight; contentWidth: width; clip: true; boundsBehavior: Flickable.StopAtBounds
                Rectangle { anchors.fill: parent; color: Theme.ink(0.05); radius: Theme.r(14) }
                TextEdit {
                    id: tx
                    width: parent.width; padding: 16
                    readOnly: true; selectByMouse: true; wrapMode: TextEdit.Wrap
                    text: ov.kind === "text" ? ov.info.text : ""
                    color: Theme.text; selectionColor: Theme.accent
                    font.family: "monospace"; font.pixelSize: 13
                }
            }
            Flickable {   // folder: what's inside
                visible: ov.kind === "folder"
                anchors.fill: parent
                contentHeight: fl.implicitHeight; clip: true; boundsBehavior: Flickable.StopAtBounds
                Flow {
                    id: fl
                    width: parent.width; spacing: 10
                    Repeater {
                        model: ov.kind === "folder" ? ov.info.entries : []
                        Column {
                            required property var modelData
                            width: 104; spacing: 4
                            IconImage { anchors.horizontalCenter: parent.horizontalCenter; implicitSize: 56
                                        source: Quickshell.iconPath(parent.modelData.dir ? "folder" : "unknown", "unknown") }
                            Txt { width: parent.width; horizontalAlignment: Text.AlignHCenter; text: parent.modelData.name; font.pixelSize: 12; elide: Text.ElideMiddle }
                        }
                    }
                }
            }
            Loader {   // video / music: plays right here
                anchors.fill: parent
                active: ov.open && (ov.kind === "video" || ov.kind === "audio")
                source: Qt.resolvedUrl("../components/QlMedia.qml")
                onLoaded: { item.path = ov.info.path; item.video = ov.kind === "video"; item.poster = ov.info.thumb ?? ""; }
            }
            Column {   // anything else
                visible: ov.kind === "other" || ov.kind === "missing"
                anchors.centerIn: parent; spacing: 12
                IconImage { anchors.horizontalCenter: parent.horizontalCenter; implicitSize: 128
                            source: Quickshell.iconPath(ov.kind === "missing" ? "dialog-warning" : "unknown", "unknown") }
                Txt { anchors.horizontalCenter: parent.horizontalCenter; text: ov.kind === "missing" ? "This file isn't there any more" : "No preview for this kind of file"; color: Theme.sub }
            }
        }
    }
}
