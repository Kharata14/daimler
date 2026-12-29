import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Widgets
import Quickshell.Hyprland
import Quickshell.Services.UPower
import QtQuick.Shapes
import qs
import qs.services
import qs.components

// The island: one black shape that springs between states.
//   Atlas (what you say, live; what he does; what he answers) > timer ringing > notification >
//   volume/brightness, keyboard layout, charger, Bluetooth > big player / big timer > recording >
//   timer > music > hover > clock.
// Size springs k 210 / c 22 (the design's); content fades out, then the new content springs in.
Rectangle {

    component DTxt: Txt { color: "#ffffff" }   // the island / lock screen stay dark in light mode too
    component DSym: Sym { color: "#ffffff" }
    id: root
    property var screenWin
    readonly property bool focusedScreen: Hyprland.focusedMonitor?.name === screenWin?.screen?.name

    // ------------------------------------------------------------------ state
    property string flash: ""            // osd | note | layout | charge | bt  (short-lived)
    property var note: null
    property var queue: []
    property string osdIcon: "volume_up"
    property real osdValue: 0
    property int osdPct: 0
    property bool osdFresh: false
    property string flashIcon: ""
    property string flashTitle: ""
    property string flashSub: ""
    property real flashLevel: -1         // battery level for charge / bt, -1 = none
    property bool flashOk: true          // done: finished fine (green) or failed (red)
    property string flashPath: ""        // done: a file to show when the island is clicked
    property var flashAct: null          // info: what clicking it does
    // the shelf: open on this screen's island, or something being dragged over it
    property bool dropHover: false
    property var pnote: null             // pnote: a phone notification / call just in
    property var replyNote: null         // replying to this phone message (the island takes the keyboard)
    onReplyNoteChanged: Ui.islandTyping = replyNote !== null && focusedScreen
    onShelfOpenChanged: if (!shelfOpen && flash !== "pnote") replyNote = null
    readonly property bool phoneTab: Ui.shelfTab === "phone" && Phone.paired
    property string snapPath: ""         // snap: the picture just taken / copied
    property string snapKind: ""
    // hovering a moment longer than a glance opens the hover card (weather, battery, phone, focus)
    property bool peekReady: false
    Timer { id: peekT; interval: 650; onTriggered: root.peekReady = true }
    Connections { target: hov; function onHoveredChanged() { if (hov.hovered) peekT.restart(); else { peekT.stop(); root.peekReady = false; } } }
    onPeekReadyChanged: if (peekReady) { Weather.refresh(); Phone.refresh(); }
    readonly property bool shelfOpen: Ui.shelf && (Ui.shelfScreen === "" ? focusedScreen : Ui.shelfScreen === screenWin?.screen?.name)

    readonly property bool atlasOn: Atlas.mode !== ""
    readonly property string st: replyNote && flash === "pnote" ? "pnote"      // typing a reply: nothing pushes it away
        : replyNote && shelfOpen && phoneTab ? "phone"
        : atlasOn ? "atlas"
        : Countdown.ringing ? "ring"
        : dropHover ? (shelfOpen && phoneTab ? "phone" : "shelf")
        : flash !== "" ? flash
        : shelfOpen ? (phoneTab ? "phone" : Ui.shelfTab === "clip" ? "clips" : "shelf")
        : Suggest.current ? "tip"
        : Ui.mediaBig && Media.has ? "big"
        : Ui.timerBig && Countdown.active ? "tbig"
        // adaptive: rest the pointer on the island whatever it shows (music, lyrics, a timer, a
        // download…) and it opens into the card with that thing's controls and everything else
        : hov.hovered && peekReady ? "peek"
        : Sys.recording ? "rec"
        : Countdown.active ? "timer"
        : Activities.top ? "act"
        : Media.playing ? "media"
        : hov.hovered ? (peekReady ? "peek" : "hover") : "idle"

    // two things at once (music + a timer, music + a download…): the other one sits in a small
    // bubble beside the island, like a phone's split island
    readonly property string second: (st === "timer" || st === "tbig" || st === "act" || st === "rec" || st === "ring") && Media.playing ? "media"
        : (st === "media" || st === "big") && Countdown.active ? "timer"
        : (st === "media" || st === "big") && Activities.top ? "act"
        : ""

    // Atlas's text decides how wide the island gets (one or two lines)
    TextMetrics { id: tm; font.family: Theme.font; font.pixelSize: 16; text: Atlas.text }
    readonly property real atlasW: Atlas.mode === "awake" ? 236 : Atlas.mode === "done" ? 170 : Math.max(320, Math.min(640, tm.advanceWidth + 120))
    readonly property real atlasH: Atlas.mode === "awake" || Atlas.mode === "done" ? 38 : tm.advanceWidth > 520 ? 88 : 66
    readonly property bool hasReminder: Atlas.nextMinutes > 0 && Atlas.nextMinutes <= 60
    // the next calendar event within the hour (Settings › Calendar): it shares the reminder's spot, the sooner one shows
    readonly property bool hasEvent: Ui.calIsland && Agenda.upMinutes > 0 && Agenda.upMinutes <= 60
    readonly property bool eventFirst: hasEvent && (!hasReminder || Agenda.upMinutes < Atlas.nextMinutes)
    // the weather when nothing else is there (Settings › Weather): the temperature, or rain coming in X min
    readonly property bool hasWeather: Ui.opt("weatherIsland") && Weather.now.temp !== undefined
    readonly property bool rainSlot: Ui.opt("weatherRain") && Weather.rainIn >= 0 && Weather.rainIn <= Ui.opt("weatherRainLead")
    readonly property string slotKind: eventFirst ? "event" : hasReminder ? "alarm" : hasEvent ? "event" : rainSlot ? "rain" : hasWeather ? "weather" : ""
    readonly property bool hasSlot: slotKind !== ""
    readonly property real slotW: slotKind === "weather" ? 44 : 60
    readonly property var sizes: ({
        idle: [(hasSlot ? 190 + slotW : 190) + (Shelf.items.length ? 46 : 0), 34], hover: [(hasSlot ? 240 + slotW : 250) + (Shelf.items.length ? 46 : 0), 38],
        shelf: [Shelf.items.length ? Math.min(660, Math.max(480, Shelf.items.length * 92 + 44)) : 480, Shelf.items.length ? 168 : 128],
        info: [Math.max(280, Math.min(480, doneTm.advanceWidth + 140)), 40],
        snap: [440, 96], phone: [640, 344], pnote: [460, replyNote && st === "pnote" ? 128 : 90],
        peek: [480, peekCol.implicitHeight + 28], morning: [480, mornCol.implicitHeight + 30], where: [480, whereCol.implicitHeight + 32],
        clips: [Shelf.clips.length ? 640 : 480, Shelf.clips.length ? 168 : 128],
        media: [Lyrics.current ? 440 : 310, 34], rec: [170, 34], osd: [300, 36], note: root.noteSize === "compact" ? [380, 54] : root.noteSize === "large" ? [460, Ui.opt("notifText") !== false && (note?.body ?? "") !== "" ? 124 : 82] : [440, 78], big: [400, Media.length > 0 ? 178 : 150],
        layout: [236, 38], charge: [250, 38], bt: [320, 40], atlas: [atlasW, atlasH],
        timer: [Countdown.label ? 250 : 190, 34], tbig: [360, 132], ring: [340, 46],
        tip: [tipW, 50 + (Math.max(1, tipFit.lineCount) - 1) * 16],
        act: [Math.max(270, Math.min(440, actTm.advanceWidth + 150)), 34],
        done: [Math.max(300, Math.min(480, doneTm.advanceWidth + 140)), 40] })
    TextMetrics { id: actTm; font.family: Theme.font; font.pixelSize: 13; text: (Activities.top?.title ?? "") + "  " + (Activities.top?.sub ?? "") }
    TextMetrics { id: doneTm; font.family: Theme.font; font.pixelSize: 14; text: root.flashTitle + "   " + root.flashSub }
    TextMetrics { id: tipTm; font.family: Theme.font; font.pixelSize: 12; text: Suggest.current?.sub ?? "" }
    readonly property real tipW: Math.max(380, Math.min(520, tipTm.advanceWidth + 230)) + (Suggest.current?.second ? 70 : 0)
    Txt { id: tipFit; visible: false; font.pixelSize: 12; text: Suggest.current?.sub ?? ""; wrapMode: tipSub.wrapMode; maximumLineCount: tipSub.most     // how many lines it takes at full width
          width: root.tipW - 52 - 10 - tipGo.width - (Suggest.current?.second ? tipTwo.width + 6 : 0) - 46 }
    Binding { target: Suggest; property: "hovered"; value: hov.hovered && root.st === "tip" }

    Spring { id: sw; target: root.sizes[root.st][0]; k: 210; c: 22; precision: 0.3 }
    Spring { id: sh; target: root.sizes[root.st][1]; k: 210; c: 22; precision: 0.3 }
    x: ((parent ? parent.width : 0) - width) / 2
    width: sw.value
    height: sh.value
    radius: Theme.r(Math.min(height / 2, 32))
    color: Theme.island
    border.width: 1
    border.color: Qt.rgba(1, 1, 1, 0.08)
    clip: true

    // ------------------------------------------------------------------ what makes it change
    function showFlash(kind, icon, title, sub, level, ms, act) {
        if (!focusedScreen || flash === "note") return;
        flashAct = act ?? null;
        flashIcon = icon; flashTitle = title; flashSub = sub; flashLevel = level;
        flash = kind; flashTimer.interval = ms; flashTimer.restart();
    }
    function showOsd(icon, v) {
        if (!focusedScreen || flash === "note") return;
        osdValue = Math.min(1, Math.max(0, v));
        if (flash !== "osd") { osdFresh = true; freshTimer.restart(); }
        osdIcon = icon; osdPct = Math.round(v * 100); flash = "osd"; flashTimer.interval = 1300; flashTimer.restart();
    }
    function showNote(item) {
        if (!focusedScreen) return;
        if (flash === "note") { queue = [...queue, item]; return; }
        note = item; flash = "note"; noteTimer.restart();
    }
    function nextNote() {
        if (queue.length) { note = queue[0]; queue = queue.slice(1); noteTimer.restart(); }
        else if (flash === "note") flash = "";
    }
    Timer { id: freshTimer; interval: 250; onTriggered: root.osdFresh = false }
    Timer { id: flashTimer; interval: 1500; onTriggered: { if ((root.flash === "snap" || root.flash === "pnote" || root.flash === "morning" || root.flash === "where") && (hov.hovered || root.replyNote)) { restart(); return; }
                                                              if (root.flash === "pnote") root.replyNote = null; if (root.flash !== "note") root.flash = ""; } }
    // Settings › Notifications › How long they stay (the pointer on the island keeps one there)
    readonly property int noteMs: ({ short: 3000, normal: 4500, long: 9000, stay: 0 })[Ui.opt("notifTime") ?? "normal"] ?? 4500
    readonly property string noteSize: Ui.opt("notifSize") ?? "normal"
    Timer { id: noteTimer; interval: root.noteMs || 4500
            onTriggered: { if (root.noteMs === 0 || hov.hovered) { restart(); return; } root.nextNote(); } }

    Connections { target: Audio; function onBump() { root.showOsd(Audio.muted ? "volume_off" : Audio.volume < 0.34 ? "volume_mute" : Audio.volume < 0.67 ? "volume_down" : "volume_up", Audio.muted ? 0 : Audio.volume); } }
    Connections { target: Bright; function onBump() { root.showOsd("light_mode", Bright.value); } }
    // for programmers (services/Dev.qml)
    Connections {
        target: Dev
        function onPortReady(p) { root.showFlash("info", "dns", "localhost:" + p.port + " is ready", p.label + " · click to open", -1, 6000, () => Quickshell.execDetached(["xdg-open", "http://localhost:" + p.port])); }
        function onPrDone(pr) { const ok = pr.state === "SUCCESS";
            root.showFlash("info", ok ? "check_circle" : "cancel", ok ? "Checks passed" : "Checks failed", pr.repo.replace(/^.*\//, "") + " #" + pr.num + " · " + pr.title, -1, 9000, () => Quickshell.execDetached(["xdg-open", pr.url])); }
        function onReviewAsked(pr) { root.showFlash("info", "rate_review", pr.by + " asks for your review", pr.repo.replace(/^.*\//, "") + " #" + pr.num + " · " + pr.title, -1, 9000, () => Quickshell.execDetached(["xdg-open", pr.url])); }
        function onNote(icon, title, sub) { root.showFlash("info", icon, title, sub, -1, 5000); }
        function onClipHint(h) {
            if (h.kind === "error") { root.showFlash("info", "bug_report", h.title, h.sub, -1, 8000, () => Dev.goTo(h)); return; }
            root.showFlash("info", { json: "data_object", jwt: "key", time: "schedule", base64: "code", url: "link" }[h.kind] ?? "content_paste", h.title, h.sub, -1, 6000, () => Quickshell.execDetached(["wl-copy", "--", h.copy])); }
    }
    // your phone's internet over USB (services/Tether.qml)
    Connections {
        target: Tether
        function onArrived(phone) { root.showFlash("info", "usb", "Internet from your phone", phone + " · over USB", -1, 3500); }
        function onSwitched(phone) { root.showFlash("info", "wifi", "The cable keeps stalling", "Using Wi-Fi · click to undo", -1, 9000, () => Tether.prefer("usb", false)); }
    }
    Connections { target: Notifs; function onPopup(item) { if ((Ui.opt("notifWhere") ?? "island") === "island") root.showNote(item); } }
    Connections {
        target: Activities
        function onFinished(it) {
            // a finished browser download: the shelf says so ("Downloaded · on the shelf"), not twice
            if (Ui.shelfDownloads && it.path && String(it.id).startsWith("dl")) return;
            root.flashOk = it.ok !== false; root.flashPath = it.path || "";
            root.showFlash("done", it.icon || "task_alt", it.title, it.sub, -1, 3600);
        }
    }
    Connections {
        target: Sys
        function onLayoutSwitched(name) {
            if (Date.now() - Recall.kbAt < 900) return;   // switched back for the app you went to: no flash
            const l = Sys.layoutInfo(name);   // the language in its own words (ქართული, Deutsch…) and its short code
            root.showFlash("layout", "keyboard", l ? l.native : name.replace(/\s*\(.*\)$/, ""), l ? l.short : "", -1, 1300);
        }
        function onChargingSwitched(on) {
            root.showFlash("charge", on ? "bolt" : "battery_full", on ? "Charging" : !Sys.plugged ? "On battery" : Sys.battery > 0.97 ? "Fully charged" : "Not charging", Math.round(Sys.battery * 100) + "%", Sys.battery, 2200);
        }
        function onDeviceConnected(name, icon, battery) {
            root.showFlash("bt", /head|audio|ear/i.test(icon + name) ? "headphones" : "bluetooth", name, "Connected", battery, 2600);
        }
    }
    // updates waiting (once a day): click opens them in the Store
    Connections { target: Updates; function onRemind(n) { if (!Ui.opt("updatesRemind")) return;
        root.showFlash("info", "system_update", n === 1 ? "1 update" : n + " updates", SysUpdate.news.length ? "Something to read first · Store" : "Store", -1, 6000, () => Quickshell.execDetached(["qs", "-c", "daimler", "ipc", "call", "store", "page", "updates"])); } }
    Connections { target: Agenda   // calendar events: 10 minutes before, and at the start
        function onSoon(e, m) { if (!Ui.dnd || Ui.allowedNow("Calendar"))
            root.showFlash("info", "event", e.title, "In " + m + " min" + (e.join && BtBattery.headset ? " · " + BtBattery.headset : e.join ? " · click to join" : e.where ? " · " + e.where : ""), -1, 15000, e.join ? () => Agenda.join(e) : null); }
        function onStarting(e) { if (!Ui.dnd || Ui.allowedNow("Calendar"))
            root.showFlash("info", "event_available", e.title, "Now" + (e.join ? " · click to join" : e.where ? " · " + e.where : ""), -1, 20000, e.join ? () => Agenda.join(e) : null); }
    }
    // voice typing, QR codes, reopening windows, eye breaks, sharing and copied passwords: short notes
    Connections { target: Dictate; function onFailed(why) { root.showFlash("info", "mic_off", "Voice typing", why, -1, 5000); } }
    Connections { target: Qr
        function onProblem(why) { root.showFlash("info", "qr_code", "QR code", why, -1, 4000); }
        function onScanned(r) {
            if (!r.ok) { if (r.error) root.showFlash("info", "qr_code_scanner", "QR code", r.error, -1, 4000); return; }
            Quickshell.execDetached(["wl-copy", r.text]);
            root.showFlash("info", "qr_code_scanner", r.url ? "Link from the QR code" : "Text from the QR code", (r.url ? "Click to open · " : "Copied · ") + r.text.slice(0, 60), -1, 9000,
                           r.url ? () => Quickshell.execDetached(["xdg-open", r.url]) : null);
        } }
    Connections { target: Closed
        function onReopened(name) { root.showFlash("info", "undo", "Opening " + name + " again", "", -1, 2500); }
        function onNothing(why) { root.showFlash("info", "undo", "Reopen", why, -1, 3000); } }
    // (island notes are short: title + subtitle fit in about 50 characters)
    Connections { target: OpenWith
        function onOffered(path, w) {
            let n = OpenWith.name(path); if (n.length > 22) n = n.slice(0, 14) + "…" + n.slice(-7);
            if (w.wine) root.showFlash("info", "window", "“" + n + "” is for Windows", w.hasWine ? "Run with Wine" : "Get Wine · 600 MB",
                                       -1, 20000, () => OpenWith.act(path, w));
            else root.showFlash("info", "apps", "No app opens “" + n + "”", w.app ? "Get " + w.app.name + " · " + w.app.size : "Find an app",
                                -1, 20000, () => OpenWith.act(path, w));
        } }
    Connections { target: TimeZone
        function onMoved(zone, from) {
            root.showFlash("info", "travel_explore", "Time zone: " + zone.replace(/_/g, " ").split("/").pop(), from ? "Undo" : "",
                           -1, 12000, from ? () => TimeZone.setZone(from) : null);
        }
        function onAsk(zone) {
            root.showFlash("info", "travel_explore", "In " + zone.replace(/_/g, " ").split("/").pop() + " time now?", "Switch the clock",
                           -1, 20000, () => TimeZone.setZone(zone));
        } }
    Connections { target: Heat
        function onHot(t, app) {
            const quiet = Sys.profile !== "power-saver";
            root.showFlash("info", "device_thermostat", "Very hot (" + Math.round(t) + "°)" + (app ? " · " + app.slice(0, 16) + " is busy" : ""),
                           quiet ? "Quiet mode" : "", -1, 12000, quiet ? () => Sys.setProfile("power-saver") : null);
        } }
    Connections { target: LowBatt
        function onTick() {
            if (LowBatt.left > 0) root.showFlash("info", "battery_alert", (LowBatt.hibernates ? "Saving your work and turning off in " : "Going to sleep in ") + LowBatt.left + " s",
                "Battery " + Math.round(Sys.battery * 100) + "% · plug in or click to cancel", -1, 3000, () => LowBatt.cancel());
            else if (root.flash === "info" && root.flashIcon === "battery_alert") root.flash = "";
        } }
    Connections { target: LongShot
        function onChanged() {
            if (LongShot.capturing) root.showFlash("info", "swipe_down", LongShot.hint || "Scroll down slowly",
                (LongShot.height > 0 ? LongShot.height + " px so far · " : "") + "click here when done", -1, 125000, () => LongShot.stop());
            else if (root.flash === "info" && root.flashIcon === "swipe_down") root.flash = "";
        } }
    Connections { target: Wifi5
        function onNeedsCountry(name) { root.showFlash("info", "wifi_channel", "5 GHz Wi-Fi may be hidden", "Set the Wi-Fi country to " + name + " · click", -1, 9000, () => Ui.openSettings("wifi")); } }
    Connections { target: Looks
        function onUsed(name) { if (name) root.showFlash("info", "palette", name, "Look put on", -1, 2500); }
        function onAdded(name) { root.showFlash("info", "palette", name, "Added to your looks · Settings › Style", -1, 3500, () => Ui.openSettings("style")); } }
    Connections { target: Screens
        function onPlugIn(label, what) {
            root.showFlash("info", "desktop_windows", label + " connected", what === "new" ? "Choose what happens when you plug it in" : what === "setup" ? "Setting it up…" : "Display settings",
                           -1, what === "new" ? 8000 : 3000, () => Ui.openSettings("display")); }
        function onApplied(label) { root.showFlash("info", "desktop_windows", label, "Set up the way you chose", -1, 3000); } }
    // a copy or download that has run a minute keeps the laptop awake: say so, once
    Timer { id: awakeSay; interval: 60000; running: Sys.busyAwake
            onTriggered: root.showFlash("info", "coffee", "Staying awake", "Until " + Activities.busyWhat + " finishes · closing the lid still sleeps", -1, 5000) }
    Connections { target: Breaks; function onDue() {
        root.showFlash("info", "visibility", "Rest your eyes", "Look at something far away for 20 seconds · click: later", -1, 20000, () => Breaks.later()); } }
    Connections { target: Auto
        function onShareQuiet(on) { root.showFlash("info", on ? "do_not_disturb_on" : "do_not_disturb_off", on ? "Notifications wait while you share" : "Sharing ended",
                                                   on ? "Nobody sees them on your screen" : "Notifications pop up again · the ones that came in are in Control Center", -1, 4500); }
        function onPasswordCleared() { root.showFlash("info", "password", "Copied password cleared", "It's no longer on the clipboard", -1, 3000); } }
    Connections { target: Privacy; function onStarted(what, app) { if (Ui.opt("privacyAlert"))
        root.showFlash("info", what === "cam" ? "videocam" : what === "mic" ? "mic" : "screen_share", app,
                       what === "cam" ? "Turned on the camera" : what === "mic" ? "Is using the microphone" : "Is sharing your screen", -1, 5000); } }
    Connections { target: Weather; function onRainSoon(m) { if (!Ui.dnd)
        root.showFlash("info", "rainy", "Rain in about " + m + " min", (Weather.now.place ? Weather.now.place + " · " : "") + "take an umbrella", -1, 12000); } }
    Connections { target: Updates; function onNewVersion(v) {
        root.showFlash("info", "update", "Daimler " + v + " is available", "Click to see what's new", -1, 9000, () => Ui.openSettings("about")); } }
    Connections { target: GameMode; function onSwitched(on, name) {
        root.showFlash("info", "sports_esports", on ? "Game mode" : "Game mode off", on ? "Performance · quiet" : "Back to normal", -1, 2600, () => Ui.openSettings("power")); } }
    // something wrong with the laptop (Health): once on the island, and kept in the notifications
    Connections { target: Health; function onAlert(a) { if (!Ui.opt(a.kind === "space" ? "spaceWarn" : "healthIsland")) return;
        const icon = a.kind === "disk" ? "hard_drive" : a.kind === "space" ? "storage" : a.kind === "battery" ? "battery_alert" : a.kind === "hot" ? "device_thermostat" : "bug_report";
        root.showFlash("info", icon, a.title, a.sub, -1, 7000, () => Ui.openSettings(a.kind === "space" ? "storage" : "health"));
        Notifs.add({ app: "Daimler", summary: a.title, body: a.sub, icon: "dialog-warning", time: Date.now() }, true);
    } }
    Connections { target: Shelf
        function onAdded(it) {
            if (root.shelfOpen || root.dropHover) return;
            if (it.from === "download") root.showFlash("info", "download_done", "Downloaded · on the shelf", it.name, -1, 3200, () => { Ui.shelfTab = "shelf"; Ui.shelfScreen = ""; Ui.shelf = true; });
            else root.showFlash("info", "inventory_2", "Kept on the shelf", it.name, -1, 2200, () => { Ui.shelfScreen = ""; Ui.shelf = true; });
        }
        function onTidyOffer(bytes, count) {
            root.showFlash("info", "cleaning_services", "Downloads: " + (bytes >= 1 << 30 ? (bytes / (1 << 30)).toFixed(1) + " GB" : Math.round(bytes / (1 << 20)) + " MB") + " of old installers",
                           count + " files older than 2 weeks · click to clean up", -1, 9000, () => Ui.openSettings("storage"));
        }
    }
    Connections { target: Retype; function onFailed(why) { root.showFlash("info", "keyboard", "Type it again", why, -1, 4000); } }
    Connections { target: Portal; function onOnline() { root.showFlash("info", "wifi", "You're online", Sys.ssid, -1, 2600); } }
    Connections { target: Usb
        function onEjectingChanged() { if (Usb.ejecting && root.flash === "info" && root.flashIcon === "usb") root.flash = ""; }   // (what it said before is over)
        function onSafe(name) { root.showFlash("info", "check_circle", name, "Safe to unplug", -1, 5000); }
        function onInUse(name, apps) { root.showFlash("info", "usb", name + " is still in use", apps ? "Open in " + apps : "A file on it is still open", -1, 7000); }
        function onProblem(name, why) { root.showFlash("info", "usb", name, why, -1, 5000); } }
    Connections { target: Audio; function onEased(name, pct) { root.showFlash("info", "headphones", name, "Started at " + pct + "%, not louder", -1, 3200); } }
    Connections { target: Later; function onNoted(title, sub) { root.showFlash("info", "sticky_note_2", title, sub, -1, 3500); } }
    Connections { target: BtBattery; function onLow(name, icon, pct) {
        root.showFlash("info", icon, name.slice(0, 24) + " · " + pct + "%", pct <= 10 ? "Almost empty, charge it now" : "Charge it when you can", -1, 7000); } }
    Connections { target: Trash; function onUndone(title, sub) { root.showFlash("info", "undo", title, sub, -1, 3500); } }
    Connections { target: SysUpdate; function onLeftBehind(n) {
        root.showFlash("info", "difference", n === 1 ? "An update left a settings file" : n + " settings files from updates", "Yours or the new one? · click", -1, 9000, () => Ui.openSettings("health")); } }
    Connections { target: Trim; function onSaved(path, kind, size, fits) {
        root.showFlash("info", kind === "gif" ? "gif" : "movie", (kind === "gif" ? "GIF" : "Video") + " · " + Trim.mb(size), fits ? "Copied, paste it where you like" : "Copied · may be too big for some chats", -1, 8000,
                       () => Quickshell.execDetached(["xdg-open", path])); } }
    // where you left off: after whatever else greets you
    property bool wherePending: false
    Connections { target: Where; function onShow() { root.wherePending = true; } }
    Timer { interval: 1500; repeat: true; running: root.wherePending
            onTriggered: { if (Ui.locked || root.flash !== "" || Suggest.current || Ui.anyPanel) return;
                           root.wherePending = false; if (root.focusedScreen && Where.shown) { root.flash = "where"; flashTimer.interval = 14000; flashTimer.restart(); } } }
    // a screenshot or a copied picture: a preview to drag anywhere, edit, save or keep
    Connections { target: Snaps; function onSnapped(path, kind) {
        if (!root.focusedScreen || root.flash === "note") return;
        root.snapPath = path; root.snapKind = Redact.fresh ? "hidden" : kind; Redact.fresh = false;
        root.flash = "snap"; flashTimer.interval = 7000; flashTimer.restart();
    } }
    // your phone: its notifications, calls, screenshots, coming and going
    function showPhone(n) {
        if (!focusedScreen || flash === "note") return;
        replyNote = null; pnote = n; flash = "pnote"; flashTimer.interval = n.call ? 30000 : n.ev ? 12000 : 6500; flashTimer.restart();
    }
    Connections { target: Phone
        function onPosted(n) { if (!Ui.dnd) root.showPhone(n); }
        function onEvent(it) { if (!Ui.dnd || it.urgent || /call/i.test(it.summary + it.body)) root.showPhone({ ev: true, it: it, app: Phone.name, title: it.summary, text: it.body, icon: it.image }); }
        function onIphoneNote(it) { if (!Ui.dnd || it.urgent || Ui.allowedNow(it.app))
                                        root.showPhone({ ev: true, it: it, app: it.app, from: it.from, title: it.summary, text: it.body, icon: it.image || "", call: it.call }); }
        function onIphoneGone(it) { if (root.flash === "pnote" && root.pnote?.it === it) root.flash = ""; }   // cleared or answered on the iPhone
        function onTestReply() { if (root.focusedScreen) root.replyNote = Phone.notes[0] ?? null; }
        function onShot(path) { if (!root.focusedScreen || root.flash === "note" || root.flash === "pnote") return;
                                root.snapPath = path; root.snapKind = "phone"; root.flash = "snap"; flashTimer.interval = 7000; flashTimer.restart(); }
        function onAlert(icon, title, sub) { root.showFlash("info", icon, title, sub, -1, 2600, () => { Ui.shelfTab = "phone"; Ui.shelfScreen = ""; Ui.shelf = true; }); }
    }
    Connections { target: Away; function onMorning() { if (!root.focusedScreen || !Ui.opt("morningCard")) return; Weather.refresh(); root.flash = "morning"; flashTimer.interval = 14000; flashTimer.restart(); } }
    Connections { target: Phone
        function onHotspotOffer() { root.showFlash("info", "wifi_tethering", "Wi-Fi is gone", "Click to use " + Phone.hotspotName, -1, 15000, () => Phone.hotspot()); }
        function onHotspotResult(ok) { root.showFlash("info", ok ? "wifi_tethering" : "portable_wifi_off", ok ? "Connected to " + Phone.hotspotName : "Couldn't connect",
                                                      ok ? "Through your phone" : "Turn on the hotspot on your phone, then try again", -1, ok ? 2500 : 4500); }
    }
    Connections { target: Away; function onBack(items) {   // "remind me when I'm back"
        Quickshell.execDetached(["pw-play", "/usr/share/sounds/freedesktop/stereo/message-new-instant.oga"]);
        Notifs.add({ id: -Date.now(), app: "Atlas", summary: "Welcome back", body: items.map(x => x.message).join("\n"),
                     icon: Atlas.conf.dir ? Atlas.conf.dir + "/atlas.svg" : "appointment-soon", image: "", time: Date.now(), urgent: true });
    } }
    Connections { target: Follow; function onSaid(icon, title, sub) { root.showFlash("info", icon, title, sub, -1, 4500); } }
    Connections { target: Countdown; function onPhased(phase, minutes) {
        root.showFlash("info", phase === "break" ? "self_improvement" : "center_focus_strong",
                       phase === "break" ? "Break · " + minutes + " min" : "Back to focus · " + minutes + " min",
                       phase === "break" ? "Notifications are through" : "Notifications wait", -1, 3500);
    } }
    // a screen plugged in / out
    property int screenCount: Quickshell.screens.length
    Connections { target: Quickshell; function onScreensChanged() {
        const n = Quickshell.screens.length;
        // (a screen plugged in says so through Screens, which knows its name, unless that's off)
        if (n !== root.screenCount && !(n > root.screenCount && Ui.opt("screenProfiles"))) root.showFlash("info", n > root.screenCount ? "desktop_windows" : "laptop", n > root.screenCount ? "Screen connected" : "Screen disconnected", "Display settings", -1, 3000, () => Ui.openSettings("display"));
        root.screenCount = n;
    } }
    // something dropped on the island (TopBar's drop zone hands it over)
    function takeDrop(drop) {
        dropHover = false;
        if (st === "phone" || (shelfOpen && phoneTab)) {   // the Phone page: dropped files go to the phone
            if (!Phone.near || !drop.hasUrls) return;
            let k = 0;
            for (const u of drop.urls) { const s = String(u); if (s.startsWith("file://")) { Phone.share(decodeURIComponent(s.slice(7))); k++; } }
            if (!k) return;
            drop.acceptProposedAction();
            showFlash("info", "send_to_mobile", "Sent to " + Phone.name, k > 1 ? k + " files" : decodeURIComponent(String(drop.urls[0]).split("/").pop()), -1, 2000);
            return;
        }
        if (drop.hasUrls && drop.urls.length) {
            for (const u of drop.urls) { const s = String(u); if (s.startsWith("file://")) Shelf.addPath(s); else Shelf.addText(s); }
        } else if (drop.hasText) Shelf.addText(drop.text);
        else return;
        drop.acceptProposedAction();
        Ui.shelfScreen = screenWin?.screen?.name ?? ""; Ui.shelf = true;
    }

    // ------------------------------------------------------------------ input
    HoverHandler { id: hov }
    // expanded and the pointer went elsewhere: fold back by itself after a while
    Timer { running: (root.st === "big" || root.st === "tbig") && !hov.hovered; interval: 6000
            onTriggered: { Ui.mediaBig = false; Ui.timerBig = false; } }
    // a finished timer, a cancelled one: nothing left to show expanded
    Connections { target: Countdown; function onActiveChanged() { if (!Countdown.active) Ui.timerBig = false; } }
    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        // press and pull: drag what the island shows out into an app (a click stays a click)
        property point downAt
        property bool dragged: false
        onPressed: (m) => { downAt = Qt.point(m.x, m.y); dragged = false; }
        onPositionChanged: (m) => {
            if (!pressed || dragged || !dragProxy.enabled || (m.buttons & Qt.LeftButton) === 0) return;
            if (Math.abs(m.x - downAt.x) + Math.abs(m.y - downAt.y) < 12) return;
            dragged = true;
            root.dragOut(dragProxy);
        }
        onReleased: dragProxy.Drag.active = false
        onClicked: (m) => {
            if (dragged) { dragged = false; return; }
            if (m.button === Qt.RightButton) { Ui.open("cc"); return; }
            if (root.st === "note") {
                const n = root.note?.n;
                try { (n?.actions ?? []).find(a => a.identifier === "default")?.invoke(); } catch (e) {}
                root.nextNote();
            } else if (root.st === "media") Ui.mediaBig = true;
            else if (root.st === "big") Ui.mediaBig = false;
            else if (root.st === "ring") Countdown.stopRing();
            else if (root.st === "done" && root.flashPath) {   // show the file in its folder
                Quickshell.execDetached(["dbus-send", "--session", "--type=method_call", "--dest=org.freedesktop.FileManager1",
                    "/org/freedesktop/FileManager1", "org.freedesktop.FileManager1.ShowItems",
                    "array:string:file://" + root.flashPath, "string:"]);
                root.flash = "";
            }
            else if (root.st === "act") {
                const k = Activities.top?.kind;
                if (k === "download") Quickshell.execDetached(["xdg-open", Theme.home + "/Downloads"]);
                else if (k === "steam") Quickshell.execDetached(["xdg-open", "steam://open/downloads"]);
            }
            else if (root.st === "timer") { Ui.mediaBig = false; Ui.timerBig = true; }
            else if (root.st === "tbig") Ui.timerBig = false;
            else if (root.st === "rec") Sys.stopRecording();
            else if (root.st === "atlas" && Atlas.mode === "said") { if (!Ui.cc) Ui.open("cc"); Ui.atlasChat = true; }   // read it all in the chat
            else if (root.st === "atlas") Quickshell.execDetached([Theme.home + "/.local/bin/atlas", "--toggle"]);    // stop him
            else if (root.st === "morning" || root.st === "where") root.flash = "";
            else if (root.st === "pnote") { if (!root.replyNote) { root.flash = ""; Phone.unread = 0; Ui.closeAll(); Ui.shelfTab = "phone"; Ui.shelfScreen = root.screenWin?.screen?.name ?? ""; Ui.shelf = true; } }
            else if (root.st === "snap") { root.flash = ""; Ui.quickLook = root.snapPath; }
            else if (root.st === "info" && root.flashAct) { const f = root.flashAct; root.flash = ""; f(); }
            // the island itself opens the shelf (voice is the Atlas icon in the dock now)
            else if (root.st === "idle" || root.st === "hover" || root.st === "peek") { Ui.closeAll(); Ui.shelfTab = "shelf"; Ui.shelfScreen = root.screenWin?.screen?.name ?? ""; Ui.shelf = true; }
        }
    }

    // ------------------------------------------------------------------ the layers
    component Layer: Item {
        id: lay
        property bool shown: false
        // like the design: the old content fades out first, the new one fades in 90 ms later
        // while springing from 0.9 to full size
        property bool late: false
        onShownChanged: { if (shown) lateTimer.restart(); else { lateTimer.stop(); late = false; } }
        Timer { id: lateTimer; interval: 90; onTriggered: lay.late = true }
        Component.onCompleted: late = shown
        Spring { id: ls; target: lay.shown ? 1 : 0.9; k: 300; c: 26; precision: 0.001 }
        anchors.fill: parent
        opacity: late ? 1 : 0
        scale: ls.value
        visible: opacity > 0.01
        Behavior on opacity { NumberAnimation { duration: 190; easing.type: Easing.OutCubic } }
    }
    component Eq: Row {
        id: eq
        property bool on: true               // only while it's actually on screen
        spacing: 2
        height: 14
        Repeater {
            model: 3
            Rectangle {
                id: bar3
                required property int index
                width: 3; height: 14; radius: 1.5
                anchors.bottom: parent.bottom
                color: Theme.islandAccent
                transformOrigin: Item.Bottom
                scale: 0.3
                // Animators run on the render thread: the bars move every frame without waking
                // the rest of the shell each time
                SequentialAnimation {
                    running: Media.playing && eq.on && !Ui.still
                    loops: Animation.Infinite
                    ScaleAnimator { target: bar3; to: 1; duration: 300 + index * 90; easing.type: Easing.InOutSine }
                    ScaleAnimator { target: bar3; to: 0.3; duration: 340 + index * 70; easing.type: Easing.InOutSine }
                }
            }
        }
    }

    Layer {   // clock (+ date on hover, + next reminder)
        shown: root.st === "idle" || root.st === "hover"
        Orb { size: 12; glow: false; anchors.left: parent.left; anchors.leftMargin: 13; anchors.verticalCenter: parent.verticalCenter }
        Row {
            anchors.centerIn: parent
            spacing: 8
            DTxt { visible: root.st === "hover"; text: Qt.formatDate(new Date(), "ddd d MMM"); color: Qt.rgba(1, 1, 1, 0.66); font.pixelSize: 13; anchors.verticalCenter: parent.verticalCenter }
            DTxt { id: clock; visible: Ui.opt("islandClock"); font.pixelSize: 14; font.weight: Font.DemiBold; font.features: { "tnum": 1 }
                   text: Qt.formatTime(new Date(), Ui.clockFmt); anchors.verticalCenter: parent.verticalCenter }
        }
        Timer { running: true; repeat: true; interval: Ui.opt("clockSeconds") ? 1000 : 5000; triggeredOnStart: true; onTriggered: clock.text = Qt.formatTime(new Date(), Ui.clockFmt) }
        Connections { target: Ui; function onClockFmtChanged() { clock.text = Qt.formatTime(new Date(), Ui.clockFmt); } }
        Row {
            visible: Shelf.items.length > 0
            anchors.right: parent.right; anchors.rightMargin: root.hasSlot ? root.slotW + 2 : 14; anchors.verticalCenter: parent.verticalCenter
            spacing: 4
            DSym { icon: "inventory_2"; size: 15; color: Qt.rgba(1, 1, 1, 0.66); anchors.verticalCenter: parent.verticalCenter }
            DTxt { text: Shelf.items.length; font.pixelSize: 12; color: Qt.rgba(1, 1, 1, 0.66); anchors.verticalCenter: parent.verticalCenter }
        }
        Row {
            visible: root.hasSlot
            anchors.right: parent.right; anchors.rightMargin: 14; anchors.verticalCenter: parent.verticalCenter
            spacing: 4
            readonly property color tint: root.slotKind === "weather" ? Qt.rgba(1, 1, 1, 0.75) : root.slotKind === "rain" ? "#64d2ff" : Theme.islandAccent
            DSym { icon: ({ event: "event", alarm: "alarm", rain: "rainy", weather: Weather.now.icon || "partly_cloudy_day" })[root.slotKind] ?? "alarm"
                   size: 15; color: parent.tint; anchors.verticalCenter: parent.verticalCenter }
            DTxt { text: root.slotKind === "event" ? Agenda.upMinutes + "m" : root.slotKind === "alarm" ? Atlas.nextMinutes + "m"
                       : root.slotKind === "rain" ? Math.max(1, Weather.rainIn) + "m" : (Weather.now.temp ?? "") + "°"
                   font.pixelSize: 12; color: parent.tint; anchors.verticalCenter: parent.verticalCenter }
        }
    }

    Layer {   // Atlas, live
        shown: root.st === "atlas"
        Orb { id: aorb; size: Atlas.mode === "awake" || Atlas.mode === "done" ? 18 : 30; active: true
              anchors.left: parent.left; anchors.leftMargin: Atlas.mode === "awake" || Atlas.mode === "done" ? 12 : 16; anchors.verticalCenter: parent.verticalCenter }
        DTxt {   // compact: listening / done
            visible: Atlas.mode === "awake" || Atlas.mode === "done"
            anchors.left: aorb.right; anchors.leftMargin: 12; anchors.verticalCenter: parent.verticalCenter
            text: Atlas.mode === "done" ? "Done" : "Listening…"
            color: Atlas.mode === "done" ? "#ffffff" : Qt.rgba(1, 1, 1, 0.66)
            font.pixelSize: 14; font.weight: Font.Medium
        }
        Column {   // full: what you said / what he's doing / what he said
            visible: !(Atlas.mode === "awake" || Atlas.mode === "done")
            anchors.left: aorb.right; anchors.leftMargin: 14; anchors.right: parent.right; anchors.rightMargin: 18
            anchors.verticalCenter: parent.verticalCenter
            spacing: 2
            Row {
                spacing: 5
                DSym { visible: Atlas.mode === "doing"; icon: "bolt"; size: 13; fill: true; color: Theme.islandAccent; anchors.verticalCenter: parent.verticalCenter }
                DTxt { text: Atlas.mode === "heard" ? "You" : Atlas.mode === "doing" ? "Atlas is on it" : "Atlas"
                      font.pixelSize: 11; font.weight: Font.DemiBold; color: Theme.islandAccent }
            }
            Text {
                textFormat: Text.PlainText
                width: parent.width
                // while you talk, the newest words stay visible: a long sentence loses its start
                text: Atlas.text.length > 96 ? "…" + Atlas.text.slice(-95) : Atlas.text
                color: "#ffffff"
                font.family: Theme.font; font.pixelSize: 16
                wrapMode: Text.WordWrap
                maximumLineCount: 2
            }
        }
    }

    Layer {   // recording
        shown: root.st === "rec"
        Row {
            anchors.centerIn: parent
            spacing: 9
            Rectangle {
                width: 10; height: 10; radius: 5; color: "#ff453a"
                anchors.verticalCenter: parent.verticalCenter
                SequentialAnimation on opacity { running: root.st === "rec"; loops: Animation.Infinite
                    NumberAnimation { to: 0.35; duration: 700 } NumberAnimation { to: 1; duration: 700 } }
            }
            DTxt { id: recT; font.pixelSize: 14; font.weight: Font.DemiBold; anchors.verticalCenter: parent.verticalCenter; font.features: { "tnum": 1 } }
            Timer { running: root.st === "rec"; repeat: true; interval: 500; triggeredOnStart: true
                onTriggered: { const s = Math.floor((Date.now() - Sys.recSince) / 1000); recT.text = Math.floor(s / 60) + ":" + String(s % 60).padStart(2, "0"); } }
            DSym { icon: "stop_circle"; size: 18; color: Qt.rgba(1, 1, 1, 0.66); anchors.verticalCenter: parent.verticalCenter }
        }
    }

    Layer {   // music playing
        shown: root.st === "media"
        Row {
            anchors.fill: parent; anchors.leftMargin: 8; anchors.rightMargin: 14
            spacing: 10
            ClippingRectangle { width: 22; height: 22; radius: Theme.r(6); anchors.verticalCenter: parent.verticalCenter; color: "#333"
                Image { anchors.fill: parent; source: Media.art; fillMode: Image.PreserveAspectCrop } }
            Item {   // the title, or the line being sung right now
                width: parent.width - 22 - 30 - 20; height: 20; anchors.verticalCenter: parent.verticalCenter
                DTxt { id: lyr; anchors.fill: parent; verticalAlignment: Text.AlignVCenter
                       text: Lyrics.current || Media.title; font.pixelSize: 13; color: Lyrics.current ? "#ffffff" : Qt.rgba(1, 1, 1, 0.66)
                       font.weight: Lyrics.current ? Font.Medium : Font.Normal
                       onTextChanged: if (Lyrics.current) { lyrIn.restart(); } }
                ParallelAnimation { id: lyrIn
                    NumberAnimation { target: lyr; property: "opacity"; from: 0.2; to: 1; duration: 260; easing.type: Easing.OutCubic }
                    NumberAnimation { target: lyr; property: "anchors.topMargin"; from: 6; to: 0; duration: 320; easing.type: Easing.OutCubic } }
            }
            Eq { on: root.st === "media"; anchors.verticalCenter: parent.verticalCenter }
        }
    }

    Layer {   // big player
        shown: root.st === "big"
        Column {
            anchors.fill: parent; anchors.margins: 16
            spacing: 14
            Row {
                spacing: 14
                width: parent.width
                ClippingRectangle { width: 64; height: 64; radius: Theme.r(14); color: "#333"
                    Image { anchors.fill: parent; source: Media.art; fillMode: Image.PreserveAspectCrop } }
                Column {
                    width: parent.width - 64 - 14 - 30
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 3
                    DTxt { width: parent.width; text: Media.title; font.pixelSize: 16; font.weight: Font.DemiBold }
                    DTxt { width: parent.width; text: Media.artist; color: Qt.rgba(1, 1, 1, 0.66) }
                }
                Eq { on: root.st === "big"; anchors.verticalCenter: parent.verticalCenter }
            }
            Item {   // progress with times; click / drag to jump
                visible: Media.length > 0
                width: parent.width; height: 14
                function fmt(us) { const t = Math.max(0, Math.floor(us)); return Math.floor(t / 60) + ":" + String(t % 60).padStart(2, "0"); }
                DTxt { id: posT; anchors.left: parent.left; anchors.verticalCenter: parent.verticalCenter; text: parent.fmt(Media.position); font.pixelSize: 11; color: Qt.rgba(1, 1, 1, 0.66); font.features: { "tnum": 1 } }
                DTxt { id: lenT; anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter; text: "-" + parent.fmt(Media.length - Media.position); font.pixelSize: 11; color: Qt.rgba(1, 1, 1, 0.66); font.features: { "tnum": 1 } }
                Rectangle {
                    id: seekBar
                    anchors.left: posT.right; anchors.right: lenT.left; anchors.margins: 10; anchors.verticalCenter: parent.verticalCenter
                    height: seekMa.containsMouse || seekMa.pressed ? 6 : 4; radius: height / 2
                    Behavior on height { NumberAnimation { duration: 140 } }
                    color: Qt.rgba(1, 1, 1, 0.2)
                    Rectangle { height: parent.height; radius: parent.radius; color: "#ffffff"
                                width: parent.width * Math.min(1, Media.position / Math.max(1, Media.length)) }
                    MouseArea {
                        id: seekMa
                        anchors.fill: parent; anchors.margins: -8; hoverEnabled: true; enabled: Media.canSeek
                        preventStealing: true
                        onReleased: (m) => Media.seek(Math.max(0, Math.min(1, (m.x - 8) / seekBar.width)))
                    }
                }
            }
            Row {
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: 26
                Repeater {
                    model: [["skip_previous", () => Media.prev()], [Media.playing ? "pause" : "play_arrow", () => Media.toggle()], ["skip_next", () => Media.next()]]
                    Rectangle {
                        required property var modelData
                        width: 42; height: 42; radius: 21
                        color: ma.pressed ? Qt.rgba(1, 1, 1, 0.22) : ma.containsMouse ? Qt.rgba(1, 1, 1, 0.12) : "transparent"
                        Spring { id: ps; target: ma.pressed ? 0.88 : 1; k: 300; c: 26; precision: 0.001 }
                        scale: ps.value
                        DSym { anchors.centerIn: parent; icon: parent.modelData[0]; size: 30; fill: true }
                        MouseArea { id: ma; anchors.fill: parent; hoverEnabled: true; onClicked: parent.modelData[1]() }
                    }
                }
            }
        }
    }

    Layer {   // volume / brightness
        shown: root.st === "osd"
        Row {
            anchors.fill: parent; anchors.leftMargin: 14; anchors.rightMargin: 16
            spacing: 12
            DSym { icon: root.osdIcon; size: 19; fill: true; anchors.verticalCenter: parent.verticalCenter }
            Rectangle {
                width: parent.width - 19 - 12 - 36 - 12; height: 6; radius: 3
                anchors.verticalCenter: parent.verticalCenter
                color: Qt.rgba(1, 1, 1, 0.18)
                Rectangle {
                    Spring { id: bar; target: root.osdValue; k: 300; c: 26; precision: 0.001 }
                    Connections { target: root; function onOsdFreshChanged() { if (root.osdFresh) bar.snap(); } }
                    width: parent.width * bar.value; height: parent.height; radius: Theme.r(3); color: Theme.islandAccent }
            }
            DTxt { width: 36; horizontalAlignment: Text.AlignRight; anchors.verticalCenter: parent.verticalCenter; text: root.osdPct; font.pixelSize: 13; color: Qt.rgba(1, 1, 1, 0.66) }
        }
    }

    Layer {   // keyboard layout / charger / Bluetooth
        shown: root.st === "layout" || root.st === "charge" || root.st === "bt" || root.st === "done" || root.st === "info"
        Row {
            anchors.left: parent.left; anchors.leftMargin: 14
            anchors.verticalCenter: parent.verticalCenter
            spacing: 10
            Item {
                width: 22; height: 22; anchors.verticalCenter: parent.verticalCenter
                DSym { anchors.centerIn: parent; icon: root.flashIcon; size: 20; fill: root.st !== "done"
                      color: root.st === "charge" && Sys.charging ? "#30d158"
                           : root.st === "done" ? (root.flashOk ? "#30d158" : "#ff453a") : "#ffffff" }
            }
            DTxt { id: flashT; text: root.flashTitle; font.pixelSize: 14; font.weight: Font.DemiBold; anchors.verticalCenter: parent.verticalCenter
                  width: Math.min(implicitWidth, root.width - 140) }
        }
        Row {
            anchors.right: parent.right; anchors.rightMargin: 14
            anchors.verticalCenter: parent.verticalCenter
            spacing: 8
            DTxt { text: root.flashSub; font.pixelSize: 13; width: Math.min(implicitWidth, Math.max(60, root.width - flashT.width - (root.flashLevel >= 0 ? 110 : 76)))   // never over the title
                   color: root.st === "layout" || (root.st === "info" && root.flashAct) ? Theme.islandAccent : Qt.rgba(1, 1, 1, 0.66); font.weight: Font.DemiBold; anchors.verticalCenter: parent.verticalCenter }
            Rectangle {   // a battery that fills to its level
                visible: root.flashLevel >= 0
                width: 26; height: 13; radius: Theme.r(4)
                color: "transparent"; border.width: 1.2; border.color: Qt.rgba(1, 1, 1, 0.5)
                anchors.verticalCenter: parent.verticalCenter
                Rectangle {
                    Spring { id: fillB; target: root.st === "charge" || root.st === "bt" ? Math.max(0.05, root.flashLevel) : 0; k: 160; c: 20; precision: 0.002 }
                    x: 2; y: 2; height: parent.height - 4; radius: Theme.r(2)
                    width: (parent.width - 4) * Math.max(0, fillB.value)
                    color: Sys.charging && root.st === "charge" ? "#30d158" : "#ffffff"
                }
            }
        }
    }

    // ------------------------------------------------------------------ your phone
    component ShelfTabs: Row {   // Shelf | Phone
        spacing: 4
        height: 26
        Repeater {
            model: [["shelf", "inventory_2", "Shelf", Shelf.items.length], ["clip", "content_paste", "Clipboard", 0], ...(Phone.paired ? [["phone", "smartphone", "Phone", Phone.unread]] : [])]
            Rectangle {
                required property var modelData
                readonly property bool on: (Ui.shelfTab === "phone" && Phone.paired ? "phone" : Ui.shelfTab === "clip" ? "clip" : "shelf") === modelData[0]
                width: tabRow.implicitWidth + 20; height: 26; radius: Theme.r(13)
                color: on ? Qt.rgba(1, 1, 1, 0.18) : tabM.containsMouse ? Qt.rgba(1, 1, 1, 0.08) : "transparent"
                Row { id: tabRow; anchors.centerIn: parent; spacing: 5
                    DSym { icon: parent.parent.modelData[1]; size: 15; fill: parent.parent.on; anchors.verticalCenter: parent.verticalCenter }
                    DTxt { text: parent.parent.modelData[2]; font.pixelSize: 13; font.weight: parent.parent.on ? Font.DemiBold : Font.Normal; anchors.verticalCenter: parent.verticalCenter }
                    DTxt { visible: parent.parent.modelData[3] > 0; text: parent.parent.modelData[3]; font.pixelSize: 11; color: Qt.rgba(1, 1, 1, 0.5); anchors.verticalCenter: parent.verticalCenter } }
                MouseArea { id: tabM; anchors.fill: parent; hoverEnabled: true
                            onClicked: { Ui.shelfTab = parent.modelData[0]; if (parent.modelData[0] === "phone") { Phone.unread = 0; Phone.getShots(); Phone.camStatus(); }
                                         if (parent.modelData[0] === "clip") Shelf.loadClips(); } }
            }
        }
    }
    component LiveBtn: Rectangle {   // a round button on the hover card's live rows
        property string icon; property bool accent: false; signal clicked()
        width: 30; height: 30; radius: 15
        color: lbm.containsMouse ? Qt.rgba(1, 1, 1, 0.24) : accent ? Qt.rgba(1, 1, 1, 0.16) : Qt.rgba(1, 1, 1, 0.08)
        DSym { anchors.centerIn: parent; icon: parent.icon; size: 17; fill: true }
        MouseArea { id: lbm; anchors.fill: parent; hoverEnabled: true; onClicked: parent.clicked() }
    }
    component MRow: Row {   // a line on the morning card
        property string icon; property string text; property color tint: "#ffffff"
        visible: text !== ""
        spacing: 10
        DSym { icon: parent.icon; size: 18; fill: true; color: parent.tint; anchors.verticalCenter: parent.verticalCenter }
        DTxt { text: parent.text; font.pixelSize: 14; anchors.verticalCenter: parent.verticalCenter; elide: Text.ElideRight; width: Math.min(implicitWidth, 410) }
    }
    // press and pull a tile: it drags out into any app (the list never grabs it to scroll);
    // a plain click is `tapped`
    component DragMA: MouseArea {
        property Item dragItem
        property real p0x; property real p0y
        property bool dragging: false
        signal tapped(var m)
        onPressed: (m) => { p0x = m.x; p0y = m.y; dragging = false; }
        onPositionChanged: (m) => {
            if (!pressed || dragging || !dragItem || Math.abs(m.x - p0x) + Math.abs(m.y - p0y) < 10) return;
            dragging = true;
            root.dragOut(dragItem);
        }
        onReleased: if (dragItem) dragItem.Drag.active = false
        onClicked: (m) => { if (!dragging) tapped(m); dragging = false; }
        // the wheel over a tile scrolls its row
        onWheel: (w) => { const lv = dragItem?.ListView.view; if (lv) root.wheelList(lv, w); else w.accepted = false; }
    }
    // something is being dragged out of the island: the click-outside catcher steps aside (or every
    // drop would land on it) and the island's own drop zone ignores it, until the drag is over
    function dragOut(item) {
        Ui.islandDrag = true;
        dragEndT.restart();
        const done = () => { Ui.islandDrag = false; try { item.Drag.dragFinished.disconnect(done); } catch (e) {} };
        item.Drag.dragFinished.connect(done);
        item.Drag.active = true;
    }
    Timer { id: dragEndT; interval: 30000; onTriggered: Ui.islandDrag = false }   // never stuck
    // the wheel (or two fingers) scrolls the rows: sideways ones too
    function wheelList(lv, e) {
        const px = e.pixelDelta.y || e.pixelDelta.x;
        const d = px ? -px : -(e.angleDelta.y || e.angleDelta.x) / 120 * 110;
        if (lv.orientation === ListView.Horizontal)
            lv.contentX = Math.max(lv.originX, Math.min(lv.originX + Math.max(0, lv.contentWidth - lv.width), lv.contentX + d));
        else
            lv.contentY = Math.max(lv.originY, Math.min(lv.originY + Math.max(0, lv.contentHeight - lv.height), lv.contentY + d));
    }
    component Pill: Rectangle {
        property string icon; property string label; property color tint: Qt.rgba(1, 1, 1, 0.1); signal clicked()
        width: label ? pillRow.implicitWidth + 16 : 26; height: 26; radius: Theme.r(13)
        color: pillM.containsMouse ? Qt.lighter(tint, 1.6) : tint
        Row { id: pillRow; anchors.centerIn: parent; spacing: 4
            DSym { icon: parent.parent.icon; size: 14; anchors.verticalCenter: parent.verticalCenter }
            DTxt { visible: text !== ""; text: parent.parent.label; font.pixelSize: 12; anchors.verticalCenter: parent.verticalCenter } }
        MouseArea { id: pillM; anchors.fill: parent; hoverEnabled: true; onClicked: parent.clicked() }
    }
    component ReplyBar: Rectangle {   // type an answer to a phone message; Enter sends it
        id: rb
        property var target: root.replyNote
        height: 34; radius: Theme.r(17)
        color: Qt.rgba(1, 1, 1, 0.12)
        border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.14)
        visible: !!target
        onVisibleChanged: if (visible) { rin.text = ""; focusT.restart(); }
        Timer { id: focusT; interval: 60; onTriggered: rin.forceActiveFocus() }
        TextInput {
            id: rin
            anchors.left: parent.left; anchors.right: send.left; anchors.leftMargin: 14; anchors.rightMargin: 8
            anchors.verticalCenter: parent.verticalCenter
            color: "#ffffff"; font.family: Theme.font; font.pixelSize: 13; clip: true
            selectionColor: Theme.islandAccent
            Text { visible: !rin.text; textFormat: Text.PlainText; text: "Reply to " + (rb.target?.title || rb.target?.app || "") + "…"; color: Qt.rgba(1, 1, 1, 0.45)
                   font: rin.font; elide: Text.ElideRight; width: rin.width }
            Keys.onReturnPressed: rb.go()
            Keys.onEnterPressed: rb.go()
            Keys.onEscapePressed: root.replyNote = null
        }
        function go() {
            if (!rin.text.trim()) return;
            Phone.reply(target, rin.text);
            const who = target?.title || target?.app || "";
            root.replyNote = null;
            root.showFlash("info", "send", "Sent", who, -1, 1500);
        }
        Rectangle {
            id: send
            anchors.right: parent.right; anchors.rightMargin: 4; anchors.verticalCenter: parent.verticalCenter
            width: 26; height: 26; radius: 13; color: rin.text.trim() ? Theme.islandAccent : Qt.rgba(1, 1, 1, 0.12)
            DSym { anchors.centerIn: parent; icon: "arrow_upward"; size: 16 }
            MouseArea { anchors.fill: parent; onClicked: rb.go() }
        }
    }
    function noteIcon(n) {
        if (!n) return "";
        if (n.icon) return String(n.icon).startsWith("/") ? "file://" + n.icon : n.icon;
        return Quickshell.iconPath((n.app || "").toLowerCase(), "smartphone");
    }
    function ago(t) { const m = Math.round((Date.now() - t) / 60000); return m < 1 ? "now" : m < 60 ? m + " min" : m < 1440 ? Math.round(m / 60) + " h" : Qt.formatDate(new Date(t), "d MMM"); }

    Layer {   // a phone notification or call, just in
        id: pnL
        shown: root.st === "pnote"
        readonly property var n: root.pnote
        readonly property bool call: !!(n?.ev) && (!!n?.call || /call/i.test((n?.title ?? "") + (n?.text ?? "")))
        Item {
            anchors.fill: parent; anchors.margins: 14
            ClippingRectangle {
                id: pIco
                property bool noImg: !root.pnote?.icon
                width: 46; height: 46; radius: Theme.r(13); color: pnL.call ? "#30d158" : Qt.rgba(1, 1, 1, 0.1)
                Image { anchors.fill: parent; visible: !pnL.call && !pIco.noImg && status === Image.Ready; source: root.noteIcon(pnL.n); sourceSize: Qt.size(92, 92); asynchronous: true }
                DSym { anchors.centerIn: parent; visible: pnL.call || pIco.noImg; icon: pnL.call ? "call" : "smartphone"; size: 24; fill: true }
                Rectangle {   // the little phone badge: this came from your phone
                    anchors.right: parent.right; anchors.bottom: parent.bottom; width: 18; height: 18; radius: 9; color: Theme.island
                    DSym { anchors.centerIn: parent; icon: "smartphone"; size: 12 } }
            }
            Column {
                anchors.left: pIco.right; anchors.leftMargin: 12; anchors.right: pBtns.left; anchors.rightMargin: 8
                y: 1; spacing: 1
                DTxt { width: parent.width; text: (pnL.n?.app ?? "") + " · " + (pnL.n?.from || Phone.name); font.pixelSize: 11; color: Qt.rgba(1, 1, 1, 0.6) }
                DTxt { width: parent.width; text: pnL.n?.title ?? ""; font.pixelSize: 14; font.weight: Font.DemiBold }
                DTxt { width: parent.width; text: (pnL.n?.text ?? "").replace(/\n/g, " · "); font.pixelSize: 12; color: Qt.rgba(1, 1, 1, 0.72) }
            }
            Row {
                id: pBtns
                anchors.right: parent.right; y: 10
                spacing: 6
                // calls and KDE Connect's own events: their buttons (e.g. Mute)
                Repeater {
                    model: (root.pnote?.it?.n?.actions ?? []).filter(a => a.identifier !== "default").slice(0, 2)
                    Pill { required property var modelData; label: modelData.text; icon: "touch_app"
                           onClicked: { try { modelData.invoke(); } catch (e) {} root.flash = ""; } }
                }
                Pill { visible: !!root.pnote?.reply && !root.replyNote; icon: "reply"; label: "Reply"; tint: Theme.islandAccent
                       onClicked: root.replyNote = root.pnote }
                Pill { visible: !root.pnote?.ev; icon: "inventory_2"; onClicked: { Phone.keep(root.pnote); root.flash = ""; } }
            }
            ReplyBar { anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom; target: root.replyNote }
        }
    }

    Layer {   // the Phone page: your phone's screenshots and notifications; drop files to send them
        id: phoneL
        shown: root.st === "phone"
        Item {
            anchors.fill: parent; anchors.margins: 14
            ShelfTabs { id: phTabs }
            DTxt {
                anchors.right: parent.right; anchors.verticalCenter: shLbl.verticalCenter
                font.pixelSize: 11; color: Qt.rgba(1, 1, 1, 0.5)
                text: !Phone.near ? Phone.name + " · not nearby"
                    : Phone.name + (Phone.info.battery >= 0 ? " · " + Phone.info.battery + "%" + (Phone.info.charging ? " ⚡" : "") : "") + (Phone.info.net ? " · " + Phone.info.net : "")
            }
            Row {
                anchors.right: parent.right; anchors.verticalCenter: phTabs.verticalCenter
                spacing: 6
                visible: Phone.near && !root.dropHover
                Pill { icon: "ring_volume"; label: "Find"; onClicked: { Phone.ring(); root.showFlash("info", "ring_volume", Phone.name + " is ringing", "", -1, 1600); } }
                Pill { icon: Phone.camLive ? "videocam" : "videocam_off"; label: Phone.camLive ? "Camera on" : "Camera"; tint: Phone.camLive ? "#30d158" : Qt.rgba(1, 1, 1, 0.1)
                       onClicked: { if (Phone.camLive) Phone.camOff(); else if (Phone.cam.deps && Phone.cam.device) Phone.camOn("front"); else { Ui.shelf = false; Ui.openSettings("phone"); } } }
                Pill { icon: "content_paste_go"; label: "Clipboard"; onClicked: { Phone.sendClipboard(); root.showFlash("info", "content_paste_go", "Clipboard sent", Phone.name, -1, 1500); } }
            }
            // screenshots
            DTxt { id: shLbl; y: 36; text: root.dropHover ? "Let go to send it to " + Phone.name : "Screenshots"; font.pixelSize: 12; font.weight: Font.DemiBold; color: root.dropHover ? Theme.islandAccent : Qt.rgba(1, 1, 1, 0.7) }

            ListView {
                id: shotList
                anchors.top: shLbl.bottom; anchors.topMargin: 6
                width: parent.width; height: 82
                orientation: ListView.Horizontal; spacing: 8; clip: true
                boundsBehavior: Flickable.StopAtBounds; interactive: false
                WheelHandler { onWheel: (e) => root.wheelList(shotList, e) }
                model: Phone.shots
                delegate: Item {
                    id: st1
                    required property var modelData
                    width: 58; height: 82
                    ClippingRectangle {
                        anchors.fill: parent; radius: Theme.r(10); color: Qt.rgba(1, 1, 1, 0.08)
                        border.width: stm.containsMouse ? 2 : 0; border.color: Theme.islandAccent
                        Image { anchors.fill: parent; source: "file://" + st1.modelData.path; sourceSize: Qt.size(116, 164); fillMode: Image.PreserveAspectCrop; asynchronous: true }
                    }
                    Drag.dragType: Drag.Automatic
                    Drag.supportedActions: Qt.CopyAction
                    Drag.mimeData: ({ "text/uri-list": "file://" + encodeURI(st1.modelData.path) + "\r\n" })
                    Drag.imageSource: "file://" + st1.modelData.path
                    Drag.imageSourceSize: Qt.size(58, 82)
                    DragMA { id: stm; dragItem: st1; anchors.fill: parent; hoverEnabled: true; acceptedButtons: Qt.LeftButton | Qt.RightButton
                                onTapped: (m) => { if (m.button === Qt.RightButton) { Shelf.addPath(st1.modelData.path); } else { Ui.shelf = false; Ui.quickLook = st1.modelData.path; } } }
                }
                DTxt { visible: !Phone.shots.length; anchors.verticalCenter: parent.verticalCenter; font.pixelSize: 12; color: Qt.rgba(1, 1, 1, 0.5)
                       text: Phone.near ? "Looking for your phone's screenshots…" : "Your phone's screenshots show here when it's nearby." }
            }
            // notifications
            DTxt { id: ntLbl; anchors.top: shotList.bottom; anchors.topMargin: 10; text: "Notifications"; font.pixelSize: 12; font.weight: Font.DemiBold; color: Qt.rgba(1, 1, 1, 0.7) }
            DTxt { visible: Phone.notes.length > 0; anchors.right: parent.right; anchors.verticalCenter: ntLbl.verticalCenter; text: "Clear"; font.pixelSize: 11; color: clrM.containsMouse ? "#ffffff" : Qt.rgba(1, 1, 1, 0.5)
                   MouseArea { id: clrM; anchors.fill: parent; anchors.margins: -4; hoverEnabled: true; onClicked: Phone.clearNotes() } }
            ListView {
                id: noteList
                anchors.top: ntLbl.bottom; anchors.topMargin: 4; anchors.bottom: parent.bottom; anchors.bottomMargin: root.replyNote ? 40 : 0
                width: parent.width
                spacing: 2; clip: true
                boundsBehavior: Flickable.StopAtBounds; interactive: false
                WheelHandler { onWheel: (e) => root.wheelList(noteList, e) }
                model: Phone.notes
                delegate: Rectangle {
                    id: nr
                    required property var modelData
                    width: noteList.width; height: 44; radius: Theme.r(12)
                    color: nrm.containsMouse || nrBtns.hov ? Qt.rgba(1, 1, 1, 0.1) : "transparent"
                    opacity: modelData.live ? 1 : 0.62
                    Image { id: nri; x: 8; anchors.verticalCenter: parent.verticalCenter; width: 28; height: 28; source: root.noteIcon(nr.modelData); sourceSize: Qt.size(56, 56); asynchronous: true }
                    Column {
                        anchors.left: nri.right; anchors.leftMargin: 10; anchors.right: nrBtns.visible ? nrBtns.left : nrT.left; anchors.rightMargin: 8
                        anchors.verticalCenter: parent.verticalCenter
                        DTxt { width: parent.width; font.pixelSize: 12; font.weight: Font.DemiBold
                               text: nr.modelData.app + (nr.modelData.title && nr.modelData.title !== nr.modelData.app ? " · " + nr.modelData.title : "") }
                        DTxt { width: parent.width; font.pixelSize: 12; color: Qt.rgba(1, 1, 1, 0.7)
                               text: (nr.modelData.replied ? "↩ " + nr.modelData.replied + "  ·  " : "") + nr.modelData.text.replace(/\n/g, " · ") }
                    }
                    DTxt { id: nrT; visible: !nrBtns.visible; anchors.right: parent.right; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter
                           text: root.ago(nr.modelData.time); font.pixelSize: 11; color: Qt.rgba(1, 1, 1, 0.45) }
                    Drag.dragType: Drag.Automatic
                    Drag.supportedActions: Qt.CopyAction
                    readonly property string dragText: (nr.modelData.title ? nr.modelData.title + ": " : "") + nr.modelData.text
                    Drag.mimeData: ({ "text/plain;charset=utf-8": nr.dragText, "text/plain": nr.dragText, "UTF8_STRING": nr.dragText })
                    DragMA { id: nrm; dragItem: nr; anchors.fill: parent; hoverEnabled: true
                                onTapped: { Shelf.copy({ kind: "text", text: nr.modelData.text }); root.showFlash("info", "content_copy", "Copied", nr.modelData.app, -1, 1300); } }
                    Row {
                        id: nrBtns
                        property bool hov: b1.containsMouse || b2.containsMouse || b3.containsMouse
                        visible: nrm.containsMouse || hov
                        anchors.right: parent.right; anchors.rightMargin: 6; anchors.verticalCenter: parent.verticalCenter
                        spacing: 4
                        component RowBtn: Rectangle {
                            property string icon; property alias containsMouse: rbm.containsMouse; signal clicked()
                            width: 28; height: 28; radius: 14; color: rbm.containsMouse ? Qt.rgba(1, 1, 1, 0.24) : Qt.rgba(1, 1, 1, 0.1)
                            DSym { anchors.centerIn: parent; icon: parent.icon; size: 15 }
                            MouseArea { id: rbm; anchors.fill: parent; hoverEnabled: true; onClicked: parent.clicked() }
                        }
                        RowBtn { id: b1; visible: !!nr.modelData.reply && nr.modelData.live && Phone.near; icon: "reply"; onClicked: root.replyNote = nr.modelData }
                        RowBtn { id: b2; icon: "inventory_2"; onClicked: { Phone.keep(nr.modelData); root.showFlash("info", "inventory_2", "Kept on the shelf", nr.modelData.app, -1, 1400); } }
                        RowBtn { id: b3; icon: "close"; onClicked: Phone.dismiss(nr.modelData) }
                    }
                }
                DTxt { visible: !Phone.notes.length; y: 10; font.pixelSize: 12; color: Qt.rgba(1, 1, 1, 0.5); text: "Your phone's notifications land here, so you can read, answer or keep them." }
            }
            ReplyBar { anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom; target: root.replyNote }
        }
        Rectangle {   // dropping: a glowing edge
            anchors.fill: parent; radius: root.radius; color: "transparent"
            border.width: 2; border.color: Theme.islandAccent; visible: root.dropHover
        }
    }

    Layer {   // the shelf's Clipboard tab: what you copied lately (cliphist)
        shown: root.st === "clips"
        Item {
            anchors.fill: parent; anchors.margins: 14
            ShelfTabs { id: clTabs }
            DTxt { anchors.right: parent.right; anchors.verticalCenter: clTabs.verticalCenter; font.pixelSize: 11; color: Qt.rgba(1, 1, 1, 0.45)
                   text: Shelf.clips.length ? "Click to copy again · drag anywhere" : "" }
            DTxt {
                visible: Shelf.clips.length === 0
                anchors.top: clTabs.bottom; anchors.topMargin: 14; width: parent.width
                horizontalAlignment: Text.AlignHCenter; wrapMode: Text.WordWrap
                text: "Things you copy show up here."; font.pixelSize: 12; color: Qt.rgba(1, 1, 1, 0.6)
            }
            ListView {
                id: clipList
                visible: Shelf.clips.length > 0
                anchors.top: clTabs.bottom; anchors.topMargin: 10
                width: parent.width; height: 104
                orientation: ListView.Horizontal; spacing: 8; clip: true
                boundsBehavior: Flickable.StopAtBounds; interactive: false
                WheelHandler { onWheel: (e) => root.wheelList(clipList, e) }
                model: Shelf.clips
                delegate: Item {
                    id: ct
                    required property var modelData
                    width: modelData.kind === "image" ? 104 : 140; height: 104
                    Rectangle {
                        anchors.fill: parent; radius: Theme.r(14)
                        color: ctm.containsMouse ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(1, 1, 1, 0.06)
                        ClippingRectangle {
                            visible: ct.modelData.kind === "image"
                            anchors.fill: parent; anchors.margins: 6; radius: Theme.r(10); color: "transparent"
                            Image { anchors.fill: parent; source: ct.modelData.kind === "image" ? "file://" + ct.modelData.path : ""
                                    sourceSize: Qt.size(184, 184); fillMode: Image.PreserveAspectCrop; asynchronous: true }
                        }
                        DTxt {
                            visible: ct.modelData.kind === "text"
                            anchors.fill: parent; anchors.margins: 10
                            text: ct.modelData.text; font.pixelSize: 11; wrapMode: Text.Wrap; elide: Text.ElideRight; maximumLineCount: 6
                            color: Qt.rgba(1, 1, 1, 0.85)
                        }
                    }
                    Drag.dragType: Drag.Automatic
                    Drag.supportedActions: Qt.CopyAction
                    Drag.mimeData: ct.modelData.kind === "image" ? ({ "text/uri-list": "file://" + encodeURI(ct.modelData.path) + "\r\n" }) : ({ "text/plain;charset=utf-8": ct.modelData.text, "text/plain": ct.modelData.text, "UTF8_STRING": ct.modelData.text })
                    DragMA { id: ctm; dragItem: ct; anchors.fill: parent; hoverEnabled: true
                                onTapped: { Shelf.copyClip(ct.modelData); root.showFlash("info", "content_copy", "Copied again", ct.modelData.kind === "image" ? "Picture" : ct.modelData.text.split("\n")[0], -1, 1400); } }
                    Rectangle {   // keep it on the shelf
                        visible: ctm.containsMouse || ckm.containsMouse
                        anchors.right: parent.right; anchors.top: parent.top; anchors.margins: 4
                        width: 22; height: 22; radius: 11; color: ckm.containsMouse ? Theme.islandAccent : Qt.rgba(0.2, 0.2, 0.22, 0.95)
                        DSym { anchors.centerIn: parent; icon: "inventory_2"; size: 13 }
                        MouseArea { id: ckm; anchors.fill: parent; hoverEnabled: true
                                    onClicked: { Shelf.keepClip(ct.modelData); root.showFlash("info", "inventory_2", "Kept on the shelf", "", -1, 1200); } }
                    }
                }
            }
        }
    }

    Layer {   // the first time you're here each day: your day at a glance
        shown: root.st === "morning"
        Column {
            id: mornCol
            x: 20; y: 16; width: parent.width - 40
            spacing: 9
            readonly property int h: new Date().getHours()
            readonly property var w: Weather.now
            readonly property var games: Follow.teams.map(t => ({ t: t, g: Follow.games[t.id] }))
                .filter(x => x.g && x.g.start && new Date(x.g.start).toDateString() === new Date().toDateString())
            DTxt { text: (mornCol.h < 12 ? "Good morning" : mornCol.h < 18 ? "Good afternoon" : "Good evening"); font.pixelSize: 20; font.weight: Font.DemiBold }
            DTxt { text: Qt.formatDate(new Date(), "dddd, d MMMM"); font.pixelSize: 13; color: Qt.rgba(1, 1, 1, 0.6) }
            Item { width: 1; height: 2 }
            MRow { icon: mornCol.w.icon ?? "partly_cloudy_day"; tint: "#ffd60a"
                   text: mornCol.w.temp !== undefined ? mornCol.w.temp + "°, " + (mornCol.w.desc ?? "").toLowerCase() + (mornCol.w.feels !== mornCol.w.temp ? " · feels " + mornCol.w.feels + "°" : "") : "" }
            MRow { icon: "alarm"; tint: "#ff9f0a"; text: Atlas.nextMinutes > 0 ? "A reminder in " + (Atlas.nextMinutes >= 60 ? Math.round(Atlas.nextMinutes / 60) + " h" : Atlas.nextMinutes + " min") : "" }
            MRow { icon: "event"; tint: "#0a84ff"
                   readonly property var evs: Ui.calIsland ? Agenda.today.filter(e => !e.allDay && e.end > Date.now()) : []
                   text: !evs.length ? "" : (evs.length === 1 ? "1 event today: " : evs.length + " events today, first: ") + evs[0].title + " at " + Qt.formatTime(new Date(evs[0].start), Ui.timeFmt) }
            Repeater {
                model: mornCol.games
                MRow { required property var modelData; icon: Follow.icon(modelData.t.sport); tint: "#30d158"
                       text: Follow.line(modelData.g) + " · " + Qt.formatTime(new Date(modelData.g.start), Ui.timeFmt) }
            }
            MRow { icon: "smartphone"; text: Phone.near ? Phone.name + (Phone.info.battery >= 0 ? " · " + Phone.info.battery + "%" + (Phone.info.charging ? " charging" : "") : "") : "" }
            MRow { icon: "notifications"; text: Notifs.list.length ? Notifs.list.length + (Notifs.list.length === 1 ? " notification" : " notifications") + (Phone.unread ? " · " + Phone.unread + " from your phone" : "") : "" }
            MRow { visible: Sys.hasBattery; icon: "battery_5_bar"; text: Math.round(Sys.battery * 100) + "% battery" + (Sys.charging ? ", charging" : "") }
        }
    }

    Layer {   // back after a few hours: what you had in front (services/Where.qml)
        shown: root.st === "where"
        Column {
            id: whereCol
            x: 20; y: 16; width: parent.width - 40
            spacing: 9
            readonly property var s: Where.shown
            DTxt { text: "Where you left off"; font.pixelSize: 20; font.weight: Font.DemiBold }
            DTxt { text: whereCol.s ? Where.when(whereCol.s.t) : ""; font.pixelSize: 13; color: Qt.rgba(1, 1, 1, 0.6) }
            Item { width: 1; height: 2 }
            MRow { icon: "code"; tint: "#30d158"; width: parent.width; text: whereCol.s?.project ? whereCol.s.project.name + (whereCol.s.project.branch ? " · " + whereCol.s.project.branch : "") : "" }
            MRow { icon: "description"; tint: "#0a84ff"; width: parent.width; text: whereCol.s?.file ?? "" }
            MRow { icon: "public"; tint: "#ff9f0a"; width: parent.width; text: whereCol.s?.page?.title ?? "" }
            MRow { icon: "apps"; width: parent.width; text: whereCol.s?.app ?? "" }
            Item { visible: Where.canBring; width: 1; height: 1 }
            Rectangle {
                visible: Where.canBring
                width: whB.implicitWidth + 30; height: 32; radius: Theme.r(16)
                color: whM.pressed ? Qt.darker(Theme.islandAccent, 1.2) : Theme.islandAccent
                Txt { id: whB; anchors.centerIn: parent; text: "Bring it back"; font.pixelSize: 13; font.weight: Font.DemiBold; color: Theme.onAccent }
                MouseArea { id: whM; anchors.fill: parent; onClicked: { root.flash = ""; Where.bring(); } }
            }
        }
    }

    Layer {   // the shelf: things you keep for later
        id: shelfL
        shown: root.st === "shelf"
        function iconFor(it) {
            if (it.kind === "text" || it.kind === "note" || !it.path) return "text-x-generic";
            if (it.kind === "link") return "text-html";
            const p = it.path.toLowerCase();
            return /\/$|^[^.]*$/.test(p.split("/").pop()) ? "folder"
                 : /\.pdf$/.test(p) ? "application-pdf"
                 : /\.(mp4|mkv|webm|mov|avi)$/.test(p) ? "video-x-generic"
                 : /\.(mp3|flac|ogg|wav|m4a|opus)$/.test(p) ? "audio-x-generic"
                 : /\.(zip|rar|7z|tar|gz|xz|zst)$/.test(p) ? "package-x-generic"
                 : /\.(docx?|odt|rtf)$/.test(p) ? "x-office-document"
                 : /\.(xlsx?|ods|csv)$/.test(p) ? "x-office-spreadsheet"
                 : /\.(pptx?|odp)$/.test(p) ? "x-office-presentation"
                 : /\.(deb|rpm|appimage|pkg\.tar\.zst)$/.test(p) ? "system-software-install"
                 : /\.(txt|md|json|py|js|qml|cs|c|cpp|h|sh|lua|toml|ya?ml|xml|html|css)$/.test(p) ? "text-x-generic"
                 : "unknown";
        }
        Item {
            anchors.fill: parent; anchors.margins: 14
            Row {
                id: shHead
                width: parent.width; height: 26
                spacing: 8
                DSym { visible: root.dropHover; icon: "inventory_2"; size: 18; fill: true; anchors.verticalCenter: parent.verticalCenter }
                DTxt { visible: root.dropHover; text: "Drop to keep it here"; font.pixelSize: 15; font.weight: Font.DemiBold; anchors.verticalCenter: parent.verticalCenter }
                ShelfTabs { visible: !root.dropHover }
            }
            Row {
                anchors.right: parent.right; anchors.verticalCenter: shHead.verticalCenter
                spacing: 6
                visible: !root.dropHover
                Repeater {
                    model: [["content_paste", "Paste", () => Shelf.paste()], ...(Shelf.items.length ? [["delete_sweep", "Clear", () => Shelf.clear()]] : [])]
                    Rectangle {
                        required property var modelData
                        width: shb.implicitWidth + 16; height: 26; radius: Theme.r(13)
                        color: shbm.containsMouse ? Qt.rgba(1, 1, 1, 0.2) : Qt.rgba(1, 1, 1, 0.1)
                        Row { id: shb; anchors.centerIn: parent; spacing: 4
                            DSym { icon: parent.parent.modelData[0]; size: 14; anchors.verticalCenter: parent.verticalCenter }
                            DTxt { text: parent.parent.modelData[1]; font.pixelSize: 12; anchors.verticalCenter: parent.verticalCenter } }
                        MouseArea { id: shbm; anchors.fill: parent; hoverEnabled: true; onClicked: parent.modelData[2]() }
                    }
                }
            }
            DTxt {
                visible: Shelf.items.length === 0
                anchors.top: shHead.bottom; anchors.topMargin: 14; width: parent.width
                horizontalAlignment: Text.AlignHCenter; wrapMode: Text.WordWrap; elide: Text.ElideNone
                text: root.dropHover ? "Let go to keep it" : "Drag files, pictures or text onto the island to keep them here.\nOr copy something and press Paste."
                font.pixelSize: 12; color: Qt.rgba(1, 1, 1, 0.6)
            }
            ListView {
                id: shList
                visible: Shelf.items.length > 0
                anchors.top: shHead.bottom; anchors.topMargin: 10
                width: parent.width; height: 104
                orientation: ListView.Horizontal; spacing: 8; clip: true
                boundsBehavior: Flickable.StopAtBounds; interactive: false
                WheelHandler { onWheel: (e) => root.wheelList(shList, e) }
                model: Shelf.items
                delegate: Item {
                    id: tile
                    required property var modelData
                    width: 84; height: 104
                    readonly property string uri: Shelf.uri(modelData)
                    Rectangle {
                        id: tileBg
                        anchors.fill: parent; radius: Theme.r(14)
                        color: tile.modelData.kind === "note" ? (tm2.containsMouse ? "#ffe066" : "#ffd60a")
                             : tm2.containsMouse ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(1, 1, 1, 0.06)
                        // the picture itself, or the file's icon
                        Image {
                            id: thumb
                            visible: tile.modelData.kind === "image" && status === Image.Ready
                            x: 10; y: 8; width: 64; height: 64
                            source: tile.modelData.kind === "image" ? "file://" + tile.modelData.path : ""
                            sourceSize: Qt.size(128, 128); fillMode: Image.PreserveAspectCrop; asynchronous: true; smooth: true
                            layer.enabled: true
                        }
                        IconImage {
                            visible: !thumb.visible && tile.modelData.kind !== "text" && tile.modelData.kind !== "note"
                            x: 14; y: 10; implicitSize: 56
                            source: Quickshell.iconPath(shelfL.iconFor(tile.modelData), "unknown")
                        }
                        DTxt {   // a text snippet shows its words
                            visible: tile.modelData.kind === "text" || tile.modelData.kind === "note"
                            x: 8; y: 8; width: 68; height: tile.modelData.kind === "note" ? 86 : 64
                            text: tile.modelData.text ?? ""; font.pixelSize: tile.modelData.kind === "note" ? 11 : 10; wrapMode: Text.Wrap; elide: Text.ElideRight
                            maximumLineCount: tile.modelData.kind === "note" ? 6 : 5; color: tile.modelData.kind === "note" ? "#1c1c1e" : Qt.rgba(1, 1, 1, 0.8)
                            font.weight: tile.modelData.kind === "note" ? Font.Medium : Font.Normal
                        }
                        DTxt {
                            anchors.bottom: parent.bottom; anchors.bottomMargin: 8
                            x: 6; width: parent.width - 12; horizontalAlignment: Text.AlignHCenter
                            visible: tile.modelData.kind !== "note"
                            text: tile.modelData.name; font.pixelSize: 11; elide: Text.ElideMiddle
                        }
                    }
                    // drag it out into any app (a file goes as a file, text as text)
                    Drag.dragType: Drag.Automatic
                    Drag.supportedActions: Qt.CopyAction
                    Drag.mimeData: tile.uri ? ({ "text/uri-list": tile.uri + "\r\n" }) : ({ "text/plain;charset=utf-8": (tile.modelData.text ?? ""), "text/plain": (tile.modelData.text ?? ""), "UTF8_STRING": (tile.modelData.text ?? "") })
                    DragMA {
                        id: tm2
                        dragItem: tile
                        anchors.fill: parent; hoverEnabled: true
                        acceptedButtons: Qt.LeftButton | Qt.RightButton
                        // click: look at it (files) or copy it (text); double-click: open it; right-click: copy
                        onTapped: (m) => {
                            if (m.button === Qt.RightButton || tile.modelData.kind === "text" || tile.modelData.kind === "note") {
                                Shelf.copy(tile.modelData);
                                root.showFlash("info", "content_copy", "Copied", tile.modelData.name, -1, 1400);
                            } else if (tile.modelData.kind === "link") Quickshell.execDetached(["xdg-open", tile.modelData.text]);
                            else { Ui.shelf = false; Ui.quickLook = tile.modelData.path; }
                        }
                        onDoubleClicked: if (tile.modelData.path) { Ui.shelf = false; Ui.quickLook = ""; Quickshell.execDetached(["xdg-open", tile.modelData.path]); }
                    }
                    Rectangle {   // send it to your phone (KDE Connect)
                        visible: Phone.near && !!tile.modelData.path && (tm2.containsMouse || pm3.containsMouse || xm.containsMouse)
                        anchors.left: parent.left; anchors.top: parent.top; anchors.margins: 3
                        width: 20; height: 20; radius: 10; color: pm3.containsMouse ? Theme.islandAccent : Qt.rgba(0.2, 0.2, 0.22, 0.95)
                        DSym { anchors.centerIn: parent; icon: "send_to_mobile"; size: 13 }
                        MouseArea { id: pm3; anchors.fill: parent; hoverEnabled: true
                                    onClicked: { Phone.share(tile.modelData.path); root.showFlash("info", "send_to_mobile", "Sent to " + (Phone.info.name ?? "phone"), tile.modelData.name, -1, 1800); } }
                    }
                    Rectangle {   // take it off the shelf
                        visible: tm2.containsMouse || xm.containsMouse || pm3.containsMouse
                        anchors.right: parent.right; anchors.top: parent.top; anchors.margins: 3
                        width: 20; height: 20; radius: 10; color: xm.containsMouse ? "#ff453a" : Qt.rgba(0.2, 0.2, 0.22, 0.95)
                        DSym { anchors.centerIn: parent; icon: "close"; size: 13 }
                        MouseArea { id: xm; anchors.fill: parent; hoverEnabled: true; onClicked: Shelf.remove(tile.modelData.id) }
                    }
                }
            }
        }
        Rectangle {   // dropping: a glowing edge
            anchors.fill: parent; radius: root.radius; color: "transparent"
            border.width: 2; border.color: Theme.islandAccent; visible: root.dropHover
        }
    }

    Layer {   // a screenshot / copied picture: drag it anywhere
        shown: root.st === "snap"
        ClippingRectangle {
            id: snapThumb
            x: 12; anchors.verticalCenter: parent.verticalCenter
            width: 124; height: 72; radius: Theme.r(12); color: Qt.rgba(1, 1, 1, 0.08)
            Image { anchors.fill: parent; source: root.snapPath ? "file://" + root.snapPath : ""; fillMode: Image.PreserveAspectCrop
                    asynchronous: true; sourceSize: Qt.size(248, 144); cache: false }
        }
        Column {
            anchors.left: snapThumb.right; anchors.leftMargin: 14; anchors.right: parent.right; anchors.rightMargin: 12
            anchors.verticalCenter: parent.verticalCenter
            spacing: 6
            DTxt { text: root.snapKind === "shot" ? "Screenshot" : root.snapKind === "hidden" ? "Private things covered" : root.snapKind === "file" ? "Screenshot saved" : root.snapKind === "phone" ? "From " + Phone.name : "Picture copied"; font.pixelSize: 14; font.weight: Font.DemiBold }
            DTxt { text: "Drag it anywhere · click to look"; font.pixelSize: 11; color: Qt.rgba(1, 1, 1, 0.6) }
            Row {
                spacing: 6
                component SnapBtn: Rectangle {
                    property string icon; property string label; signal clicked()
                    width: sbr.implicitWidth + 16; height: 26; radius: Theme.r(13)
                    color: sbm.containsMouse ? Qt.rgba(1, 1, 1, 0.22) : Qt.rgba(1, 1, 1, 0.1)
                    Row { id: sbr; anchors.centerIn: parent; spacing: 4
                        DSym { icon: parent.parent.icon; size: 14; anchors.verticalCenter: parent.verticalCenter }
                        DTxt { text: parent.parent.label; font.pixelSize: 12; anchors.verticalCenter: parent.verticalCenter } }
                    MouseArea { id: sbm; anchors.fill: parent; hoverEnabled: true; onClicked: parent.clicked() }
                }
                SnapBtn { icon: "edit"; label: "Mark up"; onClicked: { root.flash = ""; Quickshell.execDetached(["swappy", "-f", root.snapPath, "-o", root.snapPath]); } }
                SnapBtn { icon: "visibility_off"; label: "Hide"; visible: root.snapKind !== "hidden"; onClicked: { root.flash = ""; Redact.start(root.snapPath); } }
                SnapBtn { icon: "save"; label: "Save"; visible: root.snapKind !== "file" && root.snapKind !== "phone"
                          onClicked: { Quickshell.execDetached(["sh", "-c", 'd="$(xdg-user-dir PICTURES)/Screenshots"; mkdir -p "$d"; cp "$1" "$d/Screenshot_$(date +%Y-%m-%d_%H.%M.%S).png"', "_", root.snapPath]);
                                       root.showFlash("info", "save", "Saved", "Pictures › Screenshots", -1, 1600); } }
                SnapBtn { icon: "inventory_2"; label: "Keep"; onClicked: { Shelf.addPath(root.snapPath); root.flash = ""; } }
            }
        }
    }

    SystemClock { id: peekClock; precision: SystemClock.Minutes; enabled: root.st === "peek" }
    Layer {   // hover card: weather, battery, your phone, focus
        id: peekL
        shown: root.st === "peek"
        readonly property var w: Weather.now
        readonly property var bat: UPower.displayDevice
        function dur(s) { const h = Math.floor(s / 3600), m = Math.round((s % 3600) / 60); return h > 0 ? h + " h " + m + " min" : m + " min"; }
        Column {
            id: peekCol
            x: 18; y: 14; width: parent.width - 36
            spacing: 10
            Item {   // time + date | weather
                width: parent.width; height: 30
                Row { anchors.verticalCenter: parent.verticalCenter; spacing: 10
                    DTxt { text: Qt.formatTime(peekClock.date, Ui.timeFmt); font.pixelSize: 22; font.weight: Font.DemiBold; anchors.verticalCenter: parent.verticalCenter }
                    DTxt { text: Qt.formatDate(peekClock.date, "dddd, d MMM"); font.pixelSize: 13; color: Qt.rgba(1, 1, 1, 0.66); anchors.verticalCenter: parent.verticalCenter } }
                Row { anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter; spacing: 6; visible: peekL.w.temp !== undefined
                    DSym { icon: peekL.w.icon ?? "partly_cloudy_day"; size: 20; fill: true; color: "#ffd60a"; anchors.verticalCenter: parent.verticalCenter }
                    DTxt { text: (peekL.w.temp ?? "") + "°"; font.pixelSize: 18; font.weight: Font.DemiBold; anchors.verticalCenter: parent.verticalCenter }
                    DTxt { text: peekL.w.place ?? ""; font.pixelSize: 12; color: Qt.rgba(1, 1, 1, 0.6); anchors.verticalCenter: parent.verticalCenter } }
            }
            // ---- what's running right now, with its controls
            Rectangle {   // music
                visible: Media.has
                width: parent.width; height: 48; radius: Theme.r(14); color: Qt.rgba(1, 1, 1, 0.07)
                ClippingRectangle { id: pArt; x: 8; anchors.verticalCenter: parent.verticalCenter; width: 34; height: 34; radius: Theme.r(9); color: "#333"
                    Image { anchors.fill: parent; source: Media.art; fillMode: Image.PreserveAspectCrop; asynchronous: true } }
                Column {
                    anchors.left: pArt.right; anchors.leftMargin: 10; anchors.right: pMedBtns.left; anchors.rightMargin: 8; anchors.verticalCenter: parent.verticalCenter
                    DTxt { width: parent.width; text: Media.title; font.pixelSize: 13; font.weight: Font.DemiBold }
                    DTxt { width: parent.width; text: Lyrics.current || Media.artist; font.pixelSize: 12; color: Lyrics.current ? Theme.islandAccent : Qt.rgba(1, 1, 1, 0.62) }
                }
                Row { id: pMedBtns; anchors.right: parent.right; anchors.rightMargin: 8; anchors.verticalCenter: parent.verticalCenter; spacing: 4
                    LiveBtn { icon: "skip_previous"; onClicked: Media.prev() }
                    LiveBtn { icon: Media.playing ? "pause" : "play_arrow"; accent: true; onClicked: Media.toggle() }
                    LiveBtn { icon: "skip_next"; onClicked: Media.next() }
                    LiveBtn { icon: "open_in_full"; onClicked: { Ui.timerBig = false; Ui.mediaBig = true; } } }
            }
            Rectangle {   // timer / focus round
                visible: Countdown.active
                width: parent.width; height: 44; radius: Theme.r(14); color: Qt.rgba(1, 1, 1, 0.07)
                TimerRing { id: pRing; x: 12; anchors.verticalCenter: parent.verticalCenter; size: 22; tint: Countdown.paused ? Qt.rgba(1, 1, 1, 0.5) : "#ff9f0a" }
                DTxt { anchors.left: pRing.right; anchors.leftMargin: 10; anchors.verticalCenter: parent.verticalCenter; font.pixelSize: 14; font.weight: Font.DemiBold
                       font.features: { "tnum": 1 }; text: Countdown.fmt(Countdown.remaining) + (Countdown.label ? "   " : "") }
                DTxt { anchors.left: pRing.right; anchors.leftMargin: 74; anchors.right: pTBtns.left; anchors.verticalCenter: parent.verticalCenter
                       font.pixelSize: 12; color: Qt.rgba(1, 1, 1, 0.62); text: Countdown.label }
                Row { id: pTBtns; anchors.right: parent.right; anchors.rightMargin: 8; anchors.verticalCenter: parent.verticalCenter; spacing: 4
                    LiveBtn { icon: "add"; visible: !Countdown.focus; onClicked: Countdown.add(60000) }
                    LiveBtn { icon: Countdown.paused ? "play_arrow" : "pause"; accent: true; onClicked: Countdown.toggle() }
                    LiveBtn { icon: "close"; onClicked: Countdown.cancel() } }
            }
            Rectangle {   // a download, an install, a live score…
                visible: !!Activities.top
                width: parent.width; height: 40; radius: Theme.r(14); color: Qt.rgba(1, 1, 1, 0.07)
                DSym { id: pActI; x: 12; anchors.verticalCenter: parent.verticalCenter; icon: Activities.top?.icon || "downloading"; size: 19; color: Activities.top?.kind === "score" ? "#30d158" : Theme.islandAccent }
                DTxt { anchors.left: pActI.right; anchors.leftMargin: 10; anchors.right: pActR.left; anchors.rightMargin: 8; anchors.verticalCenter: parent.verticalCenter
                       font.pixelSize: 13; text: (Activities.top?.title ?? "") + (Activities.items.length > 1 ? "  +" + (Activities.items.length - 1) : "") }
                Row { id: pActR; anchors.right: parent.right; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter; spacing: 6
                    DTxt { anchors.verticalCenter: parent.verticalCenter; font.pixelSize: 12; color: Theme.islandAccent; font.weight: Font.DemiBold
                           text: (Activities.top?.progress ?? -1) >= 0 ? Math.round(Activities.top.progress * 100) + "%" : (Activities.top?.sub ?? "") }
                    LiveBtn { visible: Activities.top?.kind === "phonecam"; icon: "stop"; onClicked: { if (Activities.top.id === "phonecam") Phone.camOff(); else Phone.micOff(); } }
                    LiveBtn { visible: Activities.top?.kind === "copy"; icon: "close"; onClicked: Activities.cancel(Activities.top.id) }
                    LiveBtn { visible: Activities.top?.id === "dictate" && Dictate.stage === "listening"; icon: "stop"; accent: true; onClicked: Dictate.stop() } }
            }
            Rectangle {   // screen recording
                visible: Sys.recording
                width: parent.width; height: 40; radius: Theme.r(14); color: Qt.rgba(1, 0.27, 0.23, 0.16)
                Rectangle { id: pRec; x: 14; anchors.verticalCenter: parent.verticalCenter; width: 12; height: 12; radius: 6; color: "#ff453a" }
                DTxt { anchors.left: pRec.right; anchors.leftMargin: 10; anchors.verticalCenter: parent.verticalCenter; text: "Recording the screen"; font.pixelSize: 13 }
                LiveBtn { anchors.right: parent.right; anchors.rightMargin: 8; anchors.verticalCenter: parent.verticalCenter; icon: "stop"; onClicked: Sys.stopRecording() }
            }
            Rectangle {   // the Wi-Fi wants a sign-in
                visible: Portal.waiting
                width: parent.width; height: 44; radius: Theme.r(14); color: Qt.rgba(1, 1, 1, 0.07)
                DSym { id: pPor; x: 12; anchors.verticalCenter: parent.verticalCenter; icon: "captive_portal"; size: 19; color: "#ff9f0a" }
                DTxt { anchors.left: pPor.right; anchors.leftMargin: 10; anchors.right: pPorB.left; anchors.rightMargin: 8; anchors.verticalCenter: parent.verticalCenter; font.pixelSize: 13; text: (Sys.ssid || "This Wi-Fi") + " wants you to sign in" }
                LiveBtn { id: pPorB; anchors.right: parent.right; anchors.rightMargin: 8; anchors.verticalCenter: parent.verticalCenter; icon: "open_in_new"; accent: true; onClicked: Portal.open() }
            }
            Repeater {   // your notes for the project or app you're in (services/Later.qml)
                model: Later.hereNotes.slice(0, 3)
                Rectangle {
                    id: pNote
                    required property var modelData
                    width: peekCol.width; height: Math.max(44, pNoteT.implicitHeight + 20); radius: Theme.r(14); color: Qt.rgba(1, 1, 1, 0.07)
                    DSym { id: pNoteI; x: 12; anchors.verticalCenter: parent.verticalCenter; icon: "sticky_note_2"; size: 19; color: Theme.islandAccent }
                    DTxt { id: pNoteT; anchors.left: pNoteI.right; anchors.leftMargin: 10; anchors.right: pNoteB.left; anchors.rightMargin: 8; anchors.verticalCenter: parent.verticalCenter; font.pixelSize: 13
                           wrapMode: Text.Wrap; maximumLineCount: 6; text: pNote.modelData.text }
                    LiveBtn { id: pNoteB; anchors.right: parent.right; anchors.rightMargin: 8; anchors.verticalCenter: parent.verticalCenter; icon: "check"; accent: true; onClicked: Later.done(pNote.modelData.id) }
                }
            }
            Rectangle {   // on the phone's internet: how much it was
                visible: NetUse.phone && !!NetUse.now?.dev
                width: parent.width; height: 44; radius: Theme.r(14); color: Qt.rgba(1, 1, 1, 0.07)
                DSym { id: pNet; x: 12; anchors.verticalCenter: parent.verticalCenter; icon: "data_usage"; size: 19; color: Theme.islandAccent }
                DTxt { anchors.left: pNet.right; anchors.leftMargin: 10; anchors.right: pNetB.left; anchors.rightMargin: 8; anchors.verticalCenter: parent.verticalCenter; font.pixelSize: 13
                       text: "Phone's internet   " + NetUse.size(NetUse.now?.used ?? 0) + " used" }
                LiveBtn { id: pNetB; anchors.right: parent.right; anchors.rightMargin: 8; anchors.verticalCenter: parent.verticalCenter; icon: "open_in_new"; onClicked: Ui.openSettings("net") }
            }
            Repeater {   // USB sticks: open, eject
                model: Usb.list
                Rectangle {
                    id: pUsb
                    required property var modelData
                    width: peekCol.width; height: 44; radius: Theme.r(14); color: Qt.rgba(1, 1, 1, 0.07)
                    DSym { id: pUsbI; x: 12; anchors.verticalCenter: parent.verticalCenter; icon: "usb"; size: 19; color: Theme.islandAccent }
                    DTxt { anchors.left: pUsbI.right; anchors.leftMargin: 10; anchors.right: pUsbB.left; anchors.rightMargin: 8; anchors.verticalCenter: parent.verticalCenter; font.pixelSize: 13
                           text: pUsb.modelData.name + "   " + (Usb.ejecting === pUsb.modelData.dev ? "Finishing…" : Usb.line(pUsb.modelData)) }
                    Row { id: pUsbB; anchors.right: parent.right; anchors.rightMargin: 8; anchors.verticalCenter: parent.verticalCenter; spacing: 4
                        LiveBtn { icon: "folder_open"; onClicked: Usb.open(pUsb.modelData.dev) }
                        LiveBtn { icon: "eject"; accent: true; onClicked: Usb.eject(pUsb.modelData.dev) } }
                }
            }
            Row {   // battery (+ time left) and the next reminder
                spacing: 8
                DSym { visible: Sys.hasBattery; icon: Sys.charging ? "battery_charging_full" : "battery_5_bar"; size: 17; color: Sys.charging ? "#30d158" : "#ffffff"; anchors.verticalCenter: parent.verticalCenter }
                DTxt { visible: Sys.hasBattery; anchors.verticalCenter: parent.verticalCenter; font.pixelSize: 13
                       readonly property var d: peekL.bat
                       text: Math.round(Sys.battery * 100) + "%" + (Sys.charging ? ((d?.timeToFull ?? 0) > 60 ? " · full in " + peekL.dur(d.timeToFull) : " · charging")
                                                                   : Charger.weak ? " · the charger is too weak" : (d?.timeToEmpty ?? 0) > 60 ? " · " + peekL.dur(d.timeToEmpty) + " left" : "") }
                DTxt { visible: root.hasReminder; anchors.verticalCenter: parent.verticalCenter; font.pixelSize: 13; color: Theme.islandAccent; text: (Sys.hasBattery ? "   " : "") + "⏰ in " + Atlas.nextMinutes + " min" }
            }
            Row {   // the next calendar event (today or tomorrow)
                visible: Ui.calIsland && !!Agenda.next && Agenda.next.start - Agenda.now < 36 * 3600000
                spacing: 8
                DSym { icon: "event"; size: 17; color: Agenda.minutes === 0 ? "#30d158" : "#ffffff"; anchors.verticalCenter: parent.verticalCenter }
                DTxt { anchors.verticalCenter: parent.verticalCenter; font.pixelSize: 13; width: Math.min(implicitWidth, peekCol.width - 120); elide: Text.ElideRight
                       text: !Agenda.next ? "" : Agenda.next.title + " · " + (Agenda.minutes === 0 ? "now" : Agenda.minutes <= 60 ? "in " + Agenda.minutes + " min" : Agenda.when(Agenda.next)) }
                Rectangle { visible: !!Agenda.next?.join; width: joinT.implicitWidth + 20; height: 24; radius: Theme.r(12); color: jm.containsMouse ? "#3ddc6a" : "#30d158"; anchors.verticalCenter: parent.verticalCenter
                    DTxt { id: joinT; anchors.centerIn: parent; text: "Join"; font.pixelSize: 12; font.weight: Font.DemiBold; color: "#06240f" }
                    MouseArea { id: jm; anchors.fill: parent; hoverEnabled: true; onClicked: Agenda.join(Agenda.next) } }
            }
            Row {   // your phone
                visible: Phone.paired
                spacing: 8
                DSym { icon: "smartphone"; size: 17; anchors.verticalCenter: parent.verticalCenter }
                DTxt { anchors.verticalCenter: parent.verticalCenter; font.pixelSize: 13
                       text: (Phone.info.name ?? "Phone") + (Phone.near ? (Phone.info.battery >= 0 ? " · " + Phone.info.battery + "%" + (Phone.info.charging ? " charging" : "") : " · nearby") : " · not nearby") }
            }
            Row {   // the next game of a team you follow
                visible: !!Follow.next
                spacing: 8
                DSym { icon: Follow.icon(Follow.next?.t.sport ?? ""); size: 17; anchors.verticalCenter: parent.verticalCenter }
                DTxt { anchors.verticalCenter: parent.verticalCenter; font.pixelSize: 13
                       text: !Follow.next ? "" : Follow.next.g.state === "in" ? Follow.line(Follow.next.g) + " · " + Follow.next.g.clock
                             : Follow.line(Follow.next.g) + " · " + Qt.formatDateTime(new Date(Follow.next.g.start), "ddd d MMM, HH:mm") }
            }
            Flow {   // quick things
                width: parent.width
                spacing: 6
                component PeekBtn: Rectangle {
                    property string icon; property string label; signal clicked()
                    width: pbr.implicitWidth + 18; height: 28; radius: Theme.r(14)
                    color: pbm.containsMouse ? Qt.rgba(1, 1, 1, 0.22) : Qt.rgba(1, 1, 1, 0.1)
                    Row { id: pbr; anchors.centerIn: parent; spacing: 5
                        DSym { icon: parent.parent.icon; size: 15; anchors.verticalCenter: parent.verticalCenter }
                        DTxt { text: parent.parent.label; font.pixelSize: 12; anchors.verticalCenter: parent.verticalCenter } }
                    MouseArea { id: pbm; anchors.fill: parent; hoverEnabled: true; onClicked: parent.clicked() }
                }
                PeekBtn { icon: "center_focus_strong"; label: Countdown.focus ? "End focus" : "Focus 25 min"
                          onClicked: Countdown.focus ? Countdown.cancel() : Countdown.focusStart(25) }
                PeekBtn { icon: "inventory_2"; label: Shelf.items.length ? "Shelf · " + Shelf.items.length : "Shelf"
                          onClicked: { Ui.closeAll(); Ui.shelfTab = "shelf"; Ui.shelfScreen = root.screenWin?.screen?.name ?? ""; Ui.shelf = true; } }
                PeekBtn { icon: "content_paste"; label: "Clipboard"
                          onClicked: { Ui.closeAll(); Ui.shelfTab = "clip"; Shelf.loadClips(); Ui.shelfScreen = root.screenWin?.screen?.name ?? ""; Ui.shelf = true; } }
                PeekBtn { visible: Phone.paired; icon: "smartphone"; label: "Phone"
                          onClicked: { Ui.closeAll(); Ui.shelfTab = "phone"; Phone.unread = 0; Ui.shelfScreen = root.screenWin?.screen?.name ?? ""; Ui.shelf = true; } }
                PeekBtn { visible: !Sys.ssid && !!Phone.hotspotName; icon: "wifi_tethering"; label: Phone.joining ? "Connecting…" : "Phone hotspot"; onClicked: Phone.hotspot() }
            }
        }
    }

    Layer {   // notification
        shown: root.st === "note"
        Row {
            anchors.fill: parent; anchors.margins: 14
            spacing: 12
            ClippingRectangle {
                width: root.noteSize === "compact" ? 28 : 48; height: width; radius: Theme.r(root.noteSize === "compact" ? 8 : 13); anchors.verticalCenter: parent.verticalCenter
                color: Qt.rgba(1, 1, 1, 0.1)
                IconImage {
                    anchors.fill: parent
                    source: root.note ? (root.note.image || (root.note.icon ? Quickshell.iconPath(root.note.icon, "dialog-information") : Quickshell.iconPath((root.note.app || "").toLowerCase(), "dialog-information"))) : ""
                }
            }
            Column {
                width: parent.width - (root.noteSize === "compact" ? 40 : 60)
                anchors.verticalCenter: parent.verticalCenter
                spacing: 2
                DTxt { visible: root.noteSize !== "compact"; width: parent.width; text: (root.note?.app || "Notification"); font.pixelSize: 12; color: Qt.rgba(1, 1, 1, 0.66) }
                DTxt { width: parent.width; text: root.note?.summary ?? ""; font.pixelSize: root.noteSize === "compact" ? 14 : 15; font.weight: Font.DemiBold; elide: Text.ElideRight }
                DTxt { width: parent.width; text: Ui.opt("notifText") !== false && root.noteSize !== "compact" ? (root.note?.body ?? "") : ""; font.pixelSize: 13; color: Qt.rgba(1, 1, 1, 0.66); visible: text !== ""
                       wrapMode: root.noteSize === "large" ? Text.Wrap : Text.NoWrap; maximumLineCount: root.noteSize === "large" ? 3 : 1; elide: Text.ElideRight }
            }
        }
    }

    // a ring that empties as the timer runs down
    component TimerRing: Shape {
        id: tr
        property real size: 18
        property real line: 2.5
        property color tint: Theme.islandAccent
        property real value: -1          // 0..1 filled; -1 = follow the countdown
        width: size; height: size
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            strokeColor: Qt.rgba(1, 1, 1, 0.18); strokeWidth: tr.line; fillColor: "transparent"
            PathAngleArc { centerX: tr.size / 2; centerY: tr.size / 2; radiusX: (tr.size - tr.line) / 2; radiusY: radiusX; startAngle: 0; sweepAngle: 360 }
        }
        ShapePath {
            strokeColor: tr.tint; strokeWidth: tr.line; fillColor: "transparent"; capStyle: ShapePath.RoundCap
            PathAngleArc { centerX: tr.size / 2; centerY: tr.size / 2; radiusX: (tr.size - tr.line) / 2; radiusY: radiusX
                           startAngle: -90; sweepAngle: -360 * Math.max(0.002, tr.value >= 0 ? tr.value : 1 - Countdown.progress) }
        }
    }

    Layer {   // timer, compact
        shown: root.st === "timer"
        TimerRing { id: cring; size: 18; tint: Countdown.paused ? Qt.rgba(1, 1, 1, 0.5) : "#ff9f0a"
                    anchors.left: parent.left; anchors.leftMargin: 10; anchors.verticalCenter: parent.verticalCenter }
        DTxt {
            visible: Countdown.label !== ""
            anchors.left: cring.right; anchors.leftMargin: 9; anchors.right: ctime.left; anchors.rightMargin: 8
            anchors.verticalCenter: parent.verticalCenter
            text: Countdown.label; font.pixelSize: 13; color: Qt.rgba(1, 1, 1, 0.66); elide: Text.ElideRight
        }
        DSym { visible: Countdown.paused; icon: "pause"; size: 15; fill: true; color: Qt.rgba(1, 1, 1, 0.5)
               anchors.right: ctime.left; anchors.rightMargin: 4; anchors.verticalCenter: parent.verticalCenter }
        DTxt {
            id: ctime
            anchors.right: parent.right; anchors.rightMargin: 14; anchors.verticalCenter: parent.verticalCenter
            text: Countdown.fmt(Countdown.remaining)
            font.pixelSize: 14; font.weight: Font.DemiBold; font.features: { "tnum": 1 }
            color: Countdown.paused ? Qt.rgba(1, 1, 1, 0.5) : "#ff9f0a"
        }
    }

    Layer {   // timer, expanded: big digits, +1 min, pause / go on, cancel
        shown: root.st === "tbig"
        component RoundBtn: Rectangle {
            id: rb
            property string icon
            property color tint: Qt.rgba(1, 1, 1, 0.14)
            property color ink: "#ffffff"
            signal tapped()
            width: 44; height: 44; radius: 22
            color: rbm.pressed ? Qt.lighter(tint, 1.4) : rbm.containsMouse ? Qt.lighter(tint, 1.2) : tint
            Spring { id: rbs; target: rbm.pressed ? 0.88 : 1; k: 300; c: 26; precision: 0.001 }
            scale: rbs.value
            DSym { anchors.centerIn: parent; icon: rb.icon; size: 24; fill: true; color: rb.ink }
            MouseArea { id: rbm; anchors.fill: parent; hoverEnabled: true; onClicked: rb.tapped() }
        }
        TimerRing { id: bring; size: 64; line: 4.5; tint: Countdown.paused ? Qt.rgba(1, 1, 1, 0.5) : "#ff9f0a"
                    anchors.left: parent.left; anchors.leftMargin: 20; anchors.verticalCenter: parent.verticalCenter
            DSym { anchors.centerIn: parent; icon: "timer"; size: 24; fill: true; color: Qt.rgba(1, 1, 1, 0.8) } }
        Column {
            anchors.left: bring.right; anchors.leftMargin: 16; anchors.verticalCenter: parent.verticalCenter
            spacing: 0
            DTxt { text: Countdown.label || (Countdown.paused ? "Paused" : "Timer"); font.pixelSize: 12; color: Qt.rgba(1, 1, 1, 0.6)
                   width: 130; elide: Text.ElideRight }
            DTxt { text: Countdown.fmt(Countdown.remaining); font.pixelSize: 34; font.weight: Font.DemiBold; font.features: { "tnum": 1 }
                   color: Countdown.paused ? Qt.rgba(1, 1, 1, 0.55) : "#ffffff" }
        }
        Column {
            anchors.right: parent.right; anchors.rightMargin: 18; anchors.verticalCenter: parent.verticalCenter
            spacing: 8
            Row {
                spacing: 8
                RoundBtn { icon: Countdown.paused ? "play_arrow" : "pause"; tint: Countdown.paused ? Qt.rgba(0.19, 0.82, 0.35, 0.3) : Qt.rgba(1, 0.62, 0.04, 0.3)
                           ink: Countdown.paused ? "#30d158" : "#ff9f0a"; onTapped: Countdown.toggle() }
                RoundBtn { icon: "close"; onTapped: Countdown.cancel() }
            }
            Rectangle {   // +1 min
                width: 96; height: 26; radius: Theme.r(13)
                color: pm.pressed ? Qt.rgba(1, 1, 1, 0.24) : pm.containsMouse ? Qt.rgba(1, 1, 1, 0.18) : Qt.rgba(1, 1, 1, 0.1)
                DTxt { anchors.centerIn: parent; text: "+1 min"; font.pixelSize: 12; font.weight: Font.DemiBold }
                MouseArea { id: pm; anchors.fill: parent; hoverEnabled: true; onClicked: Countdown.add(60000) }
            }
        }
    }

    Layer {   // timer finished
        shown: root.st === "ring"
        Rectangle {
            id: bell
            width: 30; height: 30; radius: 15; color: Qt.rgba(1, 0.62, 0.04, 0.22)
            anchors.left: parent.left; anchors.leftMargin: 9; anchors.verticalCenter: parent.verticalCenter
            DSym { id: bellIcon; anchors.centerIn: parent; icon: "alarm"; size: 19; fill: true; color: "#ff9f0a"
                SequentialAnimation on rotation {   // a little shake, then a pause
                    running: root.st === "ring"; loops: Animation.Infinite
                    NumberAnimation { to: 16; duration: 70 } NumberAnimation { to: -16; duration: 140 }
                    NumberAnimation { to: 12; duration: 120 } NumberAnimation { to: -8; duration: 100 }
                    NumberAnimation { to: 0; duration: 80 } PauseAnimation { duration: 900 }
                }
            }
        }
        Column {
            anchors.left: bell.right; anchors.leftMargin: 11; anchors.right: stopPill.left; anchors.rightMargin: 10
            anchors.verticalCenter: parent.verticalCenter
            DTxt { text: "Timer done"; font.pixelSize: 14; font.weight: Font.DemiBold }
            DTxt { visible: Countdown.label !== ""; text: Countdown.label; font.pixelSize: 12; color: Qt.rgba(1, 1, 1, 0.66); width: parent.width; elide: Text.ElideRight }
        }
        Rectangle {
            id: stopPill
            width: 64; height: 30; radius: Theme.r(15); color: "#ff9f0a"
            anchors.right: parent.right; anchors.rightMargin: 9; anchors.verticalCenter: parent.verticalCenter
            Txt { anchors.centerIn: parent; text: "Stop"; font.pixelSize: 13; font.weight: Font.DemiBold; color: "#000000" }
        }
    }

    Layer {   // a suggestion: do it, or let it go
        shown: root.st === "tip"
        Rectangle {
            id: tipIcon
            width: 32; height: 32; radius: 16; color: Qt.rgba(Theme.islandAccent.r, Theme.islandAccent.g, Theme.islandAccent.b, 0.25)
            anchors.left: parent.left; anchors.leftMargin: 9; anchors.verticalCenter: parent.verticalCenter
            DSym { anchors.centerIn: parent; icon: Suggest.current?.icon ?? "lightbulb"; size: 19; fill: true; color: Theme.islandAccent }
        }
        Column {
            anchors.left: tipIcon.right; anchors.leftMargin: 11; anchors.right: tipTwo.visible ? tipTwo.left : tipGo.left; anchors.rightMargin: 10
            anchors.verticalCenter: parent.verticalCenter
            DTxt { width: parent.width; text: Suggest.current?.title ?? ""; font.pixelSize: 14; font.weight: Font.DemiBold }
            DTxt { id: tipSub; width: parent.width; text: Suggest.current?.sub ?? ""; font.pixelSize: 12; color: Qt.rgba(1, 1, 1, 0.66)
                   readonly property int most: Suggest.current?.lines ?? 1; wrapMode: most > 1 ? Text.Wrap : Text.NoWrap; maximumLineCount: most }
        }
        Rectangle {
            id: tipGo
            width: tipGoT.implicitWidth + 26; height: 30; radius: Theme.r(15)
            anchors.right: tipX.left; anchors.rightMargin: 6; anchors.verticalCenter: parent.verticalCenter
            color: tgm.pressed ? Qt.darker(Theme.islandAccent, 1.2) : Theme.islandAccent
            Spring { id: tgs; target: tgm.pressed ? 0.92 : 1; k: 300; c: 26; precision: 0.001 }
            scale: tgs.value
            Txt { id: tipGoT; anchors.centerIn: parent; text: Suggest.current?.action ?? ""; font.pixelSize: 13; font.weight: Font.DemiBold; color: Theme.onAccent }
            MouseArea { id: tgm; anchors.fill: parent; onClicked: Suggest.accept() }
        }
        Rectangle {
            id: tipTwo
            visible: !!Suggest.current?.second
            width: tipTwoT.implicitWidth + 26; height: 30; radius: Theme.r(15)
            anchors.right: tipGo.left; anchors.rightMargin: 6; anchors.verticalCenter: parent.verticalCenter
            color: t2m.containsMouse ? Qt.rgba(1, 1, 1, 0.24) : Qt.rgba(1, 1, 1, 0.14)
            DTxt { id: tipTwoT; anchors.centerIn: parent; text: Suggest.current?.second ?? ""; font.pixelSize: 13; font.weight: Font.DemiBold }
            MouseArea { id: t2m; anchors.fill: parent; hoverEnabled: true; onClicked: Suggest.acceptSecond() }
        }
        Rectangle {
            id: tipX
            width: 30; height: 30; radius: 15
            anchors.right: parent.right; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter
            color: txm.containsMouse ? Qt.rgba(1, 1, 1, 0.2) : Qt.rgba(1, 1, 1, 0.1)
            DSym { anchors.centerIn: parent; icon: "close"; size: 16; color: Qt.rgba(1, 1, 1, 0.8) }
            MouseArea { id: txm; anchors.fill: parent; hoverEnabled: true; onClicked: Suggest.next() }
        }
    }

    Layer {   // something in progress: download, Steam, an app's progress
        shown: root.st === "act"
        TimerRing {
            id: aring
            visible: (Activities.top?.progress ?? -1) >= 0
            size: 18; tint: Theme.islandAccent; value: Activities.top?.progress ?? 0
            anchors.left: parent.left; anchors.leftMargin: 10; anchors.verticalCenter: parent.verticalCenter
        }
        DSym { visible: Activities.top?.kind === "score"; icon: Activities.top?.icon ?? "sports_score"; size: 18; fill: true; color: "#30d158"
               anchors.left: parent.left; anchors.leftMargin: 10; anchors.verticalCenter: parent.verticalCenter }
        Item {   // unknown size: a turning arc
            visible: !aring.visible && Activities.top?.kind !== "score"
            width: 18; height: 18
            anchors.left: parent.left; anchors.leftMargin: 10; anchors.verticalCenter: parent.verticalCenter
            TimerRing { anchors.fill: parent; size: 18; tint: Theme.islandAccent; value: 0.72
                RotationAnimator on rotation { running: root.st === "act" && !aring.visible && !Ui.still; loops: Animation.Infinite; from: 0; to: 360; duration: 1100 } }
        }
        DTxt {
            anchors.left: aring.right; anchors.leftMargin: 9; anchors.right: actSub.left; anchors.rightMargin: 10
            anchors.verticalCenter: parent.verticalCenter
            text: Activities.top?.title ?? ""; font.pixelSize: 13; font.weight: Font.Medium
        }
        Row {
            id: actSub
            anchors.right: parent.right; anchors.rightMargin: 14; anchors.verticalCenter: parent.verticalCenter
            spacing: 6
            DTxt { text: (Activities.top?.progress ?? -1) >= 0 ? Math.round(Activities.top.progress * 100) + "%" : (Activities.top?.sub ?? "")
                   font.pixelSize: 12; color: Theme.islandAccent; font.weight: Font.DemiBold; font.features: { "tnum": 1 }
                   anchors.verticalCenter: parent.verticalCenter }
            Rectangle {   // more than one thing going on
                visible: Activities.items.length > 1
                width: 22; height: 18; radius: 9; color: Qt.rgba(1, 1, 1, 0.14); anchors.verticalCenter: parent.verticalCenter
                DTxt { anchors.centerIn: parent; text: "+" + (Activities.items.length - 1); font.pixelSize: 11 }
            }
        }
    }

    // ------------------------------------------------------------------ drag anything out
    // what the island is showing can be dragged into any app: a downloaded file, a screenshot,
    // Atlas's answer, a notification's text, the song, or (when it's just the clock) the newest
    // thing on the shelf. The shelf's tiles drag one by one.
    readonly property var dragData: {
        const f = (p) => ({ uri: "file://" + encodeURI(p), img: Shelf.isImage(p) ? p : "" });
        if (st === "snap" && snapPath) return f(snapPath);
        if (st === "pnote" && pnote && !replyNote) return { text: (pnote.title ? pnote.title + ": " : "") + (pnote.text ?? "") };
        if (st === "done" && flashPath) return f(flashPath);
        if (st === "atlas" && Atlas.mode === "said" && Atlas.text) return { text: Atlas.text };
        if (st === "note" && note) return note.image && !String(note.image).startsWith("image://") ? f(String(note.image).replace(/^file:\/\//, ""))
                                                                       : { text: [note.summary, note.body].filter(Boolean).join("\n") };
        if ((st === "media" || st === "big") && Media.title) return { text: Media.title + (Media.artist ? " — " + Media.artist : "") };
        if ((st === "idle" || st === "hover" || st === "peek") && Shelf.items.length) {
            const it = Shelf.items[0];
            return it.path ? f(it.path) : { text: it.text };
        }
        return null;
    }
    Item {
        id: dragProxy
        anchors.fill: parent
        enabled: !!root.dragData && root.st !== "shelf" && root.st !== "phone"
        Drag.dragType: Drag.Automatic
        Drag.supportedActions: Qt.CopyAction
        Drag.mimeData: root.dragData?.uri ? ({ "text/uri-list": root.dragData.uri + "\r\n" }) : ({ "text/plain;charset=utf-8": (root.dragData?.text ?? ""), "text/plain": (root.dragData?.text ?? ""), "UTF8_STRING": (root.dragData?.text ?? "") })
        Drag.imageSource: root.dragData?.img ? "file://" + root.dragData.img : ""
        Drag.imageSourceSize: Qt.size(120, 120)
    }
}
