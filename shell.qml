//@ pragma UseQApplication
//@ pragma Env QS_NO_RELOAD_POPUP=1
//@ pragma Env QT_QUICK_CONTROLS_STYLE=Basic

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import qs
import qs.services
import qs.modules

// Daimler: island + dock desktop for Hyprland. Undo a bad change: `desktop-restore` (snapshots)
// (or, from a text console, `desktop-restore`).
ShellRoot {
    id: root

    Wallpaper {}
    TopBar {}
    Dock {}
    ControlCenter {}
    Launcher {}
    Overview {}
    Picker {}
    Session {}
    Polkit {}
    Cheatsheet {}
    WhatsNew {}
    QrView {}
    Compare {}
    RedactView {}
    TrimView {}
    Toasts {}
    OverGame {}
    Lock {}
    Settings {}
    Store {}
    QuickLook {}
    TimeMachine {}

    // services that work on their own (nothing on screen asks them first): start them now
    readonly property bool _recall: !Recall.frozen
    readonly property var _always: [CleanMic.on, LowBatt.at, TextIndex.on, TimeZone.on, Heat.on, Finger.ready, OpenWith.py, Tether.plugged, Dev.py, Browsers.on, Retype.busy, Portal.on, Usb.on, Where.on, MemWatch.on, Trash.on, SysUpdate.on, Trim.on, BtBattery.on, NetUse.on, Later.on, Charger.on]
    // helpers an earlier run left behind (scripts/reap.py): cleared once at start
    Component.onCompleted: if (!Theme.test) {
        Quickshell.execDetached(["python3", "-I", Quickshell.shellDir + "/scripts/reap.py"]);
        // what Daimler remembers (clipboard pictures, the search index, notifications) is only for you to read
        Quickshell.execDetached(["sh", "-c", 'c="${XDG_CACHE_HOME:-$HOME/.cache}" s="${XDG_STATE_HOME:-$HOME/.local/state}" f="${XDG_CONFIG_HOME:-$HOME/.config}"; '
                                 + 'for d in "$c/daimler" "$s/daimler" "$s/quickshell" "$f/daimler" "$HOME/.cache/daimler" "$HOME/.local/state/quickshell"; do [ -d "$d" ] && [ ! -L "$d" ] && chmod go-rwx "$d"; done']);
        Quickshell.execDetached(["python3", "-I", Quickshell.shellDir + "/scripts/theme.py", "init"]);   // first start: colours from your wallpaper
    }

    // ---------------------------------------------------------------- helpers
    function sh(cmd) { Quickshell.execDetached(["bash", "-c", cmd]); }
    function say(summary, body) { Notifs.popup({ app: "Daimler", summary: summary, body: body || "", icon: "preferences-desktop", time: Date.now() }); }
    readonly property string scripts: Quickshell.shellDir + "/scripts"

    // ---------------------------------------------------------------- your shortcuts
    // The keybinds in hypr/keys.lua call these by name: hl.dsp.global("daimler:<name>").
    component Key: GlobalShortcut { appid: "daimler"; onPressed: action(); property var action: () => {} }

    // tap Super = search; Super+key is interrupted by hypr/keys.lua (searchTapCancel), a long hold here
    property bool releaseMightTrigger: true
    property real superPressedAt: 0
    GlobalShortcut { appid: "daimler"; name: "searchTap"
        onPressed: { root.releaseMightTrigger = true; root.superPressedAt = Date.now(); }
        onReleased: { if (root.releaseMightTrigger && Date.now() - root.superPressedAt < 600) Ui.open("search");
                      root.releaseMightTrigger = true; } }
    Key { name: "searchTapCancel"; action: () => root.releaseMightTrigger = false }
    Key { name: "search"; action: () => Ui.open("search") }
    Key { name: "workspaceNumbers" }   // holding Super: the bar shows workspace numbers

    Key { name: "overview"; action: () => { if (!Gesture.recent()) Ui.open("overview"); } }   // also Hyprland's 4-finger up/down; the panels' own gestures win
    Key { name: "clipboard"; action: () => Ui.open("clipboard") }
    Key { name: "emoji"; action: () => Ui.open("emoji") }
    Key { name: "controlCenter"; action: () => Ui.open("cc") }
    Key { name: "music"; action: () => Ui.mediaBig = !Ui.mediaBig }
    Key { name: "power"; action: () => Ui.open("session") }
    Key { name: "topBar"; action: () => Ui.barHidden = !Ui.barHidden }
    Key { name: "shortcuts"; action: () => Ui.open("keys") }
    Key { name: "lightDark"; action: () => Theme.setLight(!Theme.light) }

    // locking: hypridle sends "lock" (idle, lid, before sleep) and "lockFocus" (after waking)
    Key { name: "lock"; action: () => Ui.locked = true }
    Key { name: "lockFocus"; action: () => Ui.refocusLock() }

    // tools
    Key { name: "screenshotRegion"; action: () => root.sh("pidof slurp || hyprshot --freeze --clipboard-only --mode region --silent") }
    Key { name: "longScreenshot"; action: () => LongShot.toggle() }
    Key { name: "voiceType"; action: () => Dictate.toggle() }
    Key { name: "reopenClosed"; action: () => Closed.reopen() }
    Key { name: "retype"; action: () => Retype.go() }
    Key { name: "scanQr"; action: () => { if (Ui.opt("qrScan")) Qr.scan(); } }
    Key { name: "searchScreen"; action: () => root.sh(`pidof slurp || ${root.scripts}/lens.sh`) }
    Key { name: "copyText"; action: () => root.sh(`pidof slurp || { umask 077; f="$(mktemp --suffix=.png)"; grim -g "$(slurp)" "$f" && tesseract "$f" stdout -l $(tesseract --list-langs | awk 'NR>1{print $1}' | paste -sd+) | wl-copy && notify-send -a Daimler -- "Text copied" "$(wl-paste | head -c 200)"; rm -f "$f"; }`) }
    Key { name: "translateScreen"; action: () => root.sh(`pidof slurp || { umask 077; f="$(mktemp --suffix=.png)"; grim -g "$(slurp)" "$f" && t=$(tesseract "$f" stdout -l $(tesseract --list-langs | awk 'NR>1{print $1}' | paste -sd+)) && r=$(trans -b :en -- "$t") && printf %s "$r" | wl-copy && notify-send -a Daimler -- "Translated (copied)" "$r"; rm -f "$f"; }`) }
    Key { name: "recordRegion"; action: () => root.sh(`${root.scripts}/record.sh`) }
    Key { name: "wallpaperPick"; action: () => root.sh(`python3 -I ${root.scripts}/theme.py pick`) }
    Key { name: "wallpaperRandom"; action: () => root.sh(`python3 -I ${root.scripts}/theme.py random`) }

    // ---------------------------------------------------------------- commands from scripts
    IpcHandler { target: "brightness"
        function increment(): void { Bright.step(0.05); }
        function decrement(): void { Bright.step(-0.05); } }
    IpcHandler { target: "cliphistService"; function update(): void {} }
    IpcHandler { target: "lock"
        function activate(): void { Ui.locked = true; }
        function focus(): void { Ui.refocusLock(); } }
    IpcHandler { target: "daimler"
        function toggle(which: string): void { Ui.open(which); }
        function closeAll(): void { Ui.closeAll(); }
        function editWidgets(): void { Ui.closeAll(); Ui.deskEdit = true; }
        function longScreenshot(): void { LongShot.toggle(); }
        function state(): string { return JSON.stringify({ cc: Ui.cc, search: Ui.search, overview: Ui.overview, picker: Ui.picker, session: Ui.session }); } }

    // what Atlas (and scripts) can change: the Control Center switches, plus panels and actions
    //   qs -c daimler ipc call desktop set dark on|off|toggle     (dark, dnd, night, awake, dockautohide)
    //   qs -c daimler ipc call desktop open library|cc|overview|keys|clipboard|emoji|power|wifi|bluetooth|sound|look
    //   qs -c daimler ipc call desktop run screenshot|record|lock
    IpcHandler { target: "desktop"
        function status(): string {
            return JSON.stringify({ dark: !Theme.light, dnd: Ui.dnd, night: Sys.night, awake: Sys.awake,
                                    dockautohide: Ui.dockAutoHide, recording: Sys.recording, wifi: Sys.wifi,
                                    ssid: Sys.ssid, powerProfile: Sys.profile, battery: Math.round(Sys.battery * 100),
                                    charging: Sys.charging, volume: Math.round(Audio.volume * 100), muted: Audio.muted });
        }
        function set(name: string, value: string): string {
            // focus modes: set work|sleep on|off (dnd stays the plain one)
            if (name === "work" || name === "sleep") {
                const on = value === "toggle" ? Ui.focus !== name : value === "on" || value === "true" || value === "1";
                Ui.setFocus(on ? name : "");
                return name + (on ? " on" : " off");
            }
            const cur = { dark: !Theme.light, dnd: Ui.dnd, night: Sys.night, awake: Sys.awake, dockautohide: Ui.dockAutoHide }[name];
            if (cur === undefined) return "unknown setting " + name + " (dark, dnd, night, awake, dockautohide)";
            const want = value === "toggle" ? !cur : value === "on" || value === "true" || value === "1";
            if (want !== cur) {
                if (name === "dark") Theme.setLight(!want);
                else if (name === "dnd") Ui.setFocus(want ? "dnd" : "");
                else if (name === "night") Sys.toggleNight();
                else if (name === "awake") Sys.awake = want;
                else Ui.setDockAutoHide(want);
            }
            return name + " " + (want ? "on" : "off");
        }
        function open(what: string): string {
            const pages = { wifi: "wifi", bluetooth: "bt", sound: "sound", look: "look" };
            if (what === "chat" || what === "atlas") { if (!Ui.cc) Ui.open("cc"); Ui.atlasChat = true; return "shown"; }
            if (pages[what]) { if (!Ui.cc) Ui.open("cc"); Ui.ccPage = pages[what]; return "shown"; }
            const map = { library: "search", search: "search", cc: "cc", overview: "overview", keys: "keys",
                          clipboard: "clipboard", emoji: "emoji", power: "session" };
            if (!map[what]) return "unknown panel " + what;
            if (!(map[what] === "search" ? Ui.search : map[what] === "cc" ? Ui.cc : map[what] === "overview" ? Ui.overview
                  : map[what] === "session" ? Ui.session : Ui.picker === map[what])) Ui.open(map[what]);
            return "shown";
        }
        function run(action: string): string {
            if (action === "screenshot") Sys.screenshot();
            else if (action === "record") Sys.toggleRecording();
            else if (action === "lock") Ui.locked = true;
            else return "unknown action " + action;
            return "ok";
        }
    }
}
