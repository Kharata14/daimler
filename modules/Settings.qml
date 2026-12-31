import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Widgets
import Quickshell.Hyprland
import qs
import qs.services
import qs.components

// Daimler Settings: one place for the desktop and the system, in plain words.
//   qs -c daimler ipc call settings open [page]     (or the "Settings" app in the library)
// The window only exists while it's open (LazyLoader), so it costs nothing otherwise.
Scope {
    id: scope
    property string page: "wifi"

    Connections { target: Ui; function onSettingsPageChanged() { if (Ui.settingsPage) { scope.page = Ui.settingsPage; Ui.settingsPage = ""; } } }
    IpcHandler {
        target: "settings"
        function open(page: string): void { if (page) scope.page = page; Ui.closeAll(); Ui.settings = true; }
        function close(): void { Ui.settings = false; }
        function start(): void { Ui.openSettings(""); }   // no page: the library's "Settings" app
    }

    LazyLoader {
        active: Ui.settings
        FloatingWindow {
            id: win
            title: "Daimler Settings"
            implicitWidth: 1040; implicitHeight: 720
            color: Theme.light ? Qt.rgba(0.95, 0.95, 0.97, 0.66) : Qt.rgba(0.07, 0.07, 0.09, 0.58)
            onVisibleChanged: if (!visible) Ui.settings = false; else focusSearch.restart()
            Timer { id: focusSearch; interval: 60; onTriggered: { sq.forceActiveFocus(); sq.selectAll(); } }

            readonly property var pages: [
                { id: "wifi", label: "Wi-Fi", icon: "wifi", group: "Connections" },
                { id: "bt", label: "Bluetooth", icon: "bluetooth", group: "Connections" },
                { id: "sound", label: "Sound", icon: "volume_up", group: "Connections" },
                { id: "phone", label: "Phone", icon: "smartphone", group: "Connections" },
                { id: "vpn", label: "VPN", icon: "vpn_key", group: "Connections" },
                { id: "net", label: "Internet use", icon: "data_usage", group: "Connections" },
                { id: "look", label: "Appearance", icon: "palette", group: "Desktop" },
                { id: "style", label: "Style", icon: "style", group: "Desktop" },
                { id: "bar", label: "Top bar", icon: "toolbar", group: "Desktop" },
                { id: "notifications", label: "Notifications", icon: "notifications", group: "Desktop" },
                { id: "island", label: "Island", icon: "widgets", group: "Desktop" },
                { id: "calendar", label: "Calendar", icon: "calendar_month", group: "Desktop" },
                { id: "layouts", label: "Layouts", icon: "dashboard_customize", group: "Desktop" },
                { id: "mouse", label: "Mouse & touchpad", icon: "mouse", group: "Desktop" },
                { id: "access", label: "Accessibility", icon: "accessibility_new", group: "Desktop" },
                { id: "desktop", label: "Desktop & dock", icon: "dock_to_bottom", group: "Desktop" },
                { id: "display", label: "Display", icon: "desktop_windows", group: "Desktop" },
                { id: "atlas", label: "Atlas", icon: "graphic_eq", group: "Desktop" },
                { id: "power", label: "Battery & power", icon: "battery_charging_full", group: "System" },
                { id: "keyboard", label: "Keyboard", icon: "keyboard", group: "System" },
                { id: "time", label: "Date & time", icon: "schedule", group: "System" },
                { id: "privacy", label: "Privacy & security", icon: "shield_lock", group: "System" },
                { id: "printers", label: "Printers", icon: "print", group: "System" },
                { id: "apps", label: "Default apps", icon: "apps", group: "System" },
                { id: "startup", label: "Startup apps", icon: "rocket_launch", group: "System" },
                { id: "storage", label: "Storage", icon: "hard_drive", group: "System" },
                { id: "health", label: "Health", icon: "health_and_safety", group: "System" },
                { id: "backups", label: "Backups", icon: "settings_backup_restore", group: "System" },
                { id: "dev", label: "Developer", icon: "code", group: "System" },
                { id: "logs", label: "Logs", icon: "receipt_long", group: "System" },
                { id: "about", label: "About", icon: "info", group: "System" }
            ]

            // search: what each page has, in plain words (the sidebar filters as you type)
            readonly property var words: ({
                net: "internet use usage data traffic bandwidth download upload speed slow hotspot phone app limited metered",
                wifi: "wifi wireless internet network password hotspot connect",
                bt: "bluetooth headphones earbuds speaker mouse keyboard pair",
                sound: "sound volume speakers microphone mic output input audio headphones",
                dev: "developer programmer programming code git branch github pull request pr checks ci ports localhost dev server projects editor rider vscode terminal json jwt token base64 uuid hash sha timestamp unix clipboard error stack trace exception line unpushed commit push review compare diff phone qr time tracking hours per project",
                phone: "phone samsung android kde connect mirror screen sms messages camera files share pair iphone ios apple bluetooth notifications usb tethering tether cable hotspot internet",
                look: "appearance dark light mode wallpaper background colour color theme pointer cursor dock hide icons workspace picture video live",
                style: "style look looks ready-made share corners font windows gaps border glow dim icon shape icon pack papirus animation animations motion snappy bouncy lock screen clock lock picture",
                notifications: "notifications do not disturb dnd quiet pop-ups alerts apps screen sharing presenting corner top right bottom position where how long size compact large banner message text",
                vpn: "vpn wireguard openvpn private network tunnel lock",
                island: "island note notes reminder remind later back project app todo usb stick eject unplug wi-fi login page hotel captive portal where was i left off live progress downloads copies copying files steam store weather temperature rain umbrella celsius fahrenheit place city lyrics eye breaks rest 20",
                layouts: "layouts workspaces apps open together work games save arrange windows",
                calendar: "calendar google outlook icloud events meetings ics ical webcal reminders schedule agenda join zoom meet teams",
                mouse: "mouse touchpad shake find cursor pointer big trackpad pointer speed acceleration scroll natural tap click left-handed gestures gesture swipe pinch fingers three four",
                access: "accessibility hearing headphones loud volume limit zoom magnifier text size font bigger pointer cursor colour filter color blind grey invert motion animations",
                desktop: "desktop dock bar island widgets workspaces control center buttons vpn qr new apps open space windows",
                display: "display screen monitor resolution refresh rate hz scale brightness night light hdmi external",
                atlas: "atlas assistant voice ai gemini api key chat wake",
                power: "battery power charger weak charging saver performance sleep lid refresh rate hz 60 144 hot heat temperature overheating hibernate",
                keyboard: "keyboard add language input layout switch wrong language retype layout language georgian english shortcuts key repeat typing windows alt tab alt+tab f4 snap win voice typing dictation speech reopen closed window qr code scan your own shortcuts custom hotkey add shortcut",
                time: "date time clock zone timezone 24-hour 12-hour region travel follows",
                privacy: "privacy security password clipboard clear camera microphone screen sharing dots indicator firewall encryption lock screen sleep idle clipboard history search inside files index fingerprint app permissions flatpak",
                printers: "printers printing scanner cups",
                apps: "default apps browser mail music video files open with",
                startup: "startup login autostart apps",
                storage: "storage disk space full grew growing bigger clean cleanup junk cache trash downloads",
                health: "health disk smart battery wear temperature crashes",
                logs: "logs log errors problems crash crashes debug report journal troubleshoot help bug save send export zip what's happening",
                backups: "backups snapshots time machine restore undo update versions deleted",
                about: "about system version computer hardware cpu gpu memory ram update"
            })
            property string query: ""
            readonly property var shown: {
                const q = win.query.trim().toLowerCase();
                if (!q) return win.pages;
                const terms = q.split(/\s+/);
                return win.pages.filter(p => { const hay = (p.label + " " + (win.words[p.id] ?? "")).toLowerCase(); return terms.every(t => hay.includes(t)); });
            }

            // ---------------------------------------------------------- building blocks
            component Group: Rectangle {   // a rounded card of rows, like iOS settings
                default property alias rows: groupCol.data
                property string title: ""
                Layout.fillWidth: true
                implicitHeight: groupCol.implicitHeight + (title ? 30 : 0) + 8
                radius: Theme.r(22)
                color: Theme.tile
                Txt { visible: parent.title !== ""; x: 18; y: 12; text: parent.title; font.pixelSize: 12; font.weight: Font.DemiBold; color: Theme.sub }
                Column { id: groupCol; x: 6; y: parent.title ? 30 : 4; width: parent.width - 12 }
            }
            component Chip: Rectangle {   // a small on/off pill (which focus modes let an app through)
                property string text
                property bool on: false
                signal clicked()
                width: chT.implicitWidth + 22; height: 28; radius: Theme.r(14)
                color: on ? Theme.accent : chM.containsMouse ? Theme.tileHover : Theme.tile
                Txt { id: chT; anchors.centerIn: parent; text: parent.text; font.pixelSize: 12; font.weight: Font.DemiBold; color: parent.on ? Theme.onAccent : Theme.sub }
                MouseArea { id: chM; anchors.fill: parent; hoverEnabled: true; onClicked: parent.clicked() }
            }
            component Row2: Item {   // icon, title + subtitle, something on the right
                id: r2
                property string icon: ""
                property string title: ""
                property string sub: ""
                property bool clickable: false
                default property alias trailing: trail.data
                signal clicked()
                width: parent ? parent.width : 300
                implicitHeight: sub ? 58 : 48
                Rectangle { anchors.fill: parent; radius: Theme.r(12); color: r2.clickable && rh.containsMouse ? Theme.ink(0.08) : "transparent" }
                Sym { id: ri; visible: r2.icon !== ""; x: 12; anchors.verticalCenter: parent.verticalCenter; icon: r2.icon; size: 20; color: Theme.sub }
                Column {
                    anchors.left: ri.visible ? ri.right : parent.left; anchors.leftMargin: 12
                    anchors.right: trail.left; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter
                    Txt { width: parent.width; text: r2.title; font.pixelSize: 14 }
                    Txt { visible: r2.sub !== ""; width: parent.width; text: r2.sub; font.pixelSize: 12; color: Theme.sub }
                }
                Row { id: trail; anchors.right: parent.right; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter; spacing: 8 }
                MouseArea { id: rh; anchors.fill: parent; z: -1; hoverEnabled: true; enabled: r2.clickable; onClicked: r2.clicked() }
            }
            component Toggle: Rectangle {
                id: tg
                property bool on: false
                signal toggled()
                width: 48; height: 28; radius: Theme.r(14)
                color: on ? Theme.accent : Theme.ink(Theme.light ? 0.34 : 0.18)
                Behavior on color { ColorAnimation { duration: 180 } }
                Spring { id: tk; target: tg.on ? 1 : 0; k: 320; c: 24; precision: 0.002 }
                Rectangle { width: 22; height: 22; radius: 11; y: 3; x: 3 + 20 * tk.value; color: "white" }
                MouseArea { anchors.fill: parent; anchors.margins: -6; onClicked: tg.toggled() }
            }
            component Segments: Rectangle {   // pick one of a few
                id: sg
                property var options: []       // [[value, label]]
                property string value: ""
                signal picked(string v)
                width: segRow.implicitWidth + 8; height: 34; radius: Theme.r(17)
                color: Theme.tile
                Row {
                    id: segRow; x: 4; anchors.verticalCenter: parent.verticalCenter
                    Repeater {
                        model: sg.options
                        Rectangle {
                            required property var modelData
                            width: segTxt.implicitWidth + 26; height: 28; radius: Theme.r(14)
                            color: sg.value === modelData[0] ? Theme.fill : "transparent"
                            Behavior on color { ColorAnimation { duration: 160 } }
                            Txt { id: segTxt; anchors.centerIn: parent; text: parent.modelData[1]; font.pixelSize: 13
                                  color: sg.value === parent.modelData[0] ? Theme.inverse : Theme.sub; font.weight: Font.DemiBold }
                            MouseArea { anchors.fill: parent; onClicked: sg.picked(parent.modelData[0]) }
                        }
                    }
                }
            }
            component Slider: Item {
                id: sl
                property real value: 0
                signal moved(real v)
                width: 260; height: 28
                Rectangle { anchors.verticalCenter: parent.verticalCenter; width: parent.width; height: 8; radius: 4; color: Theme.ink(0.14)
                    Rectangle { width: Math.max(8, parent.width * sl.value); height: parent.height; radius: Theme.r(4); color: Theme.text } }
                Rectangle { x: (sl.width - 22) * sl.value; anchors.verticalCenter: parent.verticalCenter; width: 22; height: 22; radius: 11; color: "white"; border.width: 1; border.color: Theme.ink(0.15) }
                MouseArea { anchors.fill: parent
                    function at(m) { sl.moved(Math.max(0, Math.min(1, m.x / width))); }
                    onPressed: (m) => at(m); onPositionChanged: (m) => { if (pressed) at(m); } }
            }
            component Btn: Rectangle {
                id: bt
                property string text: ""
                property bool danger: false
                property bool primary: false   // the main thing to do here
                signal clicked()
                width: btTxt.implicitWidth + 28; height: 32; radius: Theme.r(16)
                color: bt.primary ? (bm2.pressed ? Qt.darker(Theme.fill, 1.15) : Theme.fill) : bm2.pressed ? Theme.ink(0.26) : bm2.containsMouse ? Theme.tileHover : Theme.tile
                Txt { id: btTxt; anchors.centerIn: parent; text: bt.text; font.pixelSize: 13; font.weight: Font.DemiBold; color: bt.primary ? Theme.inverse : bt.danger ? "#ff453a" : Theme.text }
                MouseArea { id: bm2; anchors.fill: parent; hoverEnabled: true; onClicked: bt.clicked() }
            }
            function gb(n) { return n >= 1e12 ? (n / 1e12).toFixed(1) + " TB" : n >= 1e9 ? (n / 1e9).toFixed(1) + " GB" : Math.round(n / 1e6) + " MB"; }

            // ---------------------------------------------------------- data from scripts/sysinfo.py
            property var about: ({})
            property var defaults: []
            property var startup: []
            // ---- Display: screens as you arrange them before pressing Apply
            property var dEdit: []
            property int dSel: 0
            property int confirmLeft: 0       // after Apply: seconds left to keep the new setup
            property bool dDirty: false
            function lw(m) { return Math.round(m.mode.w / m.scale); }
            function lh(m) { return Math.round(m.mode.h / m.scale); }
            function dLoad(list) {
                win.dEdit = list.filter(m => !m.disabled).map(m => ({ name: m.name, desc: m.desc, laptop: m.laptop, modes: m.modes, scale: m.scale, x: m.x, y: m.y,
                    mode: m.modes.slice().sort((a, b) => Math.abs(a.hz - m.hz) - Math.abs(b.hz - m.hz)).find(o => o.w === m.w && o.h === m.h) ?? { w: m.w, h: m.h, hz: m.hz, id: m.w + "x" + m.h + "@" + m.hz.toFixed(2) } }));
                win.dDirty = false;
            }
            function dLabel(m) { return m.laptop ? "Laptop screen" : (m.desc || m.name).replace(/ [A-Z0-9]{6,}$/, "").replace(/^Dell Inc\. /, "").replace(/Corporation /, ""); }
            // put screen i against the nearest edge of another one, tops / lefts lined up; then no gaps
            function dSnap(list, i) {
                const r = list[i]; let best = null, bd = 1e12;
                for (let j = 0; j < list.length; j++) {
                    if (j === i) continue;
                    const f = list[j];
                    for (const c of [{ x: f.x + lw(f), y: f.y }, { x: f.x - lw(r), y: f.y }, { x: f.x, y: f.y + lh(f) }, { x: f.x, y: f.y - lh(r) }]) {
                        const d = (c.x - r.x) ** 2 + (c.y - r.y) ** 2;
                        if (d < bd) { bd = d; best = c; }
                    }
                }
                if (best) { r.x = best.x; r.y = best.y; }
            }
            function dTidy(list, moved) {
                if (moved >= 0) dSnap(list, moved);
                else { const order = list.map((m, i) => i).sort((a, b) => list[a].x - list[b].x); for (const i of order.slice(1)) dSnap(list, i); }
                const mx = Math.min(...list.map(m => m.x)), my = Math.min(...list.map(m => m.y));
                for (const m of list) { m.x -= mx; m.y -= my; }
                win.dEdit = list.slice(); win.dDirty = true;
            }
            function dSet(i, change) { const l = win.dEdit.map(m => Object.assign({}, m)); Object.assign(l[i], change); win.dTidy(l, -1); }
            Process { id: dGetP; running: true; command: ["python3", "-I", Quickshell.shellDir + "/scripts/display.py", "get"]
                      stdout: StdioCollector { onStreamFinished: { try { win.dLoad(JSON.parse(text)); } catch (e) {} } } }
            Process { id: dApplyP; onExited: { win.confirmLeft = 15; confirmT.restart(); dGetP.running = true; } }
            Process { id: dRevertP; command: ["python3", "-I", Quickshell.shellDir + "/scripts/display.py", "revert"]; onExited: { win.confirmLeft = 0; dGetP.running = true; } }
            Timer { id: confirmT; interval: 1000; repeat: true; running: win.confirmLeft > 0
                    onTriggered: { win.confirmLeft -= 1; if (win.confirmLeft <= 0) dRevertP.running = true; } }
            function dApply() {
                const cfg = win.dEdit.map(m => ({ name: m.name, mode: m.mode.id, x: m.x, y: m.y, scale: m.scale }));
                dApplyP.command = ["python3", "-I", Quickshell.shellDir + "/scripts/display.py", "apply", JSON.stringify(cfg)];
                dApplyP.running = true;
            }
            // ---- battery use per app today (scripts/drain.py)
            property var drain: null
            Process { id: drP; command: ["python3", "-I", Quickshell.shellDir + "/scripts/drain.py", "report"]
                      stdout: StdioCollector { onStreamFinished: { try { win.drain = JSON.parse(text); } catch (e) {} } } }
            // ---- Backups (desktop-snapshot)
            property var backups: []
            Process { id: bkP; command: ["python3", "-I", Quickshell.shellDir + "/scripts/sysinfo.py", "backups"]
                      stdout: StdioCollector { onStreamFinished: { try { win.backups = JSON.parse(text); } catch (e) {} } } }
            Process { id: bkSaveP; command: [Theme.home + "/.local/bin/desktop-snapshot", "saved-from-settings"]; onExited: bkP.running = true }
            property string bkArmed: ""
            property var storage: null
            // new pages: Mouse & touchpad / Accessibility (scripts/hyprset.py), Date & time, Privacy & security,
            // Printers (scripts/sysset.py)
            property var hy: null
            property var tinfo: null
            property var sec: null
            property var prn: null
            property string zoneQuery: ""
            property string sysMsg: ""
            Process { id: hyP; command: ["python3", "-I", Quickshell.shellDir + "/scripts/hyprset.py", "get"]
                      stdout: StdioCollector { onStreamFinished: { try { win.hy = JSON.parse(text); } catch (e) {} } } }
            Process { id: hySetP; onExited: hyP.running = true }
            function hset(opt, v) { const h = Object.assign({}, win.hy ?? {}); h[opt] = v; win.hy = h;
                                    hySetP.command = ["python3", "-I", Quickshell.shellDir + "/scripts/hyprset.py", "set", opt, String(v)]; hySetP.running = true; }
            Process { id: timeP; command: ["python3", "-I", Quickshell.shellDir + "/scripts/sysset.py", "time"]
                      stdout: StdioCollector { onStreamFinished: { try { win.tinfo = JSON.parse(text); } catch (e) {} } } }
            Process { id: secP; command: ["python3", "-I", Quickshell.shellDir + "/scripts/sysset.py", "security"]
                      stdout: StdioCollector { onStreamFinished: { try { win.sec = JSON.parse(text); } catch (e) {} } } }
            Process { id: prnP; command: ["python3", "-I", Quickshell.shellDir + "/scripts/sysset.py", "printers"]
                      stdout: StdioCollector { onStreamFinished: { try { win.prn = JSON.parse(text); } catch (e) {} } } }
            Process { id: sysP
                      onRunningChanged: if (running) win.sysMsg = ""
                      onExited: (code) => { if (code === 126 || code === 127) win.sysMsg = "Cancelled"; else if (code !== 0) win.sysMsg = "That didn't work";
                                            timeP.running = true; secP.running = true; prnP.running = true; } }
            function sys2(args) { sysP.command = args; sysP.running = true; }
            // Settings › Keyboard › Windows-style shortcuts (scripts/hyprset.py keys / key; end of hypr/keys.lua)
            property string layoutRenaming: ""
            property string lookRenaming: ""
            // Settings › Style: theme.py does the remembering; fonts you have, a few good ones first
            // a file dialog for a picture (scripts/theme.py pick-picture); then(path) if one was chosen
            function pickPicture(title, then) { const p = picP.createObject(win, { command: ["python3", "-I", Quickshell.shellDir + "/scripts/theme.py", "pick-picture", title] }); p.then = then; p.running = true; }
            Component { id: picP; Process { id: pp; property var then: null
                stdout: StdioCollector { onStreamFinished: { try { const r = JSON.parse(text); if (r.ok && pp.then) pp.then(r.path); } catch (e) {} } }
                onExited: pp.destroy() } }
            function theme(...args) { Quickshell.execDetached(["python3", "-I", Quickshell.shellDir + "/scripts/theme.py", ...args]); }
            readonly property var allFonts: Qt.fontFamilies().filter(f => !/^(Noto (Sans|Serif) (?!$)|Noto Color|Noto Music|Material|Symbols|Nerd|DejaVu Math|Font Awesome)/.test(f) && !/(Mono|Emoji|Symbols|Icons)/.test(f))
            readonly property var fontPicks: [Theme.fontDefault, "Inter", "Noto Sans", "Roboto", "Cantarell", "Ubuntu", "IBM Plex Sans", "Open Sans", "Fira Sans",
                                              "Atkinson Hyperlegible", "Lato", "Nunito", "Poppins", "Manrope", "Outfit", "DejaVu Sans"].filter(f => f === Theme.fontDefault || Qt.fontFamilies().includes(f))
            function setFont(f) { Theme.fontChoice = f === Theme.fontDefault ? "" : f; win.theme("look", "font", f === Theme.fontDefault ? "default" : f); }
            property var wk: ({})
            Process { id: wkP; command: ["python3", "-I", Quickshell.shellDir + "/scripts/hyprset.py", "keys"]
                      stdout: StdioCollector { onStreamFinished: { try { win.wk = JSON.parse(text); } catch (e) {} } } }
            Process { id: wkSetP; onExited: wkP.running = true }
            // shake to find the cursor (hypr/keys.lua reads it; hyprset.py keeps it)
            property var ms: ({ findCursor: true, findCursorScale: 3 })
            Process { id: msP; command: ["python3", "-I", Quickshell.shellDir + "/scripts/hyprset.py", "mouse"]
                      stdout: StdioCollector { onStreamFinished: { try { win.ms = JSON.parse(text); } catch (e) {} } } }
            Process { id: msSetP; onExited: msP.running = true }
            function mset(name, v) { const m = Object.assign({}, win.ms); m[name] = v; win.ms = m;
                                     msSetP.command = ["python3", "-I", Quickshell.shellDir + "/scripts/hyprset.py", "mouse-set", name, String(v)]; msSetP.running = true; }
            // Settings › Logs (scripts/logs.py): look at one, open it in a text editor, or save them all in a .zip
            readonly property string logsPy: Quickshell.shellDir + "/scripts/logs.py"
            property var logList: []
            property var logSel: null              // the one being looked at
            property string logText: ""
            property string logMode: "all"
            property bool logPrivate: true
            property var logSaved: null
            property string logMsg: ""
            Process { id: logListP; command: ["python3", "-I", win.logsPy, "list"]
                      stdout: StdioCollector { onStreamFinished: { try { win.logList = JSON.parse(text).filter(l => l.ok); } catch (e) {} } } }
            Process { id: logShowP
                      stdout: StdioCollector { onStreamFinished: { win.logText = text; logScroll.toEnd(); } } }
            Process { id: logSaveP
                      stdout: StdioCollector { onStreamFinished: { try { win.logSaved = JSON.parse(text); } catch (e) { win.logSaved = { ok: false }; } } } }
            Process { id: logCopyP
                      stdout: StdioCollector { onStreamFinished: { try { const r = JSON.parse(text); win.logMsg = r.ok ? "Copied " + r.lines + " lines" : "Couldn't copy"; } catch (e) {} } } }
            function logShow(l, mode) { win.logSel = l; win.logMode = mode; win.logMsg = ""; win.logText = "Reading…";
                                        logShowP.running = false; logShowP.command = ["python3", "-I", win.logsPy, "show", l.id, mode]; logShowP.running = true; }
            function logSave() { if (logSaveP.running) return; win.logSaved = null;
                                 logSaveP.command = ["python3", "-I", win.logsPy, "save", win.logPrivate ? "private" : "full"]; logSaveP.running = true; }
            // Settings › Mouse & touchpad › Gestures (scripts/gestures.py; hypr/look.lua and services/Gesture.qml read it)
            property var gs: ({})
            property string gsOpen: ""            // the gesture whose choices are showing
            readonly property var gsSlots: [
                ["3side", "3 fingers left or right", "swipe"], ["3up", "3 fingers up", "swipe_up"], ["3down", "3 fingers down", "swipe_down"],
                ["3in", "Pinch in with 3 fingers", "pinch_zoom_in"], ["3out", "Pinch out with 3 fingers", "pinch_zoom_out"],
                ["4side", "4 fingers left or right", "swipe"], ["4up", "4 fingers up", "swipe_up"], ["4down", "4 fingers down", "swipe_down"],
                ["4in", "Pinch in with 4 fingers", "pinch_zoom_in"], ["4out", "Pinch out with 4 fingers", "pinch_zoom_out"]]
            readonly property var gsActions: [
                ["move", "Move the window"], ["resize", "Resize the window"], ["workspace", "Change workspace"],
                ["library", "App library"], ["cc", "Control Center"], ["overview", "All workspaces"],
                ["fullscreen", "Fullscreen"], ["float", "Float or tile"], ["close", "Close the window"],
                ["scratchpad", "Scratchpad"], ["screenshot", "Screenshot of an area"], ["media", "Play or pause"],
                ["lightDark", "Light or dark"], ["lock", "Lock the screen"], ["none", "Nothing"]]
            function gsLabel(a) { return (win.gsActions.find(x => x[0] === a) ?? ["", a])[1]; }
            function gsFits(slot, a) { const k = slot.slice(1);
                                       if (a === "workspace") return k === "side";
                                       if (a === "move" || a === "resize") return k === "side" || k === "up" || k === "down";
                                       return true; }
            Process { id: gsP; command: ["python3", "-I", Quickshell.shellDir + "/scripts/gestures.py", "get"]
                      stdout: StdioCollector { onStreamFinished: { try { win.gs = JSON.parse(text); } catch (e) {} } } }
            Process { id: gsSetP; onExited: gsP.running = true }
            function gsSet(slot, a) { const g = Object.assign({}, win.gs); g[slot] = a; win.gs = g; win.gsOpen = "";
                                      gsSetP.command = ["python3", "-I", Quickshell.shellDir + "/scripts/gestures.py", ...(slot ? ["set", slot, a] : ["reset"])]; gsSetP.running = true; }
            // where new apps open (hyprset.py windows / windows-set; hypr/rules.lua reads it)
            property var wn: ({ newApps: "here" })
            Process { id: wnP; command: ["python3", "-I", Quickshell.shellDir + "/scripts/hyprset.py", "windows"]
                      stdout: StdioCollector { onStreamFinished: { try { win.wn = JSON.parse(text); } catch (e) {} } } }
            Process { id: wnSetP; onExited: wnP.running = true }
            function wnset(name, v) { const m = Object.assign({}, win.wn); m[name] = v; win.wn = m;
                                      wnSetP.command = ["python3", "-I", Quickshell.shellDir + "/scripts/hyprset.py", "windows-set", name, v]; wnSetP.running = true; }
            function wkey(name, on) { const w = Object.assign({}, win.wk); if (name === "all") { for (const k in w) w[k] = on; } else w[name] = on; win.wk = w;
                                      wkSetP.command = ["python3", "-I", Quickshell.shellDir + "/scripts/hyprset.py", "key", name, on ? "on" : "off"]; wkSetP.running = true; }
            function loadPage(pg) {
                if (pg === "calendar") Agenda.refresh(false);
                if (pg === "island") Weather.refresh(false);
                if (pg === "layouts") Layouts.refresh();
                if (pg === "vpn") Vpn.refresh();
                if (pg === "about") Updates.checkDaimler(false);
                if (pg === "mouse" || pg === "access" || pg === "keyboard") hyP.running = true;
                if (pg === "keyboard") wkP.running = true;
                if (pg === "mouse") { msP.running = true; gsP.running = true; }
                if (pg === "desktop") wnP.running = true;
                if (pg === "logs") logListP.running = true;
                if (pg === "time") timeP.running = true;
                if (pg === "privacy") secP.running = true;
                if (pg === "printers") prnP.running = true;
            }
            // Settings › Backups: Time Machine + undoing the last update (scripts/timemachine.py)
            property var tmS: null
            property var upd: null
            property bool updArmed: false
            property string updMsg: ""
            Process { id: tmP; command: ["python3", "-I", Quickshell.shellDir + "/scripts/timemachine.py", "status"]
                      stdout: StdioCollector { onStreamFinished: { try { win.tmS = JSON.parse(text); } catch (e) {} } } }
            Process { id: updP; command: ["python3", "-I", Quickshell.shellDir + "/scripts/timemachine.py", "update"]
                      stdout: StdioCollector { onStreamFinished: { try { win.upd = JSON.parse(text); } catch (e) {} } } }
            Process { id: undoP
                      onRunningChanged: if (running) win.updMsg = "Waiting for your password…"
                      onExited: (code) => { win.updMsg = code === 0 ? "Done: the versions from before are back. Restart the apps that were updated (or the laptop, if the list had system parts)."
                                                        : code === 126 || code === 127 ? "Cancelled" : "That didn't work (nothing was changed)";
                                            win.updArmed = false; updP.running = true; } }
            property bool atlasWake: true   // Settings › Atlas: wake word (off = ~/.config/atlas/wake-off exists)
            // Settings › Atlas: on/off, voice, key (scripts/atlasctl.py; the key goes in through stdin, never shown)
            property string keyMsg: ""
            property string keyPending: ""
            property bool keyForgetArmed: false
            Timer { id: keyArmT; interval: 4000; onTriggered: win.keyForgetArmed = false }
            Process { id: atlasCtlP; onExited: Atlas.refreshConf() }
            function atlasCtl(args) { win.keyMsg = ""; atlasCtlP.command = ["python3", "-I", Quickshell.shellDir + "/scripts/atlasctl.py", ...args]; atlasCtlP.running = true; }
            Process {
                id: keySetP
                command: ["python3", "-I", Quickshell.shellDir + "/scripts/atlasctl.py", "set-key"]
                stdinEnabled: true
                onStarted: { write(win.keyPending + "\n"); win.keyPending = ""; }
                stdout: StdioCollector { onStreamFinished: { try { const r = JSON.parse(text); win.keyMsg = r.ok ? "Saved. Atlas is restarting with it" : r.why; } catch (e) { win.keyMsg = "Couldn't save it"; } } }
                onExited: { Atlas.refreshConf(); if (win.keyMsg.startsWith("Saved")) keyTestT.restart(); }
            }
            Timer { id: keyTestT; interval: 600; onTriggered: keyTestP.running = true }
            Process {
                id: keyTestP
                command: ["python3", "-I", Quickshell.shellDir + "/scripts/atlasctl.py", "test"]
                stdout: StdioCollector { onStreamFinished: { try { const r = JSON.parse(text); win.keyMsg = r.ok ? "The key works ✓" : r.why; } catch (e) {} } }
            }
            Process { running: true; command: ["test", "-e", Theme.home + "/.config/atlas/wake-off"]; onExited: (code) => win.atlasWake = code !== 0 }
            // Settings › Storage › Clean up (scripts/cleanup.py)
            property var junk: null
            property string cleaning: ""
            property string junkArmed: ""
            property var grew: null
            Process { id: growP; command: ["python3", "-I", Quickshell.shellDir + "/scripts/growth.py", "report"]
                      stdout: StdioCollector { onStreamFinished: { try { win.grew = JSON.parse(text); } catch (e) {} } } }
            Process { id: junkP; command: ["python3", "-I", Quickshell.shellDir + "/scripts/cleanup.py", "scan"]
                      stdout: StdioCollector { onStreamFinished: { try { win.junk = JSON.parse(text); } catch (e) {} } } }
            Process { id: cleanP
                      onExited: (code) => { win.cleaning = ""; junkP.running = true; storP.running = true; } }
            Process { id: aboutP; running: true; command: ["python3", "-I", Quickshell.shellDir + "/scripts/sysinfo.py", "about"]
                      stdout: StdioCollector { onStreamFinished: { try { win.about = JSON.parse(text); } catch (e) {} } } }
            Process { id: defP; running: true; command: ["python3", "-I", Quickshell.shellDir + "/scripts/sysinfo.py", "defaults"]
                      stdout: StdioCollector { onStreamFinished: { try { win.defaults = JSON.parse(text); } catch (e) {} } } }
            Process { id: autoP; running: true; command: ["python3", "-I", Quickshell.shellDir + "/scripts/sysinfo.py", "autostart"]
                      stdout: StdioCollector { onStreamFinished: { try { win.startup = JSON.parse(text); } catch (e) {} } } }
            Process { id: storP; command: ["python3", "-I", Quickshell.shellDir + "/scripts/sysinfo.py", "storage"]
                      stdout: StdioCollector { onStreamFinished: { try { win.storage = JSON.parse(text); } catch (e) {} } } }
            Process { id: setP; onExited: { defP.running = true; autoP.running = true; } }
            function sys(args) { setP.command = ["python3", "-I", Quickshell.shellDir + "/scripts/sysinfo.py", ...args]; setP.running = true; }
            Connections { target: scope; function onPageChanged() { if (scope.page === "storage") { if (!win.storage) storP.running = true; growP.running = true; if (!junkP.running) junkP.running = true; win.junkArmed = ""; }
                                                                    win.loadPage(scope.page); if (scope.page === "health") { Health.refresh(); SysUpdate.check(); } if (scope.page === "backups") { bkP.running = true; tmP.running = true; updP.running = true; win.updArmed = false; win.updMsg = ""; } if (scope.page === "display") dGetP.running = true; if (scope.page === "power") { drP.running = true; LowBatt.check(); } if (scope.page === "time") TimeZone.refresh(); if (scope.page === "privacy") { Finger.refresh(); Perms.refresh(); TextIndex.status(); } if (scope.page === "phone") { Phone.camStatus(); Tether.refresh(); } if (scope.page === "dev") { Dev.info(); Dev.loadProjects(false); Dev.credit(); Dev.saveTimes(); if (Dev.prsOn || Dev.reviewsOn) Dev.refreshPrs(); } if (scope.page === "style") { Looks.refresh(); Looks.refreshPacks(); } } }
            Component.onCompleted: { win.loadPage(scope.page); if (scope.page === "storage") { storP.running = true; growP.running = true; junkP.running = true; } if (scope.page === "backups") { bkP.running = true; tmP.running = true; updP.running = true; } if (scope.page === "health") { Health.refresh(); SysUpdate.check(); } if (scope.page === "power") { drP.running = true; LowBatt.check(); } if (scope.page === "time") TimeZone.refresh(); if (scope.page === "privacy") { Finger.refresh(); Perms.refresh(); TextIndex.status(); } }

            // ---------------------------------------------------------- sidebar
            Rectangle {
                id: side
                width: 250; height: parent.height
                color: "transparent"
                Column {
                    anchors.fill: parent; anchors.margins: 14; anchors.topMargin: 20
                    spacing: 2
                    Row {
                        spacing: 10; leftPadding: 6; bottomPadding: 14
                        Rectangle { width: 36; height: 36; radius: 18; color: Theme.accent; anchors.verticalCenter: parent.verticalCenter
                            Sym { anchors.centerIn: parent; icon: "settings"; size: 20; fill: true; color: Theme.onAccent } }
                        Txt { text: "Settings"; font.pixelSize: 22; font.weight: Font.Bold; anchors.verticalCenter: parent.verticalCenter }
                    }
                    // search
                    Rectangle {
                        width: parent.width; height: 36; radius: Theme.r(18)
                        color: Theme.tile; border.width: sq.activeFocus ? 1.5 : 0; border.color: Theme.accent
                        Sym { id: sqIcon; x: 12; anchors.verticalCenter: parent.verticalCenter; icon: "search"; size: 18; color: Theme.sub }
                        TextInput {
                            id: sq
                            anchors.left: sqIcon.right; anchors.right: parent.right; anchors.leftMargin: 8; anchors.rightMargin: 12
                            height: parent.height; verticalAlignment: TextInput.AlignVCenter
                            color: Theme.text; font.family: Theme.font; font.pixelSize: 14; clip: true; selectByMouse: true
                            onTextChanged: win.query = text
                            Keys.onReturnPressed: if (win.shown.length) { scope.page = win.shown[0].id; }
                            Keys.onEscapePressed: (e) => { if (text) { text = ""; e.accepted = true; } else e.accepted = false; }
                            Txt { visible: !sq.text; text: "Search"; color: Theme.sub; font.pixelSize: 14; anchors.verticalCenter: parent.verticalCenter }
                        }
                    }
                    Item { width: 1; height: 8 }
                    Txt { visible: win.query && !win.shown.length; leftPadding: 12; topPadding: 8; color: Theme.sub; font.pixelSize: 13; text: "Nothing matches" }
                    Flickable {
                        width: parent.width; height: parent.height - y
                        contentHeight: sideCol.height; clip: true
                        boundsBehavior: Flickable.StopAtBounds
                        Column {
                    id: sideCol
                    width: parent.width
                    Repeater {
                        model: win.shown
                        Column {
                            required property var modelData
                            required property int index
                            width: parent.width
                            Txt { visible: parent.index === 0 || win.shown[parent.index - 1].group !== parent.modelData.group
                                  text: parent.modelData.group; leftPadding: 12; topPadding: parent.index === 0 ? 0 : 12; bottomPadding: 4
                                  font.pixelSize: 11; font.weight: Font.DemiBold; color: Theme.sub }
                            Rectangle {
                                width: parent.width; height: 40; radius: Theme.r(20)
                                readonly property bool here: scope.page === parent.modelData.id
                                color: here ? Theme.fill : sm.containsMouse ? Theme.tile : "transparent"
                                Behavior on color { ColorAnimation { duration: 140 } }
                                Row {
                                    anchors.verticalCenter: parent.verticalCenter; x: 12; spacing: 12
                                    Sym { icon: parent.parent.parent.modelData.icon; size: 19; fill: parent.parent.here
                                          color: parent.parent.here ? Theme.inverse : Theme.text; anchors.verticalCenter: parent.verticalCenter }
                                    Txt { text: parent.parent.parent.modelData.label; font.pixelSize: 14; font.weight: parent.parent.here ? Font.DemiBold : Font.Normal
                                          color: parent.parent.here ? Theme.inverse : Theme.text; anchors.verticalCenter: parent.verticalCenter }
                                }
                                MouseArea { id: sm; anchors.fill: parent; hoverEnabled: true; onClicked: scope.page = parent.parent.modelData.id }
                            }
                        }
                    }
                        }
                    }
                }
            }

            Rectangle { x: side.width; y: 20; width: 1; height: parent.height - 40; color: Theme.line; opacity: 0.6 }

            // ---------------------------------------------------------- pages
            // each page slides in a little and fades up (spring), like iOS settings
            Spring { id: pageIn; target: 1; k: 300; c: 28; precision: 0.002 }
            Connections { target: scope; function onPageChanged() { pageIn.jump(0); } }
            Item {
                id: content
                anchors { left: side.right; right: parent.right; top: parent.top; bottom: parent.bottom }
                opacity: 0.2 + 0.8 * pageIn.value
                transform: Translate { x: 22 * (1 - pageIn.value) }

                // Wi-Fi, Bluetooth, Sound, Appearance: the Control Center's own pages, given more room
                CcDetail {
                    visible: ["wifi", "bt", "sound", "look"].includes(scope.page)
                    anchors { left: parent.left; right: parent.right; top: parent.top; margins: 28 }
                    embedded: true
                    headerInset: closeBtn.width + 12
                    listMax: content.height - 120
                    page: visible ? scope.page : ""
                    active: visible && Ui.settings
                }

                // the title stays put, so what scrolls never goes under the close button
                Txt {
                    visible: pageFlick.visible
                    anchors { left: parent.left; right: parent.right; top: parent.top; margins: 28; rightMargin: 28 + closeBtn.width + 12 }
                    height: 44; verticalAlignment: Text.AlignVCenter
                    text: (win.pages.find(p => p.id === scope.page) ?? {}).label ?? ""; font.pixelSize: 26; font.weight: Font.Bold
                }
                Flickable {
                    id: pageFlick
                    visible: !["wifi", "bt", "sound", "look"].includes(scope.page)
                    anchors.fill: parent; anchors.margins: 28; anchors.topMargin: 80
                    contentHeight: pageCol.implicitHeight + 20
                    clip: true; boundsBehavior: Flickable.StopAtBounds
                    ColumnLayout {
                        id: pageCol
                        width: parent.width
                        spacing: 16
                        // ------------------------------------------------ desktop & dock
                        Group {
                            visible: scope.page === "desktop"; title: "Dock"
                            Row2 { icon: "dock_to_bottom"; title: "Hide the dock"; sub: "It slides away; move the pointer to the bottom edge to bring it back"
                                   Toggle { on: Ui.dockAutoHide; onToggled: Ui.setDockAutoHide(!Ui.dockAutoHide) } }
                            Row2 { icon: "account_circle"; title: "Tell browser profiles apart"; sub: "Each open one gets its own dock icon, and its name in the top bar"
                                   Toggle { on: Browsers.on; onToggled: Ui.setOpt("browserProfiles", !Browsers.on) } }
                        }
                        Group {
                            visible: scope.page === "desktop"; title: "When you log in"
                            Row2 { icon: "history"; title: "Your apps from last time"
                                   sub: Ui.sessionRestore === "always" ? "Reopened by themselves, on their workspaces"
                                      : Ui.sessionRestore === "ask" ? "The island asks whether to reopen them" : "Start with an empty desktop"
                                   Segments { options: [["always", "Reopen"], ["ask", "Ask"], ["never", "Don't"]]
                                              value: Ui.sessionRestore; onPicked: (v) => { Ui.sessionRestore = v; Ui.save(); } } }
                            Row2 { visible: Recall.lastApps.length > 0; icon: "restore"; title: "Reopen them now"
                                   sub: Recall.lastApps.slice(0, 5).join(", ") + (Recall.lastApps.length > 5 ? " +" + (Recall.lastApps.length - 5) : "")
                                   Btn { text: "Reopen"; onClicked: Recall.restore() } }
                            Row2 { icon: "aspect_ratio"; title: "Windows remember their size"; sub: "A floating window opens where you left it, the size you made it" }
                        }
                        Group {
                            visible: scope.page === "desktop"; title: "Login screen"
                            Row2 { icon: "login"; title: "Daimler login screen"; sub: sddmP.status || "The screen where you type your password after turning the laptop on. Asks for your password to change it."
                                   Btn { text: "Undo"; onClicked: { sddmP.command = ["pkexec", Quickshell.shellDir + "/sddm/install.sh", "remove"]; sddmP.running = true; } }
                                   Btn { text: "Use Daimler"; onClicked: { sddmP.command = ["pkexec", Quickshell.shellDir + "/sddm/install.sh", "install", Theme.wallpaper]; sddmP.running = true; } } }
                            Process { id: sddmP; property string status: ""
                                      onRunningChanged: if (running) status = "Waiting for your password…"
                                      onExited: (code) => status = code === 0 ? "Done. You'll see it next time you log in." : code === 126 || code === 127 ? "Cancelled" : "That didn't work" }
                        }
                        Group {
                            visible: scope.page === "desktop"; title: "Island"
                            Row2 { icon: "lyrics"; title: "Song lyrics"; sub: "The words of what's playing, line by line (looked up on lrclib.net)"
                                   Toggle { on: Ui.lyrics; onToggled: Ui.lyrics = !Ui.lyrics } }
                            Row2 { icon: "download"; title: "Downloads on the shelf"; sub: "Every finished download lands on the island's shelf, ready to drag into a chat or folder"
                                   Toggle { on: Ui.shelfDownloads; onToggled: Ui.shelfDownloads = !Ui.shelfDownloads } }
                            Row2 { icon: "screenshot_monitor"; title: "Phone screenshots"; sub: "A screenshot you take on " + Phone.name + " shows up on the island, ready to drag"
                                   Toggle { on: Ui.phoneShots; onToggled: Ui.phoneShots = !Ui.phoneShots } }
                            Row2 { icon: "sports_score"; title: "Teams you follow"
                                   sub: Follow.teams.length ? Follow.teams.map(t => t.name).join(", ") + " · type “unfollow …” in search to stop" : "Type “follow arsenal” in search: kick-off, goals and the result on the island" }
                        }
                        Group {
                            visible: scope.page === "desktop"; title: "Notifications"
                            Row2 { icon: "do_not_disturb_on"; title: "Do not disturb"; sub: "Silence pop-ups; they still go to the notification list"
                                   Toggle { on: Ui.dnd; onToggled: Ui.dnd = !Ui.dnd } }
                        }
                        Group {
                            visible: scope.page === "desktop"; title: "Windows"
                            Row2 { icon: "add_to_photos"; title: "Where new apps open"
                                   sub: win.wn.newApps === "new" ? "Each app gets its own empty workspace; dialogs stay with their app"
                                                                 : "On the workspace you're on"
                                   Segments { options: [["here", "Where I am"], ["new", "New workspace"]]
                                              value: win.wn.newApps ?? "here"; onPicked: (v) => win.wnset("newApps", v) } }
                            Row2 { icon: "view_week"; title: "Scrolling row"; sub: "New windows open beside the current one at half width; Super + arrows move along the row" }
                            Row2 { icon: "swipe"; title: "Touchpad gestures"; sub: "Choose what 3- and 4-finger swipes and pinches do in Mouse & touchpad"
                                   clickable: true; onClicked: scope.page = "mouse"
                                   Btn { text: "Choose"; onClicked: scope.page = "mouse" } }
                        }
                        Group {
                            visible: scope.page === "desktop"; title: "Control Center buttons"
                            Row2 { icon: "vpn_key"; title: "VPN"; sub: "When you have one (Settings › VPN)"; Toggle { on: Ui.opt("ccVpn"); onToggled: Ui.setOpt("ccVpn", !Ui.opt("ccVpn")) } }
                            Row2 { icon: "qr_code"; title: "Share Wi-Fi"; sub: "A QR code a phone can scan to join"; Toggle { on: Ui.opt("ccQr"); onToggled: Ui.setOpt("ccQr", !Ui.opt("ccQr")) } }
                            Row2 { icon: "mic"; title: "Voice typing"; Toggle { on: Ui.opt("ccDictate"); onToggled: Ui.setOpt("ccDictate", !Ui.opt("ccDictate")) } }
                            Row2 { icon: "qr_code_scanner"; title: "Scan a QR code"; Toggle { on: Ui.opt("ccScan"); onToggled: Ui.setOpt("ccScan", !Ui.opt("ccScan")) } }
                        }

                        // ------------------------------------------------ display
                        Group {
                            visible: scope.page === "display"; title: "Brightness & colour"
                            Row2 { icon: "brightness_6"; title: "Brightness"; sub: Math.round(Bright.value * 100) + "%"
                                   Slider { value: Bright.value; onMoved: (v) => Bright.set(Math.max(0.02, v)) } }
                            Row2 { icon: "nightlight"; title: "Night light"; sub: "Warmer colours, easier on the eyes at night"
                                   Toggle { on: Sys.night; onToggled: Sys.toggleNight() } }
                        }
                        Group {
                            visible: scope.page === "display"; title: win.dEdit.length > 1 ? "Screens · drag them to match your desk" : "Screen"
                            Item {   // the arrangement
                                id: arrange
                                width: parent.width; height: win.dEdit.length > 1 ? 230 : 0
                                visible: win.dEdit.length > 1
                                readonly property real bw: Math.max(1, Math.max(...win.dEdit.map(m => m.x + win.lw(m))))
                                readonly property real bh: Math.max(1, Math.max(...win.dEdit.map(m => m.y + win.lh(m))))
                                readonly property real k: Math.min((width - 60) / bw, (height - 40) / bh)
                                readonly property real ox: (width - bw * k) / 2
                                readonly property real oy: (height - bh * k) / 2
                                Repeater {
                                    model: win.dEdit
                                    Rectangle {
                                        id: scr
                                        required property var modelData
                                        required property int index
                                        property real dx: 0
                                        property real dy: 0
                                        x: arrange.ox + modelData.x * arrange.k + dx
                                        y: arrange.oy + modelData.y * arrange.k + dy
                                        width: win.lw(modelData) * arrange.k - 4; height: win.lh(modelData) * arrange.k - 4
                                        radius: Theme.r(12)
                                        color: win.dSel === index ? Theme.fill : Theme.ink(0.12)
                                        border.width: 1; border.color: Theme.ink(0.2)
                                        z: sm2.pressed ? 2 : 1
                                        Column {
                                            anchors.centerIn: parent; spacing: 2
                                            Sym { anchors.horizontalCenter: parent.horizontalCenter; icon: scr.modelData.laptop ? "laptop" : "desktop_windows"; size: 26
                                                  color: win.dSel === scr.index ? Theme.inverse : Theme.text }
                                            Txt { anchors.horizontalCenter: parent.horizontalCenter; text: win.dLabel(scr.modelData); font.pixelSize: 12; font.weight: Font.DemiBold
                                                  color: win.dSel === scr.index ? Theme.inverse : Theme.text }
                                            Txt { anchors.horizontalCenter: parent.horizontalCenter; text: scr.modelData.mode.w + " × " + scr.modelData.mode.h; font.pixelSize: 11
                                                  color: win.dSel === scr.index ? Theme.inverse : Theme.sub }
                                        }
                                        MouseArea {
                                            id: sm2
                                            anchors.fill: parent; cursorShape: Qt.OpenHandCursor
                                            property point p0
                                            onPressed: (m) => { win.dSel = scr.index; p0 = mapToItem(arrange, m.x, m.y); }
                                            onPositionChanged: (m) => { const p = mapToItem(arrange, m.x, m.y); scr.dx = p.x - p0.x; scr.dy = p.y - p0.y; }
                                            onReleased: {
                                                if (Math.abs(scr.dx) + Math.abs(scr.dy) > 4) {
                                                    const l = win.dEdit.map(m => Object.assign({}, m));
                                                    l[scr.index].x = Math.round(scr.modelData.x + scr.dx / arrange.k);
                                                    l[scr.index].y = Math.round(scr.modelData.y + scr.dy / arrange.k);
                                                    scr.dx = 0; scr.dy = 0;
                                                    win.dTidy(l, scr.index);
                                                } else { scr.dx = 0; scr.dy = 0; }
                                            }
                                        }
                                        Behavior on x { enabled: !sm2.pressed; NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
                                        Behavior on y { enabled: !sm2.pressed; NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
                                    }
                                }
                            }
                            // the chosen screen's settings
                            Repeater {
                                model: win.dEdit.length ? [win.dEdit[Math.min(win.dSel, win.dEdit.length - 1)]] : []
                                Column {
                                    id: dsc
                                    required property var modelData
                                    readonly property int i: Math.min(win.dSel, win.dEdit.length - 1)
                                    width: parent.width
                                    readonly property var resList: [...new Set(modelData.modes.map(o => o.w + "x" + o.h))]
                                    readonly property var hzList: modelData.modes.filter(o => o.w === modelData.mode.w && o.h === modelData.mode.h)
                                    Row2 { icon: dsc.modelData.laptop ? "laptop" : "desktop_windows"; title: win.dLabel(dsc.modelData); sub: dsc.modelData.name + (dsc.modelData.desc ? " · " + dsc.modelData.desc : "") }
                                    Item {
                                        width: parent.width; height: resFlow.implicitHeight + 16
                                        Txt { x: 12; y: 6; text: "Resolution"; font.pixelSize: 13; color: Theme.sub; width: 110 }
                                        Flow {
                                            id: resFlow
                                            x: 130; y: 2; width: parent.width - 140; spacing: 6
                                            Repeater {
                                                model: dsc.resList
                                                Rectangle {
                                                    required property string modelData
                                                    readonly property bool chosen: modelData === dsc.modelData.mode.w + "x" + dsc.modelData.mode.h
                                                    width: rl.implicitWidth + 20; height: 28; radius: Theme.r(14)
                                                    color: chosen ? Theme.fill : rlm.containsMouse ? Theme.tileHover : Theme.ink(0.08)
                                                    Txt { id: rl; anchors.centerIn: parent; text: parent.modelData.replace("x", " × ") + (parent.modelData === dsc.resList[0] ? "  (best)" : "")
                                                          font.pixelSize: 12; color: parent.chosen ? Theme.inverse : Theme.text }
                                                    MouseArea { id: rlm; anchors.fill: parent; hoverEnabled: true
                                                        onClicked: { const [w, h] = parent.modelData.split("x").map(Number);
                                                                     const best = dsc.modelData.modes.filter(o => o.w === w && o.h === h).sort((a, b) => b.hz - a.hz)[0];
                                                                     win.dSet(dsc.i, { mode: best }); } }
                                                }
                                            }
                                        }
                                    }
                                    Item {
                                        width: parent.width; height: 40
                                        Txt { x: 12; anchors.verticalCenter: parent.verticalCenter; text: "Refresh rate"; font.pixelSize: 13; color: Theme.sub }
                                        Segments { x: 130; anchors.verticalCenter: parent.verticalCenter
                                                   options: dsc.hzList.map(o => [o.id, Math.round(o.hz) + " Hz"]).filter((o, k, a) => a.findIndex(z => z[1] === o[1]) === k)
                                                   value: dsc.modelData.mode.id
                                                   onPicked: (v) => win.dSet(dsc.i, { mode: dsc.hzList.find(o => o.id === v) }) }
                                    }
                                    Item {
                                        width: parent.width; height: 44
                                        Txt { x: 12; anchors.verticalCenter: parent.verticalCenter; text: "Size of things"; font.pixelSize: 13; color: Theme.sub }
                                        Segments { x: 130; anchors.verticalCenter: parent.verticalCenter
                                                   options: [["1", "100%"], ["1.25", "125%"], ["1.5", "150%"], ["2", "200%"]]
                                                   value: String(dsc.modelData.scale)
                                                   onPicked: (v) => win.dSet(dsc.i, { scale: Number(v) }) }
                                    }
                                }
                            }
                            Row2 {
                                visible: win.dDirty || win.confirmLeft > 0
                                icon: win.confirmLeft > 0 ? "help" : "check_circle"
                                title: win.confirmLeft > 0 ? "Keep these display settings?" : "Ready to apply"
                                sub: win.confirmLeft > 0 ? "Going back to the old ones in " + win.confirmLeft + " s" : "If the screen goes wrong, it goes back by itself after 15 seconds"
                                Btn { visible: win.confirmLeft > 0; text: "Go back"; onClicked: { confirmT.stop(); dRevertP.running = true; } }
                                Btn { visible: win.confirmLeft > 0; text: "Keep"; onClicked: { confirmT.stop(); win.confirmLeft = 0; } }
                                Btn { visible: win.confirmLeft === 0; text: "Reset"; onClicked: dGetP.running = true }
                                Btn { visible: win.confirmLeft === 0; text: "Apply"; onClicked: win.dApply() }
                            }
                        }
                        Group {
                            visible: scope.page === "display"; title: "When a screen is plugged in"
                            Row2 { icon: "cable"; title: "Set up screens I plug in"
                                   sub: Object.keys(Screens.known).length ? "Each screen below remembers what you chose. Unplug it and everything comes back to the laptop"
                                        : "Plug in a screen once, then choose here what happens when you plug it in again"
                                   Toggle { on: Ui.opt("screenProfiles"); onToggled: Ui.setOpt("screenProfiles", !Ui.opt("screenProfiles")) } }
                            Repeater {
                                model: scope.page === "display" && Ui.opt("screenProfiles") ? Object.keys(Screens.known) : []
                                Column {
                                    required property string modelData
                                    readonly property var sp: Screens.known[modelData] || ({})
                                    width: parent.width
                                    Row2 { icon: "desktop_windows"; title: sp.label || modelData; sub: Screens.connected(modelData) ? "Connected now" : "Not connected"
                                           Segments { options: [["none", "Leave workspaces"], ["all", "Move them here"]]; value: sp.move || "none"; onPicked: (v) => Screens.set(modelData, "move", v) }
                                           Btn { text: "Forget"; danger: true; onClicked: Screens.forget(modelData) } }
                                    Row2 { icon: "dashboard_customize"; title: "Then open"
                                           sub: Layouts.list.length ? "A layout from Settings › Layouts" : "Save a layout in Settings › Layouts to open it here"
                                           Segments { visible: Layouts.list.length > 0
                                                      options: [["", "Nothing"], ...Layouts.list.slice(0, 4).map(l => [l.id, l.name])]; value: sp.layout || ""
                                                      onPicked: (v) => Screens.set(modelData, "layout", v) } }
                                }
                            }
                        }
                        Group {
                            visible: scope.page === "display" && Quickshell.screens.length > 1; title: "Dock"
                            Row2 { icon: "dock_to_bottom"; title: "Show the dock on"; sub: "The top bar is on every screen"
                                   Segments { options: [["all", "All screens"], ...Quickshell.screens.map(s => [s.name, s.name.startsWith("eDP") ? "Laptop" : (win.dEdit.find(m => m.name === s.name) ? win.dLabel(win.dEdit.find(m => m.name === s.name)).split(" ")[0] : s.name)])]
                                              value: Ui.dockOn; onPicked: (v) => Ui.dockOn = v } }
                        }

                        // ------------------------------------------------ phone
                        component Field: Rectangle {
                            property alias text: fin.text
                            property string hint: ""
                            width: 150; height: 32; radius: Theme.r(10)
                            color: Theme.tile; border.width: fin.activeFocus ? 1.5 : 0; border.color: Theme.accent
                            TextInput { id: fin; anchors.fill: parent; anchors.leftMargin: 10; anchors.rightMargin: 10; verticalAlignment: TextInput.AlignVCenter
                                        color: Theme.text; font.family: Theme.font; font.pixelSize: 13; clip: true; selectByMouse: true
                                        Txt { visible: !fin.text; text: parent.parent.hint; color: Theme.sub; font.pixelSize: 13; anchors.verticalCenter: parent.verticalCenter } }
                        }
                        Group {
                            visible: scope.page === "phone"; title: "Your phone"
                            Row2 { icon: "smartphone"; title: Phone.paired ? Phone.name : "No phone yet"
                                   sub: !Phone.paired ? "Install KDE Connect on your phone and pair it" : Phone.near ? "Connected" + (Phone.info.battery >= 0 ? " · " + Phone.info.battery + "%" + (Phone.info.charging ? ", charging" : "") : "") + (Phone.info.net ? " · " + Phone.info.net : "") : "Not nearby"
                                   Btn { visible: Phone.near; text: "Find it"; onClicked: Phone.ring() }
                                   Btn { visible: Phone.paired; text: "Open on the island"; onClicked: { Ui.settings = false; Ui.closeAll(); Ui.shelfTab = "phone"; Ui.shelf = true; } } }
                            Row2 { icon: "screenshot_monitor"; title: "Screenshots on the island"; sub: "A screenshot you take on the phone shows up on the island, saved in Pictures › Phone"
                                   Toggle { on: Ui.phoneShots; onToggled: Ui.phoneShots = !Ui.phoneShots } }
                        }
                        Group {
                            visible: scope.page === "phone"; title: "iPhone"
                            Row2 { icon: "phone_iphone"
                                   title: !Phone.iphone.installed ? "Notifications from an iPhone"
                                        : Phone.iphone.phones.length ? Phone.iphone.phones.map(p => p.name + (p.connected ? " · connected" : " · not nearby")).join(", ")
                                        : "No iPhone paired yet"
                                   sub: Phone.iphoneMsg || (!Phone.iphone.installed ? "Its notifications and calls on the island, over Bluetooth. No app needed on the iPhone"
                                        : !Phone.iphone.running ? "The iPhone helper isn't running: press Pair to start it"
                                        : "Its notifications and calls show on the island")
                                   Btn { visible: !Phone.iphone.installed; text: Phone.iphoneBusy ? "Setting up…" : "Set up"; onClicked: Phone.iphoneRun("install") }
                                   Btn { visible: Phone.iphone.installed; text: Phone.iphoneBusy ? "Waiting…" : "Pair"; onClicked: Phone.iphoneRun("pair") }
                                   Btn { visible: Phone.iphone.installed && !Phone.iphoneBusy; text: "Remove"; danger: true; onClicked: Phone.iphoneRun("remove") } }
                        }
                        Group {
                            visible: scope.page === "phone"; title: "Internet over USB (tethering)"
                            Row2 { icon: "usb"; title: Tether.plugged ? Tether.phone + " over USB" : "Plug in your phone"
                                   sub: !Tether.plugged ? "Then turn on USB tethering on it: on Android in Settings › Connections › Hotspot and tethering; on an iPhone, Personal Hotspot (and tap Trust)"
                                      : Tether.usbMain ? "Your internet comes from the phone" + (Sys.ssid ? " · Wi-Fi is the backup" : "")
                                      : !Tether.connected ? "Plugged in, but not connected: check that USB tethering is on, then Connect"
                                      : Tether.fellBack ? "Using Wi-Fi: the cable's connection kept stalling"
                                      : "Connected · the internet goes through Wi-Fi"
                                   Btn { visible: Tether.plugged && !Tether.connected; text: Tether.connecting ? "Connecting…" : "Connect"; onClicked: Tether.connect() }
                                   Btn { visible: Tether.plugged && Tether.connected && !Tether.usbMain; text: "Use the phone"; onClicked: Tether.prefer("usb", false) } }
                            Row2 { icon: "swap_horiz"; title: "When the phone and Wi-Fi are both there"
                                   sub: (Ui.opt("tetherPrefer") ?? "usb") === "wifi" ? "Wi-Fi carries the internet; the phone is the backup" : "The phone carries the internet; Wi-Fi is the backup"
                                   Segments { options: [["usb", "Phone first"], ["wifi", "Wi-Fi first"]]
                                              value: Ui.opt("tetherPrefer") ?? "usb"; onPicked: (v) => Ui.setOpt("tetherPrefer", v) } }
                            Row2 { icon: "wifi"; title: "Switch to Wi-Fi when the cable stalls"
                                   sub: Tether.stalls > 0 ? "It stalled " + Tether.stalls + (Tether.stalls === 1 ? " time" : " times") + " since you plugged it in"
                                                          : "If the phone's connection stops answering twice in a few minutes, until you plug it in again"
                                   Toggle { on: Ui.opt("tetherFallback") !== false; onToggled: Ui.setOpt("tetherFallback", Ui.opt("tetherFallback") === false) } }
                        }
                        Group {
                            visible: scope.page === "phone"; title: "Hotspot"
                            Row2 { icon: "wifi_tethering"; title: Phone.hotspotName || "Your phone's hotspot"
                                   sub: Phone.hotspotName ? "When Wi-Fi drops, the island offers it. Turn the hotspot on on your phone first." : "Turn on the hotspot on your phone and join it once in Wi-Fi: Daimler remembers it"
                                   Btn { visible: !!Phone.hotspotName; text: Phone.joining ? "Connecting…" : Sys.ssid === Phone.hotspotName ? "Connected" : "Connect"; onClicked: Phone.hotspot() } }
                        }
                        Group {
                            visible: scope.page === "phone"; title: "Phone screen, camera and microphone"
                            Row2 { icon: "download"; title: "1 · The tools"; sub: Phone.cam.deps ? "Installed (scrcpy and Android tools)" : "scrcpy and Android tools, from your system's software (asks for your password)"
                                   Btn { visible: !Phone.cam.deps; text: "Install"; onClicked: Phone.camInstall() } }
                            Row2 { icon: "link"; title: "2 · Connect the phone"
                                   sub: Phone.cam.device ? "Connected" : "Once: let this computer use the phone (steps below)" }
                            Txt {
                                visible: !Phone.cam.device
                                x: 46; width: parent.width - 62; wrapMode: Text.WordWrap; font.pixelSize: 12; color: Theme.sub; lineHeight: 1.25
                                text: "On the phone: Settings › About phone › Software information › tap “Build number” 7 times.\nThen Settings › Developer options › turn on “Wireless debugging” › tap it › “Pair device with pairing code”, and type the IP address & port and the code it shows here:"
                            }
                            Row {
                                visible: !Phone.cam.device && Phone.cam.deps
                                x: 46; spacing: 8
                                Field { id: pAddr; hint: "IP address:port"; width: 180 }
                                Field { id: pCode; hint: "Code"; width: 90 }
                                Btn { text: "Pair"; onClicked: Phone.camPair(pAddr.text, pCode.text) }
                                Btn { text: "Check again"; onClicked: Phone.camStatus() }
                            }
                            Row2 { icon: "cast"; title: "Phone screen"; sub: "Your phone in a window: click, type, scroll. Also the phone button next to Control Center"
                                   Btn { text: Phone.mirroring ? "Close" : "Show"; onClicked: Phone.mirror() } }
                            Row2 { icon: "videocam"; title: "Phone camera"; sub: "Shows up as “Phone camera” in Discord, Meet, OBS…"
                                   Segments { options: [["front", "Front"], ["back", "Back"]]; value: Phone.camFacing; onPicked: (v) => { Phone.camFacing = v; if (Phone.camLive) { Phone.camOff(); restartCam.restart(); } } }
                                   Toggle { on: Phone.camLive; onToggled: Phone.camLive ? Phone.camOff() : Phone.camOn(Phone.camFacing) } }
                            Timer { id: restartCam; interval: 700; onTriggered: Phone.camOn(Phone.camFacing) }
                            Row2 { icon: "mic"; title: "Phone microphone"; sub: "Shows up as “Phone microphone” in the sound settings and in apps"
                                   Toggle { on: Phone.micLive; onToggled: Phone.micLive ? Phone.micOff() : Phone.micOn() } }
                            Row2 { visible: Phone.camMsg !== ""; icon: "info"; title: Phone.camMsg }
                        }

                        // ------------------------------------------------ atlas
                        Group {
                            visible: scope.page === "atlas"; title: "Atlas"
                            Row2 { icon: "power_settings_new"; title: "Atlas"
                                   sub: !Atlas.conf.installed ? "Not installed. Atlas is an optional voice assistant for Daimler (Georgian, uses your own Gemini key)"
                                      : Atlas.conf.enabled ? "Your assistant: ask him to do things on this computer, by typing or talking"
                                      : "Off: not running, not in the dock, nothing is sent anywhere"
                                   Btn { visible: !Atlas.conf.installed; text: "Get Atlas"
                                         onClicked: Qt.openUrlExternally("https://github.com/Kharata14/atlas") }
                                   Toggle { visible: Atlas.conf.installed; on: Atlas.conf.enabled
                                            onToggled: win.atlasCtl(["enable", Atlas.conf.enabled ? "off" : "on"]) } }
                            Row2 { visible: Atlas.enabled; icon: "record_voice_over"; title: "Voice (Google Gemini Live)"
                                   sub: Atlas.conf.voice ? "Talk to him and he answers out loud. Your voice goes to Google while he's awake"
                                                         : "Off: typing only. Clicking him opens the chat; the microphone is never used"
                                   Toggle { on: Atlas.conf.voice; onToggled: win.atlasCtl(["voice", Atlas.conf.voice ? "off" : "on"]) } }
                        }
                        Group {
                            visible: scope.page === "atlas" && Atlas.conf.installed; title: "Gemini API key"
                            Row2 { icon: Atlas.conf.key === "none" ? "key_off" : "key"
                                   title: Atlas.conf.key === "saved" ? "Saved on this computer" : Atlas.conf.key === "old" ? "Saved in the old place (Atlas's folder)" : "No key yet"
                                   sub: win.keyMsg || (Atlas.conf.key === "none" ? "Atlas needs one to think. It's free: aistudio.google.com/apikey"
                                        : Atlas.conf.key === "old" ? "Paste it (or a new one) below to move it to a private file outside the code"
                                        : "Only you can read it. It's never shown, logged or sent anywhere except Google")
                                   Btn { visible: Atlas.conf.key !== "none"; text: keyTestP.running ? "Testing…" : "Test"; onClicked: if (!keyTestP.running) keyTestP.running = true }
                                   Btn { visible: Atlas.conf.key === "saved"; text: win.keyForgetArmed ? "Sure?" : "Remove"; danger: true
                                         onClicked: { if (!win.keyForgetArmed) { win.keyForgetArmed = true; keyArmT.restart(); return; }
                                                      win.keyForgetArmed = false; win.atlasCtl(["forget-key"]); win.keyMsg = "Removed"; } } }
                            Item {
                                width: parent.width; height: 48
                                Rectangle {
                                    x: 12; width: parent.width - 24 - keySave.width - 8; height: 36; anchors.verticalCenter: parent.verticalCenter; radius: Theme.r(12)
                                    color: Theme.tile; border.width: keyIn.activeFocus ? 1.5 : 0; border.color: Theme.accent
                                    TextInput { id: keyIn; anchors.fill: parent; anchors.leftMargin: 12; anchors.rightMargin: 12; verticalAlignment: TextInput.AlignVCenter
                                                color: Theme.text; font.family: Theme.font; font.pixelSize: 13; clip: true
                                                echoMode: TextInput.Password; passwordCharacter: "•"
                                                Keys.onReturnPressed: keySave.save()
                                                Txt { visible: !keyIn.text; text: Atlas.conf.key === "none" ? "Paste your key here" : "Paste a new key to replace it"; color: Theme.sub; font.pixelSize: 13; anchors.verticalCenter: parent.verticalCenter } }
                                }
                                Btn { id: keySave; anchors.right: parent.right; anchors.rightMargin: 12; anchors.verticalCenter: parent.verticalCenter
                                      text: keySetP.running ? "Saving…" : "Save"; enabled: keyIn.text.length > 0
                                      function save() { if (!keyIn.text || keySetP.running) return; win.keyPending = keyIn.text; keyIn.text = ""; keySetP.running = true; }
                                      onClicked: save() }
                            }
                        }
                        // ------------------------------------------------ calendar
                        Group {
                            visible: scope.page === "calendar"; title: "Your calendars"
                            Row2 { visible: !Agenda.cals.length; icon: "calendar_month"; title: "No calendar yet"
                                   sub: "Add one below: the island tells you 10 minutes before an event, and video calls get a Join" }
                            Repeater {
                                model: Agenda.cals
                                Row2 { required property var modelData; icon: "calendar_month"; title: modelData.name
                                       sub: modelData.error ? modelData.error
                                            : Agenda.events.filter(e => e.cal === modelData.name).length + " events in the next week"
                                              + (modelData.checked ? " · updated " + Qt.formatTime(new Date(modelData.checked), Ui.timeFmt) : "")
                                       Btn { text: "Remove"; danger: true; onClicked: Agenda.remove(modelData.id) } }
                            }
                            Item {
                                width: parent.width; height: 48
                                Rectangle {
                                    x: 12; width: parent.width - 24 - calAdd.width - 8; height: 36; anchors.verticalCenter: parent.verticalCenter; radius: Theme.r(12)
                                    color: Theme.tile; border.width: calIn.activeFocus ? 1.5 : 0; border.color: Theme.accent
                                    TextInput { id: calIn; anchors.fill: parent; anchors.leftMargin: 12; anchors.rightMargin: 12; verticalAlignment: TextInput.AlignVCenter
                                                color: Theme.text; font.family: Theme.font; font.pixelSize: 13; clip: true
                                                echoMode: activeFocus ? TextInput.Normal : TextInput.Password; passwordCharacter: "•"   // it's private: hidden when you look away
                                                Keys.onReturnPressed: calAdd.add()
                                                Txt { visible: !calIn.text; text: "Paste the calendar's iCal address (https://… or webcal://…)"; color: Theme.sub; font.pixelSize: 13
                                                      anchors.verticalCenter: parent.verticalCenter } }
                                }
                                Btn { id: calAdd; anchors.right: parent.right; anchors.rightMargin: 12; anchors.verticalCenter: parent.verticalCenter
                                      text: Agenda.busy ? "Adding…" : "Add"; primary: calIn.text.length > 0
                                      function add() { if (!calIn.text || Agenda.busy) return; Agenda.add(calIn.text); calIn.text = ""; }
                                      onClicked: add() }
                            }
                            Txt { visible: !!Agenda.error; x: 46; width: parent.width - 62; wrapMode: Text.WordWrap; font.pixelSize: 12; color: "#ff453a"; text: Agenda.error }
                            Row2 { icon: "notifications_active"; title: "Events on the island"; sub: "10 minutes before, and when it starts. Focus mode keeps them quiet"
                                   Toggle { on: Ui.calIsland; onToggled: Ui.calIsland = !Ui.calIsland } }
                        }
                        Group {
                            visible: scope.page === "calendar"; title: "Where to find the address"
                            Txt {
                                x: 16; width: parent.width - 32; wrapMode: Text.WordWrap; font.pixelSize: 12; color: Theme.sub; lineHeight: 1.35; textFormat: Text.StyledText
                                text: "<b>Google Calendar</b>: on calendar.google.com, Settings › your calendar (left) › Integrate calendar › <i>Secret address in iCal format</i>.<br>"
                                    + "<b>Outlook</b>: on outlook.com, Settings › Calendar › Shared calendars › Publish a calendar (Can view all details) › the ICS link.<br>"
                                    + "<b>iCloud</b>: in the Calendar app, share the calendar as a Public Calendar and copy its link.<br><br>"
                                    + "The address is like a key to your calendar: Daimler keeps it where only you can read it, and only ever sends it to your calendar's own server. "
                                    + "Events are read every 10 minutes and stay on this computer."
                            }
                        }
                        Group {
                            visible: scope.page === "atlas" && Atlas.enabled; title: "Talking"
                            Row2 { icon: "graphic_eq"; title: Atlas.conf.voice ? "Talk to Atlas" : "Type to Atlas"
                                   sub: Atlas.mode !== "" ? "Listening now" : Atlas.conf.voice ? (win.atlasWake ? "Say “Atlas”, click him in the dock" : "Click him in the dock") + ", press Super+F12, or type in the library"
                                                                                               : "Click him in the dock, press Super+F12, or type in the library (Super)"
                                   Btn { text: Atlas.mode !== "" ? "Stop" : Atlas.conf.voice ? "Talk" : "Open"; onClicked: Quickshell.execDetached([Theme.home + "/.local/bin/atlas", "--toggle"]) } }
                            Row2 { visible: Atlas.conf.voice; icon: "hearing"; title: "Wake up when I say “Atlas”"
                                   sub: win.atlasWake ? "The microphone stays on to listen for his name (on this laptop only). Uses more battery"
                                                      : "Off: the microphone is fully off while he sleeps, the most battery-friendly"
                                   Toggle { on: win.atlasWake
                                            onToggled: {
                                                win.atlasWake = !win.atlasWake;
                                                // he reads it when he starts: restart him quietly (no greeting)
                                                const f = Theme.home + "/.config/atlas/wake-off", a = Theme.home + "/.local/bin/atlas";
                                                Quickshell.execDetached(["sh", "-c", (win.atlasWake ? "rm -f '" + f + "'" : "mkdir -p \"$(dirname '" + f + "')\" && touch '" + f + "'")
                                                    + "; '" + a + "' --stop; sleep 1; ATLAS_BOOT_BRIEF=0 '" + a + "' --background"]);
                                            } } }
                            Row2 { icon: "forum"; title: "Chat history"; sub: Atlas.chat.length + " messages · saved only on this computer"
                                   Btn { text: "Open"; onClicked: { Ui.settings = false; Ui.open("cc"); Ui.atlasChat = true; } }
                                   Btn { text: "Clear"; danger: true; enabled: Atlas.chat.length > 0; onClicked: Atlas.clearChat() } }
                        }
                        Group {
                            visible: scope.page === "atlas"; title: "Instant commands (no internet, no AI)"
                            Row2 { icon: "bolt"; title: "volume 50 · brightness 70 · wifi off · bluetooth on"; sub: "Georgian works too: ხმა 30 · ჩართე ვაიფაი · სიკაშკაშე დაუწიე" }
                            Row2 { icon: "bolt"; title: "dark mode on · night light on · do not disturb on"; sub: "timer 10 · 5 minutes tea · ტაიმერი 10 წუთი" }
                            Row2 { icon: "bolt"; title: "next · pause · play · screenshot · lock · open steam"; sub: "Type them in the library (Super) or Atlas's box; anything else goes to Atlas" }
                        }

                        // ------------------------------------------------ power
                        Group {
                            visible: scope.page === "power" && Sys.hasBattery; title: "Battery"
                            Row2 { icon: Sys.charging ? "battery_charging_full" : "battery_5_bar"; title: Math.round(Sys.battery * 100) + "%"
                                   sub: Sys.charging ? "Charging" : Sys.plugged ? "Plugged in" : "On battery" }
                        }
                        Group {
                            visible: scope.page === "power"; title: "Power mode"
                            Row2 { icon: "speed"; title: "Performance"; sub: Sys.profile === "power-saver" ? "Longest battery life" : Sys.profile === "performance" ? "Fastest, uses more power" : "Balanced"
                                   Segments { options: [["power-saver", "Quiet"], ["balanced", "Balanced"], ["performance", "Performance"]]; value: Sys.profile; onPicked: (v) => Sys.setProfile(v) } }
                            Row2 { icon: "coffee"; title: "Keep awake"; sub: "Don't dim, lock or sleep while this is on"
                                   Toggle { on: Sys.awake; onToggled: Sys.awake = !Sys.awake } }
                            Row2 { icon: "downloading"; title: "Stay awake while copying or downloading"
                                   sub: Sys.busyAwake ? "Staying awake until " + Activities.busyWhat + " finishes" : "No dimming, locking or sleeping until a file copy, download or install is done. Closing the lid still sleeps"
                                   Toggle { on: Ui.opt("awakeBusy"); onToggled: Ui.setOpt("awakeBusy", !Ui.opt("awakeBusy")) } }
                            Row2 { visible: Sys.hasBattery; icon: "battery_alert"; title: "When the battery is almost empty"
                                   sub: (LowBatt.action === "off" ? "Nothing: the laptop turns off at 2%, and unsaved work is lost"
                                       : LowBatt.action === "sleep" ? "At " + LowBatt.at + "% it goes to sleep: your work is kept while the battery lasts"
                                       : LowBatt.hib.ready ? "At " + LowBatt.at + "% it saves everything to the disk and turns off. Switch on: every window is back"
                                       : "At " + LowBatt.at + "% it goes to sleep: set up hibernation below to save to the disk instead")
                                   Segments { options: [["save", "Save my work"], ["sleep", "Sleep"], ["off", "Nothing"]]; value: LowBatt.action; onPicked: (v) => Ui.setOpt("lowBattAction", v) } }
                            Row2 { visible: Sys.hasBattery && LowBatt.action === "save"; icon: LowBatt.hib.ready ? "check_circle" : "save"; title: "Hibernation"
                                   sub: LowBatt.busy ? "Setting it up… (making the swap file can take a minute)" : LowBatt.msg || LowBatt.hib.text || "Checking…"
                                   Btn { visible: LowBatt.hib.reason === "setup" && !LowBatt.busy; primary: true; text: "Set up"; onClicked: LowBatt.setup(false) }
                                   Btn { visible: !!LowBatt.hib.file && !LowBatt.busy; text: "Remove"; onClicked: LowBatt.setup(true) } }
                            Row2 { icon: "device_thermostat"; title: "Warn me when it gets very hot"
                                   sub: Heat.temp > 0 ? "Processor now " + Math.round(Heat.temp) + "°. Over 90° for a minute: the island names the app and offers Quiet mode"
                                                      : "Over 90° for a minute: the island names the app and offers Quiet mode"
                                   Toggle { on: Ui.opt("heatWarn"); onToggled: Ui.setOpt("heatWarn", !Ui.opt("heatWarn")) } }
                            Row2 { visible: Sys.hasBattery; icon: "electrical_services"; title: "Tell me when the charger is too weak"
                                   sub: Charger.weak ? "It is now: plugged in, and the battery still goes down" : "Plugged in, but the battery still goes down: a small charger, or a game that needs more"
                                   Toggle { on: Ui.opt("chargerWarn"); onToggled: Ui.setOpt("chargerWarn", !Ui.opt("chargerWarn")) } }
                            Row2 { visible: Sys.hasBattery; icon: "eco"; title: "Slower screen on battery"
                                   sub: "The laptop screen at 60 Hz while unplugged (not during games), back when you plug in. Saves battery"
                                   Toggle { on: Ui.opt("lowHzOnBattery"); onToggled: Ui.setOpt("lowHzOnBattery", !Ui.opt("lowHzOnBattery")) } }
                        }
                        Group {
                            visible: scope.page === "power" && Sys.hasBattery; title: "Battery use today"
                            Row2 { visible: !(win.drain?.apps?.length); icon: "insights"; title: "Nothing yet"
                                   sub: "Unplug for a while: apps that use the battery show up here (counted every 5 minutes)" }
                            Repeater {
                                model: win.drain?.apps ?? []
                                Row2 {
                                    id: drow
                                    required property var modelData
                                    icon: ""
                                    title: modelData.name
                                    Row {
                                        spacing: 10
                                        Rectangle { width: 120; height: 6; radius: 3; color: Theme.ink(0.1); anchors.verticalCenter: parent.verticalCenter
                                            Rectangle { width: Math.max(4, parent.width * drow.modelData.share / 100); height: 6; radius: 3; color: Theme.accent } }
                                        Txt { text: Math.round(drow.modelData.share) + "%"; width: 38; horizontalAlignment: Text.AlignRight; font.pixelSize: 13; color: Theme.sub; anchors.verticalCenter: parent.verticalCenter }
                                    }
                                }
                            }
                            Row2 { visible: (win.drain?.apps?.length ?? 0) > 0; icon: "info"; title: "An estimate"
                                   sub: "Share of processor time while on battery" + (win.drain?.minutes ? ", over " + (win.drain.minutes >= 60 ? Math.floor(win.drain.minutes / 60) + " h " : "") + (win.drain.minutes % 60) + " min" : "") + ". The screen and Wi-Fi aren't counted." }
                        }
                        Group {
                            visible: scope.page === "power"; title: "Game mode"
                            Row2 { icon: "sports_esports"; title: "Automatic game mode"
                                   sub: "When a game goes fullscreen: Performance, and notifications wait. All back when you stop."
                                   Toggle { on: Ui.gameAuto; onToggled: Ui.gameAuto = !Ui.gameAuto } }
                            Row2 { icon: GameMode.active ? "bolt" : "sports_esports"; title: GameMode.active ? "Game mode is on" : "Game mode now"
                                   sub: GameMode.active ? (GameMode.game ? (GameMode.game.title || GameMode.game.class) : "Turned on by hand") : "Turn it on yourself, e.g. for a game in a window"
                                   Toggle { on: GameMode.manual; onToggled: GameMode.manual = !GameMode.manual } }
                        }

                        // ------------------------------------------------ keyboard
                        Group {
                            id: lgG
                            visible: scope.page === "keyboard"; title: "Languages you type in"
                            readonly property var have: Sys.keyboard.layouts
                            property bool adding: false
                            property var every: []         // all there are (scripts/keyboard.py all), read when you add one
                            function same(a, b) { return a.code === b.code && (a.variant || "") === (b.variant || ""); }
                            function put(list, grp) { Sys.setLanguages(list.map(l => [l.code, l.variant || ""]), grp); }
                            // what fits what you typed: languages before their variants, the start of a word before the middle
                            readonly property var hits: {
                                const q = lgIn.text.trim().toLowerCase();
                                if (!lgG.adding || !q) return [];
                                const s = (l) => { const n = (l.name + " " + l.native).toLowerCase(), i = n.indexOf(q);
                                                   return l.code === q && !l.variant ? 0 : i < 0 ? -1 : (i === 0 || l.native.toLowerCase().startsWith(q) ? 1 : / |\(/.test(n[i - 1]) ? 2 : 9) + (l.variant ? 4 : 0); };
                                return lgG.every.map(l => ({ l: l, s: s(l) })).filter(o => o.s >= 0).sort((a, b) => a.s - b.s || a.l.name.length - b.l.name.length).slice(0, 7).map(o => o.l);
                            }
                            Process { id: lgP; command: ["python3", "-I", Quickshell.shellDir + "/scripts/keyboard.py", "all"]
                                      stdout: StdioCollector { onStreamFinished: { try { lgG.every = JSON.parse(text); } catch (e) {} } } }
                            Repeater {
                                model: scope.page === "keyboard" ? lgG.have : []
                                Row2 { id: lgR
                                       required property var modelData; required property int index
                                       icon: "language"; title: modelData.name
                                       sub: [modelData.native !== modelData.name && !modelData.name.startsWith(modelData.native) ? modelData.native : "", index === 0 && lgG.have.length > 1 ? "first" : "",
                                             modelData.name === Sys.layout ? "in use now" : ""].filter(x => x).join(" · ")
                                       Btn { visible: lgR.index > 0 && lgR.modelData.latin === true; text: "Make first"
                                             onClicked: lgG.put([lgR.modelData, ...lgG.have.filter(l => !lgG.same(l, lgR.modelData))]) }
                                       Btn { visible: lgG.have.length > 1; text: "Remove"
                                             onClicked: lgG.put(lgG.have.filter(l => !lgG.same(l, lgR.modelData))) } }
                            }
                            Row2 { icon: "add"; title: "Add a language"
                                   sub: Sys.keyboardMsg || (lgG.have.length >= 4 ? "Four at most. Remove one to add another" : "It works right away and after a restart")
                                   Btn { visible: lgG.have.length < 4 || lgG.adding; primary: !lgG.adding; text: lgG.adding ? "Close" : "Add"
                                         onClicked: { lgG.adding = !lgG.adding; lgIn.text = ""; Sys.keyboardMsg = ""; if (lgG.adding) { if (!lgG.every.length) lgP.running = true; lgIn.forceActiveFocus(); } } } }
                            Item {
                                visible: lgG.adding; width: parent.width; height: 48
                                Rectangle {
                                    x: 12; width: parent.width - 24; height: 36; anchors.verticalCenter: parent.verticalCenter; radius: Theme.r(12)
                                    color: Theme.tile; border.width: lgIn.activeFocus ? 1.5 : 0; border.color: Theme.accent
                                    TextInput { id: lgIn; anchors.fill: parent; anchors.leftMargin: 12; anchors.rightMargin: 12; verticalAlignment: TextInput.AlignVCenter
                                                color: Theme.text; font.family: Theme.font; font.pixelSize: 13; clip: true; maximumLength: 60
                                                Keys.onReturnPressed: { const l = lgG.hits.find(h => !lgG.have.some(x => lgG.same(x, h))); if (l) lgG.add(l); }
                                                Txt { visible: !lgIn.text; anchors.verticalCenter: parent.verticalCenter; color: Theme.sub; font.pixelSize: 13; text: "Type a language: German, Français, Dvorak…" } }
                                }
                            }
                            function add(l) { lgG.put([...lgG.have, l]); lgG.adding = false; }
                            Repeater {
                                model: lgG.hits
                                Row2 { id: lgH
                                       required property var modelData
                                       readonly property bool there: lgG.have.some(x => lgG.same(x, modelData))
                                       title: modelData.name
                                       sub: modelData.ime ? "Only the keys: writing its characters needs an extra program, which Daimler doesn't set up" : modelData.variant || modelData.name.startsWith(modelData.native) ? "" : modelData.native
                                       clickable: !there; onClicked: lgG.add(modelData)
                                       Txt { visible: lgH.there; anchors.verticalCenter: parent.verticalCenter; text: "Added"; color: Theme.sub; font.pixelSize: 13 }
                                       Btn { visible: !lgH.there; text: "Add"; onClicked: lgG.add(lgH.modelData) } }
                            }
                            Txt { visible: lgG.adding && lgIn.text.trim() !== "" && lgG.every.length > 0 && lgG.hits.length === 0; x: 12; height: 36; verticalAlignment: Text.AlignVCenter; color: Theme.sub; font.pixelSize: 13; text: "No language called that" }
                            Row2 { visible: lgG.have.length > 1; icon: "keyboard"; title: "Switch with"
                                   sub: Sys.keyboard.switch && !["alt_shift_toggle", "ctrl_shift_toggle", "win_space_toggle", "caps_toggle"].includes(Sys.keyboard.grp) ? "Now: " + Sys.keyboard.switch : ""
                                   Segments { options: [["alt_shift_toggle", "Alt+Shift"], ["ctrl_shift_toggle", "Ctrl+Shift"], ["win_space_toggle", "Super+Space"], ["caps_toggle", "Caps Lock"]]
                                              value: Sys.keyboard.grp ?? ""; onPicked: (v) => lgG.put(lgG.have, v) } }
                        }
                        Group {
                            visible: scope.page === "keyboard"; title: "Language per app"
                            Row2 { icon: "translate"; title: "Each app keeps its language"
                                   sub: "Type one language in one app and another elsewhere: switching apps switches the language back"
                                   Toggle { on: Ui.layoutPerApp; onToggled: { Ui.layoutPerApp = !Ui.layoutPerApp; Ui.save(); } } }
                            Row2 { visible: Object.keys(Ui.appLayouts).length > 0; icon: "restart_alt"; title: "Forget what each app uses"
                                   sub: Object.keys(Ui.appLayouts).length + " apps remembered"
                                   Btn { text: "Forget"; onClicked: { Ui.appLayouts = ({}); Ui.save(); } } }
                        }
                        Group {
                            visible: scope.page === "keyboard"; title: "Key repeat"
                            Row2 { icon: "timer"; title: "Before a held key repeats"
                                   Segments { options: [["200", "Short"], ["250", "Normal"], ["400", "Long"], ["600", "Longer"]]
                                              value: String(win.hy?.["input:repeat_delay"] ?? 250); onPicked: (v) => win.hset("input:repeat_delay", Number(v)) } }
                            Row2 { icon: "speed"; title: "Repeat speed"
                                   Segments { options: [["20", "Slow"], ["35", "Normal"], ["50", "Fast"]]
                                              value: String(win.hy?.["input:repeat_rate"] ?? 35); onPicked: (v) => win.hset("input:repeat_rate", Number(v)) } }
                        }
                        Group {
                            visible: scope.page === "keyboard"; title: "Shortcuts"
                            Row2 { icon: "keyboard_command_key"; title: "All keyboard shortcuts"; sub: "Tap Super for the app library · Super + / for this list"; clickable: true
                                   onClicked: { Ui.settings = false; Ui.picker = "keys"; }
                                   Sym { icon: "chevron_right"; size: 20; color: Theme.sub } }
                        }
                        Group {
                            id: scG
                            visible: scope.page === "keyboard"; title: "Your shortcuts"
                            // scripts/shortcuts.py: kept in ~/.config/hypr/custom, only on keys nothing else uses
                            property var list: []
                            property string keys: ""
                            property string kind: "app"
                            property string what: ""
                            property string label: ""
                            property string msg: ""
                            readonly property string py: Quickshell.shellDir + "/scripts/shortcuts.py"
                            function run(args, then) { const p = scP.createObject(scG, { command: ["python3", "-I", scG.py, ...args] }); p.then = then || null; p.running = true; }
                            function refresh() { scG.run(["list"], (r) => scG.list = r); }
                            function add() {
                                if (!scG.keys) { scG.msg = "Click the keys box and press the keys first"; return; }
                                scG.run(["add", scG.keys, scG.kind, scG.what, scG.label || scWhat.text], (r) => {
                                    scG.msg = r.ok ? "" : r.error;
                                    if (r.ok) { scG.keys = ""; scG.what = ""; scG.label = ""; scWhat.text = ""; scG.refresh(); } });
                            }
                            Component { id: scP; Process { id: sp; property var then: null
                                stdout: StdioCollector { onStreamFinished: { try { const r = JSON.parse(text); if (sp.then) sp.then(r); } catch (e) {} } }
                                onExited: sp.destroy() } }
                            Connections { target: scope; function onPageChanged() { if (scope.page === "keyboard") scG.refresh(); } }
                            Component.onCompleted: if (scope.page === "keyboard") scG.refresh()
                            Repeater {
                                model: scope.page === "keyboard" ? scG.list : []
                                Row2 { required property var modelData
                                       icon: ({ app: "apps", web: "add_link", folder: "folder_open", command: "terminal" })[modelData.kind] ?? "keyboard"
                                       title: modelData.keys + " · " + (modelData.name || modelData.what)
                                       sub: modelData.kind === "app" ? "Opens an app" : modelData.what
                                       Btn { text: "Remove"; danger: true; onClicked: scG.run(["remove", modelData.keys], () => scG.refresh()) } }
                            }
                            Item {
                                width: parent.width; height: 48
                                Rectangle {   // press the keys here
                                    id: scKeyBox
                                    x: 12; width: 190; height: 36; anchors.verticalCenter: parent.verticalCenter; radius: Theme.r(12)
                                    color: Theme.tile; border.width: activeFocus ? 1.5 : 0; border.color: Theme.accent
                                    activeFocusOnTab: true
                                    Txt { anchors.centerIn: parent; font.pixelSize: 13; font.weight: scG.keys ? Font.DemiBold : Font.Normal
                                          color: scG.keys ? Theme.text : Theme.sub
                                          text: scG.keys || (scKeyBox.activeFocus ? "Press the keys…" : "Click, then press keys") }
                                    MouseArea { anchors.fill: parent; onClicked: scKeyBox.forceActiveFocus() }
                                    Keys.onPressed: (e) => {
                                        const m = [];
                                        if (e.modifiers & Qt.MetaModifier) m.push("SUPER");
                                        if (e.modifiers & Qt.ControlModifier) m.push("CTRL");
                                        if (e.modifiers & Qt.AltModifier) m.push("ALT");
                                        if (e.modifiers & Qt.ShiftModifier) m.push("SHIFT");
                                        const k = e.key;
                                        let n = "";
                                        if (k >= Qt.Key_A && k <= Qt.Key_Z) n = String.fromCharCode(65 + k - Qt.Key_A);
                                        else if (k >= Qt.Key_0 && k <= Qt.Key_9) n = String(k - Qt.Key_0);
                                        else if (k >= Qt.Key_F1 && k <= Qt.Key_F12) n = "F" + (k - Qt.Key_F1 + 1);
                                        else n = ({ [Qt.Key_Space]: "Space", [Qt.Key_Return]: "Return", [Qt.Key_Comma]: "Comma", [Qt.Key_Period]: "Period",
                                                    [Qt.Key_Slash]: "Slash", [Qt.Key_Minus]: "Minus", [Qt.Key_Equal]: "Equal", [Qt.Key_Semicolon]: "Semicolon",
                                                    [Qt.Key_Delete]: "Delete", [Qt.Key_Insert]: "Insert", [Qt.Key_Home]: "Home", [Qt.Key_End]: "End",
                                                    [Qt.Key_Up]: "Up", [Qt.Key_Down]: "Down", [Qt.Key_Left]: "Left", [Qt.Key_Right]: "Right" })[k] || "";
                                        e.accepted = true;
                                        if (k === Qt.Key_Escape && !m.length) { scG.keys = ""; return; }
                                        if (!n) return;                               // a modifier on its own: wait for the key
                                        if (!m.length || (m.length === 1 && m[0] === "SHIFT")) { scG.msg = "Use Super, Ctrl or Alt with it"; return; }
                                        scG.msg = ""; scG.keys = [...m, n].join(" + ");
                                    }
                                }
                                Segments { anchors.left: scKeyBox.right; anchors.leftMargin: 10; anchors.verticalCenter: parent.verticalCenter
                                           options: [["app", "App"], ["web", "Website"], ["folder", "Folder"], ["command", "Command"]]; value: scG.kind
                                           onPicked: (v) => { scG.kind = v; scG.what = ""; scG.label = ""; scWhat.text = ""; } }
                            }
                            Item {
                                width: parent.width; height: 48
                                Rectangle {
                                    x: 12; width: parent.width - 24 - scAdd.width - (scFolder.visible ? scFolder.width + 8 : 0) - 8; height: 36
                                    anchors.verticalCenter: parent.verticalCenter; radius: Theme.r(12)
                                    color: Theme.tile; border.width: scWhat.activeFocus ? 1.5 : 0; border.color: Theme.accent
                                    TextInput { id: scWhat; anchors.fill: parent; anchors.leftMargin: 12; anchors.rightMargin: 12; verticalAlignment: TextInput.AlignVCenter
                                                color: Theme.text; font.family: Theme.font; font.pixelSize: 13; clip: true; maximumLength: 500
                                                onTextEdited: { scG.what = scG.kind === "app" ? "" : text; scG.label = ""; }
                                                Keys.onReturnPressed: scG.add()
                                                Txt { visible: !scWhat.text; anchors.verticalCenter: parent.verticalCenter; color: Theme.sub; font.pixelSize: 13
                                                      text: ({ app: "Type an app's name, then pick it below", web: "An address, e.g. youtube.com", folder: "A folder, or choose one",
                                                               command: "A command, e.g. kitty -e htop" })[scG.kind] } }
                                }
                                Btn { id: scFolder; visible: scG.kind === "folder"; anchors.right: scAdd.left; anchors.rightMargin: 8; anchors.verticalCenter: parent.verticalCenter
                                      text: "Choose…"; onClicked: scG.run(["pick-folder"], (r) => { if (r.ok) { scG.what = r.path; scWhat.text = r.path; } }) }
                                Btn { id: scAdd; anchors.right: parent.right; anchors.rightMargin: 12; anchors.verticalCenter: parent.verticalCenter
                                      text: "Add"; primary: !!scG.keys && !!scG.what; onClicked: scG.add() }
                            }
                            Flow {   // apps matching what you typed
                                visible: scG.kind === "app" && scWhat.text.length >= 2 && !scG.what
                                x: 12; width: parent.width - 24; spacing: 8; bottomPadding: 6
                                Repeater {
                                    model: parent.visible ? DesktopEntries.applications.values.filter(a => !a.noDisplay && a.name.toLowerCase().includes(scWhat.text.toLowerCase())).slice(0, 6) : []
                                    Chip { required property var modelData; text: modelData.name
                                           onClicked: { scG.what = modelData.id; scG.label = modelData.name; scWhat.text = modelData.name; } }
                                }
                            }
                            Row2 { visible: scG.msg !== ""; icon: "error"; title: "Can't add it"; sub: scG.msg }
                            Txt { x: 14; width: parent.width - 28; wrapMode: Text.WordWrap; color: Theme.sub; font.pixelSize: 11; bottomPadding: 8
                                  text: "Keys that already do something keep doing it: pick ones that are free. Daimler's own shortcuts never change." }
                        }
                        Group {
                            visible: scope.page === "keyboard"; title: "Voice typing · Super + H"
                            Row2 { icon: "mic"; title: "Voice typing"; sub: Dictate.error ? Dictate.error : "Press Super+H, talk, press it again: the words are typed where you are. Uses Atlas's Gemini key"
                                   Toggle { on: Ui.opt("dictate"); onToggled: Ui.setOpt("dictate", !Ui.opt("dictate")) } }
                            Row2 { visible: Ui.opt("dictate"); icon: "translate"; title: "Language"
                                   Segments { options: [["auto", "Both"], ["ka", "ქართული"], ["en", "English"]]; value: Ui.opt("dictateLang"); onPicked: (v) => Ui.setOpt("dictateLang", v) } }
                            Row2 { visible: Ui.opt("dictate"); icon: "auto_fix"; title: "Tidy it up"; sub: "Leave out “um” and false starts, and add punctuation"
                                   Toggle { on: Ui.opt("dictateTidy"); onToggled: Ui.setOpt("dictateTidy", !Ui.opt("dictateTidy")) } }
                            Row2 { visible: Ui.opt("dictate"); icon: "keyboard"; title: "A space after it"; sub: "So the next words don't stick to it"
                                   Toggle { on: Ui.opt("dictateSpace"); onToggled: Ui.setOpt("dictateSpace", !Ui.opt("dictateSpace")) } }
                        }
                        Group {
                            visible: scope.page === "keyboard"; title: "More shortcuts"
                            Row2 { icon: "spellcheck"; title: "Typed in the wrong language · Super + Backspace"; sub: "Select the text first: it's typed again in your other language. Not in terminals"
                                   Toggle { on: Ui.opt("retype"); onToggled: Ui.setOpt("retype", !Ui.opt("retype")) } }
                            Row2 { icon: "undo"; title: "Reopen a closed window · Super + Shift + Z"; sub: "The last ten you closed, each on its workspace again"
                                   Toggle { on: Ui.opt("reopenClosed"); onToggled: Ui.setOpt("reopenClosed", !Ui.opt("reopenClosed")) } }
                            Row2 { icon: "qr_code_scanner"; title: "Read a QR code · Super + Shift + Q"; sub: "Pick it on the screen: a link opens, text is copied"
                                   Toggle { on: Ui.opt("qrScan"); onToggled: Ui.setOpt("qrScan", !Ui.opt("qrScan")) } }
                        }
                        Group {
                            visible: scope.page === "keyboard"; title: "Windows-style shortcuts"
                            Txt { x: 16; width: parent.width - 32; wrapMode: Text.WordWrap; font.pixelSize: 12; color: Theme.sub; lineHeight: 1.25; bottomPadding: 4
                                  text: "For hands used to Windows. Each one is off until you turn it on; Daimler's other shortcuts stay as they are." }
                            Row2 { icon: "tab"; title: "Alt + Tab switches windows"; sub: "Hold Alt and tap Tab to go further back · Alt+Shift+Tab the other way"
                                   Toggle { on: !!win.wk.altTab; onToggled: win.wkey("altTab", !win.wk.altTab) } }
                            Row2 { icon: "close"; title: "Alt + F4 closes the window"; sub: "Otherwise Alt+F4 goes to the app and Super+Q closes"
                                   Toggle { on: !!win.wk.altF4; onToggled: win.wkey("altF4", !win.wk.altF4) } }
                            Row2 { icon: "splitscreen_left"; title: "Super + arrows snap windows"; sub: "↑ maximize · ↓ restore · Super+D desktop · Super+Shift+arrows: next window"
                                   Toggle { on: !!win.wk.windowKeys; onToggled: win.wkey("windowKeys", !win.wk.windowKeys) } }
                            Row2 { icon: "search"; title: "Super + S searches"; sub: "So does Super+R · Super+A: Control Center · scratchpad: Ctrl+Super+S"
                                   Toggle { on: !!win.wk.search; onToggled: win.wkey("search", !win.wk.search) } }
                            Row2 { icon: "screenshot_monitor"; title: "Super + Print saves a screenshot"; sub: "To Pictures › Screenshots"
                                   Toggle { on: !!win.wk.print; onToggled: win.wkey("print", !win.wk.print) } }
                            Row2 { icon: "select_all"; title: "All of them"
                                   Btn { readonly property bool all: Object.keys(win.wk).length > 0 && Object.values(win.wk).every(v => v)
                                         text: all ? "Turn all off" : "Turn all on"; onClicked: win.wkey("all", !all) } }
                            Txt { x: 16; width: parent.width - 32; wrapMode: Text.WordWrap; font.pixelSize: 12; color: Theme.sub; lineHeight: 1.3; topPadding: 4; bottomPadding: 8
                                  text: "Already the same as on Windows: Super+E files · Super+L lock · Super+V clipboard · Super+. emoji · Super+Shift+S screenshot · Super+Tab all windows · Super+I settings · Ctrl+Shift+Esc task manager · Ctrl+Super+←/→ desktops · Ctrl+Alt+Del" }
                        }

                        // ------------------------------------------------ default apps
                        Txt { visible: scope.page === "apps"; text: "Which app opens each kind of file or link."; color: Theme.sub; font.pixelSize: 13 }
                        Group {
                            visible: scope.page === "apps"
                            Repeater {
                                model: scope.page === "apps" ? win.defaults : []
                                Row2 {
                                    id: dr
                                    required property var modelData
                                    icon: modelData.icon; title: modelData.label
                                    readonly property var cur: modelData.options.find(o => o.id === modelData.current)
                                    sub: cur ? cur.name : modelData.current ? modelData.current.replace(/\.desktop$/, "") : "Not set"
                                    Repeater {   // the apps that can do it: tap one to make it the default
                                        model: dr.modelData.options.slice(0, 5)
                                        Rectangle {
                                            required property var modelData
                                            readonly property bool chosen: modelData.id === dr.modelData.current
                                            width: chip.implicitWidth + 20; height: 32; radius: Theme.r(16)
                                            color: chosen ? Theme.fill : cm3.containsMouse ? Theme.tileHover : Theme.ink(0.08)
                                            Row {
                                                id: chip; anchors.centerIn: parent; spacing: 6
                                                IconImage { implicitSize: 16; source: Quickshell.iconPath(parent.parent.modelData.icon, "application-x-executable"); anchors.verticalCenter: parent.verticalCenter }
                                                Txt { text: parent.parent.modelData.name; font.pixelSize: 12; anchors.verticalCenter: parent.verticalCenter
                                                      color: parent.parent.chosen ? Theme.inverse : Theme.text }
                                            }
                                            MouseArea { id: cm3; anchors.fill: parent; hoverEnabled: true
                                                        onClicked: if (!parent.chosen) win.sys(["setdefault", dr.modelData.kind, parent.modelData.id]) }
                                        }
                                    }
                                }
                            }
                        }

                        // ------------------------------------------------ startup apps
                        Txt { visible: scope.page === "startup"; text: "Apps that start by themselves when you log in."; color: Theme.sub; font.pixelSize: 13 }
                        Group {
                            visible: scope.page === "startup"
                            Repeater {
                                model: scope.page === "startup" ? win.startup : []
                                Row2 {
                                    id: sr
                                    required property var modelData
                                    icon: "rocket_launch"; title: modelData.name; sub: modelData.comment
                                    Toggle { on: sr.modelData.on; onToggled: win.sys(["setautostart", sr.modelData.id, sr.modelData.on ? "off" : "on"]) }
                                }
                            }
                        }

                        // ------------------------------------------------ storage
                        Group {
                            visible: scope.page === "storage"; title: "Disk"
                            Repeater {
                                model: win.storage?.disks ?? []
                                Item {
                                    required property var modelData
                                    width: parent.width; height: 74
                                    Txt { x: 12; y: 8; text: (modelData.mount === "/" ? "Main disk" : modelData.mount) + " · " + win.gb(modelData.size - modelData.used) + " free of " + win.gb(modelData.size); font.pixelSize: 14 }
                                    Rectangle { x: 12; y: 36; width: parent.width - 24; height: 14; radius: 7; color: Theme.ink(0.12)
                                        Rectangle { width: parent.width * parent.parent.modelData.used / parent.parent.modelData.size; height: parent.height; radius: Theme.r(7)
                                                    color: parent.parent.modelData.used / parent.parent.modelData.size > 0.9 ? "#ff453a" : Theme.accent } }
                                    Txt { x: 12; y: 54; text: win.gb(modelData.used) + " used"; font.pixelSize: 12; color: Theme.sub }
                                }
                            }
                            Txt { visible: !win.storage; x: 12; text: "Measuring…"; color: Theme.sub; font.pixelSize: 13; height: 36; verticalAlignment: Text.AlignVCenter }
                        }
                        Group {
                            visible: scope.page === "storage"
                            title: !win.junk ? "Clean up · looking…" : "Clean up · " + win.gb(win.junk.reduce((a, j) => a + j.bytes, 0)) + " can be freed"
                            Repeater {
                                model: scope.page === "storage" ? (win.junk ?? []) : []
                                Row2 {
                                    required property var modelData
                                    icon: modelData.icon; title: modelData.title + (modelData.bytes > 0 ? " · " + win.gb(modelData.bytes) : "")
                                    sub: win.cleaning === modelData.id ? (modelData.root ? "Waiting for your password…" : "Cleaning…") : modelData.sub
                                    clickable: modelData.id === "downloads" || modelData.id === "trash"
                                    onClicked: Quickshell.execDetached(["xdg-open", modelData.id === "trash" ? "trash:///" : Theme.home + "/Downloads"])
                                    Btn {
                                        readonly property var j: parent.parent.modelData
                                        visible: j.bytes > 0 && win.cleaning !== j.id
                                        // the Trash is deleted for good: ask twice
                                        text: win.junkArmed === j.id ? "Delete for good?" : j.id === "downloads" ? "Move to Trash" : j.id === "trash" ? "Empty" : "Free " + win.gb(j.bytes)
                                        danger: win.junkArmed === j.id
                                        onClicked: {
                                            if (j.perm && win.junkArmed !== j.id) { win.junkArmed = j.id; return; }
                                            win.junkArmed = ""; win.cleaning = j.id;
                                            cleanP.command = ["python3", "-I", Quickshell.shellDir + "/scripts/cleanup.py", "clean", j.id]; cleanP.running = true;
                                        }
                                    }
                                }
                            }
                            Txt { visible: !win.junk; x: 12; text: "Measuring…"; color: Theme.sub; font.pixelSize: 13; height: 36; verticalAlignment: Text.AlignVCenter }
                        }
                        Group {
                            visible: scope.page === "storage"; title: "What grew" + (win.grew?.days ? win.grew.days === 1 ? " since yesterday" : " in " + win.grew.days + " days" : "")
                            Row2 { icon: "notifications_active"; title: "Tell me before the disk is full"; sub: "The island names what grew most. Nothing is deleted by itself"
                                   Toggle { on: Ui.opt("spaceWarn"); onToggled: Ui.setOpt("spaceWarn", !Ui.opt("spaceWarn")) } }
                            Repeater {
                                model: scope.page === "storage" ? (win.grew?.items ?? []) : []
                                Row2 {
                                    required property var modelData
                                    icon: "monitoring"; title: modelData.name + " · +" + win.gb(modelData.grew)
                                    sub: win.gb(modelData.size) + " now · " + modelData.path.replace(Theme.home, "~")
                                    clickable: true; onClicked: Quickshell.execDetached(["xdg-open", modelData.path])
                                    Sym { icon: "open_in_new"; size: 18; color: Theme.sub }
                                }
                            }
                            Txt { visible: !!win.grew && !win.grew.items.length; x: 12; color: Theme.sub; font.pixelSize: 13; height: 36; verticalAlignment: Text.AlignVCenter
                                  text: win.grew?.days ? "Nothing grew by more than 200 MB" : "Daimler looks once a day; there's something to compare from tomorrow" }
                        }
                        Group {
                            id: fgG
                            visible: scope.page === "storage"; title: "Files you forgot"
                            readonly property var r: Forgotten.found
                            component TickBtn: Rectangle {
                                property bool on: false
                                signal clicked()
                                width: 30; height: 30; radius: 15; color: tkM.containsMouse ? Theme.ink(0.12) : "transparent"
                                Sym { anchors.centerIn: parent; icon: parent.on ? "check_circle" : "radio_button_unchecked"; fill: parent.on; size: 22; color: parent.on ? Theme.accent : Theme.sub }
                                MouseArea { id: tkM; anchors.fill: parent; hoverEnabled: true; onClicked: parent.clicked() }
                            }
                            function day(t) { return Qt.formatDate(new Date(t * 1000), "d MMM yyyy"); }
                            function place(p) { return p.replace(/\/[^\/]*$/, "").replace(Theme.home, "~"); }
                            function show(p) { Quickshell.execDetached(["xdg-open", p.replace(/\/[^\/]*$/, "")]); }
                            Row2 { icon: "content_copy"; title: "Identical copies and old big files"
                                   sub: Forgotten.doing || Forgotten.msg || (fgG.r ? fgG.r.copies.length || fgG.r.old.length ? "Nothing is ticked for you. Ticked files go to the Trash; one of each copy always stays" : "Nothing forgotten: no copies, and no big files from over a year ago"
                                                                             : "Looks through your own folders, not hidden ones, code projects or games")
                                   Btn { text: scanBusy ? "Stop" : fgG.r ? "Look again" : "Look now"; readonly property bool scanBusy: Forgotten.busy; onClicked: scanBusy ? Forgotten.stop() : Forgotten.look() } }
                            Txt { visible: (fgG.r?.copies.length ?? 0) > 0; x: 12; height: 34; verticalAlignment: Text.AlignBottom; bottomPadding: 6; text: "Identical copies"; font.pixelSize: 12; font.weight: Font.DemiBold; color: Theme.sub }
                            Repeater {
                                model: scope.page === "storage" ? (fgG.r?.copies ?? []) : []
                                Item {
                                    id: cg
                                    required property var modelData
                                    x: 6; width: parent.width - 12; height: cgC.implicitHeight + 20
                                    Rectangle { width: parent.width; height: parent.height - 8; radius: Theme.r(12); color: Theme.ink(0.05) }
                                    Column { id: cgC; y: 6; width: parent.width
                                        Txt { x: 12; height: 22; text: cg.modelData.files.length + " copies · " + win.gb(cg.modelData.size) + " each"; font.pixelSize: 12; color: Theme.sub }
                                        Repeater { model: cg.modelData.files
                                            Row2 { required property var modelData
                                                   title: modelData.path.split("/").pop(); sub: fgG.place(modelData.path) + " · " + fgG.day(modelData.t)
                                                   clickable: true; onClicked: fgG.show(modelData.path)
                                                   TickBtn { on: Forgotten.ticked[modelData.path] !== undefined; onClicked: Forgotten.tick(modelData.path, cg.modelData.size, cg.modelData) } } } }
                                }
                            }
                            Txt { visible: (fgG.r?.old.length ?? 0) > 0; x: 12; height: 34; verticalAlignment: Text.AlignBottom; bottomPadding: 6; font.pixelSize: 12; font.weight: Font.DemiBold; color: Theme.sub
                                  text: fgG.r?.opened ? "Not opened or changed in a year" : "Not changed in a year · you may still be opening them, this disk doesn't note that" }
                            Repeater {
                                model: scope.page === "storage" ? (fgG.r?.old ?? []) : []
                                Row2 { required property var modelData
                                       icon: "history"; title: modelData.path.split("/").pop() + " · " + win.gb(modelData.size); sub: fgG.place(modelData.path) + " · " + fgG.day(modelData.t)
                                       clickable: true; onClicked: fgG.show(modelData.path)
                                       TickBtn { on: Forgotten.ticked[modelData.path] !== undefined; onClicked: Forgotten.tick(modelData.path, modelData.size, null) } }
                            }
                            Item { visible: !!fgG.r && (fgG.r.copies.length > 0 || fgG.r.old.length > 0); width: parent.width; height: 54
                                Row { anchors.right: parent.right; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter; spacing: 8
                                    Btn { visible: fgG.r?.copies.length > 0; text: "Tick the extra copies"; onClicked: Forgotten.tickExtras() }
                                    Btn { primary: true; enabled: Forgotten.paths.length > 0 && !Forgotten.busy
                                          text: Forgotten.paths.length ? "Move " + Forgotten.paths.length + " to the Trash · " + win.gb(Forgotten.bytes) : "Move to the Trash"; onClicked: Forgotten.trash() } } }
                        }
                        Group {
                            visible: scope.page === "storage" && !!win.storage; title: "Biggest folders in your home"
                            Repeater {
                                model: win.storage?.folders ?? []
                                Row2 {
                                    required property var modelData
                                    icon: modelData.name.startsWith(".") ? "folder_special" : "folder"
                                    title: modelData.name; sub: win.gb(modelData.size) + (modelData.name === ".cache" ? " · app caches, safe to clear from each app" : modelData.name === ".local" ? " · apps, games and their data" : "")
                                    clickable: true; onClicked: Quickshell.execDetached(["xdg-open", modelData.path])
                                    Sym { icon: "open_in_new"; size: 18; color: Theme.sub }
                                }
                            }
                        }

                        // ------------------------------------------------ internet use
                        Group {
                            id: nuG
                            visible: scope.page === "net"
                            readonly property bool here: scope.page === "net"
                            onHereChanged: NetUse.watchers += here ? 1 : -1
                            Component.onCompleted: if (here && NetUse.watchers === 0) NetUse.watchers = 1
                            Component.onDestruction: if (here) NetUse.watchers = Math.max(0, NetUse.watchers - 1)
                            readonly property var n: NetUse.now
                            title: "Right now" + (n?.dev ? " · down " + NetUse.speed(n.down) + " · up " + NetUse.speed(n.up) : "")
                            Txt { visible: !nuG.n || !nuG.n.dev; x: 12; height: 40; verticalAlignment: Text.AlignVCenter; color: Theme.sub; font.pixelSize: 13; text: nuG.n ? "Not connected" : "Looking…" }
                            Repeater {
                                model: nuG.here ? (nuG.n?.apps ?? []).length : 0
                                Row2 {
                                    required property int index
                                    readonly property var a: nuG.n?.apps[index] ?? ({ name: "", cls: "", down: 0, up: 0, used: 0 })
                                    icon: a.cls ? "apps" : "terminal"; title: NetUse.nameOf(a); sub: NetUse.size(a.used) + (NetUse.phone ? " on your phone's internet" : " since you opened this")
                                    Txt { anchors.verticalCenter: parent.verticalCenter; font.pixelSize: 13; color: a.down + a.up > 2000 ? Theme.text : Theme.sub
                                          text: a.down + a.up > 2000 ? (a.down >= a.up ? "down " + NetUse.speed(a.down) : "up " + NetUse.speed(a.up)) : "quiet" }
                                }
                            }
                            Row2 { visible: !!nuG.n?.dev; icon: "public"; title: "Everything else"; sub: NetUse.size(nuG.n?.other.used ?? 0) + " · system updates, and some video in browsers, can't be told apart"
                                   Txt { anchors.verticalCenter: parent.verticalCenter; font.pixelSize: 13; color: Theme.sub; readonly property var o: nuG.n?.other ?? ({ down: 0, up: 0 })
                                         text: o.down + o.up > 2000 ? (o.down >= o.up ? "down " + NetUse.speed(o.down) : "up " + NetUse.speed(o.up)) : "quiet" } }
                        }
                        Group {
                            visible: scope.page === "net"; title: "On your phone's internet"
                            Row2 { icon: "wifi_tethering"; title: "Tell me about big downloads"; sub: "When an app has used 300 MB, then again around 1 GB and 3 GB" + (NetUse.phone ? " · you're on it now" : "")
                                   Toggle { on: Ui.opt("netWarn"); onToggled: Ui.setOpt("netWarn", !Ui.opt("netWarn")) } }
                            Txt { x: 12; width: parent.width - 24; wrapMode: Text.WordWrap; topPadding: 4; bottomPadding: 8; font.pixelSize: 12; color: Theme.sub
                                  text: "Only while this page is open or you're on your phone's internet. Amounts are close, not exact. Which websites you visit isn't looked at, and nothing is kept." }
                        }

                        // ------------------------------------------------ vpn
                        Group {
                            visible: scope.page === "vpn"; title: Vpn.list.length ? "Your VPNs" : ""
                            Repeater {
                                model: scope.page === "vpn" ? Vpn.list : []
                                Row2 {
                                    required property var modelData
                                    icon: modelData.active ? "vpn_lock" : "vpn_key"; title: modelData.name
                                    sub: modelData.kind + (Vpn.busy === modelData.uuid ? " · connecting…" : modelData.active ? " · on" : "")
                                    Btn { text: "Remove"; danger: true; onClicked: Vpn.remove(modelData) }
                                    Toggle { on: modelData.active; onToggled: Vpn.toggle(modelData) }
                                }
                            }
                            Row2 { visible: !Vpn.list.length; icon: "vpn_key"; title: "No VPN yet"; sub: "Your VPN service gives you a file: WireGuard (.conf) or OpenVPN (.ovpn)" }
                            Row2 { icon: "upload_file"; title: "Add one from a file"; sub: Vpn.error || "A WireGuard .conf or an OpenVPN .ovpn file"
                                   Btn { text: "Choose file…"; primary: !Vpn.list.length; onClicked: Vpn.importFile() } }
                        }
                        Group {
                            visible: scope.page === "vpn"; title: "Showing it"
                            Row2 { icon: "lock"; title: "A lock in the top bar while it's on"; Toggle { on: Ui.opt("vpnBar"); onToggled: Ui.setOpt("vpnBar", !Ui.opt("vpnBar")) } }
                            Row2 { icon: "tune"; title: "A button in Control Center"; Toggle { on: Ui.opt("ccVpn"); onToggled: Ui.setOpt("ccVpn", !Ui.opt("ccVpn")) } }
                        }

                        // ------------------------------------------------ island
                        Txt { visible: scope.page === "island"; text: "What the island in the middle of the top bar shows. Everything here can be turned off."; color: Theme.sub; font.pixelSize: 13 }
                        Group {
                            visible: scope.page === "island"; title: "Live progress"
                            Row2 { icon: "downloading"; title: "Downloads"; sub: "From your browser, with how much is left"
                                   Toggle { on: Ui.opt("actDownloads"); onToggled: Ui.setOpt("actDownloads", !Ui.opt("actDownloads")) } }
                            Row2 { icon: "file_copy"; title: "Copying and moving files"; sub: "From Dolphin and other KDE apps · the × on the island stops it"
                                   Toggle { on: Ui.opt("actCopies"); onToggled: Ui.setOpt("actCopies", !Ui.opt("actCopies")) } }
                            Row2 { icon: "storefront"; title: "Store installs and updates"; sub: "What the Daimler Store is doing, while it works"
                                   Toggle { on: Ui.opt("actStore"); onToggled: Ui.setOpt("actStore", !Ui.opt("actStore")) } }
                            Row2 { icon: "sports_esports"; title: "Steam installs and updates"
                                   Toggle { on: Ui.opt("actSteam"); onToggled: Ui.setOpt("actSteam", !Ui.opt("actSteam")) } }
                            Row2 { icon: "progress_activity"; title: "Progress from other apps"; sub: "Apps that send a notification with a progress bar"
                                   Toggle { on: Ui.opt("actApps"); onToggled: Ui.setOpt("actApps", !Ui.opt("actApps")) } }
                            Row2 { icon: "terminal"; title: "Long terminal commands"; sub: "When one that took a while finishes"
                                   Toggle { on: Ui.opt("actCommands"); onToggled: Ui.setOpt("actCommands", !Ui.opt("actCommands")) } }
                        }
                        Group {
                            visible: scope.page === "island"; title: "Weather"
                            Row2 { icon: Weather.now.icon || "partly_cloudy_day"; title: "Temperature on the island"
                                   sub: Weather.now.temp !== undefined ? "Now: " + Weather.now.temp + "°" + (Weather.now.unit || "") + ", " + (Weather.now.desc || "").toLowerCase() + (Weather.now.place ? " · " + Weather.now.place : "")
                                                                       : "When nothing else is there (events and reminders come first)"
                                   Toggle { on: Ui.opt("weatherIsland"); onToggled: Ui.setOpt("weatherIsland", !Ui.opt("weatherIsland")) } }
                            Row2 { icon: "rainy"; title: "Warn me before it rains"; sub: "A note on the island, and the minutes until it starts"
                                   Segments { visible: Ui.opt("weatherRain"); options: [["15", "15 min"], ["30", "30 min"], ["60", "1 hour"]]
                                              value: String(Ui.opt("weatherRainLead")); onPicked: (v) => Ui.setOpt("weatherRainLead", Number(v)) }
                                   Toggle { on: Ui.opt("weatherRain"); onToggled: Ui.setOpt("weatherRain", !Ui.opt("weatherRain")) } }
                            Row2 { icon: "thermostat"; title: "Units"
                                   Segments { options: [["auto", "Automatic"], ["c", "°C"], ["f", "°F"]]; value: Ui.opt("weatherUnit"); onPicked: (v) => Ui.setOpt("weatherUnit", v) } }
                            Row2 { icon: "place"; title: "Place"
                                   sub: Weather.badPlace ? "Couldn't find “" + Ui.opt("weatherPlace") + "”. Try the name of a town" : Ui.opt("weatherPlace") ? Ui.opt("weatherPlace") : "Where your internet connection is"
                                   Btn { visible: !!Ui.opt("weatherPlace"); text: "Use my connection"; onClicked: { placeIn.text = ""; Ui.setOpt("weatherPlace", ""); } } }
                            Item {
                                width: parent.width; height: 48
                                Rectangle {
                                    x: 12; width: parent.width - 24 - placeSet.width - 8; height: 36; anchors.verticalCenter: parent.verticalCenter; radius: Theme.r(12)
                                    color: Theme.tile; border.width: placeIn.activeFocus ? 1.5 : 0; border.color: Theme.accent
                                    TextInput { id: placeIn; anchors.fill: parent; anchors.leftMargin: 12; anchors.rightMargin: 12; verticalAlignment: TextInput.AlignVCenter
                                                color: Theme.text; font.family: Theme.font; font.pixelSize: 13; clip: true; maximumLength: 60
                                                Keys.onReturnPressed: placeSet.set()
                                                Txt { visible: !placeIn.text; text: "A town, e.g. Batumi"; color: Theme.sub; font.pixelSize: 13; anchors.verticalCenter: parent.verticalCenter } }
                                }
                                Btn { id: placeSet; anchors.right: parent.right; anchors.rightMargin: 12; anchors.verticalCenter: parent.verticalCenter
                                      text: "Set"; primary: placeIn.text.trim().length > 0
                                      function set() { if (!placeIn.text.trim()) return; Ui.setOpt("weatherPlace", placeIn.text.trim()); placeIn.text = ""; }
                                      onClicked: set() }
                            }
                        }
                        Group {
                            visible: scope.page === "island"; title: "Also on the island"
                            Row2 { icon: "event"; title: "Calendar events"; sub: "The next one, and a note before it starts (Settings › Calendar)"
                                   Toggle { on: Ui.calIsland; onToggled: Ui.calIsland = !Ui.calIsland } }
                            Row2 { icon: "lyrics"; title: "Song lyrics"; sub: "The words of the song that's playing"
                                   Toggle { on: Ui.lyrics; onToggled: Ui.lyrics = !Ui.lyrics } }
                            Row2 { icon: "inventory_2"; title: "New downloads on the shelf"; sub: "Drag them from the island to where they go"
                                   Toggle { on: Ui.shelfDownloads; onToggled: { Ui.shelfDownloads = !Ui.shelfDownloads; Ui.save(); } } }
                            Row2 { icon: "screenshot"; title: "Screenshots from your phone"
                                   Toggle { on: Ui.phoneShots; onToggled: Ui.phoneShots = !Ui.phoneShots } }
                            Row2 { icon: "update"; title: "New Daimler versions"; sub: "A note once per version; it never updates by itself"
                                   Toggle { on: Ui.updateCheck; onToggled: Ui.updateCheck = !Ui.updateCheck } }
                            Row2 { icon: "system_update_alt"; title: "Waiting app and system updates"; sub: "At most once a day; the Store has the list"
                                   Toggle { on: Ui.opt("updatesRemind"); onToggled: Ui.setOpt("updatesRemind", !Ui.opt("updatesRemind")) } }
                            Row2 { icon: "health_and_safety"; title: "Problems with the laptop"; sub: "A disk, the battery or the temperature (Settings › Health)"
                                   Toggle { on: Ui.opt("healthIsland"); onToggled: Ui.setOpt("healthIsland", !Ui.opt("healthIsland")) } }
                            Row2 { icon: "history"; title: "Where you left off"; sub: "Your last project, file and page, when you come back"
                                   Segments { visible: Ui.opt("whereWas"); options: [["1", "1 hour"], ["3", "3 hours"], ["8", "8 hours"]]
                                              value: String(Ui.opt("whereHours")); onPicked: (v) => Ui.setOpt("whereHours", Number(v)) }
                                   Toggle { on: Ui.opt("whereWas"); onToggled: Ui.setOpt("whereWas", !Ui.opt("whereWas")) } }
                            Row2 { icon: "usb"; title: "USB sticks"; sub: "Open and Eject when you plug one in; “Safe to unplug” when it's done"
                                   Toggle { on: Ui.opt("usbIsland"); onToggled: Ui.setOpt("usbIsland", !Ui.opt("usbIsland")) } }
                            Row2 { icon: "headphones"; title: "Headphones, mouse or controller running out"; sub: "At 20% and at 10%, and before a call in your calendar"
                                   Toggle { on: Ui.opt("btLow"); onToggled: Ui.setOpt("btLow", !Ui.opt("btLow")) } }
                            Row2 { icon: "delete"; title: "Undo after deleting"; sub: "When files go to the Trash, a button puts them back"
                                   Toggle { on: Ui.opt("trashUndo"); onToggled: Ui.setOpt("trashUndo", !Ui.opt("trashUndo")) } }
                            Row2 { icon: "movie"; title: "Trim after a screen recording"; sub: "Cut the ends and save a small video or GIF that fits in a chat"
                                   Toggle { on: Ui.opt("recTrim"); onToggled: Ui.setOpt("recTrim", !Ui.opt("recTrim")) } }
                            Row2 { icon: "captive_portal"; title: "Wi-Fi with a login page"; sub: "Hotels, cafés: offers to open the page where you sign in"
                                   Toggle { on: Ui.opt("portalAsk"); onToggled: Ui.setOpt("portalAsk", !Ui.opt("portalAsk")) } }
                            Row2 { icon: "wb_twilight"; title: "Good morning card"; sub: "The first time you use the laptop each morning: weather, events, reminders"
                                   Toggle { on: Ui.opt("morningCard"); onToggled: Ui.setOpt("morningCard", !Ui.opt("morningCard")) } }
                        }
                        Group {
                            visible: scope.page === "island"; title: "Eye breaks"
                            Row2 { icon: "visibility"; title: "Remind me to rest my eyes"; sub: "Look away for 20 seconds. Not during games, fullscreen video, calls or Do not disturb"
                                   Segments { visible: Ui.opt("breaks"); options: [["20", "20 min"], ["30", "30 min"], ["50", "50 min"], ["60", "1 hour"]]
                                              value: String(Ui.opt("breakEvery")); onPicked: (v) => Ui.setOpt("breakEvery", Number(v)) }
                                   Toggle { on: Ui.opt("breaks"); onToggled: Ui.setOpt("breaks", !Ui.opt("breaks")) } }
                        }
                        Group {
                            visible: scope.page === "island"; title: "Notes for when you're back"
                            Row2 { icon: "sticky_note_2"; title: Later.notes.length ? "Leave another one" : "Leave yourself a note"
                                   sub: "In search: “later fix the save bug” for the project or app you're in, or “later harbor: fix the save bug”" }
                            Repeater {
                                model: scope.page === "island" ? Later.notes : []
                                Row2 { required property var modelData
                                       icon: modelData.kind === "project" ? "code" : "apps"; title: modelData.text; sub: "When you're back in " + modelData.name
                                       Btn { text: "Done"; onClicked: Later.done(modelData.id) } }
                            }
                        }
                        Group {
                            visible: scope.page === "island"; title: "Suggestions · a tap does it, nothing happens by itself"
                            Row2 { icon: "battery_alert"; title: "Battery low: power saver?"
                                   Toggle { on: Ui.opt("sugSaver"); onToggled: Ui.setOpt("sugSaver", !Ui.opt("sugSaver")) } }
                            Row2 { icon: "power"; title: "Plugged in: back to balanced?"
                                   Toggle { on: Ui.opt("sugBalanced"); onToggled: Ui.setOpt("sugBalanced", !Ui.opt("sugBalanced")) } }
                            Row2 { icon: "headphones"; title: "Headphones connected: play the music?"
                                   Toggle { on: Ui.opt("sugResume"); onToggled: Ui.setOpt("sugResume", !Ui.opt("sugResume")) } }
                            Row2 { icon: "nightlight"; title: "Late in the evening: night light?"
                                   Toggle { on: Ui.opt("sugNight"); onToggled: Ui.setOpt("sugNight", !Ui.opt("sugNight")) } }
                        }

                        // ------------------------------------------------ layouts
                        // ------------------------------------------------ style: looks, corners, windows, font
                        Txt { visible: scope.page === "style"; Layout.fillWidth: true; Layout.preferredWidth: 100; wrapMode: Text.WordWrap; color: Theme.sub; font.pixelSize: 13
                              text: "A look keeps everything about how the desktop looks: wallpaper, light or dark, colour, island, panels, corners, font and windows. Colours are in Appearance." }
                        Group {
                            visible: scope.page === "style" && Looks.starters.length > 0; title: "Ready-made looks"
                            Txt { x: 14; width: parent.width - 28; wrapMode: Text.WordWrap; color: Theme.sub; font.pixelSize: 12
                                  text: "Try one: it keeps your wallpaper. Save it under Your looks to come back to what you have now first." }
                            Flow {
                                x: 12; width: parent.width - 24; spacing: 10; bottomPadding: 6
                                Repeater {
                                    model: scope.page === "style" ? Looks.starters : []
                                    Rectangle {   // a small picture of the look: its light/dark, corners and accent tone
                                        id: stc
                                        required property var modelData
                                        width: 150; height: 92; radius: Theme.r(14)
                                        color: stM.containsMouse ? Theme.tileHover : Theme.tile
                                        readonly property real cr: ({ round: 10, softer: 6, square: 2 })[modelData.corners] ?? 10
                                        Rectangle {
                                            x: 10; y: 10; width: parent.width - 20; height: 44; radius: stc.cr
                                            color: stc.modelData.mode === "light" ? "#eef0f3" : "#1d2026"
                                            border.width: stc.modelData.border ? 1 : 0; border.color: Theme.accent
                                            Rectangle { x: 8; y: 8; width: 46; height: 28; radius: stc.cr * 0.7
                                                        color: stc.modelData.mode === "light" ? "#ffffff" : "#2c3038" }
                                            Rectangle { x: 60; y: 8; width: parent.width - 68; height: 12; radius: stc.cr * 0.5
                                                        color: Theme.accent; opacity: ({ grey: 0.25, muted: 0.45, soft: 0.65, vivid: 1, playful: 0.9 })[stc.modelData.style] ?? 0.7 }
                                            Rectangle { x: 60; y: 24; width: (parent.width - 68) * 0.6; height: 12; radius: stc.cr * 0.5
                                                        color: stc.modelData.mode === "light" ? "#d8dbe0" : "#3a3f48" }
                                        }
                                        Txt { x: 12; y: 62; text: stc.modelData.name; font.pixelSize: 13; font.weight: Font.DemiBold }
                                        Txt { anchors.right: parent.right; anchors.rightMargin: 12; y: 64; font.pixelSize: 11; color: Theme.sub
                                              text: ({ smooth: "", snappy: "snappy", bouncy: "bouncy", minimal: "calm" })[stc.modelData.anim] ?? "" }
                                        MouseArea { id: stM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                                    onClicked: Looks.useStarter(stc.modelData.id) }
                                    }
                                }
                            }
                        }
                        Group {
                            visible: scope.page === "style"; title: "Your looks"
                            Repeater {
                                model: scope.page === "style" ? Looks.list : []
                                Row2 {
                                    required property var modelData
                                    icon: "palette"; title: modelData.name; sub: Looks.describe(modelData)
                                    Btn { text: "Rename"; onClicked: { win.lookRenaming = modelData.id; lookIn.text = modelData.name; lookIn.forceActiveFocus(); } }
                                    Btn { text: "Save what I have"; onClicked: Looks.update(modelData.id) }
                                    Btn { text: "Share"; onClicked: Looks.share(modelData.id) }
                                    Btn { text: "Remove"; danger: true; onClicked: Looks.remove(modelData.id) }
                                    Btn { text: "Use"; primary: true; onClicked: Looks.use(modelData.id) }
                                }
                            }
                            Row2 { visible: !Looks.list.length; icon: "palette"; title: "No looks yet"; sub: "Set things up the way you like them, then save it below" }
                            Item {
                                width: parent.width; height: 48
                                Rectangle {
                                    x: 12; width: parent.width - 24 - lookSave.width - lookAdd.width - 16; height: 36; anchors.verticalCenter: parent.verticalCenter; radius: Theme.r(12)
                                    color: Theme.tile; border.width: lookIn.activeFocus ? 1.5 : 0; border.color: Theme.accent
                                    TextInput { id: lookIn; anchors.fill: parent; anchors.leftMargin: 12; anchors.rightMargin: 12; verticalAlignment: TextInput.AlignVCenter
                                                color: Theme.text; font.family: Theme.font; font.pixelSize: 13; clip: true; maximumLength: 40
                                                Keys.onReturnPressed: lookSave.go()
                                                Keys.onEscapePressed: { win.lookRenaming = ""; lookIn.text = ""; }
                                                Txt { visible: !lookIn.text; text: win.lookRenaming ? "A new name" : "Save what you have now as… e.g. Work or Cosy night"; color: Theme.sub; font.pixelSize: 13; anchors.verticalCenter: parent.verticalCenter } }
                                }
                                Btn { id: lookAdd; anchors.right: lookSave.left; anchors.rightMargin: 8; anchors.verticalCenter: parent.verticalCenter
                                      text: "Add from a file"; onClicked: Looks.importFile() }
                                Btn { id: lookSave; anchors.right: parent.right; anchors.rightMargin: 12; anchors.verticalCenter: parent.verticalCenter
                                      text: win.lookRenaming ? "Rename" : "Save"; primary: lookIn.text.trim().length > 0
                                      function go() {
                                          if (!lookIn.text.trim()) return;
                                          if (win.lookRenaming) Looks.rename(win.lookRenaming, lookIn.text); else Looks.save(lookIn.text.trim());
                                          win.lookRenaming = ""; lookIn.text = "";
                                      }
                                      onClicked: go() }
                            }
                            Row2 { visible: Looks.msg !== ""; icon: "error"; title: "That didn't work"; sub: Looks.msg }
                        }
                        Group {
                            visible: scope.page === "style" && Looks.list.length > 0; title: "Day and night"
                            Row2 { icon: "wb_twilight"; title: "Change the look by itself"
                                   sub: Looks.auto.on ? "Now: " + (Looks.name(Looks.auto[Looks.period()]) || "nothing chosen") : "A day look in the morning, a night look in the evening"
                                   Toggle { on: Looks.auto.on; onToggled: Looks.setAuto(!Looks.auto.on) } }
                            Row2 { visible: Looks.auto.on; icon: "light_mode"; title: "Day look"
                                   Segments { options: Looks.list.slice(0, 4).map(l => [l.id, l.name]); value: Looks.auto.day; onPicked: (v) => Looks.setAuto(true, v, "") } }
                            Row2 { visible: Looks.auto.on; icon: "schedule"; title: "Day starts at"
                                   Segments { options: [["5", "5:00"], ["6", "6:00"], ["7", "7:00"], ["8", "8:00"], ["9", "9:00"]]; value: String(Looks.auto.dayAt); onPicked: (v) => Looks.setAuto(true, "", "", v, "") } }
                            Row2 { visible: Looks.auto.on; icon: "bedtime"; title: "Night look"
                                   Segments { options: Looks.list.slice(0, 4).map(l => [l.id, l.name]); value: Looks.auto.night; onPicked: (v) => Looks.setAuto(true, "", v) } }
                            Row2 { visible: Looks.auto.on; icon: "schedule"; title: "Night starts at"
                                   Segments { options: [["17", "17:00"], ["18", "18:00"], ["19", "19:00"], ["20", "20:00"], ["21", "21:00"], ["22", "22:00"]]; value: String(Looks.auto.nightAt); onPicked: (v) => Looks.setAuto(true, "", "", "", v) } }
                        }
                        Group {
                            visible: scope.page === "style"; title: "Corners"
                            Row2 { icon: "rounded_corner"; title: "How round things are"; sub: "Panels, the island, the dock and app windows"
                                   Segments { options: [["round", "Round"], ["softer", "Softer"], ["square", "Square"]]; value: Theme.corners
                                              onPicked: (v) => { Theme.corners = v; win.theme("look", "corners", v); } } }
                        }
                        Group {
                            visible: scope.page === "style"; title: "App icons"
                            Row2 { icon: "apps"; title: "Shape"; sub: "In the dock and the app library"
                                   Segments { options: [["asis", "As made"], ["circle", "Circle"], ["squircle", "Squircle"], ["rounded", "Rounded"]]; value: Theme.iconShape
                                              onPicked: (v) => { Theme.iconShape = v; win.theme("look", "icons", v); } } }
                            Row2 { icon: "category"; title: "Icon pack"
                                   sub: Looks.packRestart ? "Apps use it now; restart Daimler to see it in the dock and app library"
                                        : Looks.packs.packs.length > 1 ? "For apps, files and folders everywhere" : "Only one is installed"
                                   Btn { visible: Looks.packRestart; primary: true; text: "Restart now"; onClicked: Looks.restartDesktop() }
                                   Btn { visible: !Looks.packs.papirus && !Looks.packRestart; text: "Get Papirus"; onClicked: Ui.installApp("repo", "papirus-icon-theme", "Papirus icons", "") } }
                            Flow {
                                x: 12; width: parent.width - 24; spacing: 8; bottomPadding: 8
                                Repeater {
                                    model: scope.page === "style" ? Looks.packs.packs : []
                                    Chip { required property var modelData; text: modelData.name; on: modelData.id === (Theme.iconPack || Looks.packs.now)
                                           onClicked: { Theme.iconPack = modelData.id; Looks.packs = Object.assign({}, Looks.packs, { now: modelData.id });
                                                        win.theme("look", "iconpack", modelData.id); Looks.packRestart = true; } }
                                }
                            }
                        }
                        Group {
                            visible: scope.page === "style"; title: "Lock screen"
                            Row2 { icon: "lock_clock"; title: "Clock"
                                   Segments { options: [["classic", "Classic"], ["bold", "Bold"], ["thin", "Thin"], ["stacked", "Stacked"]]; value: Theme.lockClock
                                              onPicked: (v) => { Theme.lockClock = v; win.theme("look", "lockclock", v); } } }
                            Row2 { icon: "photo_library"; title: "Picture"; sub: Ui.opt("lockPic") ? Ui.opt("lockPic").split("/").pop() : "The same as your wallpaper"
                                   Btn { visible: !!Ui.opt("lockPic"); text: "Use the wallpaper"; onClicked: Ui.setOpt("lockPic", "") }
                                   Btn { text: "Choose…"; onClicked: win.pickPicture("Lock screen picture", (p) => Ui.setOpt("lockPic", p)) } }
                            Row2 { icon: "blur_on"; title: "Blur the picture"
                                   Toggle { on: Ui.opt("lockBlur"); onToggled: Ui.setOpt("lockBlur", !Ui.opt("lockBlur")) } }
                            Row2 { icon: "visibility"; title: "Show"; sub: "Under the clock, for anyone who looks at the screen"
                                   Chip { text: "Weather"; on: Ui.opt("lockWeather"); onClicked: Ui.setOpt("lockWeather", !Ui.opt("lockWeather")) }
                                   Chip { text: "Next event"; on: Ui.opt("lockEvent"); onClicked: Ui.setOpt("lockEvent", !Ui.opt("lockEvent")) }
                                   Chip { text: "Music"; on: Ui.opt("lockMusic"); onClicked: Ui.setOpt("lockMusic", !Ui.opt("lockMusic")) }
                                   Chip { text: "Notifications"; on: Ui.opt("lockNotifs"); onClicked: Ui.setOpt("lockNotifs", !Ui.opt("lockNotifs")) } }
                        }
                        Group {
                            visible: scope.page === "style"; title: "How things move"
                            Row2 { icon: "motion_mode"; title: ({ smooth: "Smooth", snappy: "Snappy", bouncy: "Bouncy", minimal: "Minimal" })[Theme.anim] ?? "Smooth"
                                   sub: ({ smooth: "Soft springs with a little bounce", snappy: "The same springs, quicker", bouncy: "More bounce, more fun",
                                           minimal: "Quick, with no bounce (like Reduce motion)" })[Theme.anim] ?? ""
                                   Segments { options: [["smooth", "Smooth"], ["snappy", "Snappy"], ["bouncy", "Bouncy"], ["minimal", "Minimal"]]; value: Theme.anim
                                              onPicked: (v) => { Theme.anim = v; win.theme("look", "anim", v); } } }
                        }
                        Group {
                            visible: scope.page === "style"; title: "Windows"
                            Row2 { icon: "select_window"; title: "Space between windows"
                                   Segments { options: [["none", "None"], ["small", "Small"], ["normal", "Normal"], ["large", "Large"]]; value: Theme.gaps
                                              onPicked: (v) => { Theme.gaps = v; win.theme("window", "gaps", v); } } }
                            Row2 { icon: "border_style"; title: "Border"
                                   Segments { options: [["0", "None"], ["1", "Thin"], ["2", "Medium"], ["3", "Thick"]]; value: String(Theme.border)
                                              onPicked: (v) => { Theme.border = Number(v); win.theme("window", "border", v); } } }
                            Row2 { icon: "blur_on"; title: "Glow around the window you're using"; sub: "A soft light in your accent colour"
                                   Toggle { on: Theme.glow; onToggled: { Theme.glow = !Theme.glow; win.theme("look", "glow", Theme.glow ? "on" : "off"); } } }
                            Row2 { icon: "density_medium"; title: "Dim the other windows"
                                   Segments { options: [["off", "Off"], ["light", "A little"], ["medium", "More"], ["strong", "A lot"]]; value: Theme.dim
                                              onPicked: (v) => { Theme.dim = v; win.theme("window", "dim", v); } } }
                        }
                        Group {
                            visible: scope.page === "style"; title: "Font"
                            Row2 { icon: "font_download"; title: Theme.font; sub: "For panels, the island, Settings and the rest of the desktop. Text size is in Accessibility" }
                            Flow {
                                x: 12; width: parent.width - 24; spacing: 6; bottomPadding: 8
                                Repeater {
                                    model: scope.page === "style" ? win.fontPicks : []
                                    Rectangle {
                                        required property string modelData
                                        readonly property bool cur: Theme.font === modelData
                                        width: fpT.implicitWidth + 26; height: 36; radius: Theme.r(12)
                                        color: cur ? Theme.accent : fpM.containsMouse ? Theme.tileHover : Theme.ink(0.06)
                                        Text { id: fpT; textFormat: Text.PlainText; anchors.centerIn: parent; text: modelData === Theme.fontDefault ? modelData + " (Daimler)" : modelData
                                               font.family: modelData; font.pixelSize: 14; color: parent.cur ? Theme.onAccent : Theme.text }
                                        MouseArea { id: fpM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: win.setFont(modelData) }
                                    }
                                }
                            }
                            Item {
                                width: parent.width; height: 48
                                Rectangle {
                                    x: 12; width: parent.width - 24; height: 36; anchors.verticalCenter: parent.verticalCenter; radius: Theme.r(12)
                                    color: Theme.tile; border.width: fontIn.activeFocus ? 1.5 : 0; border.color: Theme.accent
                                    TextInput { id: fontIn; anchors.fill: parent; anchors.leftMargin: 12; anchors.rightMargin: 12; verticalAlignment: TextInput.AlignVCenter
                                                color: Theme.text; font.family: Theme.font; font.pixelSize: 13; clip: true; maximumLength: 40
                                                Txt { visible: !fontIn.text; text: "Another font you have… type its name"; color: Theme.sub; font.pixelSize: 13; anchors.verticalCenter: parent.verticalCenter } }
                                }
                            }
                            Repeater {
                                model: fontIn.text.trim().length > 1 ? win.allFonts.filter(f => f.toLowerCase().includes(fontIn.text.trim().toLowerCase())).slice(0, 8) : []
                                Row2 {
                                    required property string modelData
                                    title: modelData; clickable: true; onClicked: { win.setFont(modelData); fontIn.text = ""; }
                                    Text { text: "Aa Bb ქართ 123"; font.family: modelData; font.pixelSize: 15; color: Theme.sub }
                                }
                            }
                        }

                        // ------------------------------------------------ top bar
                        Group {
                            visible: scope.page === "bar"; title: "Left side"
                            Row2 { icon: "steppers"; title: "Workspace dots"; sub: "One dot per workspace; click one to go there"
                                   Toggle { on: Ui.opt("barDots"); onToggled: Ui.setOpt("barDots", !Ui.opt("barDots")) } }
                            Row2 { icon: "apps"; title: "The app you're using"; sub: "Its name, and its menu when you click it"
                                   Toggle { on: Ui.opt("barApp"); onToggled: Ui.setOpt("barApp", !Ui.opt("barApp")) } }
                        }
                        Group {
                            visible: scope.page === "bar"; title: "Right side · in this order"
                            Repeater {
                                model: scope.page === "bar" ? Ui.barList : []
                                Row2 {
                                    required property var modelData
                                    required property int index
                                    readonly property var info: ({ tray: ["apps", "App icons", "Apps running in the background (the tray)"],
                                                                   git: ["commit", "Git branch", "Of the project in the window you're in, a dot when there are changes"],
                                                                   weather: ["partly_cloudy_day", "Weather", "Temperature where you are"],
                                                                   keyboard: ["keyboard", "Keyboard language", "EN, KA… the one you type in"],
                                                                   vpn: ["vpn_lock", "VPN", "A lock while a VPN is on"],
                                                                   volume: ["volume_up", "Volume", "Speaker icon, crossed out when muted"],
                                                                   wifi: ["wifi", "Wi-Fi", "Signal, or airplane mode"],
                                                                   bt: ["bluetooth", "Bluetooth", "While it's on"],
                                                                   dnd: ["do_not_disturb_on", "Do not disturb", "While notifications wait"],
                                                                   battery: ["battery_full", "Battery", "Laptops only"],
                                                                   clock: ["schedule", "Clock", "The time (and the date, below)"] })[modelData.id] || ["error", modelData.id, ""]
                                    icon: info[0]; title: info[1]; sub: info[2]
                                    Btn { text: "↑"; onClicked: Ui.barMove(modelData.id, -1); opacity: index > 0 ? 1 : 0.3 }
                                    Btn { text: "↓"; onClicked: Ui.barMove(modelData.id, 1); opacity: index < Ui.barList.length - 1 ? 1 : 0.3 }
                                    Toggle { on: modelData.on; onToggled: Ui.barToggle(modelData.id) }
                                }
                            }
                            Row2 { icon: "battery_5_bar"; title: "Battery percentage"; sub: "Next to the battery icon"
                                   Toggle { on: Ui.opt("barBattPct"); onToggled: Ui.setOpt("barBattPct", !Ui.opt("barBattPct")) } }
                        }
                        Group {
                            visible: scope.page === "bar"; title: "Clock"
                            Row2 { icon: "schedule"; title: "Clock on the island"; sub: "When the island has nothing else to show"
                                   Toggle { on: Ui.opt("islandClock"); onToggled: Ui.setOpt("islandClock", !Ui.opt("islandClock")) } }
                            Row2 { icon: "timer"; title: "Seconds"
                                   Toggle { on: Ui.opt("clockSeconds"); onToggled: Ui.setOpt("clockSeconds", !Ui.opt("clockSeconds")) } }
                            Row2 { icon: "calendar_today"; title: "The date next to the top bar clock"; sub: "Turn the clock on above to see it"
                                   Toggle { on: Ui.opt("clockDate"); onToggled: Ui.setOpt("clockDate", !Ui.opt("clockDate")) } }
                            Row2 { icon: "nest_clock_farsight_analog"; title: "24-hour clock"; sub: "Also in Date & time"
                                   Toggle { on: Ui.clock24; onToggled: { Ui.clock24 = !Ui.clock24; Ui.save(); } } }
                        }

                        Txt { visible: scope.page === "layouts"; Layout.fillWidth: true; Layout.preferredWidth: 100; wrapMode: Text.WordWrap; color: Theme.sub; font.pixelSize: 13
                              text: "Put your apps on their workspaces the way you like them (say, browser and code editor on 1, chat on 2), then save that as a layout. Opening it later starts whatever isn't open yet, each on its workspace." }
                        Group {
                            visible: scope.page === "layouts"; title: Layouts.list.length ? "Your layouts" : ""
                            Repeater {
                                model: scope.page === "layouts" ? Layouts.list : []
                                Row2 {
                                    required property var modelData
                                    icon: "dashboard_customize"; title: modelData.name
                                    sub: modelData.apps.slice(0, 5).join(", ") + (modelData.apps.length > 5 ? " +" + (modelData.apps.length - 5) : "")
                                         + " · " + modelData.spaces + (modelData.spaces === 1 ? " workspace" : " workspaces")
                                    Btn { text: "Rename"; onClicked: { win.layoutRenaming = modelData.id; layIn.text = modelData.name; layIn.forceActiveFocus(); } }
                                    Btn { text: "Save open windows"; onClicked: Layouts.update(modelData.id) }
                                    Btn { text: "Remove"; danger: true; onClicked: Layouts.remove(modelData.id) }
                                    Btn { text: "Open"; primary: true; onClicked: { Layouts.open(modelData.id); Ui.settings = false; } }
                                }
                            }
                            Row2 { visible: !Layouts.list.length; icon: "dashboard_customize"; title: "No layouts yet"; sub: "Arrange your apps, then save them below" }
                        }
                        Group {
                            visible: scope.page === "layouts"; title: win.layoutRenaming ? "Rename" : "Save what's open now"
                            Item {
                                width: parent.width; height: 48
                                Rectangle {
                                    x: 12; width: parent.width - 24 - laySave.width - 8; height: 36; anchors.verticalCenter: parent.verticalCenter; radius: Theme.r(12)
                                    color: Theme.tile; border.width: layIn.activeFocus ? 1.5 : 0; border.color: Theme.accent
                                    TextInput { id: layIn; anchors.fill: parent; anchors.leftMargin: 12; anchors.rightMargin: 12; verticalAlignment: TextInput.AlignVCenter
                                                color: Theme.text; font.family: Theme.font; font.pixelSize: 13; clip: true; maximumLength: 40
                                                Keys.onReturnPressed: laySave.go()
                                                Keys.onEscapePressed: { win.layoutRenaming = ""; layIn.text = ""; }
                                                Txt { visible: !layIn.text; text: "A name, e.g. Work or Games"; color: Theme.sub; font.pixelSize: 13; anchors.verticalCenter: parent.verticalCenter } }
                                }
                                Btn { id: laySave; anchors.right: parent.right; anchors.rightMargin: 12; anchors.verticalCenter: parent.verticalCenter
                                      text: win.layoutRenaming ? "Rename" : "Save"; primary: layIn.text.trim().length > 0
                                      function go() {
                                          if (!layIn.text.trim()) return;
                                          if (win.layoutRenaming) Layouts.rename(win.layoutRenaming, layIn.text); else Layouts.save(layIn.text.trim());
                                          win.layoutRenaming = ""; layIn.text = "";
                                      }
                                      onClicked: go() }
                            }
                            Txt { visible: !!Layouts.msg; x: 46; width: parent.width - 62; wrapMode: Text.WordWrap; font.pixelSize: 12; color: "#ff453a"; text: Layouts.msg }
                        }
                        Group {
                            visible: scope.page === "layouts"; title: "Opening them"
                            Row2 { icon: "search"; title: "Show layouts in search"; sub: "Type a layout's name (or “layout”) after tapping Super"
                                   Toggle { on: Ui.opt("layoutsSearch"); onToggled: Ui.setOpt("layoutsSearch", !Ui.opt("layoutsSearch")) } }
                        }

                        // ------------------------------------------------ notifications
                        Group {
                            visible: scope.page === "notifications"; title: "How they look"
                            Row2 { icon: "picture_in_picture"; title: "Where they show up"
                                   sub: Ui.opt("notifWhere") === "right" ? "In the top right corner of the screen you're on"
                                      : Ui.opt("notifWhere") === "bottomRight" ? "In the bottom right corner of the screen you're on"
                                      : "On the island, at the top of the screen"
                                   Segments { options: [["island", "Island"], ["right", "Top right"], ["bottomRight", "Bottom right"]]
                                              value: Ui.opt("notifWhere") ?? "island"; onPicked: (v) => Ui.setOpt("notifWhere", v) } }
                            Row2 { icon: "timer"; title: "How long they stay"
                                   sub: Ui.opt("notifTime") === "stay" ? "Until you close them (urgent ones always stay)" : "The pointer on one keeps it there"
                                   Segments { options: [["short", "Short"], ["normal", "Normal"], ["long", "Long"], ["stay", "Until I close it"]]
                                              value: Ui.opt("notifTime") ?? "normal"; onPicked: (v) => Ui.setOpt("notifTime", v) } }
                            Row2 { icon: "format_size"; title: "Size"
                                   sub: Ui.opt("notifSize") === "compact" ? "One line: just the title"
                                      : Ui.opt("notifSize") === "large" ? "More of the message, and the app's buttons (Reply, Mark as read…)" : "The title and a line or two"
                                   Segments { options: [["compact", "Compact"], ["normal", "Normal"], ["large", "Large"]]
                                              value: Ui.opt("notifSize") ?? "normal"; onPicked: (v) => Ui.setOpt("notifSize", v) } }
                            Row2 { icon: "visibility"; title: "Show what the message says"
                                   sub: Ui.opt("notifText") !== false ? "Off: only who it's from and the title, handy when sharing your screen" : "Only who it's from and the title"
                                   Toggle { on: Ui.opt("notifText") !== false; onToggled: Ui.setOpt("notifText", Ui.opt("notifText") === false) } }
                            Row2 { icon: "notifications_active"; title: "See how they look"
                                   Btn { text: "Show one"
                                         onClicked: Notifs.popup({ id: Date.now(), app: "Daimler", summary: "This is how notifications look",
                                                                   body: "You can change where they show up, how long they stay and how big they are.",
                                                                   icon: "preferences-desktop", image: "", time: Date.now(), n: null }) } }
                        }
                        Group {
                            visible: scope.page === "notifications"; title: "Focus · hold the Focus button in Control Center to switch"
                            Row2 { icon: "do_not_disturb_off"; title: "Off"; sub: "Every notification pops up"; clickable: true; onClicked: Ui.setFocus("")
                                   Sym { visible: !Ui.dnd; icon: "check"; size: 20; color: Theme.accent } }
                            Row2 { icon: "do_not_disturb_on"; title: "Do not disturb"; sub: "Nothing pops up (urgent ones still do). Everything waits in Control Center"
                                   clickable: true; onClicked: Ui.setFocus("dnd")
                                   Sym { visible: Ui.dnd && (Ui.focus === "dnd" || Ui.focus === ""); icon: "check"; size: 20; color: Theme.accent } }
                            Row2 { icon: "work"; title: "Work"; sub: "Only the apps you allow below pop up"; clickable: true; onClicked: Ui.setFocus("work")
                                   Sym { visible: Ui.focus === "work"; icon: "check"; size: 20; color: Theme.accent } }
                            Row2 { icon: "bedtime"; title: "Sleep"; sub: "Night light on; only the apps you allow below pop up"; clickable: true; onClicked: Ui.setFocus("sleep")
                                   Sym { visible: Ui.focus === "sleep"; icon: "check"; size: 20; color: Theme.accent } }
                            Row2 { icon: "schedule"; title: "Sleep by itself at night"
                                   sub: Ui.sleepAuto.on ? "From " + Ui.sleepAuto.from + ":00 to " + Ui.sleepAuto.to + ":00" : "Off"
                                   Segments { visible: Ui.sleepAuto.on; options: [["22", "22:00"], ["23", "23:00"], ["0", "0:00"], ["1", "1:00"]]
                                              value: String(Ui.sleepAuto.from); onPicked: (v) => { Ui.sleepAuto = Object.assign({}, Ui.sleepAuto, { from: Number(v) }); Ui.save(); } }
                                   Segments { visible: Ui.sleepAuto.on; options: [["6", "6:00"], ["7", "7:00"], ["8", "8:00"], ["9", "9:00"]]
                                              value: String(Ui.sleepAuto.to); onPicked: (v) => { Ui.sleepAuto = Object.assign({}, Ui.sleepAuto, { to: Number(v) }); Ui.save(); } }
                                   Toggle { on: Ui.sleepAuto.on; onToggled: { Ui.sleepAuto = Object.assign({}, Ui.sleepAuto, { on: !Ui.sleepAuto.on }); Ui.save(); } } }
                        }
                        Group {
                            visible: scope.page === "notifications"; title: "By itself"
                            Row2 { icon: "screen_share"; title: "Do not disturb while sharing the screen"; sub: "In a call or a presentation nobody sees your messages; they wait in Control Center"
                                   Toggle { on: Ui.opt("shareDnd"); onToggled: Ui.setOpt("shareDnd", !Ui.opt("shareDnd")) } }
                        }
                        Group {
                            visible: scope.page === "notifications"; title: "History"
                            Row2 { icon: "history"; title: "Keep notifications after a restart"; sub: "For a week, in Control Center (saved only on this laptop)"
                                   Toggle { on: Ui.notifHistory; onToggled: { Ui.notifHistory = !Ui.notifHistory; Ui.save(); } } }
                        }
                        Group {
                            visible: scope.page === "notifications"
                            title: Ui.notifApps.length ? "Apps · show, quietly (kept without a pop-up) or off" : "Apps"
                            Repeater {
                                model: scope.page === "notifications" ? Ui.notifApps.slice().sort((a, b) => a.localeCompare(b)) : []
                                Row2 {
                                    required property var modelData
                                    icon: "apps"; title: modelData
                                    sub: ["work", "sleep"].filter(m => (Ui.focusAllow[m] ?? []).includes(modelData)).map(m => m === "work" ? "Allowed in Work" : "Allowed in Sleep").join(" · ")
                                    Chip { text: "Work"; on: (Ui.focusAllow.work ?? []).includes(parent.parent.modelData)
                                           onClicked: Ui.setFocusAllow("work", parent.parent.modelData, !on) }
                                    Chip { text: "Sleep"; on: (Ui.focusAllow.sleep ?? []).includes(parent.parent.modelData)
                                           onClicked: Ui.setFocusAllow("sleep", parent.parent.modelData, !on) }
                                    Segments { options: [["show", "Show"], ["quiet", "Quietly"], ["off", "Off"]]
                                               value: Ui.notifRules[parent.parent.modelData] ?? "show"; onPicked: (v) => Ui.setNotifRule(parent.parent.modelData, v) }
                                }
                            }
                            Txt { visible: !Ui.notifApps.length; x: 12; height: 40; verticalAlignment: Text.AlignVCenter; color: Theme.sub; font.pixelSize: 13
                                  text: "Apps show up here after their first notification" }
                        }

                        // ------------------------------------------------ mouse & touchpad
                        Group {
                            visible: scope.page === "mouse"; title: "Mouse"
                            Row2 { icon: "speed"; title: "Pointer speed"
                                   Segments { options: [["-0.5", "Slower"], ["-0.25", "Slow"], ["0", "Normal"], ["0.25", "Fast"], ["0.5", "Faster"]]
                                              value: String(win.hy?.["input:sensitivity"] ?? 0); onPicked: (v) => win.hset("input:sensitivity", Number(v)) } }
                            Row2 { icon: "trending_up"; title: "Pointer acceleration"; sub: "Faster movements go further. Off: the same distance at any speed"
                                   Toggle { on: (win.hy?.["input:accel_profile"] ?? "flat") !== "flat"
                                            onToggled: win.hset("input:accel_profile", (win.hy?.["input:accel_profile"] ?? "flat") === "flat" ? "adaptive" : "flat") } }
                            Row2 { icon: "swap_vert"; title: "Natural scrolling"; sub: "The content moves with the wheel, like on a phone"
                                   Toggle { on: !!win.hy?.["input:natural_scroll"]; onToggled: win.hset("input:natural_scroll", !win.hy?.["input:natural_scroll"]) } }
                            Row2 { icon: "mouse"; title: "Scroll speed"
                                   Segments { options: [["0.5", "Slow"], ["1", "Normal"], ["1.5", "Fast"], ["2", "Faster"]]
                                              value: String(win.hy?.["input:scroll_factor"] ?? 1); onPicked: (v) => win.hset("input:scroll_factor", Number(v)) } }
                            Row2 { icon: "front_hand"; title: "Left-handed"; sub: "Swaps the left and right buttons"
                                   Toggle { on: !!win.hy?.["input:left_handed"]; onToggled: win.hset("input:left_handed", !win.hy?.["input:left_handed"]) } }
                        }
                        Group {
                            visible: scope.page === "mouse"; title: "Finding the pointer"
                            Row2 { icon: "arrow_selector_tool"; title: "Shake to find it"; sub: "Quickly back and forth: the pointer grows for a moment (not in fullscreen)"
                                   Segments { visible: win.ms.findCursor !== false; options: [["2", "Big"], ["3", "Bigger"], ["4", "Huge"]]
                                              value: String(win.ms.findCursorScale ?? 3); onPicked: (v) => win.mset("findCursorScale", Number(v)) }
                                   Toggle { on: win.ms.findCursor !== false; onToggled: win.mset("findCursor", win.ms.findCursor === false) } }
                        }
                        Group {
                            visible: scope.page === "mouse"; title: "Touchpad"
                            Row2 { icon: "touch_app"; title: "Tap to click"
                                   Toggle { on: !!win.hy?.["input:touchpad:tap-to-click"]; onToggled: win.hset("input:touchpad:tap-to-click", !win.hy?.["input:touchpad:tap-to-click"]) } }
                            Row2 { icon: "swap_vert"; title: "Natural scrolling"
                                   Toggle { on: !!win.hy?.["input:touchpad:natural_scroll"]; onToggled: win.hset("input:touchpad:natural_scroll", !win.hy?.["input:touchpad:natural_scroll"]) } }
                            Row2 { icon: "ads_click"; title: "Two-finger click is right-click"
                                   Toggle { on: !!win.hy?.["input:touchpad:clickfinger_behavior"]; onToggled: win.hset("input:touchpad:clickfinger_behavior", !win.hy?.["input:touchpad:clickfinger_behavior"]) } }
                            Row2 { icon: "keyboard_hide"; title: "Ignore the touchpad while typing"
                                   Toggle { on: !!win.hy?.["input:touchpad:disable_while_typing"]; onToggled: win.hset("input:touchpad:disable_while_typing", !win.hy?.["input:touchpad:disable_while_typing"]) } }
                            Row2 { icon: "swipe_vertical"; title: "Scroll speed"
                                   Segments { options: [["0.4", "Slow"], ["0.7", "Normal"], ["1", "Fast"], ["1.4", "Faster"]]
                                              value: String(win.hy?.["input:touchpad:scroll_factor"] ?? 0.7); onPicked: (v) => win.hset("input:touchpad:scroll_factor", Number(v)) } }
                            Row2 { icon: "swipe_up"; title: "Panels follow your fingers"
                                   sub: "When a 4-finger swipe opens the app library or Control Center, it moves with your fingers"
                                   Toggle { on: Ui.opt("gestures"); onToggled: Ui.setOpt("gestures", !Ui.opt("gestures")) } }
                        }
                        Group {
                            visible: scope.page === "mouse"; title: "Gestures · what your fingers do on the touchpad"
                            Repeater {
                                model: win.gsSlots
                                Column {
                                    id: gsRow
                                    required property var modelData
                                    readonly property string slot: modelData[0]
                                    width: parent.width
                                    Row2 { icon: gsRow.modelData[2]; title: gsRow.modelData[1]; sub: win.gsLabel(win.gs[gsRow.slot] ?? "")
                                           clickable: true; onClicked: win.gsOpen = win.gsOpen === gsRow.slot ? "" : gsRow.slot
                                           Btn { text: win.gsOpen === gsRow.slot ? "Done" : "Change"; onClicked: win.gsOpen = win.gsOpen === gsRow.slot ? "" : gsRow.slot } }
                                    Flow {
                                        visible: win.gsOpen === gsRow.slot
                                        x: 44; width: parent.width - 56; spacing: 6; bottomPadding: 10
                                        Repeater {
                                            model: win.gsActions.filter(a => win.gsFits(gsRow.slot, a[0]))
                                            Chip { required property var modelData
                                                   text: modelData[1]; on: (win.gs[gsRow.slot] ?? "") === modelData[0]
                                                   onClicked: win.gsSet(gsRow.slot, modelData[0]) }
                                        }
                                    }
                                }
                            }
                            Row2 { icon: "restart_alt"; title: "Daimler's own gestures"; sub: "Move windows with 3 fingers, change workspace and open panels with 4"
                                   Btn { text: "Put them back"; onClicked: win.gsSet("", "") } }
                        }

                        // ------------------------------------------------ accessibility
                        Group {
                            visible: scope.page === "access"; title: "Seeing"
                            Row2 { icon: "format_size"; title: "Text size in apps"
                                   Segments { options: [["1", "Normal"], ["1.15", "Large"], ["1.3", "Larger"]]
                                              value: String(Ui.textScale); onPicked: (v) => { Ui.textScale = Number(v); Ui.save();
                                                  Quickshell.execDetached(["sh", Quickshell.shellDir + "/scripts/appearance.sh", "text", v]); } } }
                            Row2 { icon: "zoom_in"; title: "Zoom"; sub: "Magnifies the screen around the pointer"
                                   Segments { options: [["1", "Off"], ["1.5", "1.5×"], ["2", "2×"], ["3", "3×"]]
                                              value: String(win.hy?.["cursor:zoom_factor"] ?? 1); onPicked: (v) => win.hset("cursor:zoom_factor", Number(v)) } }
                            Row2 { icon: "arrow_selector_tool"; title: "Bigger pointer"
                                   Toggle { on: Ui.cursorSize > 24; onToggled: Ui.setCursor(Ui.cursor, Ui.cursorSize > 24 ? 24 : 32) } }
                            Row2 { icon: "filter_b_and_w"; title: "Colour filter"
                                   readonly property string sh: win.hy?.["decoration:screen_shader"] ?? ""
                                   Segments { options: [["", "None"], ["grayscale", "Grey"], ["invert", "Invert"], ["deutan", "Red-green"], ["protan", "Red-weak"], ["tritan", "Blue-yellow"]]
                                              value: (parent.parent.sh.match(/shaders\/(\w+)\.frag/) ?? ["", ""])[1]
                                              onPicked: (v) => win.hset("decoration:screen_shader", v ? Theme.home + "/.config/quickshell/daimler/hypr/shaders/" + v + ".frag" : "") } }
                        }
                        Group {
                            visible: scope.page === "access"; title: "Hearing"
                            Row2 { icon: "headphones"; title: "Headphones never start too loud"; sub: "The most they start with when you connect them; you can turn them up"
                                   Segments { options: [["0", "Off"], ["50", "50%"], ["70", "70%"], ["85", "85%"]]
                                              value: String(Ui.opt("earMax")); onPicked: (v) => Ui.setOpt("earMax", Number(v)) } }
                        }
                        Group {
                            visible: scope.page === "access"; title: "Motion"
                            Row2 { icon: "animation"; title: "Reduce motion"; sub: "Panels and the island settle quickly, without bouncing"
                                   Toggle { on: Ui.reduceMotion; onToggled: { Ui.reduceMotion = !Ui.reduceMotion; Ui.save(); } } }
                            Row2 { icon: "slide_library"; title: "Window animations"
                                   Toggle { on: win.hy?.["animations:enabled"] ?? true; onToggled: win.hset("animations:enabled", !(win.hy?.["animations:enabled"] ?? true)) } }
                        }

                        // ------------------------------------------------ date & time
                        Group {
                            visible: scope.page === "time"; title: "Date & time"
                            Row2 { icon: "update"; title: "Set the time automatically"; sub: win.tinfo ? (win.tinfo.synced ? "In sync with the internet's clock" : "Not in sync yet") : ""
                                   Toggle { on: !!win.tinfo?.ntp; onToggled: win.sys2(["python3", "-I", Quickshell.shellDir + "/scripts/sysset.py", "set-ntp", win.tinfo?.ntp ? "off" : "on"]) } }
                            Row2 { icon: "schedule"; title: "24-hour clock"; sub: Qt.formatTime(new Date(), Ui.timeFmt)
                                   Toggle { on: Ui.clock24; onToggled: { Ui.clock24 = !Ui.clock24; Ui.save(); } } }
                            Row2 { icon: "travel_explore"; title: "Time zone follows you"
                                   sub: TimeZone.msg || (!Ui.opt("tzAuto") ? "When you travel, the clock switches to local time. Uses the same services as the weather to know where you are"
                                        : TimeZone.allowed ? "On: it switches by itself and tells you on the island (not while a VPN is on)"
                                        : "On: the island asks before switching. Allow it once to switch without your password")
                                   Btn { visible: Ui.opt("tzAuto") && !TimeZone.allowed; text: "Allow"; onClicked: TimeZone.allow(true) }
                                   Toggle { on: Ui.opt("tzAuto"); onToggled: { const v = !Ui.opt("tzAuto"); Ui.setOpt("tzAuto", v);
                                                                               if (v) TimeZone.allow(true); else if (TimeZone.allowed) TimeZone.allow(false); } } }
                            Row2 { icon: "public"; title: "Time zone · " + (win.tinfo?.zone ?? "…").replace(/_/g, " "); sub: win.sysMsg || "Type a city below to change it (asks for your password)" }
                            Rectangle {
                                x: 12; width: parent.width - 24; height: 36; radius: Theme.r(12)
                                color: Theme.tile; border.width: zq.activeFocus ? 1.5 : 0; border.color: Theme.accent
                                TextInput { id: zq; anchors.fill: parent; anchors.leftMargin: 12; anchors.rightMargin: 12; verticalAlignment: TextInput.AlignVCenter
                                            color: Theme.text; font.family: Theme.font; font.pixelSize: 13; clip: true; selectByMouse: true
                                            onTextChanged: win.zoneQuery = text
                                            Txt { visible: !zq.text; text: "City, e.g. London, Tokyo, New York"; color: Theme.sub; font.pixelSize: 13; anchors.verticalCenter: parent.verticalCenter } }
                            }
                            Repeater {
                                model: scope.page === "time" && win.zoneQuery.length >= 2 && win.tinfo
                                       ? win.tinfo.zones.filter(z => z.toLowerCase().replace(/_/g, " ").includes(win.zoneQuery.toLowerCase())).slice(0, 8) : []
                                Row2 {
                                    required property var modelData
                                    icon: "location_on"; title: modelData.replace(/_/g, " ")
                                    clickable: true
                                    onClicked: { win.zoneQuery = ""; zq.text = ""; win.sys2(["python3", "-I", Quickshell.shellDir + "/scripts/sysset.py", "set-zone", modelData]); }
                                }
                            }
                        }

                        // ------------------------------------------------ privacy & security
                        Group {
                            visible: scope.page === "privacy" && (Finger.st.reader || Finger.st.installed); title: "Fingerprint"
                            Row2 { visible: !Finger.st.installed; icon: "fingerprint"; title: "Use your fingerprint"
                                   sub: Finger.busy ? "Installing the fingerprint service…" : Finger.msg || "Unlock the screen and approve password prompts with a finger (installs fprintd: asks for your password)"
                                   Btn { visible: !Finger.busy; primary: true; text: "Install"; onClicked: Finger.install() } }
                            Row2 { visible: Finger.st.installed; icon: "fingerprint"; title: Finger.enrolling ? "Adding your fingerprint" : Finger.ready ? "Fingerprint added" : "Add your fingerprint"
                                   sub: Finger.enrolling ? (Finger.msg || "Touch the fingerprint reader") : Finger.msg || (Finger.ready ? "Your right index finger" : "Touch the reader several times when asked")
                                   Btn { visible: !Finger.busy; primary: !Finger.ready; text: Finger.ready ? "Add again" : "Add"; onClicked: Finger.enroll() }
                                   Btn { visible: Finger.ready && !Finger.busy; danger: true; text: "Remove"; onClicked: Finger.remove() } }
                            Row2 { visible: Finger.ready; icon: "lock"; title: "Unlock the screen"; sub: "Touch the reader on the lock screen instead of typing your password"
                                   Toggle { on: Ui.opt("fingerLock"); onToggled: Ui.setOpt("fingerLock", !Ui.opt("fingerLock")) } }
                            Row2 { visible: Finger.ready; icon: "admin_panel_settings"; title: "Password prompts"
                                   sub: "When an app asks for your password (installing, system settings), a finger works too. Changing this asks for your password once"
                                   Toggle { on: Finger.st.prompts; onToggled: if (!Finger.busy) Finger.prompts(!Finger.st.prompts) } }
                        }
                        Group {
                            visible: scope.page === "privacy"; title: "Search inside files"
                            Row2 { icon: "manage_search"; title: "Find files by the words in them"
                                   sub: TextIndex.on ? (TextIndex.st.files ? TextIndex.st.files + " files read" : "Reading them in the background")
                                                       + " · documents, PDFs and screenshots, kept on this laptop"
                                                     : "Off: the app library finds files by their names only. Turning it off deletes what was read"
                                   Toggle { on: Ui.opt("textIndex"); onToggled: TextIndex.setOn(!Ui.opt("textIndex")) } }
                        }
                        Group {
                            visible: scope.page === "privacy" && Perms.apps.length > 0; title: "App permissions"
                            Row2 { icon: "info"; title: "Flatpak apps"; sub: "What each one may use. Switch something off and the app loses it the next time it starts" }
                            Repeater {
                                model: Perms.apps
                                Item {
                                    id: pa
                                    required property var modelData
                                    width: parent.width; height: 74
                                    Image { id: pi; x: 12; y: 10; width: 26; height: 26; sourceSize: Qt.size(52, 52)
                                            source: Quickshell.iconPath(pa.modelData.id, true) || Quickshell.iconPath("application-x-executable", true) }
                                    Txt { x: 50; y: 13; width: parent.width - 150; elide: Text.ElideRight; text: pa.modelData.name; font.pixelSize: 14 }
                                    Txt { visible: pa.modelData.changed; anchors.right: parent.right; anchors.rightMargin: 12; y: 13
                                          text: "Reset"; color: Theme.accent; font.pixelSize: 12; font.weight: Font.DemiBold
                                          MouseArea { anchors.fill: parent; anchors.margins: -6; onClicked: Perms.reset(pa.modelData.id) } }
                                    Row {
                                        x: 50; y: 38; spacing: 6
                                        Repeater {
                                            model: pa.modelData.asks
                                            Chip { required property string modelData
                                                   text: Perms.labels[modelData] ?? modelData; on: pa.modelData.on.includes(modelData)
                                                   onClicked: Perms.set(pa.modelData.id, modelData, !on) }
                                        }
                                        Txt { visible: pa.modelData.asks.length === 0; text: "Asks for nothing special"; color: Theme.sub; font.pixelSize: 12 }
                                    }
                                }
                            }
                        }
                        Group {
                            visible: scope.page === "privacy"; title: "When something is watching or listening"
                            Row2 { icon: "radio_button_checked"; title: "Dots in the top bar"; sub: "Green: camera · orange: microphone · blue: screen sharing. Click them to see which app"
                                   Toggle { on: Ui.opt("privacyDots"); onToggled: Ui.setOpt("privacyDots", !Ui.opt("privacyDots")) } }
                            Row2 { icon: "screen_share"; title: "Screen sharing too"; sub: "While an app sees your screen (a call, a recording)"
                                   Toggle { on: Ui.opt("privacyScreen"); onToggled: Ui.setOpt("privacyScreen", !Ui.opt("privacyScreen")) } }
                            Row2 { icon: "mic_off"; title: "Microphone off while locked"
                                   sub: "Muted while locked, back when you unlock. The lock screen also says if an app is using the camera"
                                   Toggle { on: Ui.opt("lockMute"); onToggled: Ui.setOpt("lockMute", !Ui.opt("lockMute")) } }
                            Row2 { icon: "campaign"; title: "Tell me when an app starts"; sub: "A note on the island the moment an app turns one on"
                                   Toggle { on: Ui.opt("privacyAlert"); onToggled: Ui.setOpt("privacyAlert", !Ui.opt("privacyAlert")) } }
                        }
                        Group {
                            visible: scope.page === "privacy"; title: "Copied passwords"
                            Row2 { icon: "password"; title: "Clear copied passwords"; sub: "From a password manager: gone from the clipboard after a while, never in history"
                                   Segments { visible: Ui.opt("clearPasswords"); options: [["15", "15 s"], ["30", "30 s"], ["60", "1 min"]]
                                              value: String(Ui.opt("clearAfter")); onPicked: (v) => Ui.setOpt("clearAfter", Number(v)) }
                                   Toggle { on: Ui.opt("clearPasswords"); onToggled: Ui.setOpt("clearPasswords", !Ui.opt("clearPasswords")) } }
                        }
                        Group {
                            visible: scope.page === "privacy"
                            title: Privacy.history.length ? "Camera, microphone and screen · this week" : "Camera, microphone and screen"
                            Repeater {
                                model: scope.page === "privacy" ? Privacy.history.slice(0, 25) : []
                                Row2 {
                                    required property var modelData
                                    icon: modelData.what === "cam" ? "videocam" : modelData.what === "screen" ? "screen_share" : "mic"
                                    title: modelData.app + (modelData.what === "screen" ? " saw your screen" : " used the " + (modelData.what === "cam" ? "camera" : "microphone"))
                                    sub: new Date(modelData.t).toLocaleString(Qt.locale(), "ddd d MMM, ") + Qt.formatTime(new Date(modelData.t), Ui.timeFmt)
                                }
                            }
                            Row2 { visible: !Privacy.history.length; icon: "verified_user"; title: "Nothing has used them yet"; sub: "Every app that turns on the camera or the microphone is listed here (kept on this laptop)" }
                            Row2 { visible: Privacy.history.length > 0; icon: "delete_sweep"; title: "Clear this list"
                                   Btn { text: "Clear"; onClicked: Privacy.clearHistory() } }
                        }
                        Group {
                            visible: scope.page === "privacy"; title: "Security"
                            Row2 { icon: win.sec?.firewall ? "security" : "gpp_bad"; title: "Firewall · " + (win.sec?.firewall ? "on" : "off")
                                   sub: win.sysMsg || (win.sec?.firewall ? "Other computers can't connect to this one unless an app asks for it" : "Turn it on, especially on public Wi-Fi (asks for your password)")
                                   Toggle { visible: !!win.sec?.ufw; on: !!win.sec?.firewall
                                            onToggled: win.sys2(["pkexec", "ufw", win.sec?.firewall ? "disable" : "enable"]) } }
                            Row2 { icon: win.sec?.encrypted ? "lock" : "lock_open"; title: "Disk encryption · " + (win.sec?.encrypted ? "on" : "off")
                                   sub: win.sec?.encrypted ? "Your files can't be read without your password, even if the disk is taken out"
                                                           : "Anyone who takes the disk out can read your files. It can only be turned on when installing the system" }
                        }
                        Group {
                            visible: scope.page === "privacy"; title: "When you step away"
                            Row2 { icon: "lock_clock"; title: "Lock the screen after"
                                   Segments { options: [["2", "2 min"], ["5", "5 min"], ["10", "10 min"], ["15", "15 min"], ["0", "Never"]]
                                              value: String(win.sec?.lockAfter >= 100000 ? 0 : win.sec?.lockAfter ?? 5)
                                              onPicked: (v) => win.sys2(["python3", "-I", Quickshell.shellDir + "/scripts/sysset.py", "idle", "lock", v]) } }
                            Row2 { icon: "monitor"; title: "Turn the screen off after"
                                   Segments { options: [["5", "5 min"], ["10", "10 min"], ["20", "20 min"], ["0", "Never"]]
                                              value: String(win.sec?.screenOff >= 100000 ? 0 : win.sec?.screenOff ?? 10)
                                              onPicked: (v) => win.sys2(["python3", "-I", Quickshell.shellDir + "/scripts/sysset.py", "idle", "screen", v]) } }
                            Row2 { icon: "bedtime"; title: "Sleep after"
                                   Segments { options: [["15", "15 min"], ["30", "30 min"], ["60", "1 hour"], ["0", "Never"]]
                                              value: String(win.sec?.sleepAfter >= 100000 ? 0 : win.sec?.sleepAfter ?? 15)
                                              onPicked: (v) => win.sys2(["python3", "-I", Quickshell.shellDir + "/scripts/sysset.py", "idle", "sleep", v]) } }
                        }
                        Group {
                            visible: scope.page === "privacy"; title: "History"
                            Row2 { icon: "content_paste"; title: "Clipboard history"; sub: "What you copied, kept for the island's Clipboard tab"
                                   Btn { text: "Clear"; onClicked: { Quickshell.execDetached(["cliphist", "wipe"]); Shelf.loadClips(); } } }
                            Row2 { icon: "history"; title: "Recently opened files"; sub: "The list apps show under Recent"
                                   Btn { text: "Clear"; onClicked: Quickshell.execDetached(["sh", "-c", "printf '<?xml version=\"1.0\" encoding=\"UTF-8\"?>\\n<xbel version=\"1.0\"/>\\n' > \"$HOME/.local/share/recently-used.xbel\""]) } }
                            Row2 { icon: "forum"; title: "Atlas chat history"; sub: Atlas.chat.length + " messages"
                                   Btn { text: "Clear"; danger: true; enabled: Atlas.chat.length > 0; onClicked: Atlas.clearChat() } }
                        }

                        // ------------------------------------------------ printers
                        Group {
                            visible: scope.page === "printers"; title: "Printers"
                            Row2 { visible: !!win.prn && !win.prn.cups; icon: "print_disabled"; title: "Printing isn't installed"
                                   sub: win.sysMsg || "Adds the printing system; printers on your Wi-Fi then appear by themselves (asks for your password)"
                                   Btn { text: sysP.running ? "Installing…" : "Install"
                                         onClicked: if (!sysP.running) win.sys2(["pkexec", "sh", "-c", "pacman -S --needed --noconfirm cups cups-pdf system-config-printer && systemctl enable --now cups.socket && (systemctl enable --now avahi-daemon 2>/dev/null; true)"]) } }
                            Repeater {
                                model: scope.page === "printers" ? (win.prn?.printers ?? []) : []
                                Row2 {
                                    required property var modelData
                                    icon: modelData.default ? "print_connect" : "print"
                                    title: modelData.name.replace(/_/g, " ") + (modelData.default ? " · default" : "")
                                    sub: modelData.state
                                    Btn { text: "Test page"; onClicked: Quickshell.execDetached(["lp", "-d", parent.parent.modelData.name, "/usr/share/cups/data/testprint"]) }
                                    Btn { visible: !parent.parent.modelData.default; text: "Make default"
                                          onClicked: { Quickshell.execDetached(["lpoptions", "-d", parent.parent.modelData.name]); prnT.restart(); } }
                                }
                            }
                            Timer { id: prnT; interval: 800; onTriggered: prnP.running = true }
                            Row2 { visible: !!win.prn?.cups && !(win.prn?.printers ?? []).length; icon: "search"; title: "No printers found"
                                   sub: "Turn the printer on and connect it to the same Wi-Fi, or plug it in with USB" }
                            Row2 { visible: !!win.prn?.cups; icon: "add"; title: "Add a printer"; sub: "For printers that don't show up by themselves"
                                   Btn { text: "Add…"; onClicked: Quickshell.execDetached(["system-config-printer"]) } }
                        }

                        // ------------------------------------------------ health
                        Group {
                            visible: scope.page === "health" && (SysUpdate.files.length > 0 || SysUpdate.msg !== ""); title: "Settings files left by updates"
                            Repeater {
                                model: scope.page === "health" ? SysUpdate.files : []
                                Column {
                                    id: pn
                                    required property var modelData
                                    readonly property bool open: SysUpdate.shown === modelData.file
                                    width: parent.width
                                    Row2 {
                                        icon: "description"; title: pn.modelData.name
                                        sub: pn.modelData.why ? pn.modelData.why : pn.modelData.same ? "The two are the same" : pn.modelData.mine === null ? "New one from " + Qt.formatDate(new Date(pn.modelData.t * 1000), "d MMM yyyy")
                                             : pn.modelData.mine + " lines only in yours, " + pn.modelData.theirs + " only in the new one"
                                        Btn { text: pn.open ? "Hide" : "Compare"; onClicked: SysUpdate.show(pn.modelData) }
                                        Btn { visible: !pn.modelData.why; enabled: !SysUpdate.busy; text: "Take the new one"; onClicked: SysUpdate.swap("take", pn.modelData) }
                                        Btn { enabled: !SysUpdate.busy; primary: true; text: SysUpdate.busy === pn.modelData.file ? "Waiting…" : "Keep mine"; onClicked: SysUpdate.swap("keep", pn.modelData) }
                                    }
                                    Rectangle {
                                        visible: pn.open; x: 12; width: parent.width - 24; height: visible ? Math.min(300, dfC.implicitHeight + 20) : 0
                                        radius: Theme.r(12); color: Theme.ink(0.08); clip: true
                                        Flickable {
                                            anchors.fill: parent; anchors.margins: 10; contentHeight: dfC.implicitHeight; clip: true; boundsBehavior: Flickable.StopAtBounds
                                            Column { id: dfC; width: parent.width
                                                Repeater { model: pn.open ? SysUpdate.lines : []
                                                    Txt { required property var modelData
                                                          width: dfC.width; elide: Text.ElideRight; font.family: "monospace"; font.pixelSize: 11
                                                          color: modelData.k === "-" ? "#ff6961" : modelData.k === "+" ? "#30d158" : Theme.sub
                                                          text: modelData.k === "@" ? "···" : (modelData.k === "-" ? "yours  " : modelData.k === "+" ? "new    " : "       ") + modelData.text } }
                                                Txt { visible: SysUpdate.linesNote !== ""; text: SysUpdate.linesNote; font.pixelSize: 12; color: Theme.sub } }
                                        }
                                    }
                                }
                            }
                            Txt { x: 12; width: parent.width - 24; wrapMode: Text.WordWrap; topPadding: 6; bottomPadding: 8; font.pixelSize: 12; color: Theme.sub
                                  text: SysUpdate.msg || "Not sure? Keep yours: the computer works with it now. Asks for your password; the one you don't use is kept in /var/backups/daimler" }
                        }
                        Group {
                            visible: scope.page === "health"; title: "Disks"
                            Repeater {
                                model: scope.page === "health" ? (Health.data?.disks ?? []) : []
                                Row2 {
                                    required property var modelData
                                    icon: modelData.warn ? "warning" : "hard_drive"
                                    title: modelData.model + " · " + (modelData.warn ? "needs attention" : "healthy")
                                    sub: modelData.health + "% life left · " + (modelData.errors ? modelData.errors + " read errors · " : "no errors · ")
                                         + modelData.temp + " °C · used " + Math.round(modelData.hours / 24) + " days in total"
                                }
                            }
                            Txt { visible: !Health.data; x: 12; text: "Checking…"; color: Theme.sub; font.pixelSize: 13; height: 36; verticalAlignment: Text.AlignVCenter }
                        }
                        Group {
                            visible: scope.page === "health" && !!Health.data; title: "Battery and temperatures"
                            Row2 { icon: (Health.data?.battery?.health ?? 100) < 60 ? "battery_alert" : "battery_full"
                                   title: Health.data?.battery ? "Battery holds " + Health.data.battery.health + "% of its original charge" : "No battery"
                                   sub: (Health.data?.battery?.health ?? 100) >= 80 ? "Healthy" + (Health.data?.battery?.cycles ? " · " + Health.data.battery.cycles + " charge cycles" : "")
                                        : "Worn: it lasts less than it used to. Keeping it between 20 and 80% slows this down" }
                            Row2 { icon: "device_thermostat"
                                   readonly property var t: Health.data?.temps ?? ({})
                                   title: "Processor " + (t.cpu ?? "–") + " °C" + (t.gpu !== undefined ? " · graphics " + t.gpu + " °C" : "") + (t.nvidia !== undefined ? " · NVIDIA " + t.nvidia + " °C" : "")
                                   sub: (t.cpu ?? 0) >= 90 ? "Hot. Check the vents aren't blocked" : (t.cpu ?? 0) >= 75 ? "Warm: something is working hard" : "Cool" }
                        }
                        Group {
                            visible: scope.page === "health" && !!Health.data
                            title: (Health.data?.crashes ?? []).length ? "Apps that crashed this week" : "Apps that crashed this week · none"
                            Repeater {
                                model: scope.page === "health" ? (Health.data?.crashes ?? []) : []
                                Row2 {
                                    required property var modelData
                                    icon: modelData.day >= 3 ? "warning" : "bug_report"
                                    title: modelData.app + " · " + modelData.count + (modelData.count === 1 ? " time" : " times")
                                    sub: "Last: " + new Date(modelData.last * 1000).toLocaleString(Qt.locale(), "ddd d MMM, HH:mm") + (modelData.day >= 3 ? " · keeps crashing today" : "")
                                }
                            }
                        }

                        Group {
                            visible: scope.page === "health"; title: "Warnings"
                            Row2 { icon: "memory_alt"; title: "Memory almost full"; sub: "Names the app using the most and offers to close it, before everything gets stuck"
                                   Toggle { on: Ui.opt("memWarn"); onToggled: Ui.setOpt("memWarn", !Ui.opt("memWarn")) } }
                            Row2 { icon: "campaign"; title: "News before an update"; sub: "When Arch asks for a step by hand for something you have installed"
                                   Toggle { on: Ui.opt("archNews"); onToggled: Ui.setOpt("archNews", !Ui.opt("archNews")) } }
                            Row2 { icon: "restart_alt"; title: SysUpdate.restart ? "Restart when you can" : "Restart needed"
                                   sub: SysUpdate.restart ? SysUpdate.restart.text : "Only when something really stops working until you restart" + (SysUpdate.looked ? " · not needed now" : "")
                                   Toggle { on: Ui.opt("restartNote"); onToggled: Ui.setOpt("restartNote", !Ui.opt("restartNote")) } }
                            Row2 { icon: "notifications"; title: "Settings files left by updates"; sub: "When an update brings its own version of a file that was changed here"
                                   Toggle { on: Ui.opt("pacnewNote"); onToggled: Ui.setOpt("pacnewNote", !Ui.opt("pacnewNote")) } }
                        }
                        // ------------------------------------------------ backups
                        // ------------------------------------------------ logs
                        Group {
                            visible: scope.page === "dev"; title: "Your projects"
                            Row2 { icon: "code"; title: "Projects in search"
                                   sub: Dev.projects.length + (Dev.projects.length === 1 ? " project" : " projects") + " · type part of a name to open it, “t name” for a terminal there"
                                   Toggle { on: Ui.opt("devProjects") !== false; onToggled: Ui.setOpt("devProjects", Ui.opt("devProjects") === false) } }
                            Row2 { icon: "edit_square"; title: "Open them in"
                                   sub: Dev.editor ? "Always this one" : "Automatic: the one that fits (Godot projects in Godot, C# in Rider…)"
                                   Segments { options: [["", "Automatic"]].concat(Object.keys(Dev.editors).slice(0, 4).map(k => [k, Dev.editors[k]]))
                                              value: Dev.editor; onPicked: (v) => Dev.setEditor(v) } }
                            Repeater {
                                model: scope.page === "dev" ? Dev.roots : []
                                Row2 { required property var modelData
                                       icon: "folder"; title: modelData.replace(Theme.home, "~"); sub: "Daimler looks for projects here (two folders deep)"
                                       Btn { text: "Remove"; onClicked: Dev.delRoot(modelData) } }
                            }
                            Row2 { icon: "create_new_folder"; title: "Somewhere else"; sub: "Projects in a folder Daimler didn't find"
                                   Btn { text: "Add a folder"; onClicked: Dev.addRoot() } }
                        }
                        Group {
                            visible: scope.page === "dev"; title: "Git and GitHub"
                            Row2 { icon: "commit"; title: "Branch in the top bar"
                                   sub: Dev.ctx.branch ? "Now: " + Dev.ctx.name + " · " + Dev.ctx.branch + (Dev.ctx.dirty ? " · " + Dev.ctx.dirty + " changed" : "") : "For the terminal or editor you're in, with a dot when there are changes"
                                   Toggle { on: Dev.gitOn; onToggled: Ui.barToggle("git") } }
                            Row2 { icon: "check_circle"; title: "Pull request checks on the island"
                                   sub: Dev.prsWhy === "nogh" ? "Needs the GitHub command line tool (gh)"
                                      : Dev.prsWhy === "nologin" ? "Sign in once in a terminal: gh auth login"
                                      : Dev.prsOk ? Dev.prs.length + " open · the island says when their checks pass or fail · asks GitHub every 3 minutes"
                                      : "When the checks on your open pull requests pass or fail (through your own gh sign-in)"
                                   Toggle { on: Dev.prsOn; onToggled: Ui.setOpt("devPrs", !Dev.prsOn) } }
                            Row2 { icon: "rate_review"; title: "Reviews waiting for you"
                                   sub: Dev.reviewsOn && Dev.prsOk && Dev.reviews.length ? Dev.reviews.length + " waiting · in Control Center › Dev servers, where “Try it” opens one in its own folder"
                                      : "Pull requests someone asked you to review: on the island and in Control Center, where “Try it” opens one in its own folder"
                                   Toggle { on: Dev.reviewsOn; onToggled: Ui.setOpt("devReviews", !Dev.reviewsOn) } }
                            Row2 { icon: "cloud_upload"; title: "Unpushed work in the power menu"; sub: "Projects with changes that aren't committed, or commits that aren't pushed, before you shut down"
                                   Toggle { on: Ui.opt("devUnpushed") !== false; onToggled: Ui.setOpt("devUnpushed", Ui.opt("devUnpushed") === false) } }
                        }
                        Group {
                            id: timeG
                            property string range: "7"
                            readonly property var list: scope.page === "dev" && Dev.timeOn ? Dev.timesFor(Number(range)) : []
                            readonly property real total: list.reduce((n, p) => n + p.secs, 0)
                            visible: scope.page === "dev"; title: "Time per project"
                            Row2 { icon: "timer"; title: "Count the time in each project and branch"
                                   sub: "While its editor or terminal is in front; stops 3 minutes after you leave. Kept for 60 days, only on this computer"
                                   Toggle { on: Dev.timeOn; onToggled: { if (Dev.timeOn) Dev.saveTimes(); Ui.setOpt("devTime", !Dev.timeOn); } } }
                            Row2 { visible: Dev.timeOn; icon: "calendar_month"; title: timeG.total ? Dev.span(timeG.total) + " in all" : "Nothing counted yet"
                                   Segments { options: [["1", "Today"], ["7", "7 days"], ["30", "30 days"]]; value: timeG.range; onPicked: (v) => timeG.range = v }
                                   Btn { visible: Dev.timesRev >= 0 && Object.keys(Dev.times).length > 0; text: timeG.armed ? "Delete it all?" : "Clear"; danger: timeG.armed
                                         onClicked: { if (!timeG.armed) { timeG.armed = true; return; } timeG.armed = false; Dev.clearTimes(); } } }
                            property bool armed: false
                            Repeater {
                                model: timeG.list.slice(0, 8)
                                Item {
                                    id: tp
                                    required property var modelData
                                    width: parent ? parent.width : 300; height: 58
                                    Txt { id: tpN; x: 12; y: 8; width: parent.width - tpT.width - 34; text: tp.modelData.name }
                                    Txt { id: tpT; anchors.right: parent.right; anchors.rightMargin: 12; y: 8; text: Dev.span(tp.modelData.secs); font.weight: Font.DemiBold }
                                    Txt { x: 12; y: 27; width: parent.width - 24; font.pixelSize: 12; color: Theme.sub
                                          text: tp.modelData.branches.filter(b => b[0]).slice(0, 3).map(b => b[0] + " " + Dev.span(b[1])).join(" · ") }
                                    Rectangle { x: 12; y: 49; width: parent.width - 24; height: 4; radius: 2; color: Theme.ink(0.1)
                                                Rectangle { width: parent.width * tp.modelData.secs / Math.max(1, timeG.list[0]?.secs ?? 1); height: 4; radius: 2; color: Theme.accent } }
                                }
                            }
                        }
                        Group {
                            visible: scope.page === "dev"; title: "Dev servers"
                            Row2 { icon: "dns"; title: "Watch localhost"
                                   sub: Dev.devPorts.length ? Dev.devPorts.map(p => ":" + p.port + " " + p.label).join(" · ") : "What your programs serve on this computer, in Control Center, with Open and Stop"
                                   Toggle { on: Dev.portsOn; onToggled: Ui.setOpt("devPorts", !Dev.portsOn) } }
                            Row2 { visible: Dev.portsOn; icon: "notifications_active"; title: "Tell me when one is ready"; sub: "“localhost:5173 is ready” on the island; click it to open"
                                   Toggle { on: Ui.opt("devPortNote") !== false; onToggled: Ui.setOpt("devPortNote", Ui.opt("devPortNote") === false) } }
                            Row2 { visible: Dev.portsOn; icon: "widgets"; title: "A Control Center button while one runs"; sub: "Opens the list"
                                   Toggle { on: Ui.opt("ccDev") !== false; onToggled: Ui.setOpt("ccDev", Ui.opt("ccDev") === false) } }
                        }
                        Group {
                            visible: scope.page === "dev"; title: "Copying and quick tools"
                            Row2 { icon: "content_paste"; title: "Offer to format or decode what you copy"
                                   sub: "JSON, tokens (JWT), Unix times, base64, encoded links: click the island and the result is copied. Done on this computer; a password manager's copies are skipped"
                                   Toggle { on: Dev.clipOn; onToggled: Ui.setOpt("devClip", !Dev.clipOn) } }
                            Row2 { icon: "bug_report"; title: "Open the line a copied error is about"
                                   sub: "Copy an error, a stack trace or “Player.cs:42”: click the island and your editor opens that line"
                                   Toggle { on: Dev.errOn; onToggled: Ui.setOpt("devErrors", !Dev.errOn) } }
                            Row2 { icon: "search"; title: "In search"
                                   sub: "compare (the last two copies) · uuid · sha256 text · md5 text · base64 text · unbase64 text · urlencode text · ts (now) · ts 1700000000 · jwt token · json text" }
                        }
                        Group {
                            visible: scope.page === "logs"; title: "Send them to someone"
                            Row2 { icon: "folder_zip"; title: "Save all logs"
                                   sub: logSaveP.running ? "Collecting them…"
                                      : win.logSaved?.ok ? "Saved " + win.logSaved.name + " (" + Math.max(1, Math.round(win.logSaved.size / 1024)) + " KB) in Downloads"
                                      : win.logSaved ? "That didn't work" + (win.logSaved.error ? ": " + win.logSaved.error : "")
                                      : "One .zip file in Downloads with every log below and a short summary of this computer"
                                   Btn { visible: !!win.logSaved?.ok; text: "Show in folder"
                                         onClicked: Quickshell.execDetached(["sh", "-c", 'dbus-send --session --dest=org.freedesktop.FileManager1 --type=method_call /org/freedesktop/FileManager1 org.freedesktop.FileManager1.ShowItems array:string:"file://$1" string:"" || xdg-open "$(dirname "$1")"', "sh", win.logSaved.path]) }
                                   Btn { text: logSaveP.running ? "Saving…" : "Save"; primary: !win.logSaved?.ok; onClicked: win.logSave() } }
                            Row2 { icon: "visibility_off"; title: "Hide personal details"
                                   sub: win.logPrivate ? "Your name, the computer's name, Wi-Fi names, addresses and places are blanked out"
                                                       : "Everything as it is. Keys, passwords and calendar links are still blanked out"
                                   Toggle { on: win.logPrivate; onToggled: { win.logPrivate = !win.logPrivate; win.logSaved = null; } } }
                            Row2 { icon: "shield_lock"; title: "Nothing is sent anywhere"
                                   sub: "The file stays on this computer until you share it. Your chats with Atlas are never in it" }
                        }
                        Group {
                            visible: scope.page === "logs" && !win.logSel; title: "Look at one"
                            Repeater {
                                model: win.logList
                                Row2 {
                                    required property var modelData
                                    icon: modelData.icon; title: modelData.name; sub: modelData.sub; clickable: true
                                    onClicked: win.logShow(modelData, "all")
                                    Btn { visible: parent.parent.modelData.filter; text: "Problems"; onClicked: win.logShow(parent.parent.modelData, "problems") }
                                    Btn { text: "View"; onClicked: win.logShow(parent.parent.modelData, "all") }
                                }
                            }
                            Row2 { visible: win.logList.length === 0; icon: "hourglass_empty"; title: "Looking for logs…" }
                        }
                        Group {
                            visible: scope.page === "logs" && !!win.logSel; title: win.logSel ? win.logSel.name : ""
                            Row2 { icon: "arrow_back"; title: win.logMode === "problems" ? "Only lines that look like problems" : "The newest 400 lines"
                                   sub: win.logMsg || "Select text to copy part of it"; clickable: true; onClicked: win.logSel = null
                                   Segments { visible: win.logSel?.filter ?? false; options: [["all", "Everything"], ["problems", "Only problems"]]; value: win.logMode
                                              onPicked: (v) => win.logShow(win.logSel, v) } }
                            Item {
                                width: parent.width; height: 44
                                Row {
                                    x: 12; spacing: 8; anchors.verticalCenter: parent.verticalCenter
                                    Btn { text: "Back"; onClicked: win.logSel = null }
                                    Btn { text: "Refresh"; onClicked: win.logShow(win.logSel, win.logMode) }
                                    Btn { text: "Copy all"; onClicked: { logCopyP.command = ["python3", "-I", win.logsPy, "copy", win.logSel.id, win.logMode]; logCopyP.running = true; } }
                                    Btn { text: "Open in text editor"; onClicked: Quickshell.execDetached(["python3", "-I", win.logsPy, "open", win.logSel.id]) }
                                }
                            }
                            Rectangle {
                                width: parent.width; height: 400; radius: Theme.r(14); color: Theme.ink(Theme.light ? 0.05 : 0.22)
                                Flickable {
                                    id: logScroll
                                    anchors.fill: parent; anchors.margins: 12
                                    contentWidth: width; contentHeight: logEdit.implicitHeight
                                    clip: true; boundsBehavior: Flickable.StopAtBounds
                                    property bool stick: false        // keep the newest lines in view while the text arrives
                                    function toEnd() { stick = true; contentY = Math.max(0, contentHeight - height); }
                                    onContentHeightChanged: if (stick) contentY = Math.max(0, contentHeight - height)
                                    onMovementStarted: stick = false
                                    TextEdit {
                                        id: logEdit
                                        width: logScroll.width
                                        text: win.logText; readOnly: true; selectByMouse: true; wrapMode: TextEdit.WrapAnywhere
                                        textFormat: TextEdit.PlainText
                                        font.family: Theme.mono; font.pixelSize: 11; color: Theme.text
                                        selectionColor: Theme.accent; selectedTextColor: Theme.onAccent
                                    }
                                }
                            }
                        }

                        Group {
                            visible: scope.page === "backups"; title: "Time Machine"
                            Row2 { icon: "history"; title: "Your files, every hour"
                                   sub: !win.tmS ? "Looking…" : win.tmS.home.count + " snapshots of your home folder, back to " + win.tmS.home.oldest
                                        + " · kept " + win.tmS.home.hourly + " hours, " + win.tmS.home.daily + " days, " + win.tmS.home.weekly + " weeks"
                                   Btn { text: "Deleted files"; onClicked: { Ui.settings = false; Ui.versionsOf = Theme.home + "/Downloads"; } }
                                   Btn { text: "Browse home"; onClicked: { Ui.settings = false; Ui.versionsOf = Theme.home; } } }
                            Row2 { icon: "ads_click"; title: "Earlier versions of any file"
                                   sub: "Right-click it in Dolphin › Earlier versions, or press Earlier versions in Quick Look (Space on a file)" }
                        }
                        Group {
                            visible: scope.page === "backups"; title: "System updates"
                            Row2 { icon: "system_update_alt"
                                   title: !win.upd ? "Looking…" : win.upd.none ? "No update to undo" : "Last update · " + win.upd.when
                                   sub: win.updMsg || (!win.upd || win.upd.none ? "" :
                                        win.upd.upgraded.slice(0, 6).map(p => p.name + " " + p.old.replace(/-\d+$/, "") + " → " + p.new.replace(/-\d+$/, "")).join(", ")
                                        + (win.upd.upgraded.length > 6 ? " and " + (win.upd.upgraded.length - 6) + " more" : "")
                                        + (win.upd.missing.length ? " · " + win.upd.missing.length + " can't go back (old version no longer saved)" : "")
                                        + (win.upd.core.length ? " · includes system parts (" + win.upd.core.join(", ") + "): restart after undoing" : ""))
                                   Btn { visible: !!win.upd && !win.upd.none && win.upd.files.length > 0 && !undoP.running
                                         text: win.updArmed ? "Undo it — sure?" : "Undo update"; danger: win.updArmed
                                         onClicked: {
                                             if (!win.updArmed) { win.updArmed = true; return; }
                                             undoP.command = ["pkexec", Quickshell.shellDir + "/scripts/tm-root.sh", "undo", ...win.upd.files]; undoP.running = true;
                                         } } }
                            Row2 { icon: "restart_alt"; title: "If the laptop won't start after an update"
                                   sub: "In the boot menu, pick “Snapshots” and start the one from before the update. Every update saves one (" + (win.tmS?.root.count ?? "…") + " kept)" }
                        }
                        Group {
                            visible: scope.page === "backups"; title: "Your desktop"
                            Row2 { icon: "settings_backup_restore"; title: "Back up the desktop"
                                   sub: "Daimler, its settings, Hyprland's settings and Atlas. Restoring saves the current state first, so it can be undone too."
                                   Btn { text: bkSaveP.running ? "Saving…" : "Back up now"; onClicked: if (!bkSaveP.running) bkSaveP.running = true } }
                        }
                        Group {
                            visible: scope.page === "backups"; title: win.backups.length + " saved · the newest 20 are kept"
                            Repeater {
                                model: scope.page === "backups" ? win.backups : []
                                Row2 {
                                    required property var modelData
                                    required property int index
                                    icon: index === 0 ? "history" : "schedule"
                                    title: modelData.note.charAt(0).toUpperCase() + modelData.note.slice(1)
                                    sub: modelData.date + " · " + modelData.size
                                    Btn {
                                        text: win.bkArmed === parent.parent.modelData.file ? "Restore — sure?" : "Restore"
                                        danger: win.bkArmed === parent.parent.modelData.file
                                        onClicked: {
                                            const f = parent.parent.modelData.file;
                                            if (win.bkArmed !== f) { win.bkArmed = f; return; }
                                            Quickshell.execDetached(["setsid", Theme.home + "/.local/bin/desktop-snapshot", "restore", f]);
                                        }
                                    }
                                }
                            }
                        }

                        // ------------------------------------------------ about
                        Group {
                            visible: scope.page === "about"
                            Row2 { icon: "laptop"; title: win.about.model || "This computer"; sub: win.about.host ?? "" }
                            Row2 { icon: "deployed_code"; title: win.about.os ?? ""; sub: "Linux " + (win.about.kernel ?? "") + " · Hyprland " + (win.about.hyprland ?? "") }
                            Row2 { icon: "memory"; title: win.about.cpu ?? ""; sub: (win.about.gpus ?? []).join(" · ") }
                            Row2 { icon: "memory_alt"; title: win.gb(win.about.memory ?? 0) + " memory"; sub: "Storage: " + win.gb(win.about.disk?.[1] ?? 0) + " (" + win.gb((win.about.disk?.[1] ?? 0) - (win.about.disk?.[0] ?? 0)) + " free)" }
                            Row2 { icon: "auto_awesome"; title: "Daimler desktop"; sub: "Version " + (win.about.daimler ?? "") + " · up " + Math.floor((win.about.uptime ?? 0) / 3600) + " h " + Math.floor((win.about.uptime ?? 0) % 3600 / 60) + " min"
                                   Btn { text: "What's new"; onClicked: { Ui.settings = false; Ui.open("whatsnew"); } } }
                        }
                        Group {
                            visible: scope.page === "about"; title: "Updates"
                            Row2 { icon: Updates.daimler.newer ? "update" : "verified"
                                   title: Updates.daimler.newer ? "Daimler " + Updates.daimler.latest + " is available" : Updates.daimler.latest ? "You have the newest version" : "Daimler updates"
                                   sub: Updates.updating || (Updates.daimler.newer ? "Update whenever you like: your settings stay, and if it doesn't start, this version comes back"
                                        : Updates.daimler.checked ? "Checked " + Qt.formatDateTime(new Date(Updates.daimler.checked), "ddd d MMM, " + Ui.timeFmt) : "Not checked yet")
                                   Btn { visible: !!Updates.daimler.newer; text: "What's new"; onClicked: Qt.openUrlExternally(Updates.daimler.url) }
                                   Btn { visible: !!Updates.daimler.newer; text: Updates.daimlerBusy ? "Updating…" : "Update"; primary: true; onClicked: Updates.updateDaimler() }
                                   Btn { visible: !Updates.daimler.newer && !Updates.daimlerBusy; text: "Check now"; onClicked: Updates.checkDaimler(true) } }
                            Txt { visible: !!Updates.daimler.newer && !!Updates.daimler.notes; x: 46; width: parent.width - 62; wrapMode: Text.WordWrap
                                  font.pixelSize: 12; color: Theme.sub; lineHeight: 1.25; maximumLineCount: 8; elide: Text.ElideRight
                                  text: (Updates.daimler.notes ?? "").replace(/[`*#]/g, "") }
                            Row2 { icon: "notifications"; title: "Tell me about new versions"; sub: "Once a day Daimler asks GitHub for the newest version. It never updates by itself"
                                   Toggle { on: Ui.updateCheck; onToggled: Ui.updateCheck = !Ui.updateCheck } }
                        }
                    }
                }
            }

            Rectangle {   // outside the pages, so it stays still when they slide in
                id: closeBtn
                anchors { right: parent.right; rightMargin: 28; top: parent.top; topMargin: 33 }
                width: 34; height: 34; radius: Theme.r(17); color: closeM.containsMouse ? Theme.tileHover : Theme.tile
                Sym { anchors.centerIn: parent; icon: "close"; size: 17 }
                MouseArea { id: closeM; anchors.fill: parent; hoverEnabled: true; onClicked: Ui.settings = false }
            }
        }
    }
}
