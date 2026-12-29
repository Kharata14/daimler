pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs

// Browser profiles (Chrome, Brave, Edge, Vivaldi, Chromium): with two or more, every window shows
// whose it is, and each open profile gets its own dock icon. The windows themselves don't say:
// scripts/browsers.py finds out from the browser's own note of the profile used last, once per
// window, while it's in front. A profile opened from Daimler is known right away.
Singleton {
    id: root
    readonly property bool on: Ui.opt("browserProfiles") !== false
    readonly property string py: Quickshell.shellDir + "/scripts/browsers.py"
    readonly property var kinds: /^(google-chrome(-beta|-unstable)?|chromium|brave-browser(-beta|-nightly)?|vivaldi-(stable|snapshot)|microsoft-edge(-beta|-dev)?|com\.google\.chrome|org\.chromium\.chromium|com\.brave\.browser|com\.microsoft\.edge|com\.vivaldi\.vivaldi)$/
    property var info: ({})      // browser -> { profiles: [{ id, name, letter, color, pic }], last }
    property var known: ({})     // window address -> { b: browser, p: profile id, pid, n: how well known, sure }
    property var seen: ({})      // addresses that were already there
    property var opening: null   // a profile just opened from here: { b, p, until }

    function clsOf(c) { const k = (c?.class || c?.initialClass || "").toLowerCase(); return root.kinds.test(k) ? k : ""; }
    function many(b) { return root.on && (root.info[b]?.profiles?.length ?? 0) > 1; }
    function profile(b, id) { return root.info[b]?.profiles?.find(p => p.id === id) ?? null; }
    // the profile of a window ({ id, name, letter, color, pic }), or null: not a browser, only one profile, or not known yet
    function of(c) {
        if (!root.on || !c) return null;
        const k = root.known[c.address];
        return k && k.p && root.many(k.b) ? root.profile(k.b, k.p) : null;
    }
    // dock keys: "brave-browser#Profile 1" is one profile of an app
    function split(key) { const i = (key || "").indexOf("#"); return i < 0 ? [key || "", ""] : [key.slice(0, i), key.slice(i + 1)]; }
    // the browser's name in `info` for a desktop id
    function browserOf(id) {
        const k = (id || "").toLowerCase();
        return root.kinds.test(k) ? k : "";
    }
    function ofKey(key) { const [id, p] = split(key); return p && root.on ? profile(browserOf(id), p) : null; }
    function windows(c) {        // the windows that belong with this one: same app, same profile
        const p = root.of(c)?.id ?? "";
        return Hypr.windowsOf(c.class || c.initialClass || "").filter(w => !p || root.of(w)?.id === p);
    }
    function launch(id, p) {
        const e = Pins.entry(id), b = root.browserOf(id);
        if (!e) return;
        if (!p || !b) { e.execute(); return; }
        root.opening = { b: b, p: p, until: Date.now() + 9000 };
        Quickshell.execDetached({ command: [...e.command, "--profile-directory=" + p], workingDirectory: e.workingDirectory || Theme.home });
    }

    // ---- learning which window is whose
    readonly property var front: root.on ? (Hypr.clients.find(c => c.focusHistoryID === 0 && root.clsOf(c)) ?? null) : null
    readonly property string frontAddr: front?.address ?? ""
    onFrontAddrChanged: ask()
    // a panel of Daimler's has the keyboard: the browser doesn't think it's in front, so its note says
    // nothing about this window. Start over when the panel is gone.
    readonly property bool busy: Ui.locked || Ui.islandTyping || Ui.deskEdit || Ui.keysHeld > 0
    onBusyChanged: ask()
    function ask() {
        waitP.running = false;
        const c = root.front;
        if (root.busy || !c || root.known[c.address]?.sure) return;
        const now = Date.now();
        askT.addr = c.address; askT.since = now;
        askT.restart();
    }
    Timer {     // passing over a window on the way to another one starts nothing
        id: askT
        property string addr: ""
        property real since: 0
        interval: 700
        onTriggered: {
            const c = root.front;
            if (root.busy || !c || c.address !== addr) return;
            if (waitP.running) { waitP.running = false; restart(); return; }
            waitP.addr = addr; waitP.pid = c.pid; waitP.command = ["python3", "-I", root.py, "wait", root.clsOf(c), String(c.pid), String(Math.round(since))];
            waitP.running = true;
        }
    }
    Process {
        id: waitP
        property string addr: ""
        property int pid: 0
        stdout: StdioCollector { onStreamFinished: {
            if (!text || root.busy || root.frontAddr !== waitP.addr) return;      // (another window came to the front meanwhile)
            let r; try { r = JSON.parse(text); } catch (e) { return; }
            if (r.ok) root.setInfo(Object.assign({}, root.info, { [r.key]: r.info }));
            root.learn(waitP.addr, waitP.pid, r);
        } }
    }
    // One look can be wrong, so a window is looked at again each time it comes to the front, until
    // enough looks agree. One that says something else replaces what was known.
    function learn(addr, pid, r) {
        if (!r.ok) { note(addr, { b: r.key, p: "", pid: pid, n: 9, sure: true }); return; }   // (a browser with settings of its own)
        const old = root.known[addr], n = (old && old.p === r.id && old.b === r.key ? old.n || 0 : 0) + (r.changed ? 2 : 1);
        note(addr, { b: r.key, p: r.id, pid: pid, n: n, sure: n >= 3 });
    }
    function setInfo(i) { if (JSON.stringify(i) !== JSON.stringify(root.info)) root.info = i; }
    function note(addr, k) {
        const old = root.known[addr];
        if (old && old.p === k.p && old.b === k.b && old.n === k.n) return;
        root.known = Object.assign({}, root.known, { [addr]: k });
        keepF.setText(JSON.stringify(root.known));
    }
    Connections {
        target: Hypr
        function onClientsChanged() {
            const now = {}, gone = [];
            let fresh = null;
            for (const c of Hypr.clients) {
                const b = root.clsOf(c);
                if (!b) continue;
                now[c.address] = true;
                if (!root.seen[c.address]) {
                    if (root.opening && Date.now() < root.opening.until && !root.known[c.address]
                        && (b === root.opening.b || root.browserOf(Pins.entry(c.class)?.id) === root.opening.b))
                        (fresh = fresh ?? {})[c.address] = { b: root.opening.b, p: root.opening.p, pid: c.pid, n: 2, sure: false };
                }
            }
            root.seen = now;
            for (const a in root.known) if (!now[a]) gone.push(a);
            if (fresh) root.opening = null;          // (that was the one; others are found out as usual)
            if (!gone.length && !fresh) return;
            const k = Object.assign({}, root.known, fresh ?? {});
            for (const a of gone) delete k[a];
            root.known = k;
            keepF.setText(JSON.stringify(k));
        }
    }
    // a restart of Daimler doesn't forget (the windows are the same ones; gone after a restart of the computer)
    FileView {
        id: keepF
        path: (Quickshell.env("XDG_RUNTIME_DIR") || Theme.home + "/.cache") + "/daimler-browsers" + (Theme.test ? "-test" : "") + ".json"
        printErrors: false
        onLoaded: { try {
            const k = JSON.parse(text()), out = {};
            for (const a in k) if (Hypr.clients.length === 0 || Hypr.clients.some(c => c.address === a && c.pid === k[a].pid)) out[a] = k[a];
            root.known = Object.assign(out, root.known);
        } catch (e) {} }
    }
    Process {
        id: listP
        command: ["python3", "-I", root.py, "list"]
        stdout: StdioCollector { onStreamFinished: { try { root.setInfo(Object.assign({}, root.info, JSON.parse(text))); } catch (e) {} } }
    }
    function look() { if (root.on && !listP.running) listP.running = true; }
    onOnChanged: { look(); ask(); }
    Component.onCompleted: look()
    // names and colours can change in the browser: read again when the search opens (it lists them)
    Connections { target: Ui; function onSearchChanged() { if (Ui.search) root.look(); } }

    IpcHandler { target: "browsers"; enabled: Theme.test
        function state(): string { return JSON.stringify(Hypr.clients.filter(c => root.clsOf(c)).map(c => ({ a: c.address, k: root.known[c.address] ?? null, name: root.of(c)?.name ?? "" }))); }
        function busy(): string { return root.busy + " " + Ui.keysHeld; }
        function info(): string { return JSON.stringify(root.info); }
        function launch(id: string, p: string): void { root.launch(id, p); } }
}
