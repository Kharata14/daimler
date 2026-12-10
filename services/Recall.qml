pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import qs

// Daimler remembers, so you don't have to set things up again:
//  - your session: the open apps (scripts/session.py, every 2 min and before Log out / Restart /
//    Shut down). At the first start after you log in it offers to reopen them (Settings › Desktop)
//  - each floating window's size and place (per app + the window's first title, so an app's
//    dialogs get their own), put back when it opens again
//  - each app's keyboard language (us / ge): switching apps switches it back
Singleton {
    id: root
    readonly property string script: Quickshell.shellDir + "/scripts/session.py"
    readonly property string stateDir: Quickshell.env("HOME") + "/.local/state/quickshell"

    // ------------------------------------------------------------- session
    property bool frozen: false              // after Log out / Restart / Shut down was chosen
    // only when the apps or their workspaces changed since the last save
    readonly property string appsKey: Hypr.clients.filter(c => (c.workspace?.id ?? 0) > 0).map(c => c.class + "@" + c.workspace.id).sort().join(" ")
    property string savedKey: "-"
    function saveNow() {
        if (Theme.test || root.frozen || root.appsKey === root.savedKey) return;
        root.savedKey = root.appsKey;
        Quickshell.execDetached(["python3", "-I", root.script, "save"]);
    }
    // the power menu runs this: save, then the action, in one go (apps closing as the computer
    // shuts down mustn't overwrite it)
    function leaveCmd(action) { root.frozen = true; return "python3 -I '" + root.script + "' save; " + action; }
    Timer { running: !Theme.test; repeat: true; interval: 120000; onTriggered: root.saveNow() }

    property var lastApps: []                // what was open last time (for the offer and Settings)
    function restore() { Quickshell.execDetached(["python3", "-I", root.script, "restore"]); Suggest.withdraw("session"); }
    Process {
        id: peekP
        command: ["python3", "-I", root.script, "peek"]
        stdout: StdioCollector { onStreamFinished: { try { root.lastApps = JSON.parse(text).apps ?? []; root.offer(); } catch (e) {} } }
    }
    property bool offerPending: false
    function offer() {
        if (!root.offerPending || !root.lastApps.length) return;
        root.offerPending = false;
        if (Ui.sessionRestore === "always") { root.restore(); return; }
        if (Ui.sessionRestore !== "ask") return;
        const n = root.lastApps;
        Suggest.offer({ id: "session", icon: "history", title: "Reopen your apps?",
                        sub: n.slice(0, 3).join(", ") + (n.length > 3 ? " +" + (n.length - 3) : ""),
                        action: "Reopen", run: () => root.restore() });
    }
    // first start since you logged in (not a Daimler restart): keep last time's session aside, then offer it
    Process {
        running: !Theme.test
        command: ["sh", "-c", "f=\"$XDG_RUNTIME_DIR/daimler-session-started\"; [ -e \"$f\" ] && exit 1; touch \"$f\"; python3 -I '" + root.script + "' rotate"]
        onExited: (code) => { if (code === 0) { root.offerPending = true; firstT.start(); } else peekP.running = true; }
    }
    Timer { id: firstT; interval: 9000; onTriggered: peekP.running = true }   // after the login apps opened

    // ------------------------------------------------------------- window sizes
    property var geo: ({})                   // "class|first title" -> {x, y, w, h}
    property var seen: ({})                  // address -> when Daimler first saw it (ms; 0 = before Daimler started)
    property bool primed: false
    function keyOf(c) { return (c.class || c.initialClass || "?") + "|" + (c.initialTitle || ""); }
    function onScreen(x, y) { return Quickshell.screens.some(s => x >= s.x - 20 && y >= s.y - 20 && x < s.x + s.width - 60 && y < s.y + s.height - 60); }
    FileView {
        id: geoFile
        path: Theme.test ? "" : root.stateDir + "/daimler-windows.json"
        onLoaded: { try { root.geo = JSON.parse(text()); } catch (e) {} }
    }
    Timer { id: geoSave; interval: 4000; onTriggered: geoFile.setText(JSON.stringify(root.geo)) }
    Connections {
        target: Hypr
        function onClientsChanged() {
            if (Theme.test) return;
            const now = Date.now(), seen = {}, g = Object.assign({}, root.geo);
            let changed = false;
            for (const c of Hypr.clients) {
                const a = c.address, k = root.keyOf(c);
                seen[a] = root.seen[a] ?? (root.primed ? now : 0);
                if (!c.floating || c.fullscreen || c.pinned || (c.workspace?.id ?? 0) <= 0) continue;
                if (root.seen[a] === undefined && root.primed) {
                    // a new floating window: put it where it was last time
                    const m = g[k];
                    if (m && root.onScreen(m.x, m.y)) {
                        Hypr.dispatch(`hl.dsp.window.resize({ x = ${m.w}, y = ${m.h}, exact = true, window = "address:${a}" })`);
                        Hypr.dispatch(`hl.dsp.window.move({ x = ${m.x}, y = ${m.y}, exact = true, window = "address:${a}" })`);
                    }
                    continue;
                }
                if (now - seen[a] < 1500) continue;      // just opened (or just put back): not yet
                const [x, y] = c.at, [w, h] = c.size;
                if (w < 120 || h < 80) continue;
                const o = g[k];
                if (!o || o.x !== x || o.y !== y || o.w !== w || o.h !== h) { g[k] = { x: x, y: y, w: w, h: h }; changed = true; }
            }
            root.seen = seen; root.primed = true;
            if (changed) { root.geo = g; geoSave.restart(); }
        }
    }

    // ------------------------------------------------------------- keyboard language per app
    property string focusClass: ""
    property int curIdx: -1                  // the language in use now (-1: not known yet)
    property real kbAt: 0                    // when Daimler itself switched it (the island stays quiet)
    Process {
        id: kbP
        command: ["hyprctl", "devices", "-j"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const k = JSON.parse(text).keyboards.find(k => k.main) ?? null;
                    if (!k || k.active_layout_index === undefined) return;
                    root.curIdx = k.active_layout_index;
                    if (!root.focusClass) return;
                    if ((Ui.appLayouts[root.focusClass] ?? -1) === k.active_layout_index) return;
                    const l = Object.assign({}, Ui.appLayouts); l[root.focusClass] = k.active_layout_index;
                    Ui.appLayouts = l; Ui.save();
                } catch (e) {}
            }
        }
    }
    Connections {
        target: Hyprland
        function onRawEvent(ev) {
            if (Theme.test) return;
            if (!Ui.layoutPerApp) { if (ev.name === "activelayout") root.curIdx = -1; return; }   // not tracked: unknown
            if (ev.name === "activewindow") {
                const cls = ev.data.split(",")[0];
                if (!cls || cls === root.focusClass) return;
                root.focusClass = cls;
                const want = Ui.appLayouts[cls];
                if (want !== undefined && want !== root.curIdx) {
                    root.kbAt = Date.now(); root.curIdx = want;
                    Quickshell.execDetached(["hyprctl", "switchxkblayout", "all", String(want)]);
                }
            } else if (ev.name === "activelayout") {
                if (Date.now() - root.kbAt > 700) kbP.running = true;   // you switched it: remember it for this app
            }
        }
    }
}
