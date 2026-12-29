import QtQuick
import QtQuick.Layouts
import QtQuick.Shapes
import Quickshell
import Quickshell.Io
import Quickshell.Widgets
import Quickshell.Bluetooth
import qs
import qs.services
import qs.components

// Widgets on the blurred background while Control Center is open: clock, calendar, Atlas,
// battery & devices, now playing. They spring in from the left, one after another.
Item {
    id: root
    property bool open: false

    component Card: Glass {
        id: card
        property int idx: 0
        property bool armed: false
        Connections { target: root; function onOpenChanged() { if (root.open) arm.restart(); else { arm.stop(); card.armed = false; } } }
        Timer { id: arm; interval: 60 + card.idx * 45; onTriggered: card.armed = true }
        Spring { id: cs; target: card.armed ? 1 : 0; k: 220; c: 22; precision: 0.002 }
        radius: Theme.r(28)
        opacity: Math.max(0, Math.min(1, cs.value))
        transform: Translate { x: -36 * (1 - cs.value) }
        scale: 0.96 + 0.04 * cs.value
    }

    // ------------------------------------------------------------------ clock
    Column {
        id: clockCol
        x: 44; y: 60
        property bool armed: false
        Connections { target: root; function onOpenChanged() { if (root.open) clockArm.restart(); else { clockArm.stop(); clockCol.armed = false; } } }
        Timer { id: clockArm; interval: 20; onTriggered: clockCol.armed = true }
        Spring { id: clS; target: clockCol.armed ? 1 : 0; k: 220; c: 22; precision: 0.002 }
        opacity: Math.max(0, Math.min(1, clS.value))
        transform: Translate { y: -20 * (1 - clS.value) }
        Txt { id: bigDate; font.pixelSize: 24; font.weight: Font.Medium; color: Theme.ink(0.85) }
        Txt { id: bigTime; font.pixelSize: 118; font.weight: Font.DemiBold; font.letterSpacing: -4 }
        Timer { running: root.open; repeat: true; interval: 1000; triggeredOnStart: true
            onTriggered: { const d = new Date(); bigTime.text = Qt.formatTime(d, Ui.timeFmt); bigDate.text = Qt.formatDate(d, "dddd, d MMMM"); } }
    }

    // the Atlas widget grows out of its card into the whole widget area (and back)
    readonly property bool chatOpen: Ui.atlasChat && root.open
    onOpenChanged: if (!open) Ui.atlasChat = false
    Spring { id: ex; target: root.chatOpen ? 1 : 0; k: root.chatOpen ? 230 : 420; c: root.chatOpen ? 25 : 42; precision: 0.002 }   // closing: quick, no wobble

    GridLayout {
        id: grid
        x: 44; y: clockCol.y + clockCol.height + 22
        enabled: !root.chatOpen
        opacity: 1 - Math.min(1, ex.value * 1.4)
        scale: 1 - 0.03 * ex.value
        columns: 2
        rowSpacing: 18; columnSpacing: 18

        // ------------------------------------------------------------- calendar
        Card {
            idx: 1
            Layout.preferredWidth: 300; Layout.preferredHeight: 300
            id: calCard
            property int shift: 0                      // months away from this one (arrows / wheel)
            Connections { target: root; function onOpenChanged() { if (root.open) calCard.shift = 0; } }
            MouseArea { anchors.fill: parent; onWheel: (w) => calCard.shift += w.angleDelta.y > 0 ? -1 : 1 }
            Column {
                anchors.fill: parent; anchors.margins: 20
                spacing: 12
                readonly property var today: new Date()
                Item {
                    width: parent.width; height: 24
                    Txt { anchors.verticalCenter: parent.verticalCenter; text: Qt.formatDate(cal.t, "MMMM yyyy"); font.pixelSize: 17; font.weight: Font.DemiBold
                          color: calCard.shift === 0 ? Theme.accent : Theme.text
                          MouseArea { anchors.fill: parent; onClicked: calCard.shift = 0 } }   // back to today
                    Row {
                        anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter; spacing: 2
                        Repeater {
                            model: [["chevron_left", -1], ["chevron_right", 1]]
                            Rectangle {
                                required property var modelData
                                width: 28; height: 28; radius: 14
                                color: am.containsMouse ? Theme.ink(0.16) : "transparent"
                                Sym { anchors.centerIn: parent; icon: parent.modelData[0]; size: 20; color: Theme.sub }
                                MouseArea { id: am; anchors.fill: parent; hoverEnabled: true; onClicked: calCard.shift += parent.modelData[1] }
                            }
                        }
                    }
                }
                Grid {
                    id: cal
                    columns: 7; columnSpacing: 0; rowSpacing: 4
                    readonly property var now: new Date()
                    readonly property var t: new Date(now.getFullYear(), now.getMonth() + calCard.shift, 1)
                    readonly property int first: (new Date(t.getFullYear(), t.getMonth(), 1).getDay() + 6) % 7   // weeks start on Monday
                    readonly property int days: new Date(t.getFullYear(), t.getMonth() + 1, 0).getDate()
                    Repeater {
                        model: ["M", "T", "W", "T", "F", "S", "S"]
                        Txt { required property string modelData; width: 37; height: 22; horizontalAlignment: Text.AlignHCenter; text: modelData; color: Theme.sub; font.pixelSize: 12; font.weight: Font.DemiBold }
                    }
                    Repeater {
                        model: cal.first + cal.days
                        Item {
                            required property int index
                            readonly property int day: index - cal.first + 1
                            readonly property bool isToday: calCard.shift === 0 && day === cal.now.getDate()
                            width: 37; height: 30
                            Rectangle { visible: parent.isToday; anchors.centerIn: parent; width: 30; height: 30; radius: 15; color: Theme.accent }
                            Txt { visible: parent.day > 0; anchors.centerIn: parent; text: parent.day; font.pixelSize: 14
                                  font.weight: parent.isToday ? Font.Bold : Font.Normal; color: parent.isToday ? Theme.onAccent : Theme.text }
                        }
                    }
                }
            }
        }

        // ------------------------------------------------------------- Atlas
        // Type to him (he does it quietly and answers here and on the island), or tap the mic to talk.
        Card {
            id: atlasCard
            visible: Atlas.enabled        // only when the Atlas add-on is installed and on
            idx: 2
            Layout.preferredWidth: 300; Layout.preferredHeight: 300
            property bool running: false
            property string asked: ""
            property string reply: ""
            FileView { path: Quickshell.env("XDG_RUNTIME_DIR") + "/atlas.pid"; watchChanges: true; onFileChanged: reload()
                       onLoaded: atlasCard.running = true; onLoadFailed: atlasCard.running = false }
            function send() {
                const t = askInput.text.trim();
                if (!t || askProc.running) return;
                asked = t; reply = ""; askInput.text = "";
                askProc.command = [Theme.home + "/.local/bin/atlas", "--ask", t];
                askProc.running = true;
            }
            Process {
                id: askProc
                stdout: StdioCollector { onStreamFinished: atlasCard.reply = text.trim() || "Done." }
                onExited: (code) => { if (code !== 0 && !atlasCard.reply) atlasCard.reply = "Couldn't reach Atlas."; }
            }
            Rectangle {   // the whole conversation
                z: 1
                anchors.right: parent.right; anchors.top: parent.top; anchors.margins: 22
                width: 36; height: 36; radius: 18
                color: hist.containsMouse ? Theme.tileHover : Theme.tile
                Sym { anchors.centerIn: parent; icon: "forum"; size: 18 }
                MouseArea { id: hist; anchors.fill: parent; hoverEnabled: true; onClicked: Ui.atlasChat = true }
            }
            Column {
                anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top; anchors.margins: 20
                spacing: 10
                Row {
                    spacing: 14
                    Orb { size: 40; active: Atlas.mode !== "" || askProc.running || Atlas.asking; anchors.verticalCenter: parent.verticalCenter }
                    Column {
                        anchors.verticalCenter: parent.verticalCenter
                        Txt { text: "Atlas"; font.pixelSize: 18; font.weight: Font.DemiBold }
                        Txt { text: askProc.running ? "On it…" : Atlas.mode !== "" ? "Listening" : atlasCard.running ? "Asleep · say “Atlas” or type" : "Not running · type to start him"
                              color: Theme.sub; font.pixelSize: 13 }
                    }
                }
                // the last typed exchange
                Txt { visible: atlasCard.asked !== ""; width: parent.width; text: atlasCard.asked; color: Theme.sub; font.pixelSize: 12; elide: Text.ElideRight }
                Text { visible: atlasCard.asked !== ""; textFormat: Text.PlainText; width: parent.width; text: askProc.running ? "…" : atlasCard.reply
                       color: Theme.text; font.family: Theme.font; font.pixelSize: 14; wrapMode: Text.WordWrap; maximumLineCount: 4; elide: Text.ElideRight
                       MouseArea { anchors.fill: parent; enabled: parent.truncated; cursorShape: Qt.PointingHandCursor; onClicked: Ui.atlasChat = true } }
                // otherwise: what you last said to him, and his reminders
                Txt { visible: atlasCard.asked === "" && Atlas.lastHeard !== ""; width: parent.width; text: "You said"; color: Theme.accent; font.pixelSize: 11; font.weight: Font.DemiBold }
                Text { textFormat: Text.PlainText; visible: atlasCard.asked === "" && Atlas.lastHeard !== ""; width: parent.width; text: Atlas.lastHeard; color: Theme.text; font.family: Theme.font; font.pixelSize: 14; wrapMode: Text.WordWrap; maximumLineCount: 2; elide: Text.ElideRight }
                Txt { visible: atlasCard.asked === "" && Atlas.reminders.length > 0; width: parent.width; text: "Reminders"; color: Theme.accent; font.pixelSize: 11; font.weight: Font.DemiBold }
                Repeater {
                    model: atlasCard.asked === "" ? Atlas.reminders.slice().sort((a, b) => a.due_at - b.due_at).slice(0, 2) : []
                    Row {
                        required property var modelData
                        spacing: 8
                        Sym { icon: "alarm"; size: 15; color: Theme.sub; anchors.verticalCenter: parent.verticalCenter }
                        Txt { text: Qt.formatTime(new Date(modelData.due_at * 1000), Ui.timeFmt) + "  " + modelData.message; width: 230; font.pixelSize: 13 }
                    }
                }
                Txt { visible: atlasCard.asked === "" && Atlas.lastHeard === "" && Atlas.reminders.length === 0; width: parent.width; wrapMode: Text.WordWrap; elide: Text.ElideNone
                      text: "Type a task, e.g. “timer 10 min”, “dark mode on”, “how much battery?”"; color: Theme.sub; font.pixelSize: 13 }
            }
            Row {   // type here; the mic wakes him to talk instead
                anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom; anchors.margins: 16
                spacing: 8
                Rectangle {
                    width: parent.width - (Atlas.voice ? 48 : 0); height: 40; radius: Theme.r(20)
                    color: askInput.activeFocus ? Theme.tileHover : Theme.tile
                    border.width: askInput.activeFocus ? 1 : 0; border.color: Theme.ink(0.3)
                    TextInput {
                        id: askInput
                        anchors.left: parent.left; anchors.leftMargin: 16; anchors.right: sendBtn.left; anchors.rightMargin: 6
                        anchors.verticalCenter: parent.verticalCenter
                        color: Theme.text; selectionColor: Theme.accent; clip: true
                        font.family: Theme.font; font.pixelSize: 14
                        Keys.onReturnPressed: atlasCard.send()
                        Keys.onEnterPressed: atlasCard.send()
                        Keys.onEscapePressed: { if (text) text = ""; else Ui.cc = false; }
                        Txt { visible: !askInput.text; text: "Type to Atlas…"; color: Theme.sub; font.pixelSize: 14; anchors.verticalCenter: parent.verticalCenter }
                    }
                    Rectangle {
                        id: sendBtn
                        width: 30; height: 30; radius: 15
                        anchors.right: parent.right; anchors.rightMargin: 5; anchors.verticalCenter: parent.verticalCenter
                        color: askInput.text.trim() ? Theme.accent : "transparent"
                        Behavior on color { ColorAnimation { duration: 150 } }
                        Sym { anchors.centerIn: parent; icon: "arrow_upward"; size: 18; color: askInput.text.trim() ? Theme.onAccent : Theme.sub }
                        MouseArea { anchors.fill: parent; onClicked: atlasCard.send() }
                    }
                    MouseArea { anchors.fill: parent; anchors.rightMargin: 40; cursorShape: Qt.IBeamCursor
                                onPressed: (m) => { askInput.forceActiveFocus(); m.accepted = false; } }
                }
                Rectangle {
                    visible: Atlas.voice
                    width: 40; height: 40; radius: 20
                    color: Atlas.mode !== "" ? Theme.accent : talk.containsMouse ? Theme.tileHover : Theme.tile
                    Sym { anchors.centerIn: parent; icon: Atlas.mode !== "" ? "mic_off" : "mic"; size: 20; fill: true
                          color: Atlas.mode !== "" ? Theme.onAccent : Theme.text }
                    MouseArea { id: talk; anchors.fill: parent; hoverEnabled: true
                        onClicked: { Quickshell.execDetached([Theme.home + "/.local/bin/atlas", "--toggle"]); if (Atlas.mode === "") Ui.cc = false; } }
                }
            }
        }

        // ------------------------------------------------------------- battery & devices
        Card {
            idx: 3
            Layout.preferredWidth: 300; Layout.preferredHeight: 210
            Row {
                anchors.fill: parent; anchors.margins: 20
                spacing: 18
                Item {   // the battery ring: laptops only
                    visible: Sys.hasBattery
                    width: 96; height: 96; anchors.verticalCenter: parent.verticalCenter
                    Spring { id: batS; target: root.open ? Sys.battery : 0; k: 140; c: 20; precision: 0.001 }
                    Shape {
                        anchors.fill: parent
                        preferredRendererType: Shape.CurveRenderer
                        ShapePath { strokeColor: Theme.ink(0.14); strokeWidth: 9; fillColor: "transparent"; capStyle: ShapePath.RoundCap
                            PathAngleArc { centerX: 48; centerY: 48; radiusX: 42; radiusY: 42; startAngle: 0; sweepAngle: 360 } }
                        ShapePath { strokeColor: Sys.charging ? "#30d158" : Sys.battery < 0.2 ? "#ff6b6b" : Theme.text; strokeWidth: 9; fillColor: "transparent"; capStyle: ShapePath.RoundCap
                            PathAngleArc { centerX: 48; centerY: 48; radiusX: 42; radiusY: 42; startAngle: -90; sweepAngle: 360 * Math.max(0.002, batS.value) } }
                    }
                    Column {
                        anchors.centerIn: parent
                        Sym { anchors.horizontalCenter: parent.horizontalCenter; icon: Sys.charging ? "bolt" : "laptop"; size: 18; fill: true; color: Sys.charging ? "#30d158" : Theme.sub }
                        Txt { anchors.horizontalCenter: parent.horizontalCenter; text: Math.round(Sys.battery * 100) + "%"; font.pixelSize: 18; font.weight: Font.DemiBold }
                    }
                }
                Column {
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width - (Sys.hasBattery ? 96 + 18 : 0)
                    spacing: 8
                    Txt { text: !Sys.hasBattery ? "Devices" : Sys.charging ? "Charging" : Sys.plugged ? "Plugged in" : "On battery"; font.weight: Font.DemiBold }
                    Repeater {
                        model: Bluetooth.devices.values.filter(d => d.connected)
                        Row {   // icon, name (shortened to fit), battery
                            id: devRow
                            required property var modelData
                            width: parent.width
                            spacing: 6
                            Sym { id: devIcon; icon: /head|audio/i.test(modelData.icon || "") ? "headphones" : "bluetooth"; size: 16; color: Theme.sub; anchors.verticalCenter: parent.verticalCenter }
                            Txt { width: devRow.width - devIcon.width - devPct.width - devRow.spacing * 2; text: devRow.modelData.name; font.pixelSize: 13; elide: Text.ElideRight
                                  anchors.verticalCenter: parent.verticalCenter }
                            Txt { id: devPct; width: devRow.modelData.batteryAvailable ? implicitWidth : 0; visible: devRow.modelData.batteryAvailable
                                  text: Math.round(devRow.modelData.battery * 100) + "%"; font.pixelSize: 13; color: Theme.sub; font.features: { "tnum": 1 }
                                  anchors.verticalCenter: parent.verticalCenter }
                        }
                    }
                    Txt { visible: Bluetooth.devices.values.filter(d => d.connected).length === 0; text: "No devices connected"; color: Theme.sub; font.pixelSize: 13 }
                }
            }
        }

        // ------------------------------------------------------------- now playing
        Card {
            idx: 4
            visible: Media.has
            Layout.preferredWidth: 300; Layout.preferredHeight: 210
            RowLayout {
                anchors.fill: parent; anchors.margins: 18
                spacing: 16
                ClippingRectangle { Layout.preferredWidth: 110; Layout.preferredHeight: 110; radius: Theme.r(18); color: "#333"
                    Image { anchors.fill: parent; source: Media.art; fillMode: Image.PreserveAspectCrop } }
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 4
                    Txt { Layout.fillWidth: true; text: Media.title; font.pixelSize: 15; font.weight: Font.DemiBold }
                    Txt { Layout.fillWidth: true; text: Media.artist; font.pixelSize: 13; color: Theme.sub }
                    Item { Layout.preferredHeight: 10 }
                    Row {
                        spacing: 6
                        Repeater {
                            model: [["skip_previous", () => Media.prev()], [Media.playing ? "pause" : "play_arrow", () => Media.toggle()], ["skip_next", () => Media.next()]]
                            Item { required property var modelData; width: 40; height: 40
                                Sym { anchors.centerIn: parent; icon: parent.modelData[0]; size: 30; fill: true }
                                MouseArea { anchors.fill: parent; onClicked: parent.modelData[1]() } }
                        }
                    }
                }
            }
        }
    }

    Glass {
        id: chatPanel
        visible: ex.value > 0.002
        z: 5
        // from the Atlas card's own frame to the whole widget area
        readonly property real fx: grid.x + atlasCard.x
        readonly property real fy: grid.y + atlasCard.y
        readonly property real tw: Math.max(grid.width, 600)
        readonly property real th: Math.max(grid.height, 520)
        x: fx + (grid.x - fx) * ex.value
        y: fy + (grid.y - fy) * ex.value
        width: atlasCard.width + (tw - atlasCard.width) * ex.value
        height: atlasCard.height + (th - atlasCard.height) * ex.value
        radius: Theme.r(28 + 4 * ex.value)
        MouseArea { anchors.fill: parent }   // clicks stay inside
        AtlasChat {
            anchors.fill: parent; anchors.margins: 16
            active: root.chatOpen || ex.value > 0.05
            opacity: root.chatOpen ? Math.max(0, Math.min(1, (ex.value - 0.35) / 0.5)) : Math.max(0, (ex.value - 0.6) / 0.4)
            onClose: Ui.atlasChat = false
        }
    }
}
