import QtQuick
import Quickshell
import Quickshell.Io
import qs
import qs.services
import qs.components

// Super+V clipboard history (cliphist) and Super+. emoji, in one glass card.
Overlay {
    id: ov
    readonly property string mode: Ui.picker
    open: mode === "clipboard" || mode === "emoji"
    keyCatcher: false
    onCloseRequested: Ui.picker = ""
    property int sel: 0
    property var clips: []          // [{id, text, image}]
    property var emoji: []          // [{c, words}]
    readonly property bool isEmoji: mode === "emoji" || (mode === "" && lastMode === "emoji")
    property string lastMode: "clipboard"
    onModeChanged: if (mode === "clipboard" || mode === "emoji") { lastMode = mode; field.text = ""; sel = 0; if (mode === "clipboard") clipProc.running = true; field.focusNow(); }

    Process {
        id: clipProc
        command: ["cliphist", "list"]
        stdout: StdioCollector {
            onStreamFinished: {
                ov.clips = text.split("\n").filter(l => l.includes("\t")).slice(0, 200).map(l => {
                    const i = l.indexOf("\t"), body = l.slice(i + 1);
                    const img = body.match(/^\[\[ binary data (.+?) \]\]$/);
                    return { id: l.slice(0, i), text: img ? "Image · " + img[1] : body, image: !!img };
                });
            }
        }
    }
    FileView {
        path: Quickshell.shellDir + "/data/emoji.txt"
        onLoaded: {
            ov.emoji = text().split("\n").filter(l => l.trim()).map(l => { const s = l.indexOf(" "); return { c: l.slice(0, s), words: l.slice(s + 1).toLowerCase() }; });
        }
    }

    readonly property var shown: {
        const q = field.text.trim().toLowerCase();
        if (isEmoji) return (q ? emoji.filter(e => e.words.includes(q)) : emoji).slice(0, 240);
        return q ? clips.filter(c => c.text.toLowerCase().includes(q)) : clips;
    }
    onShownChanged: sel = 0
    function pick(i) {
        const it = shown[i]; if (!it) return;
        Ui.picker = "";
        if (isEmoji) Quickshell.execDetached(["wl-copy", it.c]);
        else Quickshell.execDetached(["bash", "-c", `printf '%s' "$1" | cliphist decode | wl-copy`, "_", it.id]);
    }
    readonly property int cols: 10

    Glass {
        strong: true
        width: Math.min(isEmoji ? 600 : 660, parent.width - 40)
        Spring { id: cardH; target: Math.min(560, field.height + 14 + (ov.isEmoji ? grid.contentHeight : list.contentHeight) + 8); k: 260; c: 25; precision: 0.3 }
        height: cardH.value
        x: (parent.width - width) / 2
        y: parent.height * 0.15
        radius: Theme.r(28)
        clip: true
        MouseArea { anchors.fill: parent }

        SearchField {
            id: field
            width: parent.width
            icon: ov.isEmoji ? "mood" : "content_paste"
            placeholder: ov.isEmoji ? "Search emoji" : "Search clipboard history"
            onCancel: Ui.picker = ""
            onGoDown: ov.sel = Math.min(ov.sel + (ov.isEmoji ? ov.cols : 1), ov.shown.length - 1)
            onGoUp: ov.sel = Math.max(ov.sel - (ov.isEmoji ? ov.cols : 1), 0)
            onSubmit: ov.pick(ov.sel)
        }
        Rectangle { y: field.height; width: parent.width; height: 1; color: Theme.line }

        ListView {
            id: list
            visible: !ov.isEmoji
            y: field.height + 7; x: 8; width: parent.width - 16
            height: parent.height - y - 8
            clip: true; spacing: 2
            model: ov.isEmoji ? [] : ov.shown
            currentIndex: ov.sel
            onCurrentIndexChanged: positionViewAtIndex(currentIndex, ListView.Contain)
            delegate: Rectangle {
                required property var modelData
                required property int index
                width: list.width; height: 46; radius: Theme.r(14)
                color: index === ov.sel ? Theme.tileHover : (cm.containsMouse ? Theme.tile : "transparent")
                Row {
                    anchors.fill: parent; anchors.leftMargin: 14; spacing: 12
                    Sym { icon: modelData.image ? "image" : "notes"; size: 18; color: Theme.sub; anchors.verticalCenter: parent.verticalCenter }
                    Txt { width: parent.width - 60; text: modelData.text.replace(/\s+/g, " "); anchors.verticalCenter: parent.verticalCenter }
                }
                MouseArea { id: cm; anchors.fill: parent; hoverEnabled: true; onClicked: ov.pick(index) }
            }
            Txt { visible: ov.shown.length === 0; anchors.centerIn: parent; text: "Nothing here yet"; color: Theme.sub }
        }

        GridView {
            id: grid
            visible: ov.isEmoji
            y: field.height + 7; x: 10; width: parent.width - 20
            height: parent.height - y - 8
            cellWidth: width / ov.cols; cellHeight: cellWidth
            clip: true
            model: ov.isEmoji ? ov.shown : []
            currentIndex: ov.sel
            onCurrentIndexChanged: positionViewAtIndex(currentIndex, GridView.Contain)
            delegate: Rectangle {
                required property var modelData
                required property int index
                width: grid.cellWidth; height: grid.cellHeight; radius: Theme.r(14)
                color: index === ov.sel ? Theme.tileHover : (em.containsMouse ? Theme.tile : "transparent")
                Spring { id: es; target: em.pressed ? 0.85 : (em.containsMouse ? 1.15 : 1); k: 300; c: 22; precision: 0.001 }
                scale: es.value
                Text { anchors.centerIn: parent; text: modelData.c; font.pixelSize: 28 }
                MouseArea { id: em; anchors.fill: parent; hoverEnabled: true; onClicked: ov.pick(index) }
            }
        }
    }
}
