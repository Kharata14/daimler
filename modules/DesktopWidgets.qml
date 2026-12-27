import QtQuick
import QtQuick.Layouts
import Quickshell
import qs
import qs.services
import qs.components

// Widgets on the desktop (under your windows): clock, weather, calendar, system, note.
// Right-click the desktop › Edit widgets: add them from the bar at the bottom, drag them where you
// like, × removes one, a note's text is typed in edit mode. Kept in Ui opts "deskWidgets":
// [{ k, x, y, scr, text }] with x/y as fractions of the screen, so they stay put on any resolution.
Item {
    id: root
    required property var screen          // the ShellScreen this wallpaper is on
    property Item backdrop: null          // the wallpaper picture, for the glass
    readonly property string scr: screen?.name ?? ""
    readonly property var all: Ui.loaded ? (Ui.opt("deskWidgets") || []) : []
    // a widget belongs to the screen it was put on; when that screen isn't plugged in, the first one shows it
    readonly property bool first: Quickshell.screens.length > 0 && Quickshell.screens[0].name === scr
    function mine(w) { return w.scr === scr || (first && !Quickshell.screens.some(s => s.name === w.scr)); }
    readonly property bool editing: Ui.deskEdit

    function save(i, patch) {
        const l = all.slice(); l[i] = Object.assign({}, l[i], patch); Ui.setOpt("deskWidgets", l);
    }
    function add(k) {
        const n = all.filter(w => mine(w)).length;
        Ui.setOpt("deskWidgets", all.concat([{ k: k, scr: scr, x: 0.06 + (n % 4) * 0.2, y: 0.12 + Math.floor(n / 4) * 0.3, text: "" }]));
    }
    function remove(i) { const l = all.slice(); l.splice(i, 1); Ui.setOpt("deskWidgets", l); }

    readonly property bool wantStats: all.some(w => w.k === "system" && mine(w))
    onWantStatsChanged: Stats.watchers += wantStats ? 1 : -1
    Component.onDestruction: if (wantStats) Stats.watchers -= 1
    readonly property bool wantWeather: all.some(w => w.k === "weather" && mine(w))
    Timer { running: root.wantWeather; repeat: true; interval: 20 * 60000; triggeredOnStart: true; onTriggered: Weather.refresh(false) }
    property date now: new Date()
    Timer { running: root.all.length > 0; repeat: true; interval: 1000; triggeredOnStart: true; onTriggered: root.now = new Date() }

    component Label: Txt { color: Theme.sub; font.pixelSize: 12; font.weight: Font.DemiBold; font.capitalization: Font.AllUppercase; font.letterSpacing: 0.6 }

    Repeater {
        model: root.all
        Item {
            id: wd
            required property var modelData
            required property int index
            visible: root.mine(modelData)
            readonly property string k: modelData.k
            width: k === "clock" ? 340 : k === "calendar" ? 300 : k === "note" ? 260 : 250
            height: k === "clock" ? 150 : k === "calendar" ? 290 : k === "note" ? 200 : k === "system" ? 170 : 150
            // where it's kept, unless it's being dragged right now
            x: drag.active ? x : Math.round(Math.max(0, Math.min(root.width - width, modelData.x * root.width)))
            y: drag.active ? y : Math.round(Math.max(0, Math.min(root.height - height, modelData.y * root.height)))
            opacity: 0
            Component.onCompleted: opacity = 1
            Behavior on opacity { NumberAnimation { duration: 400; easing.type: Easing.OutCubic } }
            scale: drag.active ? 1.03 : 1
            Behavior on scale { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }

            Glass {
                anchors.fill: parent
                radius: Theme.r(26)
                backdrop: root.backdrop
                sheen: false
            }
            // dashed-looking outline while editing
            Rectangle {
                anchors.fill: parent; anchors.margins: -4
                visible: root.editing
                radius: Theme.r(30); color: "transparent"
                border.width: 2; border.color: Theme.accent; opacity: drag.active ? 1 : 0.6
            }

            Loader {
                anchors.fill: parent; anchors.margins: 18
                sourceComponent: wd.k === "clock" ? clockC : wd.k === "weather" ? weatherC : wd.k === "calendar" ? calC
                               : wd.k === "system" ? sysC : noteC
                property var w: wd.modelData
                property int i: wd.index
            }

            // moving it (edit mode)
            MouseArea {
                id: drag
                property bool active: drag.drag.active
                anchors.fill: parent
                enabled: root.editing
                visible: root.editing
                cursorShape: Qt.SizeAllCursor
                drag.target: wd
                drag.minimumX: 0; drag.maximumX: root.width - wd.width
                drag.minimumY: 0; drag.maximumY: root.height - wd.height
                drag.threshold: 2
                onReleased: root.save(wd.index, { x: Math.round(wd.x / 8) * 8 / root.width, y: Math.round(wd.y / 8) * 8 / root.height })
            }
            // remove
            Rectangle {
                visible: root.editing
                width: 28; height: 28; radius: 14
                x: parent.width - 18; y: -10
                color: xm.containsMouse ? "#e5484d" : Theme.ink(0.85)
                Sym { anchors.centerIn: parent; icon: "close"; size: 17; color: xm.containsMouse ? "#ffffff" : (Theme.light ? "#ffffff" : "#000000") }
                MouseArea { id: xm; anchors.fill: parent; anchors.margins: -4; hoverEnabled: true; onClicked: root.remove(wd.index) }
            }
        }
    }

    // ------------------------------------------------------------------ the widgets
    Component {
        id: clockC
        Column {
            spacing: -4
            Txt { text: Qt.formatDate(root.now, "dddd, d MMMM"); font.pixelSize: 17; font.weight: Font.Medium; color: Theme.ink(0.8) }
            Txt { text: Qt.formatTime(root.now, Ui.timeFmt); font.pixelSize: 82; font.weight: Font.DemiBold; font.letterSpacing: -3 }
        }
    }
    Component {
        id: weatherC
        Item {
            readonly property var n: Weather.now
            Label { text: n.place || "Weather" }
            Row {
                y: 24; spacing: 10
                Sym { icon: n.icon || "partly_cloudy_day"; size: 52; anchors.verticalCenter: parent.verticalCenter; color: Theme.accent }
                Txt { text: n.temp !== undefined ? n.temp + "°" : "–"; font.pixelSize: 52; font.weight: Font.DemiBold; anchors.verticalCenter: parent.verticalCenter }
            }
            Txt { anchors.bottom: parent.bottom; width: parent.width; elide: Text.ElideRight; color: Theme.sub; font.pixelSize: 13
                  text: n.error === "place" ? "Set your town in Settings › Island" : (n.desc || "") }
        }
    }
    Component {
        id: calC
        Column {
            spacing: 8
            Label { text: Qt.formatDate(root.now, "MMMM yyyy") }
            Grid {
                id: g
                columns: 7; rowSpacing: 2
                readonly property var t: new Date(root.now.getFullYear(), root.now.getMonth(), 1)
                readonly property int lead: (t.getDay() + 6) % 7
                readonly property int days: new Date(t.getFullYear(), t.getMonth() + 1, 0).getDate()
                Repeater {
                    model: ["M", "T", "W", "T", "F", "S", "S"]
                    Txt { required property string modelData; width: 37; height: 20; horizontalAlignment: Text.AlignHCenter; text: modelData; color: Theme.sub; font.pixelSize: 11; font.weight: Font.DemiBold }
                }
                Repeater {
                    model: g.lead + g.days
                    Item {
                        required property int index
                        readonly property int day: index - g.lead + 1
                        readonly property bool today: day === root.now.getDate()
                        width: 37; height: 30
                        Rectangle { visible: parent.today; anchors.centerIn: parent; width: 28; height: 28; radius: 14; color: Theme.accent }
                        Txt { visible: parent.day > 0; anchors.centerIn: parent; text: parent.day; font.pixelSize: 13
                              font.weight: parent.today ? Font.Bold : Font.Normal; color: parent.today ? Theme.onAccent : Theme.text }
                    }
                }
            }
        }
    }
    Component {
        id: sysC
        Column {
            spacing: 9
            Label { text: "System" }
            Repeater {
                model: [
                    { n: "CPU", v: Stats.cpu, t: Math.round(Stats.cpu * 100) + "%" + (Stats.cpuTemp > 0 ? " · " + Math.round(Stats.cpuTemp) + "°" : "") },
                    { n: "Memory", v: Stats.ramUsed / Math.max(1, Stats.ramTotal), t: Stats.ramUsed.toFixed(1) + " / " + Math.round(Stats.ramTotal) + " GB" },
                    { n: "Battery", v: Sys.hasBattery ? Sys.battery : 0, t: Sys.hasBattery ? Math.round(Sys.battery * 100) + "%" + (Sys.charging ? " · charging" : "") : "No battery" }
                ]
                Column {
                    required property var modelData
                    width: parent.width; spacing: 4
                    Item { width: parent.width; height: 16
                        Txt { text: modelData.n; font.pixelSize: 13 }
                        Txt { anchors.right: parent.right; text: modelData.t; font.pixelSize: 13; color: Theme.sub } }
                    Rectangle { width: parent.width; height: 5; radius: 3; color: Theme.ink(0.14)
                        Rectangle { width: parent.width * Math.max(0, Math.min(1, modelData.v)); height: parent.height; radius: 3; color: Theme.accent
                                    Behavior on width { NumberAnimation { duration: 500; easing.type: Easing.OutCubic } } } }
                }
            }
        }
    }
    Component {
        id: noteC
        Item {
            Label { id: nl; text: "Note" }
            TextEdit {
                id: te
                anchors { top: nl.bottom; topMargin: 8; left: parent.left; right: parent.right; bottom: parent.bottom }
                text: w.text || ""
                readOnly: !root.editing
                wrapMode: TextEdit.Wrap
                color: Theme.text; font.family: Theme.font; font.pixelSize: 15
                selectionColor: Theme.accent; selectByMouse: root.editing
                clip: true
                z: 2   // above the drag area while editing, so you can type
                onActiveFocusChanged: if (!activeFocus && text !== (w.text || "")) root.save(i, { text: text })
                Connections { target: root; function onEditingChanged() { if (!root.editing && te.text !== (w.text || "")) root.save(i, { text: te.text }); } }
                Txt { visible: !parent.text; text: root.editing ? "Type your note…" : "Right-click the desktop › Edit widgets to write here"; color: Theme.sub
                      font.pixelSize: 13; width: parent.width; wrapMode: Text.Wrap }
            }
        }
    }

    // ------------------------------------------------------------------ edit bar
    Glass {
        id: bar
        visible: root.editing
        strong: true
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom; anchors.bottomMargin: 110
        height: 56; width: barRow.width + 24
        radius: Theme.r(28)
        Row {
            id: barRow
            anchors.centerIn: parent
            spacing: 6
            Repeater {
                model: [["clock", "schedule", "Clock"], ["weather", "partly_cloudy_day", "Weather"], ["calendar", "calendar_month", "Calendar"],
                        ["system", "monitoring", "System"], ["note", "sticky_note_2", "Note"]]
                Rectangle {
                    required property var modelData
                    height: 40; width: br.width + 26; radius: 20
                    color: bm.containsMouse ? Theme.ink(0.16) : Theme.ink(0.08)
                    Row { id: br; anchors.centerIn: parent; spacing: 6
                        Sym { icon: modelData[1]; size: 18; anchors.verticalCenter: parent.verticalCenter }
                        Txt { text: modelData[2]; font.pixelSize: 13; anchors.verticalCenter: parent.verticalCenter } }
                    MouseArea { id: bm; anchors.fill: parent; hoverEnabled: true; onClicked: root.add(modelData[0]) }
                }
            }
            Rectangle {
                height: 40; width: dt.width + 30; radius: 20; color: Theme.accent
                Txt { id: dt; anchors.centerIn: parent; text: "Done"; color: Theme.onAccent; font.pixelSize: 13; font.weight: Font.DemiBold }
                MouseArea { anchors.fill: parent; onClicked: Ui.deskEdit = false }
            }
        }
    }
}
