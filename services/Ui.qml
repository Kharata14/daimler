pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import qs

// Which panel is open (opening one closes the others, so they never pile up), plus the few
// settings you can change from Control Center, saved between sessions.
Singleton {
    id: root
    property bool cc: false          // Control Center
    property bool search: false
    property bool overview: false
    property string picker: ""       // "", "clipboard" or "emoji"
    property bool session: false
    property bool locked: false
    property int keysHeld: 0         // how many of Daimler's panels have the keyboard (components/HoldsKeys.qml)
    property bool barHidden: false
    property bool dnd: false
    property bool mediaBig: false
    property string ccPage: ""      // ask Control Center to open on a page (wifi, bt, sound, look)
    property bool atlasChat: false   // the Atlas widget, grown into the full conversation
    property bool settings: false    // the Daimler Settings window
    property string settingsPage: "" // ask it to open on a page
    property bool store: false       // the Daimler Store window
    property bool deskEdit: false    // desktop widgets: moving, adding, removing (right-click the desktop)
    property bool shelf: false       // the island, opened into the shelf
    property string shelfScreen: ""  // which screen's island it opened on ("" = the focused one)
    property string quickLook: ""    // a file shown in Quick Look
    property string versionsOf: ""   // Time Machine: earlier versions of this file / folder
    property string dockOn: "all"    // which screens get the dock: all, or one screen's name
    property bool gameAuto: true     // game mode by itself when a game goes fullscreen
    property bool shelfDownloads: true
    property string cursor: "Adwaita"    // the pointer, the same in every app (Settings › Appearance)
    property int cursorSize: 24
    property bool clock24: true          // Settings › Date & time
    readonly property string timeFmt: clock24 ? "HH:mm" : "h:mm AP"
    // the clocks themselves (island, top bar): with seconds if you like (Settings › Top bar)
    readonly property string clockFmt: (clock24 ? "HH:mm" : "h:mm") + (opt("clockSeconds") ? ":ss" : "") + (clock24 ? "" : " AP")
    // the status pill's items, in your order (Settings › Top bar); ones added in later versions join at the end, off
    readonly property var barKnown: ["tray", "git", "weather", "keyboard", "vpn", "volume", "wifi", "bt", "dnd", "battery", "clock"]
    readonly property var barNewOn: ["git"]      // added later, but on (only shows in a git project)
    readonly property var barList: {
        const mine = (opt("barItems") || []).filter(x => x && barKnown.includes(x.id));
        const seen = mine.map(x => x.id);
        const extra = barKnown.filter(id => !seen.includes(id)).map(id => ({ id: id, on: !["weather", "keyboard", "volume", "clock"].includes(id) }));
        return mine.length ? mine.concat(extra.map(x => ({ id: x.id, on: barNewOn.includes(x.id) }))) : extra;
    }
    function barMove(id, by) {
        const l = barList.slice(); const i = l.findIndex(x => x.id === id); const j = i + by;
        if (i < 0 || j < 0 || j >= l.length) return;
        [l[i], l[j]] = [l[j], l[i]]; setOpt("barItems", l);
    }
    function barToggle(id) { setOpt("barItems", barList.map(x => x.id === id ? { id: x.id, on: !x.on } : x)); }
    property var notifRules: ({})        // Settings › Notifications: app -> "show" | "quiet" | "off"
    property var notifApps: []           // apps that have sent notifications (for that list)
    function noteSeen(app) { if (app && !root.notifApps.includes(app)) { root.notifApps = [...root.notifApps, app].slice(-60); root.save(); } }
    function setNotifRule(app, rule) { const r = Object.assign({}, root.notifRules); r[app] = rule; root.notifRules = r; root.save(); }
    // Phase 3: memory and focus
    property string sessionRestore: "ask"  // at login: "ask" | "always" | "never" (services/Recall.qml)
    property bool layoutPerApp: true     // each app keeps its keyboard language
    property var appLayouts: ({})        // class -> layout index
    property bool notifHistory: true     // notifications stay after a restart (Control Center)
    // focus: "" | "dnd" | "work" | "sleep". Any focus holds pop-ups (Ui.dnd); each lets its own apps through
    property string focus: ""
    property var focusAllow: ({ work: [], sleep: [] })
    property var sleepAuto: ({ on: false, from: 23, to: 7 })
    property bool _focusAuto: false
    function setFocus(m) {
        root.focus = m; root._settingDnd = true; root.dnd = m !== ""; root._settingDnd = false;
        if (m === "sleep" && !Sys.night) Sys.toggleNight();
        root.save();
    }
    property bool _settingDnd: false
    onDndChanged: { if (!_settingDnd && !dnd && focus !== "") focus = ""; save(); }
    function setFocusAllow(m, app, on) {
        const a = Object.assign({}, root.focusAllow), l = (a[m] ?? []).filter(x => x !== app);
        if (on) l.push(app);
        a[m] = l; root.focusAllow = a; root.save();
    }
    function allowedNow(app) { return root.focus !== "" && root.focus !== "dnd" && (root.focusAllow[root.focus] ?? []).includes(app); }
    Timer {   // Sleep by itself at night (Settings › Notifications)
        running: root.sleepAuto.on && !Theme.test; repeat: true; interval: 60000; triggeredOnStart: true
        onTriggered: {
            const h = new Date().getHours(), f = root.sleepAuto.from, t = root.sleepAuto.to;
            const inside = f > t ? (h >= f || h < t) : (h >= f && h < t);
            if (inside && root.focus === "" && !root._focusAuto) { root._focusAuto = true; root.setFocus("sleep"); }
            else if (!inside && root._focusAuto) { root._focusAuto = false; if (root.focus === "sleep") root.setFocus(""); }
        }
    }
    property bool reduceMotion: false    // Settings › Accessibility: no sliding / bouncing
    property real textScale: 1.0         // Settings › Accessibility: text size in apps
    // the same pointer and icon set in every app (colours come from the wallpaper colour generator)
    function syncApps() {
        if (Theme.test || !loaded) return;
        Quickshell.execDetached(["sh", Quickshell.shellDir + "/scripts/appearance.sh", "sync", root.cursor, String(root.cursorSize), Theme.light ? "light" : "dark"]);
    }
    function setCursor(name, size) { root.cursor = name; root.cursorSize = size ?? root.cursorSize; root.save(); root.syncApps(); }
    Connections { target: Theme; function onLightChanged() { root.syncApps(); } }   // finished downloads land on the island's shelf
    property bool phoneShots: true   // new phone screenshots come to the island
    property bool calIsland: true    // calendar events on the island (Settings › Calendar)
    property bool updateCheck: true  // look for a new Daimler version once a day (never installs by itself)
    property bool lyrics: true       // the song's words on the island while music plays
    property string shelfTab: "shelf"   // the shelf's pages: shelf | phone
    property bool islandDrag: false    // dragging something out of the island right now
    property bool islandTyping: false   // the island takes the keyboard (replying to a phone message)
    function openSettings(page) { closeAll(); root.settingsPage = page || ""; root.settings = true; }   // "settings" alone is the FileView below
    property bool timerBig: false    // the island's timer, expanded
    property bool dockAutoHide: true // the dock slides away; push the pointer to the bottom edge to bring it back
    signal refocusLock()
    // install an app through the Store's queue (the island shows it), then open a file with it
    signal installApp(string src, string name, string label, string thenOpen)
    // nobody has touched the keyboard or pointer for 30 s: looping decorations (the orb's breath,
    // the music bars) hold still until the next touch, so an idle desktop stops redrawing itself
    readonly property bool still: idle.isIdle
    // how many Springs are moving right now; liquid glass only re-measures itself while something moves
    property int moving: 0
    IdleMonitor { id: idle; timeout: 30; respectInhibitors: false }
    readonly property bool anyPanel: cc || search || overview || picker !== "" || session

    function closeAll() { deskEdit = false; shelf = false; cc = false; search = false; overview = false; picker = ""; session = false; mediaBig = false; timerBig = false; }
    function open(which) {
        const was = which === "cc" ? cc : which === "search" ? search : which === "overview" ? overview
                  : which === "session" ? session : picker === which;
        closeAll();
        if (was) return;                                  // pressing the same key again closes it
        if (which === "cc") cc = true;
        else if (which === "search") search = true;
        else if (which === "overview") overview = true;
        else if (which === "session") session = true;
        else picker = which;
    }

    function save() { if (loaded) settings.setText(JSON.stringify({ dockAutoHide: root.dockAutoHide, dnd: root.dnd, dockOn: root.dockOn, gameAuto: root.gameAuto, phoneShots: root.phoneShots, calIsland: root.calIsland, updateCheck: root.updateCheck, lyrics: root.lyrics, shelfDownloads: root.shelfDownloads, cursor: root.cursor, cursorSize: root.cursorSize, clock24: root.clock24, notifRules: root.notifRules, notifApps: root.notifApps, reduceMotion: root.reduceMotion, textScale: root.textScale, sessionRestore: root.sessionRestore, layoutPerApp: root.layoutPerApp, appLayouts: root.appLayouts, notifHistory: root.notifHistory, focus: root.focus, focusAllow: root.focusAllow, sleepAuto: root.sleepAuto, opts: root.opts })); }
    function setDockAutoHide(v) { root.dockAutoHide = v; save(); }
    onDockOnChanged: save()
    onGameAutoChanged: save()
    onPhoneShotsChanged: save()
    onCalIslandChanged: save()
    onUpdateCheckChanged: save()
    onLyricsChanged: save()
    // newer on/off switches and choices, all in one map (Settings): Ui.opt("name"), Ui.setOpt("name", v)
    readonly property var optDefaults: ({
        deskWidgets: [],
        textIndex: true,             // search inside documents and screenshots (services/TextIndex.qml)
        tzAuto: false,               // the time zone follows where you are (services/TimeZone.qml)
        heatWarn: true,
        devPorts: true, devPortNote: true, devPrs: true, devClip: true, devProjects: true, devErrors: true, devReviews: true, devUnpushed: true, devTime: true, browserProfiles: true,   // Settings › Developer
        retype: true, portalAsk: true, usbIsland: true, whereWas: true, whereHours: 3, spaceWarn: true,   // Keyboard, Island, Storage
        btLow: true, netWarn: true, chargerWarn: true,  // Island, Internet use, Battery & power
        memWarn: true, trashUndo: true, recTrim: true, archNews: true, restartNote: true, pacnewNote: true,   // Health, Island
        earMax: 70,                  // headphones start at this volume at most, % (0: no limit; services/Audio.qml)
        tetherPrefer: "usb",         // phone over USB and Wi-Fi both there: which one the internet uses
        tetherFallback: true,        // the cable keeps stalling: move to Wi-Fi until it's plugged in again
        notifWhere: "island",        // where pop-ups show: island | right (top right) | bottomRight
        notifTime: "normal",         // how long: short | normal | long | stay (until you close it)
        notifSize: "normal",         // compact | normal | large
        notifText: true,             // show what the message says (off: only who it's from and the title)
        lockPic: "",                 // the lock screen's own picture ("" = the wallpaper)
        lockBlur: true,
        lockWeather: true, lockEvent: true, lockMusic: true, lockNotifs: true,
        wsWalls: ({}),               // a picture for some workspaces {"2": "/path"} (Appearance)
        liveOnBattery: false,        // live wallpapers also play on battery (modules/Wallpaper.qml)
        lockMute: true,              // microphones muted while the screen is locked (modules/Lock.qml)
        lowBattAction: "save",       // battery almost empty: save (hibernate, else sleep) | sleep | off (services/LowBatt.qml)
        lowBattAt: 3,
        cleanMic: false,
        fingerLock: true,            // the lock screen also takes a finger, once one is added (services/Finger.qml)             // noise filter on the microphone (services/CleanMic.qml)             // desktop widgets [{ k, x, y, scr, text }] (modules/DesktopWidgets.qml)
        actDownloads: true, actSteam: true, actApps: true, actCommands: true, actCopies: true, actStore: true,   // live progress on the island
        weatherIsland: true, weatherRain: true, weatherRainLead: 15, weatherUnit: "auto", weatherPlace: "",      // weather
        privacyDots: true, privacyScreen: true, privacyAlert: false,                                              // camera / mic / screen
        layoutsSearch: true,                                                                                       // layouts
        morningCard: true, updatesRemind: true, healthIsland: true,                                                // notes on the island
        sugSaver: true, sugBalanced: true, sugResume: true, sugNight: true,                                        // suggestions on the island
        gestures: true,                                                                                            // 4-finger touchpad swipes
        lowHzOnBattery: true, shareDnd: true, clearPasswords: true, clearAfter: 30,                                // automatic things (services/Auto.qml)
        dictate: true, dictateLang: "auto", dictateTidy: true, dictateSpace: true,                                 // voice typing
        qrScan: true, reopenClosed: true, breaks: false, breakEvery: 50,                                           // QR, reopen, eye breaks
        screenProfiles: true, screens: ({}), awakeBusy: true, barItems: [], barBattPct: true, barDots: true, barApp: true,
        clockSeconds: false, clockDate: false, islandClock: true,                                                    // screens you plug in, staying awake while busy
        ccVpn: true, ccQr: true, ccDictate: true, ccScan: true, vpnBar: true                                       // Control Center buttons, VPN lock
    })
    property var opts: ({})
    function opt(k) { return root.opts[k] ?? root.optDefaults[k]; }
    function setOpt(k, v) { const o = Object.assign({}, root.opts); o[k] = v; root.opts = o; save(); }
    property bool loaded: false
    FileView {
        id: settings
        path: Quickshell.env("HOME") + "/.local/state/quickshell/daimler-settings.json"
        onLoaded: { try { const s = JSON.parse(text()); root.dockAutoHide = s.dockAutoHide ?? true; root.dnd = s.dnd ?? false;
                                     root.dockOn = s.dockOn ?? "all"; root.gameAuto = s.gameAuto ?? true; root.phoneShots = s.phoneShots ?? true; root.calIsland = s.calIsland ?? true; root.updateCheck = s.updateCheck ?? true; root.lyrics = s.lyrics ?? true; root.shelfDownloads = s.shelfDownloads ?? true; root.cursor = s.cursor ?? "Adwaita"; root.cursorSize = s.cursorSize ?? 24; root.clock24 = s.clock24 ?? true; root.notifRules = s.notifRules ?? ({}); root.notifApps = s.notifApps ?? []; root.reduceMotion = s.reduceMotion ?? false; root.textScale = s.textScale ?? 1.0; root.sessionRestore = s.sessionRestore ?? "ask"; root.layoutPerApp = s.layoutPerApp ?? true; root.appLayouts = s.appLayouts ?? ({}); root.notifHistory = s.notifHistory ?? true; root.focusAllow = s.focusAllow ?? ({ work: [], sleep: [] }); root.sleepAuto = s.sleepAuto ?? ({ on: false, from: 23, to: 7 }); root.opts = s.opts ?? ({}); root._settingDnd = true; root.focus = s.focus ?? ""; root._settingDnd = false; } catch (e) {} root.loaded = true; root.syncApps(); }
        onLoadFailed: root.loaded = true
    }
}
