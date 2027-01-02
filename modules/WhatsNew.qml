import QtQuick
import Quickshell
import Quickshell.Io
import qs
import qs.services
import qs.components

// "What's new": once, the first time Daimler starts after an update (not after the first install),
// and again from Settings › About. It reads CHANGELOG.md, so it works offline, and a line that names a
// setting ("Settings › Calendar") gets a button that opens it.
// It fits how far you came: from the version before, just this one's changes; from an old one, every
// version in between, newest first, each under its number, with the numbers on top to jump to.
//   qs -c daimler ipc call whatsnew open | since 0.2.0
Overlay {
    id: ov
    open: Ui.picker === "whatsnew"
    onCloseRequested: Ui.picker = ""
    onOpenChanged: {
        if (open) { ov.all = false; flick.contentY = 0; return; }
        // seen once it's closed (an older Daimler, put back for a while, doesn't count)
        if (ov.version && ov.vcmp(ov.version, ov.seen) > 0) { ov.seen = ov.version; seenF.setText(ov.version); }
    }
    onKeyPressed: (e) => {
        if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter) Ui.picker = "";
        else if (e.key === Qt.Key_Down) flick.flick(0, -900); else if (e.key === Qt.Key_Up) flick.flick(0, 900);
        else if (e.key === Qt.Key_PageDown || e.key === Qt.Key_Space) flick.flick(0, -2600); else if (e.key === Qt.Key_PageUp) flick.flick(0, 2600);
    }

    property string version: ""
    property string from: ""              // the version you had before, if this is an update
    property string seen: ""
    property var versions: []             // all of them: [{ v, items: [{ title, text, icon, page }], small: [the smaller fixes] }]
    property bool all: false              // "Earlier versions": back to the first one
    readonly property var groups: {
        if (all) return versions;
        const since = from ? versions.filter(g => vcmp(g.v, from) > 0 && vcmp(g.v, version) <= 0) : [];
        return since.length ? since : versions.filter(g => g.v === version).concat(versions).slice(0, 1);
    }
    readonly property int count: groups.reduce((n, g) => n + g.items.length + g.small.length, 0)
    readonly property bool built: open || progress > 0.01     // the cards exist only while it's on screen

    readonly property var pages: ({ "Wi-Fi": "wifi", "Bluetooth": "bt", "Sound": "sound", "Phone": "phone", "Appearance": "look", "Style": "style", "Top bar": "bar",
                                    "Notifications": "notifications", "Calendar": "calendar", "Mouse & touchpad": "mouse",
                                    "Accessibility": "access", "Desktop & dock": "desktop", "Logs": "logs", "Display": "display", "Atlas": "atlas",
                                    "Battery & power": "power", "Keyboard": "keyboard", "About": "about", "Island": "island",
                                    "Layouts": "layouts", "Privacy & security": "privacy", "VPN": "vpn", "Date & time": "time", "Developer": "dev", "Storage": "storage", "Health": "health", "Internet use": "net" })
    function iconFor(t) {
        const s = t.toLowerCase();
        return /^games and memory/.test(s) ? "sports_esports" : /^it didn.t crash/.test(s) ? "help" : /^daimler uses less/.test(s) ? "memory_alt" : /^memory in the logs/.test(s) ? "description" : /^add a language/.test(s) ? "language" : /^remind me when/.test(s) ? "sticky_note_2" : /^charger too/.test(s) ? "electrical_services" : /^headphones about/.test(s) ? "headphones" : /^what.s using the/.test(s) ? "data_usage" : /^files you forgot/.test(s) ? "content_copy" : /^before it freezes/.test(s) ? "memory_alt" : /^undo a delete/.test(s) ? "delete" : /^trim a rec/.test(s) ? "movie" : /^a speaker for/.test(s) ? "speaker" : /^read before/.test(s) ? "campaign" : /^settings files/.test(s) ? "difference" : /^restart needed/.test(s) ? "restart_alt" : /^from an error/.test(s) ? "bug_report" : /^unpushed work/.test(s) ? "cloud_upload" : /^reviews waiting/.test(s) ? "rate_review" : /^a dev server on your phone/.test(s) ? "qr_code" : /^compare two copies/.test(s) ? "difference" : /^time per project/.test(s) ? "timer" : /^git branch/.test(s) ? "commit" : /^pull request/.test(s) ? "check_circle" : /^dev servers/.test(s) ? "dns" : /^projects in search/.test(s) ? "code" : /^copied json/.test(s) ? "data_object" : /^quick tools/.test(s) ? "calculate" : /^phone over usb/.test(s) ? "usb" : /^internet over usb/.test(s) ? "usb" : /^tidier notifications/.test(s) ? "notifications" : /^your own gestures/.test(s) ? "swipe" : /^notifications your way/.test(s) ? "notifications_active" : /^new apps on a new workspace/.test(s) ? "add_to_photos" : /^logs/.test(s) ? "receipt_long" : /^ready-made looks/.test(s) ? "auto_awesome" : /^a picture for each workspace/.test(s) ? "photo_library" : /^lock screen your way/.test(s) ? "lock_clock" : /^how things move/.test(s) ? "motion_mode" : /^app icon shapes/.test(s) ? "apps" : /^your own shortcuts/.test(s) ? "keyboard_command_key" : /^search inside files/.test(s) ? "manage_search" : /^files no app/.test(s) ? "apps" : /^windows programs/.test(s) ? "window" : /^overheating/.test(s) ? "device_thermostat" : /^time zone follows/.test(s) ? "travel_explore" : /^live wallpapers/.test(s) ? "movie" : /^app permissions/.test(s) ? "shield_lock" : /^microphone off/.test(s) ? "mic_off" : /^desktop widgets/.test(s) ? "widgets" : /^long screenshots/.test(s) ? "vertical_align_bottom" : /^save your work/.test(s) ? "battery_alert" : /^clean microphone/.test(s) ? "graphic_eq" : /^fingerprint/.test(s) ? "fingerprint" : /^5 ghz/.test(s) ? "wifi_channel" : /^your own colou?rs/.test(s) ? "palette" : /^looks /.test(s) ? "style" : /^corners /.test(s) ? "rounded_corner" : /^windows /.test(s) ? "select_window" : /^font /.test(s) ? "font_download" : /^top bar /.test(s) ? "toolbar" : /^clearer or more solid/.test(s) ? "blur_on" : /^a tinted island/.test(s) ? "widgets" : /^colou?r style/.test(s) ? "contrast" : /^screens you plug/.test(s) ? "desktop_windows" : /^stays awake/.test(s) ? "downloading" : /^shake/.test(s) ? "arrow_selector_tool" : /^voice|dictat/.test(s) ? "mic" : /^qr/.test(s) ? "qr_code" : /^vpn/.test(s) ? "vpn_key" : /^copied password/.test(s) ? "password"
             : /^reopen/.test(s) ? "undo" : /^eye break/.test(s) ? "visibility" : /^60 hz/.test(s) ? "eco"
             : /calendar|event/.test(s) ? "calendar_month" : /iphone/.test(s) ? "phone_iphone" : /phone/.test(s) ? "smartphone"
             : /light mode|dark mode|colour|color/.test(s) ? "contrast" : /version|update/.test(s) ? "update"
             : /weather|rain/.test(s) ? "partly_cloudy_day" : /layout/.test(s) ? "dashboard_customize" : /cop(y|ies)|files/.test(s) ? "file_copy"
             : /screen shar|sharing/.test(s) ? "screen_share" : /island/.test(s) ? "widgets"
             : /store|package/.test(s) ? "storefront" : /lock/.test(s) ? "lock" : /shortcut|key/.test(s) ? "keyboard" : "auto_awesome";
    }
    function inline(s) {   // the bits of Markdown a changelog line uses
        return s.replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/\*\*(.+?)\*\*/g, "<b>$1</b>").replace(/`([^`]+)`/g, "$1")
                .replace(/\[([^\]]+)\]\([^)]+\)/g, "$1");
    }
    function vcmp(a, b) {        // "0.2.10" > "0.2.9"; anything that isn't a version counts as 0
        const x = String(a).split(".").map(n => parseInt(n) || 0), y = String(b).split(".").map(n => parseInt(n) || 0);
        for (let i = 0; i < Math.max(x.length, y.length); i++) if ((x[i] ?? 0) !== (y[i] ?? 0)) return (x[i] ?? 0) - (y[i] ?? 0);
        return 0;
    }
    function parse(md) {
        ov.versions = md.split(/^## /m).slice(1).map(sec => {
            const lines = [], names = Object.keys(ov.pages).sort((x, y) => y.length - x.length);
            // "More for programmers (Settings › Developer):" before the list counts for all of it
            const intro = sec.split(/^\s*[-*] /m)[0], general = names.find(n => intro.includes("Settings › " + n));
            for (const l of sec.split("\n").slice(1)) {
                if (/^\s*[-*] /.test(l)) lines.push(l.replace(/^\s*[-*] /, "").trim());
                else if (/^\s{2,}\S/.test(l) && lines.length) lines[lines.length - 1] += " " + l.trim();
            }
            const big = [], rest = [];
            for (const l of lines) {
                const m = l.match(/^\*\*(.+?)\*\*[:\s—-]*(.*)$/);
                const where = names.find(n => l.includes("Settings › " + n)) ?? general;
                if (m) big.push({ title: m[1], text: ov.inline(m[2]).replace(/^./, c => c.toUpperCase()), icon: ov.iconFor(m[1] + " " + m[2]),
                                  page: where ? ov.pages[where] : "" });
                else rest.push(ov.inline(l.replace(/^Fixed:\s*/, "")).replace(/^./, c => c.toUpperCase()));
            }
            return { v: sec.split("\n")[0].trim().split(/\s/)[0], items: big, small: rest };
        }).filter(g => /^\d/.test(g.v) && g.items.length + g.small.length > 0);
    }

    // what to show, and whether this start is the first one after an update
    FileView { id: verF; path: Quickshell.shellDir + "/VERSION"; onLoaded: { ov.version = text().trim(); ov.decide(); } }
    FileView { id: logF; path: Quickshell.shellDir + "/CHANGELOG.md"; property bool got: false; onLoaded: { got = true; ov.decide(); } }
    FileView { id: seenF; path: Quickshell.env("HOME") + "/.local/state/daimler/seen-version"; printErrors: false
               property bool done: false; property bool got: false
               onLoaded: { got = true; done = true; ov.decide(); } onLoadFailed: { done = true; ov.decide(); } }
    // the last update, "from to", so Settings › About shows the same list again later
    FileView { id: spanF; path: Quickshell.env("HOME") + "/.local/state/daimler/last-update"; printErrors: false
               property bool done: false; onLoaded: { done = true; ov.decide(); } onLoadFailed: { done = true; ov.decide(); } }
    property bool decided: false
    function decide() {
        if (decided || !ov.version || !logF.got || !seenF.done || !spanF.done) return;
        decided = true;
        const seen = seenF.got ? seenF.text().trim() : "";
        ov.seen = seen;
        ov.parse(logF.text());
        if (!seen) { ov.seen = ov.version; seenF.setText(ov.version); return; }          // the first install: nothing is "new"
        if (ov.vcmp(ov.version, seen) > 0) {
            ov.from = seen;
            spanF.setText(seen + " " + ov.version);
            showT.start();
        } else {
            const sp = spanF.text().trim().split(" ");
            if (sp.length === 2 && sp[1] === ov.version) ov.from = sp[0];
        }
    }
    Timer { id: showT; interval: 8000; onTriggered: { if (Ui.locked || Ui.picker !== "" || Ui.settings) { restart(); return; } Ui.picker = "whatsnew"; } }
    IpcHandler { target: "whatsnew"
        function open(): void { Ui.closeAll(); Ui.picker = "whatsnew"; }
        function since(v: string): void { ov.from = v; Ui.closeAll(); Ui.picker = "whatsnew"; } }

    component Btn: Rectangle {
        id: bt
        property string text
        property bool primary: false
        signal clicked()
        width: btT.implicitWidth + 36; height: 38; radius: Theme.r(19)
        color: primary ? (btM.pressed ? Qt.darker(Theme.fill, 1.15) : Theme.fill) : btM.containsMouse ? Theme.tileHover : Theme.tile
        Txt { id: btT; anchors.centerIn: parent; text: bt.text; font.pixelSize: 14; font.weight: Font.DemiBold; color: bt.primary ? Theme.inverse : Theme.text }
        MouseArea { id: btM; anchors.fill: parent; hoverEnabled: true; onClicked: bt.clicked() }
    }

    Glass {
        id: card
        strong: true
        anchors.centerIn: parent
        width: Math.min(parent.width - 120, 640)
        height: Math.min(parent.height - 120, head.height + col.implicitHeight + foot.height + 72)
        radius: Theme.r(30)
        MouseArea { anchors.fill: parent; z: -1 }

        // ---- stays on top: where you came from, and the versions in between
        Column {
            id: head
            anchors { left: parent.left; right: parent.right; top: parent.top; margins: 24 }
            spacing: 14
            Row {
                spacing: 14
                Rectangle { width: 52; height: 52; radius: 26; color: Theme.fill
                    Sym { anchors.centerIn: parent; icon: "update"; size: 28; fill: true; color: Theme.inverse } }
                Column {
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 2
                    Txt { text: ov.all ? "Every version of Daimler" : "What's new in Daimler " + ov.version; font.pixelSize: 22; font.weight: Font.DemiBold }
                    Txt { color: Theme.sub; font.pixelSize: 13
                          text: ov.all ? ov.groups.length + " versions, newest first"
                              : !ov.from ? "This version's changes"
                              : ov.groups.length > 1 ? "Updated from " + ov.from + ": " + ov.count + " changes in " + ov.groups.length + " versions. Your settings stayed as they were"
                              : "Updated from " + ov.from + ". Your settings stayed as they were" }
                }
            }
            Flow {
                visible: ov.groups.length > 1
                width: parent.width; spacing: 6
                Repeater {
                    model: ov.built && ov.groups.length > 1 ? ov.groups : []
                    Rectangle {
                        id: chip
                        required property var modelData
                        required property int index
                        readonly property bool cur: flick.at === index
                        width: chT.implicitWidth + 22; height: 28; radius: Theme.r(14)
                        color: cur ? Theme.fill : chM.containsMouse ? Theme.tileHover : Theme.tile
                        Txt { id: chT; anchors.centerIn: parent; text: chip.modelData.v; font.pixelSize: 12; font.weight: Font.DemiBold; color: chip.cur ? Theme.inverse : Theme.text }
                        MouseArea { id: chM; anchors.fill: parent; hoverEnabled: true; onClicked: flick.go(chip.index) }
                    }
                }
            }
        }

        Flickable {
            id: flick
            anchors { left: parent.left; right: parent.right; top: head.bottom; bottom: foot.top; leftMargin: 24; rightMargin: 24; topMargin: 14; bottomMargin: 10 }
            contentHeight: col.implicitHeight
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            // the version at the top of the list (the last ones can't reach the top: at the end, the last)
            readonly property int at: {
                if (atYEnd && contentY > 0) return ov.groups.length - 1;
                let n = 0;
                for (let i = 0; i < secs.count; i++) if ((secs.itemAt(i)?.y ?? 1e9) <= contentY + 24) n = i;
                return n;
            }
            function go(i) { const it = secs.itemAt(i); if (!it) return; cancelFlick(); goA.to = Math.max(0, Math.min(it.y, contentHeight - height)); goA.restart(); }
            NumberAnimation { id: goA; target: flick; property: "contentY"; duration: Ui.reduceMotion ? 0 : 320; easing.type: Easing.OutCubic }
            onMovementStarted: goA.stop()
            Column {
                id: col
                width: parent.width
                spacing: 22
                Repeater {
                    id: secs
                    model: ov.built ? ov.groups : []
                    Column {
                        id: sec
                        required property var modelData
                        required property int index
                        readonly property bool many: ov.groups.length > 1
                        readonly property bool tight: many && index > 0        // older ones: the same words, less room
                        width: col.width
                        spacing: tight ? 6 : 12
                        Row {
                            visible: sec.many
                            spacing: 8; leftPadding: 6; bottomPadding: 2
                            Txt { text: sec.modelData.v; font.pixelSize: 17; font.weight: Font.DemiBold }
                            Txt { visible: text !== ""; anchors.verticalCenter: parent.verticalCenter; text: sec.modelData.v === ov.version ? "the one you have now" : ""; color: Theme.sub; font.pixelSize: 12 }
                        }
                        Repeater {
                            model: sec.modelData.items
                            Rectangle {
                                id: it
                                required property var modelData
                                width: col.width; height: Math.max(sec.tight ? 48 : 64, itCol.implicitHeight + (sec.tight ? 18 : 24)); radius: Theme.r(sec.tight ? 16 : 20)
                                color: Theme.tile
                                Rectangle { id: itIc; x: 14; y: sec.tight ? 10 : 14; width: sec.tight ? 28 : 38; height: width; radius: width / 2; color: Qt.alpha(Theme.accent, Theme.light ? 0.16 : 0.22)
                                    Sym { anchors.centerIn: parent; icon: it.modelData.icon; size: sec.tight ? 16 : 21; fill: true; color: Theme.light ? Theme.accent : Qt.lighter(Theme.accent, 1.15) } }
                                Column {
                                    id: itCol
                                    x: sec.tight ? 54 : 66; y: sec.tight ? 9 : 12; width: parent.width - x - (go.visible ? go.width + 26 : 16)
                                    spacing: 3
                                    Txt { width: parent.width; text: it.modelData.title; font.weight: Font.DemiBold; font.pixelSize: sec.tight ? 14 : 15; wrapMode: Text.WordWrap }
                                    Txt { width: parent.width; text: it.modelData.text; textFormat: Text.StyledText; color: Theme.sub; font.pixelSize: sec.tight ? 12 : 13; wrapMode: Text.WordWrap; lineHeight: sec.tight ? 1.1 : 1.2 }
                                }
                                Rectangle {
                                    id: go
                                    visible: it.modelData.page !== ""
                                    anchors.right: parent.right; anchors.rightMargin: 14; anchors.verticalCenter: parent.verticalCenter
                                    width: goT.implicitWidth + 28; height: sec.tight ? 28 : 32; radius: Theme.r(16)
                                    color: gm.containsMouse ? Theme.tileHover : Theme.ink(0.1)
                                    Txt { id: goT; anchors.centerIn: parent; text: "Show me"; font.pixelSize: sec.tight ? 12 : 13; font.weight: Font.DemiBold }
                                    MouseArea { id: gm; anchors.fill: parent; hoverEnabled: true; onClicked: { Ui.picker = ""; Ui.openSettings(it.modelData.page); } }
                                }
                            }
                        }
                        Column {
                            visible: sec.modelData.small.length > 0
                            width: col.width
                            spacing: 6
                            leftPadding: 6
                            Txt { visible: sec.modelData.items.length > 0; text: "Also"; font.weight: Font.DemiBold; color: Theme.sub; font.pixelSize: 13; bottomPadding: 2 }
                            Repeater {
                                model: sec.modelData.small
                                Row {
                                    required property string modelData
                                    spacing: 8
                                    Txt { text: "•"; color: Theme.sub; font.pixelSize: 13 }
                                    Txt { width: col.width - 40; text: modelData; textFormat: Text.StyledText; color: Theme.sub; font.pixelSize: 13; wrapMode: Text.WordWrap }
                                }
                            }
                        }
                    }
                }
            }
        }

        // ---- stays at the bottom, however long the list is
        Item {
            id: foot
            anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: 24; bottomMargin: 20 }
            height: 40
            Row {
                anchors.verticalCenter: parent.verticalCenter; x: 6; spacing: 18
                Txt { text: ov.all ? "Only what's new" : "Earlier versions"; visible: ov.all || ov.groups.length < ov.versions.length; color: Theme.accent; font.pixelSize: 13
                      MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: { flick.contentY = 0; ov.all = !ov.all; } } }
                Txt { text: "On GitHub"; color: Theme.accent; font.pixelSize: 13
                      MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                  onClicked: { Qt.openUrlExternally("https://github.com/Kharata14/daimler/releases"); Ui.picker = ""; } } }
            }
            Btn { anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter; text: "Got it"; primary: true; onClicked: Ui.picker = "" }
        }
    }
}
