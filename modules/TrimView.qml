import QtQuick
import Quickshell
import qs
import qs.services
import qs.components

// Cutting a screen recording before you send it (services/Trim.qml): drag the two ends, see it play,
// save it as a small video or a GIF. Space plays, Enter saves the video.
Overlay {
    id: ov
    open: Ui.picker === "trim"
    dim: 0.5
    onCloseRequested: Trim.close()
    onKeyPressed: (e) => {
        if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter) Trim.save("video");
        else if (e.key === Qt.Key_Space) play.item?.toggle();
    }
    component Btn2: Rectangle {
        id: b
        property string text
        property bool main: false
        signal clicked()
        opacity: enabled ? 1 : 0.45
        width: bT.implicitWidth + 36; height: 38; radius: Theme.r(19)
        color: main ? (bM.pressed ? Qt.darker(Theme.fill, 1.15) : Theme.fill) : bM.containsMouse ? Theme.tileHover : Theme.tile
        Txt { id: bT; anchors.centerIn: parent; text: b.text; font.pixelSize: 14; font.weight: b.main ? Font.DemiBold : Font.Normal; color: b.main ? Theme.inverse : Theme.text }
        MouseArea { id: bM; anchors.fill: parent; hoverEnabled: true; onClicked: b.clicked() }
    }

    Glass {
        strong: true
        radius: Theme.r(28)
        anchors.centerIn: parent
        width: 760
        height: stage.height + 236
        MouseArea { anchors.fill: parent }          // clicks on the card don't close it

        Column {
            x: 24; y: 18; width: parent.width - 48
            Txt { text: "Trim the recording"; font.pixelSize: 17; font.weight: Font.DemiBold }
            Txt { width: parent.width; elide: Text.ElideRight; font.pixelSize: 12; color: Theme.sub
                  text: Trim.error || "Drag the ends. It's saved as a new file, small enough for a chat; the recording stays as it is" }
        }
        Rectangle {
            id: stage
            readonly property real k: Trim.w > 0 ? Trim.h / Trim.w : 9 / 16
            x: 24; y: 72; width: parent.width - 48
            height: Math.min(width * k, ov.height - 380)
            radius: Theme.r(14); color: "#000000"; clip: true
            Loader {
                id: play
                anchors.fill: parent
                active: ov.open && Trim.length > 0
                source: "../components/TrimPlayer.qml"
                onLoaded: { item.path = Trim.path; item.from = Qt.binding(() => Trim.from); item.to = Qt.binding(() => Trim.to); }
            }
            MouseArea { id: sm; anchors.fill: parent; hoverEnabled: true; onClicked: play.item?.toggle() }
            Rectangle {
                anchors.centerIn: parent; width: 58; height: 58; radius: 29; color: Qt.rgba(0, 0, 0, 0.55)
                visible: Trim.length > 0 && (!play.item?.playing || sm.containsMouse)
                Sym { anchors.centerIn: parent; icon: play.item?.playing ? "pause" : "play_arrow"; size: 32; fill: true; color: "white" }
            }
            Txt { visible: Trim.looking; anchors.centerIn: parent; text: "Opening…"; color: "white"; font.pixelSize: 13 }
        }
        Item {      // the strip with the two ends
            id: strip
            readonly property real px: Trim.length > 0 ? width / Trim.length : 0
            x: 34; width: parent.width - 68; height: 54
            anchors.top: stage.bottom; anchors.topMargin: 16
            opacity: Trim.length > 0 ? 1 : 0.4
            Rectangle { anchors.fill: parent; radius: Theme.r(8); color: Theme.tile }
            Row { anchors.fill: parent
                Repeater { model: Trim.pics
                    Image { required property string modelData; width: strip.width / Math.max(1, Trim.pics.length); height: strip.height
                            source: "file://" + modelData; fillMode: Image.PreserveAspectCrop; cache: false; asynchronous: true } } }
            Rectangle { width: Trim.from * strip.px; height: parent.height; color: Qt.rgba(0, 0, 0, 0.62) }
            Rectangle { x: Trim.to * strip.px; width: strip.width - x; height: parent.height; color: Qt.rgba(0, 0, 0, 0.62) }
            Rectangle { x: Trim.from * strip.px; width: (Trim.to - Trim.from) * strip.px; height: parent.height; color: "transparent"; border.width: 3; border.color: "#ffd60a"; radius: Theme.r(6) }
            Rectangle { visible: !!play.item; x: Math.max(Trim.from, Math.min(Trim.to, play.item?.at ?? 0)) * strip.px - 1; width: 2; height: parent.height; color: "white" }
            MouseArea { anchors.fill: parent; onPressed: (m) => play.item?.seek(Math.max(Trim.from, Math.min(Trim.to, m.x / strip.px))) }
            Repeater {
                model: 2
                Rectangle {
                    id: end
                    required property int index
                    readonly property real at: index ? Trim.to : Trim.from
                    x: at * strip.px - (index ? 0 : width); y: -3; width: 14; height: strip.height + 6; radius: Theme.r(5); color: "#ffd60a"
                    Rectangle { anchors.centerIn: parent; width: 2; height: 18; radius: 1; color: "#5a4a00" }
                    MouseArea {
                        anchors.fill: parent; anchors.margins: -6; cursorShape: Qt.SizeHorCursor; preventStealing: true
                        onPositionChanged: (m) => {
                            if (!pressed || strip.px <= 0) return;
                            const s = mapToItem(strip, m.x, 0).x / strip.px, gap = Math.min(0.5, Trim.length);
                            if (end.index) Trim.to = Math.max(Trim.from + gap, Math.min(Trim.length, s)); else Trim.from = Math.max(0, Math.min(Trim.to - gap, s));
                            play.item?.seek(end.index ? Trim.to : Trim.from);
                        }
                    }
                }
            }
        }
        Txt { x: 34; anchors.top: strip.bottom; anchors.topMargin: 10; font.pixelSize: 12; color: Theme.sub; visible: Trim.length > 0
              text: Trim.clock(Trim.from) + " – " + Trim.clock(Trim.to) + " · " + Trim.clock(Trim.to - Trim.from) + " long" }
        Row {
            anchors { right: parent.right; rightMargin: 22; bottom: parent.bottom; bottomMargin: 18 }
            spacing: 10
            Btn2 { text: "Cancel"; onClicked: Trim.close() }
            Btn2 { text: "Save as GIF"; enabled: Trim.length > 0; onClicked: Trim.save("gif") }
            Btn2 { text: "Save video"; main: true; enabled: Trim.length > 0; onClicked: Trim.save("video") }
        }
    }
}
