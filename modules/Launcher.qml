import QtQuick
import Quickshell
import Quickshell.Widgets
import Quickshell.Io
import qs
import qs.services
import qs.components

// Tap Super: the app library. A big glass window: search on top; with nothing typed, your most
// used apps and then every app (A-Z) in a grid; typing filters the grid live and adds quick
// answers (maths, actions, Ask Atlas, web search) above it. Arrows move, Enter opens, Esc closes,
// right-click an app to pin / unpin it in the dock. Drag an app onto another to make a folder.
Overlay {
    id: ov
    open: Ui.search
    keyCatcher: false
    dim: 0.34
    onCloseRequested: Ui.search = false
    follow: Gesture.target === "search" ? Gesture.follow : -1
    releaseVelocity: Gesture.velocity
    // a swipe already drew the tiles in: don't stagger them again when it lands open
    onOpenChanged: if (!open) folderId = ""; else { recentProc.running = true; if (Ui.opt("devProjects") !== false) Dev.loadProjects(false); field.text = ""; sel = 0; field.focusNow(); grid.contentY = 0; if (progress < 0.2) { fresh = true; freshT.restart(); } }
    onFollowChanged: if (follow >= 0 && !open && !recentProc.running) recentProc.running = true
    onFollowingChanged: if (following && field.text !== "") { field.text = ""; sel = 0; grid.contentY = 0; }
    // tiles only stagger in when it opens; while typing they just appear
    property bool fresh: false
    Timer { id: freshT; interval: 600; onTriggered: ov.fresh = false }
    property int sel: 0

    readonly property string q: field.text.trim().toLowerCase()
    Binding { target: Later; property: "asking"; value: Ui.search && /^later/.test(ov.q) }
    readonly property var actions: [
        { name: "Remind me when I'm back", keys: "later reminder remind me note todo back project app", sub: "type: later <what> · for this project or app", icon: "sticky_note_2", stay: true, prime: q === "later", run: () => { field.text = "later "; field.focusNow(); } },
        { name: "Control Center", keys: "wifi wi-fi bluetooth volume brightness settings quick", sub: "Wi-Fi, Bluetooth, sliders, music", icon: "tune", run: () => Ui.open("cc") },
        { name: "Lock screen", keys: "lock", sub: "Super+L", icon: "lock", run: () => Ui.locked = true },
        { name: "Do not disturb", keys: "dnd focus silent notifications quiet", sub: Ui.dnd ? "On · turn off" : "Off · turn on", icon: "do_not_disturb_on", run: () => Ui.dnd = !Ui.dnd },
        { name: "Night light", keys: "blue light warm night", sub: Sys.night ? "On · turn off" : "Off · turn on", icon: "nightlight", run: () => Sys.toggleNight() },
        { name: Theme.light ? "Dark mode" : "Light mode", keys: "dark light theme mode appearance", sub: "Switch the whole desktop", icon: Theme.light ? "dark_mode" : "light_mode", run: () => Theme.setLight(!Theme.light) },
        { name: "Keep awake", keys: "caffeine awake sleep idle coffee", sub: Sys.awake ? "On · turn off" : "Off · no sleep or lock", icon: "coffee", run: () => Sys.awake = !Sys.awake },
        { name: "Screenshot", keys: "screenshot snip capture print", sub: "Select an area, copied", icon: "screenshot_region", run: () => Sys.screenshot() },
        { name: "Long screenshot", keys: "long screenshot scrolling scroll capture whole page full page", sub: "Select an area, then scroll through it · Ctrl+Super+Shift+S", icon: "vertical_align_bottom", run: () => LongShot.start() },
        { name: Sys.recording ? "Stop recording" : "Record screen", keys: "record video screencast capture", sub: "Select an area", icon: "screen_record", run: () => Sys.toggleRecording() },
        { name: "Workspace overview", keys: "overview windows workspaces", sub: "Super+Tab", icon: "grid_view", run: () => Ui.open("overview") },
        { name: "Clipboard history", keys: "clipboard paste copy history", sub: "Super+V", icon: "content_paste", run: () => Ui.open("clipboard") },
        { name: "Compare the last two copies", keys: "compare diff difference copies clipboard", sub: "Side by side, with what changed", icon: "difference", prime: /^(compare|diff)$/.test(q), run: () => Dev.compare() },
        { name: "Emoji", keys: "emoji smiley", sub: "Super+.", icon: "mood", run: () => Ui.open("emoji") },
        { name: "Keyboard shortcuts", keys: "keys shortcuts keybinds cheatsheet help", sub: "Super+/", icon: "keyboard", run: () => Ui.open("keys") },
        { atlas: true, name: "Talk to Atlas", keys: "atlas voice talk speak assistant", sub: "Wake him to talk (voice)", icon: "mic", run: () => Quickshell.execDetached([Theme.home + "/.local/bin/atlas", "--wake"]) },
        { name: "Power", keys: "power shutdown restart reboot sleep logout suspend", sub: "Sleep, restart, shut down", icon: "power_settings_new", run: () => Ui.open("session") }
    ]
    function score(q, s) {
        s = (s || "").toLowerCase();
        if (!s) return 0;
        if (s.startsWith(q)) return 4;
        if (s.split(/[\s\-_.]+/).some(w => w.startsWith(q))) return 3;
        return s.includes(q) ? 1.5 : 0;
    }
    readonly property var allApps: Pins.apps.filter(e => !e.noDisplay)
                                     .sort((a, b) => a.name.localeCompare(b.name))
    // the grid: [{ e: app } | { f: folder }]. Apps in folders live in them; searching shows every
    // matching app flat, folders or not.
    readonly property var apps: {
        if (!q) {
            const inFolder = new Set();
            for (const f of Pins.folders) for (const a of f.apps) inFolder.add(a);
            const list = allApps.filter(e => !inFolder.has(e.id)).map(e => ({ e: e, name: e.name }));
            for (const f of Pins.folders) list.push({ f: f, name: f.name });
            return list.sort((a, b) => a.name.localeCompare(b.name));
        }
        return allApps.map(e => ({ e, s: Math.max(score(q, e.name) * 2, score(q, e.genericName), score(q, (e.keywords || []).join(" ")) * 0.8, score(q, e.id) * 0.6) }))
                      .filter(x => x.s > 0)
                      .map(x => ({ e: x.e, s: x.s + Math.min(1, (Pins.usage[x.e.id] || 0) / 20) }))
                      .sort((a, b) => b.s - a.s).map(x => ({ e: x.e, name: x.e.name }));
    }
    Process { id: qrClip; command: ["wl-paste", "-n", "-t", "text"]; stdout: StdioCollector { onStreamFinished: Qr.show(text, "What's copied") } }
    readonly property var frequent: {
        const u = Pins.usage;
        return allApps.filter(e => u[e.id]).sort((a, b) => u[b.id] - u[a.id]).slice(0, 8);
    }
    // quick answers above the grid while typing
    readonly property var extras: {
        if (!q) return [];
        const out = timerExtras();
        // instant commands (scripts/instant.py: volume, wifi, music, open apps…), no AI.
        // First on Enter, unless it's a single word that also names an app.
        if (instantHit && instantFor === field.text.trim())
            out.unshift({ kind: "instant", prime: q.indexOf(" ") > 0 || apps.length === 0, name: instantHit.name, sub: instantHit.sub || "Right away",
                          icon: instantHit.icon, run: () => Quickshell.execDetached(["python3", "-I", Quickshell.shellDir + "/scripts/instant.py", instantFor]) });
        if (convHit && convFor === field.text.trim())
            out.unshift({ kind: "calc", prime: true, name: "= " + convHit.result, sub: "Enter copies it", icon: "currency_exchange",
                          run: () => Quickshell.execDetached(["wl-copy", convHit.copy]) });
        if (/^[\d\s.+\-*/()%^,]+$/.test(q) && /\d/.test(q) && /[+\-*/%^]/.test(q)) {
            try {
                const v = Function(`"use strict"; return (${q.replace(/\^/g, "**").replace(/,/g, ".")
                                                             .replace(/(\d+(?:\.\d+)?)\s*%(?!\s*[\d(])/g, "($1/100)")});`)();   // 12% = 0.12
                if (isFinite(v)) out.push({ kind: "calc", prime: true, name: "= " + String(+v.toFixed(10)), sub: "Enter copies it", icon: "calculate", run: () => Quickshell.execDetached(["wl-copy", String(+v.toFixed(10))]) });
            } catch (e) {}
        }
        if (toolHit && toolFor === field.text.trim() && toolHit.name)
            out.unshift({ kind: "calc", prime: true, name: toolHit.name, sub: toolHit.sub, icon: toolHit.icon || "code",
                          run: () => Quickshell.execDetached(["wl-copy", "--", toolHit.copy]) });
        // your projects (Settings › Developer): "harbor" opens it in your editor, "t harbor" a terminal there
        if (Ui.opt("devProjects") !== false && q.length >= 2) {
            const tm = field.text.trim().match(/^(?:t|term|terminal|cd)\s+(.+)$/i);
            const pq = tm ? tm[1].toLowerCase() : q;
            const hits = Dev.projects.map(p => ({ p, s: score(pq, p.name) })).filter(x => x.s > 0).sort((a, b) => b.s - a.s || a.p.name.length - b.p.name.length).slice(0, 2);
            const kinds = { godot: "Godot", dotnet: "C#", node: "Node", python: "Python", rust: "Rust", go: "Go", java: "Java", c: "C/C++", make: "Make" };
            for (const h of hits) {
                const p = h.p;
                out.push(tm ? { kind: "action", prime: h === hits[0], name: "Terminal in " + p.name, sub: p.path.replace(Theme.home, "~"), icon: "terminal", run: () => Dev.open(p.path, "terminal") }
                            : { kind: "action", name: "Open " + p.name, sub: (kinds[p.kind] ? kinds[p.kind] + " project" : "Project") + " · " + p.path.replace(Theme.home, "~"),
                                icon: "code", run: () => Dev.open(p.path, "editor") });
            }
        }
        for (const a of actions) if ((!a.atlas || Atlas.voice) && (score(q, a.name) > 0 || score(q, a.sub) >= 3 || score(q, a.keys) >= 3)) out.push(Object.assign({ kind: "action" }, a));
        // "qr <text>": a QR code of it; "qr" alone: of what's copied; "qr wifi": the Wi-Fi you're on
        const qrm = field.text.trim().match(/^qr(?:\s+(.+))?$/i);
        if (qrm) {
            if (qrm[1] && /^(wi-?fi|wlan)$/i.test(qrm[1].trim())) out.unshift({ kind: "action", prime: true, name: "Show a QR code of this Wi-Fi", sub: "For a phone to join", icon: "qr_code", run: () => Qr.wifi() });
            else if (qrm[1]) out.unshift({ kind: "action", prime: true, name: "Show it as a QR code", sub: "“" + qrm[1] + "”", icon: "qr_code", run: () => Qr.show(qrm[1], "QR code") });
            else out.unshift({ kind: "action", prime: true, name: "Show what's copied as a QR code", sub: "or type: qr <text> · qr wifi", icon: "qr_code", run: () => qrClip.running = true });
        }
        // "later fix the save bug": shown when you're back in this project or app (services/Later.qml)
        const lm = field.text.trim().match(/^later\s+(.+)$/i);
        if (lm) {
            const l = Later.targets(lm[1]).filter(o => o.text);
            for (const o of l.slice().reverse()) out.unshift({ kind: "action", prime: o === l[0], name: "Remind me when I'm back in " + o.name, sub: "“" + o.text + "”", icon: "sticky_note_2", run: () => Later.add(o) });
            if (!l.length) out.unshift({ kind: "action", prime: true, stay: true, name: "Remind me when I'm back", sub: "type: later <project or app>: <text>", icon: "sticky_note_2", run: () => field.focusNow() });
        }
        // a browser profile by its name: "work" goes to that window, or opens one
        if (q.length >= 2)
            for (const e of allApps) {
                const b = Browsers.browserOf(e.id);
                if (!b || !Browsers.many(b)) continue;
                for (const p of Browsers.info[b].profiles) {
                    if (score(q, p.name) <= 0 && !(q.includes(" ") && score(q, e.name + " " + p.name) >= 3)) continue;
                    const w = Hypr.clients.filter(c => Browsers.known[c.address]?.b === b && Browsers.of(c)?.id === p.id).sort((x, y) => x.focusHistoryID - y.focusHistoryID)[0];
                    out.unshift({ kind: "action", prime: p.name.toLowerCase() === q, name: e.name + " · " + p.name, sub: w ? "Go to its window" : "Open a window", icon: "account_circle", profile: p,
                                  run: () => w ? Hypr.focusAddr(w.address) : Browsers.launch(e.id, p.id) });
                }
            }
        // your layouts (Settings › Layouts): "work", "layout", "layout work"
        if (Ui.opt("layoutsSearch"))
            for (const l of Layouts.list)
                if (score(q, l.name) > 0 || score(q, "layout " + l.name) >= 3 || (q.length >= 3 && "layouts".startsWith(q)))
                    out.push({ kind: "action", name: "Open layout “" + l.name + "”", sub: l.apps.slice(0, 4).join(", ") + (l.spaces > 1 ? " · " + l.spaces + " workspaces" : ""),
                               icon: "dashboard_customize", run: () => Layouts.open(l.id) });
        const raw = field.text.trim();
        // typed: Atlas does it quietly (no voice) and answers on the island. "atlas ..." or a
        // question mark puts him first, so Enter asks him even when an app name matches.
        const forAtlas = /^(atlas|ატლას[ი]?)[\s,:]+/i.test(raw) || /^\?|\?$/.test(raw);
        const ask = raw.replace(/^(atlas|ატლას[ი]?)[\s,:]+/i, "").replace(/^\?\s*/, "");
        const atlasItem = { kind: "atlas", prime: forAtlas, name: "Ask Atlas", sub: "“" + ask + "” · he answers on the island", icon: "graphic_eq",
                            run: () => Quickshell.execDetached([Theme.home + "/.local/bin/atlas", "--ask", ask]) };
        const web = { kind: "web", name: "Search the web", sub: "“" + raw + "”", icon: "travel_explore", run: () => Quickshell.execDetached(["xdg-open", "https://duckduckgo.com/?q=" + encodeURIComponent(raw)]) };
        // at most three quick answers / actions, then Atlas and the web are always there
        const head = out.slice(0, 3);
        if (!Atlas.enabled) return [...head, web];   // Atlas isn't installed (or is off)
        return forAtlas ? [atlasItem, ...head, web] : [...head, atlasItem, web];
    }
    // keyboard selection: the frequent row (when shown) and the grid are one sequence
    readonly property bool showFrequent: !q && frequent.length > 0
    readonly property int count: (showFrequent ? frequent.length : 0) + apps.length
    function appAt(i) { return showFrequent ? (i < frequent.length ? { e: frequent[i] } : apps[i - frequent.length]) : apps[i]; }
    function launch(e) { if (!e) return; Ui.search = false; Pins.used(e.id); e.execute(); }
    function activate(it) { if (!it) return; if (it.f) ov.folderId = it.f.id; else launch(it.e); }

    // ------------------------------------------------------------ files
    // recent files when the search is empty; matching files (plocate + fd, scripts/files.py) when typing
    property var recentFiles: []
    property var fileHits: []
    property string fileQuery: ""
    // zip a file or folder next to itself; the island shows the result (drag it from there)
    function zip(path) {
        if (zipper.running) return;
        const name = path.replace(/\/$/, "").split("/").pop();
        zipper.out = path.replace(/\/$/, "") + ".zip";
        zipper.command = ["sh", "-c", 'cd "$(dirname "$1")" && rm -f "$2" && zip -qry "$2" "$(basename "$1")"', "_", path.replace(/\/$/, ""), zipper.out];
        Activities.set({ id: "zip", kind: "zip", title: "Compressing " + name, sub: "", progress: -1, icon: "folder_zip" });
        zipper.running = true;
    }
    Process {
        id: zipper
        property string out
        onExited: (code) => { Activities.drop("zip");
            Activities.finish({ id: "zip-done", title: code === 0 ? "Compressed" : "Couldn't compress it", sub: zipper.out.split("/").pop(), icon: code === 0 ? "folder_zip" : "error", path: code === 0 ? zipper.out : "", ok: code === 0 }); }
    }
    function openFile(f, folder) {
        Ui.search = false;
        Quickshell.execDetached(["xdg-open", folder ? f.path.slice(0, f.path.lastIndexOf("/")) || "/" : f.path]);
    }
    Process {
        id: recentProc
        command: ["python3", "-I", Quickshell.shellDir + "/scripts/files.py", "recent"]
        stdout: StdioCollector { onStreamFinished: { try { ov.recentFiles = JSON.parse(text); } catch (e) {} } }
    }
    Process {
        id: findProc
        property string asked: ""
        command: ["python3", "-I", Quickshell.shellDir + "/scripts/files.py", "search", asked]
        stdout: StdioCollector {
            onStreamFinished: {
                // a newer query may have come in meanwhile: only keep the answer to the current one
                if (findProc.asked !== ov.fileQuery) return;
                try { ov.fileHits = JSON.parse(text); } catch (e) { ov.fileHits = []; }
            }
        }
        onExited: if (asked !== ov.fileQuery && ov.fileQuery.length >= 2) findSoon.restart()
    }
    // "100 usd to gel", "5 km in miles": scripts/convert.py (qalc)
    property var convHit: null
    property string convFor: ""
    Process {
        id: convProc
        property string asked: ""
        command: ["python3", "-I", Quickshell.shellDir + "/scripts/convert.py", asked]
        stdout: StdioCollector { onStreamFinished: {
            if (convProc.asked !== ov.fileQuery) return;
            let h = null; try { h = text.trim() ? JSON.parse(text) : null; } catch (e) {}
            ov.convFor = convProc.asked; ov.convHit = h;
        } }
        onExited: if (asked !== ov.fileQuery && ov.fileQuery.length >= 2) convSoon.restart()
    }
    Timer { id: convSoon; interval: 200
            onTriggered: { if (convProc.running) return; if (!/^\s*[\d.,]+\s*\S.*\s(to|in|into)\s+\S/i.test(ov.fileQuery)) { ov.convHit = null; return; }
                           convProc.asked = ov.fileQuery; convProc.running = true; } }
    // "uuid", "sha256 text", "base64 text", "ts", "ts 1700000000", "jwt …", "json …": scripts/dev.py tool
    property var toolHit: null
    property string toolFor: ""
    readonly property var toolWords: /^(uuid|guid|md5|sha1|sha256|sha512|base64|unbase64|b64d|base64d|urlencode|urlenc|urldecode|urldec|ts|unix|epoch|timestamp|jwt|json|pretty)(\s|$)/i
    Process {
        id: toolProc
        property string asked: ""
        command: ["python3", "-I", Quickshell.shellDir + "/scripts/dev.py", "tool", asked]
        stdout: StdioCollector { onStreamFinished: {
            if (toolProc.asked !== ov.fileQuery) return;
            let h = null; try { h = JSON.parse(text); } catch (e) {}
            ov.toolFor = toolProc.asked; ov.toolHit = h && h.name ? h : null;
        } }
        onExited: if (asked !== ov.fileQuery && ov.toolWords.test(ov.fileQuery)) toolSoon.restart()
    }
    Timer { id: toolSoon; interval: 120
            onTriggered: { if (toolProc.running) return; if (!ov.toolWords.test(ov.fileQuery)) { ov.toolHit = null; return; }
                           toolProc.asked = ov.fileQuery; toolProc.running = true; } }
    property var instantHit: null
    property string instantFor: ""
    Process {
        id: instantProc
        property string asked: ""
        command: ["python3", "-I", Quickshell.shellDir + "/scripts/instant.py", "--check", asked]
        stdout: StdioCollector {
            onStreamFinished: {
                if (instantProc.asked !== ov.fileQuery) return;
                let h = null;
                try { h = text.trim() ? JSON.parse(text) : null; } catch (e) {}
                ov.instantFor = instantProc.asked; ov.instantHit = h;
            }
        }
        onExited: if (asked !== ov.fileQuery && ov.fileQuery.length >= 2) instantSoon.restart()
    }
    Timer {
        id: instantSoon
        interval: 90
        onTriggered: { if (instantProc.running) return; instantProc.asked = ov.fileQuery; instantProc.running = true; }
    }
    Timer {
        id: findSoon
        interval: 160
        onTriggered: { if (findProc.running) return; findProc.asked = ov.fileQuery; findProc.running = true; }
    }
    onQChanged: {
        sel = 0;
        fileQuery = field.text.trim();
        if (fileQuery.length < 2) { fileHits = []; findSoon.stop(); instantHit = null; instantSoon.stop(); convHit = null; }
        else { findSoon.restart(); instantSoon.restart(); convSoon.restart(); }
        if (toolWords.test(fileQuery)) toolSoon.restart(); else toolHit = null;
    }

    // ------------------------------------------------------------ folders
    property string folderId: ""
    readonly property var folder: Pins.folders.find(f => f.id === folderId) ?? null
    // drag an app: onto another app = new folder, onto a folder = into it, out of an open folder = out
    property var dragEntry: null
    property bool dragFromFolder: false
    property real dragX: 0
    property real dragY: 0
    property var dropOn: null            // the grid item under the dragged icon
    function dragStart(e, fromFolder) { dragEntry = e; dragFromFolder = fromFolder; }
    function dragMove(x, y) {
        dragX = x; dragY = y;
        if (dragFromFolder) { dropOn = null; return; }
        const p = card.mapToItem(appFlow, x, y);
        const c = appFlow.childAt(p.x, p.y);
        dropOn = c && c.modelData && (c.modelData.f || c.modelData.e?.id !== dragEntry?.id) ? c.modelData : null;
    }
    function dragEnd() {
        const e = dragEntry;
        if (e && dragFromFolder) {
            const p = card.mapToItem(folderPanel, dragX, dragY);
            if (p.x < 0 || p.y < 0 || p.x > folderPanel.width || p.y > folderPanel.height) Pins.removeFromFolder(e.id);
        } else if (e && dropOn) {
            if (dropOn.f) Pins.addToFolder(dropOn.f.id, e.id);
            else Pins.makeFolder(e.id, dropOn.e.id);
        }
        dragEntry = null; dropOn = null;
    }
    // "timer 10", "10 min timer", "5m tea", "timer 1h30m pasta": start one on the island.
    // "timer" alone, while one runs: pause / go on / cancel it.
    function timerExtras() {
        const words = field.text.trim().split(/\s+/);
        const named = words.some(w => /^(timer|countdown|ტაიმერი)$/i.test(w));
        const rest = words.filter(w => !/^(timer|countdown|ტაიმერი|set|start|a|for|of|on)$/i.test(w));
        for (let n = Math.min(4, rest.length); n > 0; n--) {
            const spec = rest.slice(0, n).join("");
            // a bare number only counts when you said "timer"
            if (!named && !/[a-z:]/i.test(spec)) continue;
            const ms = Countdown.parse(spec);
            if (ms < 1000) continue;
            const label = rest.slice(n).join(" ");
            const m = Math.round(ms / 60000);
            const said = ms % 60000 === 0 && m < 60 ? m + " min" : Countdown.fmt(ms);
            return [{ kind: "timer", prime: true, name: "Start a " + said + " timer", icon: "timer",
                      sub: (label ? "“" + label + "” · " : "") + "on the island, Enter starts it",
                      run: () => Countdown.start(ms, label) }];
        }
        if (named && Countdown.active)
            return [{ kind: "timer", prime: true, name: Countdown.paused ? "Continue the timer" : "Pause the timer", icon: Countdown.paused ? "play_arrow" : "pause",
                      sub: Countdown.fmt(Countdown.remaining) + " left", run: () => Countdown.toggle() },
                    { kind: "action", name: "Cancel the timer", icon: "timer_off", sub: Countdown.label || "Stops it", run: () => Countdown.cancel() }];
        if (named) return [{ kind: "timer", prime: true, name: "Start a 5 min timer", icon: "timer", sub: "or add a time: timer 10, 25m tea, 1:30", run: () => Countdown.start(300000, "") }];
        return [];
    }
    function runExtra(x) { if (x.stay) { x.run(); return; } Ui.search = false; x.run(); }
    function submit() {
        if (extras.length && extras[0].prime) return runExtra(extras[0]);
        if (count) return activate(appAt(sel));
        if (fileHits.length) return openFile(fileHits[0], false);
        const atlas = extras.find(x => x.kind === "atlas");
        if (atlas) runExtra(atlas);   // nothing matched: ask Atlas
    }
    function move(d) {
        if (!count) return;
        // up / down by a row; between the frequent row and the grid they jump straight across
        if (Math.abs(d) > 1 && showFrequent) {
            if (d > 0 && sel < frequent.length) { sel = Math.min(count - 1, frequent.length + Math.min(sel, grid.cols - 1)); return; }
            if (d < 0 && sel >= frequent.length && sel - frequent.length < grid.cols) { sel = Math.min(sel - frequent.length, frequent.length - 1); return; }
        }
        sel = Math.max(0, Math.min(count - 1, sel + d));
    }
    onSelChanged: {
        const gi = sel - (showFrequent ? frequent.length : 0);
        if (gi < 0) { grid.contentY = 0; return; }
        const row = Math.floor(gi / grid.cols), top = grid.gridTop + row * grid.cellH;
        if (top < grid.contentY) grid.contentY = top;
        else if (top + grid.cellH > grid.contentY + grid.height) grid.contentY = top + grid.cellH - grid.height;
    }

    component FileChip: Rectangle {
        id: fc
        property var file
        height: 52; radius: Theme.r(16)
        color: fcm.containsMouse ? Theme.tileHover : Theme.tile
        Behavior on color { ColorAnimation { duration: 120 } }
        Item {
            id: fcIcon
            x: 9; width: 34; height: 34; anchors.verticalCenter: parent.verticalCenter
            IconImage { anchors.fill: parent; visible: !thumb.visible
                        source: Quickshell.iconPath(fc.file?.icon ?? "", fc.file?.fallback ?? "text-x-generic") }
            ClippingRectangle {   // pictures show themselves
                id: thumb
                anchors.fill: parent; radius: Theme.r(8); color: "transparent"
                visible: !!fc.file?.image && pic.status === Image.Ready
                Image { id: pic; anchors.fill: parent; fillMode: Image.PreserveAspectCrop; asynchronous: true
                        source: fc.file?.image ? "file://" + fc.file.path : ""; sourceSize: Qt.size(68, 68) }
            }
        }
        Column {
            anchors.left: fcIcon.right; anchors.leftMargin: 10; anchors.right: parent.right; anchors.rightMargin: fcActs.visible ? fcActs.width + 14 : 10
            anchors.verticalCenter: parent.verticalCenter
            Txt { width: parent.width; text: fc.file?.name ?? ""; font.pixelSize: 13; font.weight: Font.Medium }
            Txt { width: parent.width; text: fc.file?.dir ?? ""; font.pixelSize: 11; color: Theme.sub; elide: Text.ElideMiddle }
        }
        MouseArea {
            id: fcm; anchors.fill: parent; hoverEnabled: true
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            onClicked: (m) => ov.openFile(fc.file, m.button === Qt.RightButton)   // right-click: its folder
        }
        Row {   // on hover: look at it, keep it on the shelf, send it to your phone, zip it, copy where it is
            id: fcActs
            property bool hov: false
            visible: fcm.containsMouse || hov
            anchors.right: parent.right; anchors.rightMargin: 8; anchors.verticalCenter: parent.verticalCenter
            spacing: 4
            Repeater {
                model: [["visibility", () => { Ui.search = false; Ui.quickLook = fc.file.path; }, true],
                        ["inventory_2", () => Shelf.addPath(fc.file.path), true],
                        ["send_to_mobile", () => Phone.share(fc.file.path), Phone.near],
                        ["folder_zip", () => ov.zip(fc.file.path), !/\.(zip|7z|rar|gz|xz|zst)$/i.test(fc.file?.path ?? "")],
                        ["content_copy", () => Quickshell.execDetached(["wl-copy", fc.file.path]), true]].filter(x => x[2])
                Rectangle {
                    required property var modelData
                    width: 30; height: 30; radius: 15; color: am.containsMouse ? Theme.ink(0.2) : Theme.ink(0.08)
                    Sym { anchors.centerIn: parent; icon: parent.modelData[0]; size: 16 }
                    MouseArea { id: am; anchors.fill: parent; hoverEnabled: true; onClicked: parent.modelData[1]()
                                onContainsMouseChanged: fcActs.hov = containsMouse }
                }
            }
        }
        // drag it straight out of the search into any app
        Drag.dragType: Drag.Automatic
        Drag.supportedActions: Qt.CopyAction
        Drag.mimeData: ({ "text/uri-list": "file://" + encodeURI(fc.file?.path ?? "") + "\r\n" })
        Drag.active: fdh.active
        DragHandler { id: fdh; target: null }
    }

    component AppTile: Item {
        id: at
        property var entry: null
        property var folder: null            // a folder tile instead of an app
        property bool inFolder: false        // shown inside the open folder
        property bool selected: false
        readonly property bool dropTarget: !!ov.dropOn && (folder ? ov.dropOn.f?.id === folder.id : ov.dropOn.e?.id === entry?.id)
        readonly property bool beingDragged: !!ov.dragEntry && !!entry && ov.dragEntry.id === entry.id
        property int staggerIdx: 0
        width: 120; height: 118
        property bool armed: !ov.fresh
        Timer { running: ov.fresh; interval: 40 + Math.min(at.staggerIdx, 30) * 14; onTriggered: at.armed = true }
        Spring { id: tsp; target: at.armed ? 1 : 0; k: 240; c: 22; precision: 0.002 }
        Spring { id: press; target: tma.pressed ? 0.9 : tma.containsMouse ? 1.06 : 1; k: 320; c: 24; precision: 0.001 }
        opacity: Math.max(0, Math.min(1, tsp.value)) * (at.beingDragged ? 0.3 : 1)
        Rectangle {
            anchors.fill: parent; anchors.margins: 4
            radius: Theme.r(22)
            color: at.dropTarget ? Theme.tileHover : at.selected ? Theme.tileHover : tma.containsMouse ? Theme.tile : "transparent"
            border.width: at.dropTarget ? 2 : 0; border.color: Theme.accent
            Behavior on color { ColorAnimation { duration: 120 } }
        }
        Spring { id: dropS; target: at.dropTarget ? 1.12 : 1; k: 300; c: 22; precision: 0.001 }
        AppIcon {
            id: icon
            visible: !at.folder
            anchors.horizontalCenter: parent.horizontalCenter
            y: 16
            implicitSize: 58
            scale: press.value * dropS.value * (0.86 + 0.14 * tsp.value)
            source: at.folder ? "" : Quickshell.iconPath(at.entry?.icon || "", "application-x-executable")
        }
        Rectangle {   // folder: its first four apps, small, in a rounded square
            visible: !!at.folder
            anchors.horizontalCenter: parent.horizontalCenter
            y: 16; width: 58; height: 58; radius: Theme.r(17)
            scale: press.value * dropS.value * (0.86 + 0.14 * tsp.value)
            color: Theme.ink(0.16)
            border.width: 1; border.color: Theme.ink(0.12)
            Grid {
                anchors.centerIn: parent
                columns: 2; spacing: 4
                Repeater {
                    model: at.folder ? at.folder.apps.slice(0, 4) : []
                    IconImage { required property string modelData; implicitSize: 21
                                source: Quickshell.iconPath(Pins.entry(modelData)?.icon || "", "application-x-executable") }
                }
            }
        }
        Rectangle {   // pinned in the dock
            visible: !at.folder && Pins.has(at.entry?.id ?? "")
            x: icon.x + icon.width - 12; y: icon.y - 4
            width: 18; height: 18; radius: 9; color: Theme.accent
            Sym { anchors.centerIn: parent; icon: "push_pin"; size: 12; fill: true; color: Theme.onAccent }
        }
        Txt {
            anchors.top: icon.bottom; anchors.topMargin: 8
            x: 8; width: parent.width - 16
            horizontalAlignment: Text.AlignHCenter
            text: at.folder ? at.folder.name : at.entry?.name ?? ""
            font.pixelSize: 13
            wrapMode: Text.WordWrap; maximumLineCount: 2; elide: Text.ElideRight
        }
        MouseArea {
            id: tma
            anchors.fill: parent; hoverEnabled: true
            preventStealing: true
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            property point start
            property bool dragged: false
            onPressed: (m) => { start = Qt.point(m.x, m.y); dragged = false; }
            onPositionChanged: (m) => {
                if (!pressed || !at.entry || !(m.buttons & Qt.LeftButton)) return;
                if (!dragged && Math.hypot(m.x - start.x, m.y - start.y) > 12) { dragged = true; ov.dragStart(at.entry, at.inFolder); }
                if (dragged) { const p = tma.mapToItem(card, m.x, m.y); ov.dragMove(p.x, p.y); }
            }
            onReleased: if (dragged) ov.dragEnd()
            onClicked: (m) => {
                if (dragged) return;
                if (at.folder) { ov.folderId = at.folder.id; return; }
                if (m.button === Qt.RightButton) { if (at.inFolder) Pins.removeFromFolder(at.entry.id); else Pins.toggle(at.entry.id); }
                else ov.launch(at.entry);
            }
        }
    }

    Glass {
        id: card
        strong: true
        width: Math.min(parent.width - 160, 1180)
        height: Math.min(parent.height - 140, 800)
        anchors.centerIn: parent
        radius: Theme.r(34)
        clip: true
        MouseArea { anchors.fill: parent }

        SearchField {
            id: field
            x: 18; y: 12; width: parent.width - 36
            placeholder: Atlas.enabled ? "Search apps, actions, maths, or ask Atlas" : "Search apps, files, actions and maths"
            onCancel: { if (ov.folderId) ov.folderId = ""; else Ui.search = false; }
            onGoDown: ov.move(grid.cols)
            onGoUp: ov.move(-grid.cols)
            onGoLeft: ov.move(-1)
            onGoRight: ov.move(1)
            onSubmit: ov.submit()
        }
        Rectangle { y: field.y + field.height + 4; x: 24; width: parent.width - 48; height: 1; color: Theme.line }

        // quick answers (while typing)
        Row {
            id: extrasRow
            visible: ov.extras.length > 0
            x: 24; y: field.y + field.height + 16
            spacing: 10
            Repeater {
                model: ov.extras
                Rectangle {
                    id: ex
                    required property var modelData
                    width: exRow.implicitWidth + 28; height: 52; radius: Theme.r(18)
                    color: ex.modelData.prime ? Theme.accent : exm.containsMouse ? Theme.tileHover : Theme.tile
                    Row {
                        id: exRow
                        anchors.centerIn: parent; spacing: 10
                        ProfileBadge { profile: ex.modelData.profile ?? null; size: 24; anchors.verticalCenter: parent.verticalCenter }
                        Sym { visible: !ex.modelData.profile; icon: ex.modelData.icon; size: 20; anchors.verticalCenter: parent.verticalCenter
                              color: ex.modelData.prime ? Theme.onAccent : Theme.text }
                        Column {
                            anchors.verticalCenter: parent.verticalCenter
                            Txt { text: ex.modelData.name; font.pixelSize: ex.modelData.prime ? 17 : 14; font.weight: Font.DemiBold
                                  color: ex.modelData.prime ? Theme.onAccent : Theme.text }
                            Txt { text: ex.modelData.sub; font.pixelSize: 11; width: Math.min(implicitWidth, 220)
                                  color: ex.modelData.prime ? Theme.onAccent : Theme.sub }
                        }
                    }
                    MouseArea { id: exm; anchors.fill: parent; hoverEnabled: true; onClicked: ov.runExtra(ex.modelData) }
                }
            }
        }

        Flickable {
            id: grid
            readonly property int cols: Math.max(1, Math.floor(width / 120))
            readonly property real cellW: width / cols
            readonly property real cellH: 118
            readonly property real gridTop: (freqBlock.visible ? freqBlock.height + gridCol.spacing : 0)
                                          + (recentBlock.visible ? recentBlock.height + gridCol.spacing : 0)
                                          + allLabel.height + gridCol.spacing
            x: 20; width: parent.width - 40
            y: (extrasRow.visible ? extrasRow.y + extrasRow.height + 12 : field.y + field.height + 14)
            height: parent.height - y - 14
            contentHeight: gridCol.implicitHeight
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            Behavior on contentY { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }

            Column {
                id: gridCol
                width: grid.width
                spacing: 14
                Column {
                    id: freqBlock
                    visible: ov.showFrequent
                    width: parent.width
                    spacing: 4
                    Txt { leftPadding: 10; text: "Frequently used"; font.weight: Font.DemiBold; color: Theme.sub; font.pixelSize: 13 }
                    Row {
                        Repeater {
                            model: ov.showFrequent ? ov.frequent : []
                            Item {
                                required property var modelData
                                required property int index
                                width: grid.cellW; height: grid.cellH
                                AppTile { anchors.centerIn: parent; entry: parent.modelData; staggerIdx: parent.index; selected: ov.sel === parent.index }
                            }
                        }
                    }
                    Rectangle { x: 10; width: parent.width - 20; height: 1; color: Theme.line }
                }
                Column {   // recent files: one row
                    id: recentBlock
                    readonly property int cols: Math.max(1, Math.floor(width / 260))
                    visible: ov.q === "" && ov.recentFiles.length > 0
                    width: parent.width
                    spacing: 8
                    Txt { leftPadding: 10; text: "Recent files"; font.weight: Font.DemiBold; color: Theme.sub; font.pixelSize: 13 }
                    Row {
                        x: 6; spacing: 8
                        Repeater {
                            model: recentBlock.visible ? ov.recentFiles.slice(0, recentBlock.cols) : []
                            FileChip { required property var modelData; file: modelData
                                       width: (recentBlock.width - 12 - 8 * (recentBlock.cols - 1)) / recentBlock.cols }
                        }
                    }
                    Rectangle { x: 10; width: parent.width - 20; height: 1; color: Theme.line }
                }
                Txt {
                    id: allLabel
                    visible: ov.q === ""
                    height: visible ? implicitHeight : 0
                    leftPadding: 10; text: "All apps · " + ov.allApps.length; font.weight: Font.DemiBold; color: Theme.sub; font.pixelSize: 13
                }
                Txt {
                    visible: ov.q !== "" && ov.apps.length === 0 && ov.fileHits.length === 0
                    width: parent.width; topPadding: 40
                    horizontalAlignment: Text.AlignHCenter; color: Theme.sub
                    text: "No apps called “" + field.text.trim() + "”" + (ov.extras[0]?.prime || !Atlas.enabled ? "" : " — Enter asks Atlas")
                }
                Flow {
                    id: appFlow
                    width: parent.width
                    Repeater {
                        model: ov.apps
                        Item {
                            required property var modelData
                            required property int index
                            readonly property int seq: index + (ov.showFrequent ? ov.frequent.length : 0)
                            width: grid.cellW; height: grid.cellH
                            AppTile { anchors.centerIn: parent; entry: parent.modelData.e ?? null; folder: parent.modelData.f ?? null
                                      staggerIdx: parent.index + 6; selected: ov.sel === parent.seq }
                        }
                    }
                }
                Column {   // files matching the search
                    id: filesBlock
                    readonly property int cols: Math.max(1, Math.floor(width / 260))
                    visible: ov.q !== "" && ov.fileHits.length > 0
                    width: parent.width
                    spacing: 8
                    Txt { leftPadding: 10; text: "Files"; font.weight: Font.DemiBold; color: Theme.sub; font.pixelSize: 13 }
                    Flow {
                        x: 6; width: parent.width - 12; spacing: 8
                        Repeater {
                            model: filesBlock.visible ? ov.fileHits : []
                            FileChip { required property var modelData; file: modelData
                                       width: (filesBlock.width - 12 - 8 * (filesBlock.cols - 1)) / filesBlock.cols }
                        }
                    }
                }
            }
        }
    
        // ------------------------------------------------------------ an open folder
        Item {
            anchors.fill: parent
            visible: fsp.value > 0.01
            z: 10
            Spring { id: fsp; target: ov.folder ? 1 : 0; k: 280; c: 25; precision: 0.002 }
            Rectangle {   // the library behind it dims; click it to close the folder
                anchors.fill: parent; radius: card.radius
                color: Theme.light ? Qt.rgba(1, 1, 1, 0.45) : Qt.rgba(0, 0, 0, 0.4)
                opacity: Math.min(1, fsp.value)
                MouseArea { anchors.fill: parent; onClicked: ov.folderId = "" }
            }
            Glass {
                id: folderPanel
                strong: true
                anchors.centerIn: parent
                width: Math.min(parent.width - 160, Math.max(420, Math.min(5, ov.folder?.apps.length ?? 1) * 120 + 48))
                height: 96 + Math.ceil((ov.folder?.apps.length ?? 1) / Math.max(1, Math.floor((width - 48) / 120))) * 118
                radius: Theme.r(30)
                opacity: Math.min(1, fsp.value * 1.4)
                scale: 0.86 + 0.14 * fsp.value
                MouseArea { anchors.fill: parent }
                TextInput {   // the name; click to rename, Enter keeps it
                    id: fname
                    anchors.horizontalCenter: parent.horizontalCenter; y: 22
                    width: Math.min(parent.width - 60, Math.max(80, contentWidth + 8))
                    horizontalAlignment: TextInput.AlignHCenter
                    text: ov.folder?.name ?? ""
                    color: Theme.text; selectionColor: Theme.accent
                    font.family: Theme.font; font.pixelSize: 22; font.weight: Font.DemiBold
                    onEditingFinished: { if (ov.folder) Pins.renameFolder(ov.folder.id, text); field.focusNow(); }
                    Keys.onEscapePressed: { text = ov.folder?.name ?? ""; field.focusNow(); }
                    Rectangle { anchors.fill: parent; anchors.margins: -6; radius: Theme.r(10); z: -1
                                color: fname.activeFocus ? Theme.ink(0.1) : "transparent" }
                }
                Flow {
                    x: 24; y: 78; width: parent.width - 48
                    Repeater {
                        model: ov.folder?.apps ?? []
                        Item {
                            required property string modelData
                            width: 120; height: 118
                            AppTile { anchors.centerIn: parent; entry: Pins.entry(parent.modelData); inFolder: true }
                        }
                    }
                }
                Txt { anchors.horizontalCenter: parent.horizontalCenter; anchors.bottom: parent.bottom; anchors.bottomMargin: 10
                      text: "Drag an app out to remove it"; font.pixelSize: 11; color: Theme.sub }
            }
        }

        // the icon under the pointer while dragging
        IconImage {
            z: 20
            visible: !!ov.dragEntry
            implicitSize: 64
            x: ov.dragX - 32; y: ov.dragY - 32
            source: ov.dragEntry ? Quickshell.iconPath(ov.dragEntry.icon || "", "application-x-executable") : ""
        }
}
}
