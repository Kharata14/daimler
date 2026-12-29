import QtQuick
import Quickshell
import Quickshell.Io
import qs
import qs.services
import qs.components

// "What's new": once, the first time Daimler starts after an update (not after the first install),
// and again from Settings › About. It reads this version's part of CHANGELOG.md, so it works offline,
// and a line that names a setting ("Settings › Calendar") gets a button that opens it.
//   qs -c daimler ipc call whatsnew open
Overlay {
    id: ov
    open: Ui.picker === "whatsnew"
    onCloseRequested: Ui.picker = ""
    onOpenChanged: if (!open && ov.version) seenF.setText(ov.version)   // seen once it's closed

    property string version: ""
    property string from: ""              // the version you had before, if this is an update
    property var items: []                // [{ title, text, icon, page }]
    property var small: []                // the smaller fixes, as plain lines

    readonly property var pages: ({ "Wi-Fi": "wifi", "Bluetooth": "bt", "Sound": "sound", "Phone": "phone", "Appearance": "look", "Style": "style", "Top bar": "bar",
                                    "Notifications": "notifications", "Calendar": "calendar", "Mouse & touchpad": "mouse",
                                    "Accessibility": "access", "Desktop & dock": "desktop", "Logs": "logs", "Display": "display", "Atlas": "atlas",
                                    "Battery & power": "power", "Keyboard": "keyboard", "About": "about", "Island": "island",
                                    "Layouts": "layouts", "Privacy & security": "privacy", "VPN": "vpn", "Date & time": "time", "Developer": "dev" })
    function iconFor(t) {
        const s = t.toLowerCase();
        return /^from an error/.test(s) ? "bug_report" : /^unpushed work/.test(s) ? "cloud_upload" : /^reviews waiting/.test(s) ? "rate_review" : /^a dev server on your phone/.test(s) ? "qr_code" : /^compare two copies/.test(s) ? "difference" : /^time per project/.test(s) ? "timer" : /^git branch/.test(s) ? "commit" : /^pull request/.test(s) ? "check_circle" : /^dev servers/.test(s) ? "dns" : /^projects in search/.test(s) ? "code" : /^copied json/.test(s) ? "data_object" : /^quick tools/.test(s) ? "calculate" : /^phone over usb/.test(s) ? "usb" : /^internet over usb/.test(s) ? "usb" : /^tidier notifications/.test(s) ? "notifications" : /^your own gestures/.test(s) ? "swipe" : /^notifications your way/.test(s) ? "notifications_active" : /^new apps on a new workspace/.test(s) ? "add_to_photos" : /^logs/.test(s) ? "receipt_long" : /^ready-made looks/.test(s) ? "auto_awesome" : /^a picture for each workspace/.test(s) ? "photo_library" : /^lock screen your way/.test(s) ? "lock_clock" : /^how things move/.test(s) ? "motion_mode" : /^app icon shapes/.test(s) ? "apps" : /^your own shortcuts/.test(s) ? "keyboard_command_key" : /^search inside files/.test(s) ? "manage_search" : /^files no app/.test(s) ? "apps" : /^windows programs/.test(s) ? "window" : /^overheating/.test(s) ? "device_thermostat" : /^time zone follows/.test(s) ? "travel_explore" : /^live wallpapers/.test(s) ? "movie" : /^app permissions/.test(s) ? "shield_lock" : /^microphone off/.test(s) ? "mic_off" : /^desktop widgets/.test(s) ? "widgets" : /^long screenshots/.test(s) ? "vertical_align_bottom" : /^save your work/.test(s) ? "battery_alert" : /^clean microphone/.test(s) ? "graphic_eq" : /^fingerprint/.test(s) ? "fingerprint" : /^5 ghz/.test(s) ? "wifi_channel" : /^your own colou?rs/.test(s) ? "palette" : /^looks /.test(s) ? "style" : /^corners /.test(s) ? "rounded_corner" : /^windows /.test(s) ? "select_window" : /^font /.test(s) ? "font_download" : /^top bar /.test(s) ? "toolbar" : /^clearer or more solid/.test(s) ? "blur_on" : /^a tinted island/.test(s) ? "widgets" : /^colou?r style/.test(s) ? "contrast" : /^screens you plug/.test(s) ? "desktop_windows" : /^stays awake/.test(s) ? "downloading" : /^shake/.test(s) ? "arrow_selector_tool" : /^voice|dictat/.test(s) ? "mic" : /^qr/.test(s) ? "qr_code" : /^vpn/.test(s) ? "vpn_key" : /^copied password/.test(s) ? "password"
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
        const parts = md.split(/^## /m).slice(1);
        // every version since the one you had (an update can skip some), else just this one
        const ver = p => p.split("\n")[0].trim().split(/\s/)[0];
        const since = ov.from ? parts.filter(p => ov.vcmp(ver(p), ov.from) > 0 && ov.vcmp(ver(p), ov.version) <= 0) : [];
        const sec = since.length ? since.join("\n") : (parts.find(p => ver(p) === ov.version) ?? parts[0] ?? "");
        const lines = [];
        for (const l of sec.split("\n").slice(1)) {
            if (/^\s*[-*] /.test(l)) lines.push(l.replace(/^\s*[-*] /, "").trim());
            else if (/^\s{2,}\S/.test(l) && lines.length) lines[lines.length - 1] += " " + l.trim();
        }
        const big = [], rest = [];
        for (const l of lines) {
            const m = l.match(/^\*\*(.+?)\*\*[:\s—-]*(.*)$/);
            const where = Object.keys(ov.pages).sort((x, y) => y.length - x.length).find(n => l.includes("Settings › " + n));
            if (m) big.push({ title: m[1], text: ov.inline(m[2]).replace(/^./, c => c.toUpperCase()), icon: ov.iconFor(m[1] + " " + m[2]),
                              page: where ? ov.pages[where] : "" });
            else rest.push(ov.inline(l.replace(/^Fixed:\s*/, "")).replace(/^./, c => c.toUpperCase()));
        }
        ov.items = big; ov.small = rest;
    }

    // what to show, and whether this start is the first one after an update
    FileView { id: verF; path: Quickshell.shellDir + "/VERSION"; onLoaded: { ov.version = text().trim(); ov.decide(); } }
    FileView { id: logF; path: Quickshell.shellDir + "/CHANGELOG.md"; property bool got: false; onLoaded: { got = true; ov.decide(); } }
    FileView { id: seenF; path: Quickshell.env("HOME") + "/.local/state/daimler/seen-version"; printErrors: false
               property bool done: false; property bool got: false
               onLoaded: { got = true; done = true; ov.decide(); } onLoadFailed: { done = true; ov.decide(); } }
    property bool decided: false
    function decide() {
        if (decided || !ov.version || !logF.got || !seenF.done) return;
        decided = true;
        const seen = seenF.got ? seenF.text().trim() : "";
        if (seen && seen !== ov.version) ov.from = seen;
        ov.parse(logF.text());
        if (!seen) { seenF.setText(ov.version); return; }          // the first install: nothing is "new"
        if (seen !== ov.version) showT.start();
    }
    Timer { id: showT; interval: 8000; onTriggered: { if (Ui.locked || Ui.picker !== "" || Ui.settings) { restart(); return; } Ui.picker = "whatsnew"; } }
    IpcHandler { target: "whatsnew"; function open(): void { ov.parse(logF.text()); Ui.closeAll(); Ui.picker = "whatsnew"; } }

    Glass {
        id: card
        strong: true
        anchors.centerIn: parent
        width: Math.min(parent.width - 120, 640)
        height: Math.min(parent.height - 120, col.implicitHeight + 48)
        radius: Theme.r(30)
        MouseArea { anchors.fill: parent; z: -1 }
        Flickable {
            anchors { fill: parent; margins: 24 }
            contentHeight: col.implicitHeight
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            Column {
                id: col
                width: parent.width
                spacing: 14
                Row {
                    spacing: 14
                    Rectangle { width: 52; height: 52; radius: 26; color: Theme.fill
                        Sym { anchors.centerIn: parent; icon: "update"; size: 28; fill: true; color: Theme.inverse } }
                    Column {
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 2
                        Txt { text: "What's new in Daimler " + ov.version; font.pixelSize: 22; font.weight: Font.DemiBold }
                        Txt { text: ov.from ? "Updated from " + ov.from + ". Your settings stayed as they were" : "This version's changes"; color: Theme.sub; font.pixelSize: 13 }
                    }
                }
                Item { width: 1; height: 2 }
                Repeater {
                    model: ov.items
                    Rectangle {
                        id: it
                        required property var modelData
                        width: col.width; height: Math.max(64, itCol.implicitHeight + 24); radius: Theme.r(20)
                        color: Theme.tile
                        Rectangle { id: itIc; x: 14; y: 14; width: 38; height: 38; radius: 19; color: Qt.alpha(Theme.accent, Theme.light ? 0.16 : 0.22)
                            Sym { anchors.centerIn: parent; icon: it.modelData.icon; size: 21; fill: true; color: Theme.light ? Theme.accent : Qt.lighter(Theme.accent, 1.15) } }
                        Column {
                            id: itCol
                            x: 66; y: 12; width: parent.width - 66 - (go.visible ? go.width + 26 : 16)
                            spacing: 3
                            Txt { width: parent.width; text: it.modelData.title; font.weight: Font.DemiBold; font.pixelSize: 15; wrapMode: Text.WordWrap }
                            Txt { width: parent.width; text: it.modelData.text; textFormat: Text.StyledText; color: Theme.sub; font.pixelSize: 13; wrapMode: Text.WordWrap; lineHeight: 1.2 }
                        }
                        Rectangle {
                            id: go
                            visible: it.modelData.page !== ""
                            anchors.right: parent.right; anchors.rightMargin: 14; anchors.verticalCenter: parent.verticalCenter
                            width: goT.implicitWidth + 28; height: 32; radius: Theme.r(16)
                            color: gm.containsMouse ? Theme.tileHover : Theme.ink(0.1)
                            Txt { id: goT; anchors.centerIn: parent; text: "Show me"; font.pixelSize: 13; font.weight: Font.DemiBold }
                            MouseArea { id: gm; anchors.fill: parent; hoverEnabled: true; onClicked: { Ui.picker = ""; Ui.openSettings(it.modelData.page); } }
                        }
                    }
                }
                Column {
                    visible: ov.small.length > 0
                    width: col.width
                    spacing: 6
                    leftPadding: 6
                    Txt { text: "Also"; font.weight: Font.DemiBold; color: Theme.sub; font.pixelSize: 13; bottomPadding: 2 }
                    Repeater {
                        model: ov.small
                        Row {
                            required property string modelData
                            spacing: 8
                            Txt { text: "•"; color: Theme.sub; font.pixelSize: 13 }
                            Txt { width: col.width - 40; text: modelData; textFormat: Text.StyledText; color: Theme.sub; font.pixelSize: 13; wrapMode: Text.WordWrap }
                        }
                    }
                }
                Item {
                    width: col.width; height: 40
                    Txt { anchors.verticalCenter: parent.verticalCenter; x: 6; text: "All changes on GitHub"; color: Theme.accent; font.pixelSize: 13
                          MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                      onClicked: { Qt.openUrlExternally("https://github.com/Kharata14/daimler/releases"); Ui.picker = ""; } } }
                    Rectangle {
                        anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                        width: okT.implicitWidth + 36; height: 38; radius: Theme.r(19)
                        color: om.pressed ? Qt.darker(Theme.fill, 1.15) : Theme.fill
                        Txt { id: okT; anchors.centerIn: parent; text: "Got it"; font.pixelSize: 14; font.weight: Font.DemiBold; color: Theme.inverse }
                        MouseArea { id: om; anchors.fill: parent; onClicked: Ui.picker = "" }
                    }
                }
            }
        }
    }
}
