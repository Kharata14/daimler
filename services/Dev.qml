pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import qs

// For programmers (scripts/dev.py, Settings › Developer):
//  - the git branch of the window you're in, in the bar
//  - your open pull requests' checks, on the island when they pass or fail (your own `gh` login)
//  - what your programs serve on localhost: Control Center › Dev servers, and "localhost:5173 is ready"
//  - your projects in search
//  - copied JSON, tokens, timestamps, base64: the island offers to format or decode them (here, nothing sent)
//  - a copied error: the island opens the line of your code it's about
//  - pull requests waiting for your review, each to try in its own folder (scripts/devgit.py)
//  - a dev server on your phone, through a link only the QR code has (scripts/devshare.py)
//  - what isn't committed or pushed, in the power menu; the last two copies compared (modules/Compare.qml)
//  - how long you spent in each project and branch (kept only on this computer)
Singleton {
    id: root
    readonly property string py: Quickshell.shellDir + "/scripts/dev.py"
    property var projects: []
    property var editors: ({})
    property var roots: []
    property var ctx: ({})                 // {name, root, branch, dirty, ahead, behind}
    property var ports: []                 // [{port, addr, proc, label, pid, dev, local}]
    readonly property var devPorts: ports.filter(p => p.dev)
    property var prs: []
    property bool prsOk: false
    property string prsWhy: ""             // nogh | nologin | error
    signal portReady(var p)
    signal prDone(var pr)
    signal clipHint(var h)
    signal reviewAsked(var pr)
    signal note(string icon, string title, string sub)     // a short word on the island
    readonly property string scripts: Quickshell.shellDir + "/scripts/"

    readonly property bool gitOn: Ui.barList.some(x => x.id === "git" && x.on)
    readonly property bool portsOn: Ui.opt("devPorts") !== false
    readonly property bool prsOn: Ui.opt("devPrs") !== false
    readonly property bool clipOn: Ui.opt("devClip") !== false
    readonly property bool errOn: Ui.opt("devErrors") !== false
    readonly property bool reviewsOn: Ui.opt("devReviews") !== false
    readonly property bool timeOn: Ui.opt("devTime") !== false

    property real _projAt: 0
    function loadProjects(refresh) {
        if (projP.running || (!refresh && Date.now() - root._projAt < 30000 && root.projects.length)) return;
        root._projAt = Date.now();
        projP.command = ["python3", "-I", root.py, "projects"].concat(refresh ? ["refresh"] : []);
        projP.running = true;
    }
    function open(path, how) { Quickshell.execDetached(["python3", "-I", root.py, "open", path, how || "editor"]); }
    function stop(pid) { stopP.command = ["python3", "-I", root.py, "stop", String(pid)]; stopP.running = true; }
    function refreshPorts() { if (!portP.running) portP.running = true; }
    function refreshPrs() { if (!prP.running) prP.running = true; }
    property string editor: ""             // your choice, "" = automatic
    function setEditor(id) { root.editor = id; Quickshell.execDetached(["python3", "-I", root.py, "editor", id || "auto"]); }
    function addRoot() { rootP.command = ["python3", "-I", root.py, "addroot"]; rootP.running = true; }
    function delRoot(p) { rootP.command = ["python3", "-I", root.py, "delroot", p]; rootP.running = true; }
    Process { id: rootP; onExited: { root.info(); root.loadProjects(false); } }
    FileView { path: (Quickshell.env("XDG_CONFIG_HOME") || Theme.home + "/.config") + "/daimler/dev.json"; watchChanges: true; printErrors: false
               onLoaded: { try { root.editor = JSON.parse(text()).editor ?? ""; } catch (e) {} } onFileChanged: reload() }
    function info() { if (!infoP.running) infoP.running = true; }

    Process { id: projP
        stdout: StdioCollector { onStreamFinished: { try { root.projects = JSON.parse(text); } catch (e) {} } } }
    Process { id: infoP
        command: ["sh", "-c", 'python3 -I "$1" editors; python3 -I "$1" roots', "_", root.py]
        stdout: StdioCollector { onStreamFinished: {
            const l = text.trim().split("\n");
            try { root.editors = JSON.parse(l[0]); root.roots = JSON.parse(l[1]); } catch (e) {}
        } } }
    Process { id: stopP; onExited: Qt.callLater(root.refreshPorts) }

    // ------------------------------------------------ git of the window you're in
    readonly property var focused: Hypr.clients.find(c => c.focusHistoryID === 0) ?? null
    readonly property string focusKey: focused ? focused.address + " " + focused.title : ""
    property bool ctxWanted: false         // a note is waiting for a project (services/Later.qml)
    readonly property bool ctxOn: gitOn || timeOn || ctxWanted          // the bar's branch, or time per project
    onFocusKeyChanged: if (ctxOn) ctxSoon.restart()
    onCtxOnChanged: if (ctxOn) ctxSoon.restart(); else root.ctx = ({})
    Timer { id: ctxSoon; interval: 350; onTriggered: root.askCtx() }
    Timer { interval: 8000; repeat: true; running: root.ctxOn && !Ui.locked && !!root.ctx.root; onTriggered: root.askCtx() }   // commits, edits
    readonly property var devApps: /foot|kitty|alacritty|wezterm|konsole|terminal|kgx|ghostty|xterm|tilix|terminator|code|codium|vscodium|cursor|zed|jetbrains|rider|idea|pycharm|webstorm|clion|goland|rustrover|phpstorm|android-studio|sublime|kate|kwrite|nvim|neovide|emacs|godot|lapce|helix|gedit|texteditor|geany/i
    function askCtx() {
        const f = root.focused;
        if (!f || !f.pid || !root.devApps.test(f.class || f.initialClass || "")) { if (root.ctx.root) root.ctx = ({}); return; }
        if (ctxP.running) { ctxSoon.restart(); return; }
        ctxP.command = ["python3", "-I", root.py, "ctx", String(f.pid), f.class || "", f.title || ""];
        ctxP.running = true;
    }
    Process { id: ctxP
        stdout: StdioCollector { onStreamFinished: { try { root.ctx = JSON.parse(text) || ({}); } catch (e) { root.ctx = ({}); } } } }

    // ------------------------------------------------ localhost
    property var _seenPorts: null
    // every 5 s only `ss` (a few ms); the full look (dev.py) only when what listens changed
    property string _ssLast: ""
    Timer { interval: 5000; repeat: true; triggeredOnStart: true; running: !Theme.test && root.portsOn && !Ui.locked; onTriggered: if (!ssP.running) ssP.running = true }
    Process { id: ssP
        command: ["ss", "-ltnpH"]
        stdout: StdioCollector { onStreamFinished: {
            const k = text.split("\n").map(l => l.replace(/\s+/g, " ").replace(/,fd=\d+/g, "")).sort().join("\n");
            if (k !== root._ssLast) { root._ssLast = k; root.refreshPorts(); }
        } } }
    Process { id: portP
        command: ["python3", "-I", root.py, "ports"]
        stdout: StdioCollector { onStreamFinished: {
            let l; try { l = JSON.parse(text); } catch (e) { return; }
            root.ports = l;
            const now = new Set(l.map(p => p.port + ":" + p.pid));
            if (root._seenPorts && Ui.opt("devPortNote") !== false)
                for (const p of l) if (p.dev && !root._seenPorts.has(p.port + ":" + p.pid)) { root.portReady(p); break; }
            root._seenPorts = now;
        } } }

    // ------------------------------------------------ pull requests
    property var _prState: null
    Timer { interval: 180000; repeat: true; triggeredOnStart: true; running: !Theme.test && (root.prsOn || root.reviewsOn) && !Ui.locked; onTriggered: root.refreshPrs() }
    Process { id: prP
        command: ["python3", "-I", root.py, "prs"]
        stdout: StdioCollector { onStreamFinished: {
            let r; try { r = JSON.parse(text); } catch (e) { return; }
            root.prsOk = !!r.ok; root.prsWhy = r.why ?? ""; root.prs = r.prs ?? [];
            if (!r.ok) return;
            root.reviews = r.reviews ?? [];
            // someone asked since the last look (what was there when Daimler started isn't news)
            if (root._asked && root.reviewsOn) for (const p of root.reviews) if (!root._asked.has(p.id)) { root.reviewAsked(p); break; }
            root._asked = new Set(root.reviews.map(p => p.id));
            const st = {};
            for (const p of root.prs) {
                st[p.id] = p.state;
                if (!root._prState) continue;
                const was = root._prState[p.id];
                const done = p.state === "SUCCESS" || p.state === "FAILURE" || p.state === "ERROR";
                // finished since the last look, or a new one that already failed
                if (root.prsOn && done && (was === "PENDING" || was === "EXPECTED" || (was === undefined && p.state !== "SUCCESS"))) root.prDone(p);
            }
            root._prState = st;
        } } }

    // ------------------------------------------------ the clipboard
    // each copy: its text on stdin to dev.py (not kept anywhere); password managers' copies are skipped
    property real _clipStart: 0          // it also tells about what was copied before it started: not news
    Process {
        running: !Theme.test && (root.clipOn || root.errOn)
        onRunningChanged: if (running) root._clipStart = Date.now()
        command: ["setpriv", "--pdeathsig", "KILL", "wl-paste", "-t", "text", "--watch", "sh", "-c",
                  '[ "$CLIPBOARD_STATE" = sensitive ] && { cat >/dev/null; exit 0; }; t=$(head -c 500000); ' +
                  // JSON, an encoded link, or "File.ext:12", "File.ext(12", "line 12" somewhere in it; else only one long word
                  'case "$t" in "{"*|"["*|http*%*|*.[a-z]*:[0-9]*|*.[a-z]*:line\\ [0-9]*|*.[a-z]*\\([0-9]*|*", line "[0-9]*) ;; *[!0-9]*) case "$t" in *[!A-Za-z0-9+/=_.-]*) exit 0;; esac; [ ${#t} -ge 16 ] || exit 0;; "") exit 0;; esac; ' +
                  'printf %s "$t" | python3 -I "$1" clip', "_", root.py]
        stdout: SplitParser { onRead: (line) => {
            let h; try { h = JSON.parse(line); } catch (e) { return; }
            if (h && h.kind && !Retype.quiet() && (h.kind === "error" ? root.errOn : root.clipOn) && Date.now() - root._clipStart > 2500) root.clipHint(h);
        } }
    }

    function goTo(h) { Quickshell.execDetached(["python3", "-I", root.py, "goto", h.file, String(h.line)]); }

    // ------------------------------------------------ pull requests waiting for your review
    property var reviews: []               // [{id, num, title, repo, url, by}]
    property var _asked: null
    property var tried: []                 // [{id, dir, title}] the ones in their own folder
    property string trying: ""             // the one being fetched
    property string tryMsg: ""
    readonly property var triedOnly: tried.filter(t => !reviews.some(r => r.id === t.id))
    function triedDir(id) { return root.tried.find(t => t.id === id)?.dir ?? ""; }
    function loadTried() { if (!Theme.test && !triedP.running) triedP.running = true; }
    function tryPr(pr) {
        if (root.trying) return;
        root.trying = pr.id; root.tryMsg = "";
        tryP.command = ["python3", "-I", root.scripts + "devgit.py", "try", pr.repo, String(pr.num), pr.title]; tryP.running = true;
    }
    function donePr(id) {
        if (root.trying) return;
        const m = id.match(/^(.*)#(\d+)$/); if (!m) return;
        root.trying = id; root.tryMsg = "";
        doneP.command = ["python3", "-I", root.scripts + "devgit.py", "done", m[1], m[2]]; doneP.running = true;
    }
    Process { id: triedP
        command: ["python3", "-I", root.scripts + "devgit.py", "reviews"]
        stdout: StdioCollector { onStreamFinished: { try { root.tried = JSON.parse(text); } catch (e) {} } } }
    Process { id: tryP
        stdout: StdioCollector { onStreamFinished: {
            const id = root.trying; root.trying = "";
            let r = {}; try { r = JSON.parse(text); } catch (e) {}
            root.loadTried();
            if (r.ok) { root.open(r.dir, "editor"); root.note("rate_review", "Opening " + id.replace(/^.*\//, "").replace("#", " #"), "In its own folder; your work isn't touched"); }
            else { root.tryMsg = r.error || "Couldn't get it"; root.note("rate_review", "Couldn't get " + id.replace(/^.*\//, "").replace("#", " #"), root.tryMsg); }
        } } }
    Process { id: doneP
        stdout: StdioCollector { onStreamFinished: {
            root.trying = "";
            let r = {}; try { r = JSON.parse(text); } catch (e) {}
            if (!r.ok) root.tryMsg = r.error || "Couldn't remove it";
            root.loadTried();
        } } }

    // ------------------------------------------------ a dev server on your phone
    property int sharePort: 0              // the one your phone can open now
    property string shareUrl: ""
    property bool _shareClosed: false      // the firewall may be in the way
    function share(port) {
        if (root.sharePort === port && root.shareUrl) { root.showShare(); return; }
        if (Theme.test) { root.sharePort = port; root.shareUrl = "http://192.0.2.10:1722/daimler-example"; root.showShare(); return; }
        root._shareNext = port;
        if (shareP.running) shareP.running = false; else root._shareGo();     // one at a time
    }
    function unshare() { root._shareNext = 0; shareP.running = false; root.sharePort = 0; root.shareUrl = ""; }
    property int _shareNext: 0
    function _shareGo() {
        const p = root._shareNext; root._shareNext = 0; root.shareUrl = ""; root.sharePort = p;
        if (!p) return;
        shareP.command = ["setpriv", "--pdeathsig", "TERM", "python3", "-I", root.scripts + "devshare.py", String(p)]; shareP.running = true;
    }
    function showShare() {
        Qr.show(root.shareUrl, "localhost:" + root.sharePort + " on your phone",
                root._shareClosed ? "Scan it with a phone on this Wi-Fi. If it doesn't open, the firewall is closed for it (Settings › Privacy & security)"
                                  : "Scan it with a phone on this Wi-Fi. Only a phone that scans it gets in, until you close it in Control Center");
    }
    Process { id: shareP
        stdout: SplitParser { onRead: (line) => {
            let r; try { r = JSON.parse(line); } catch (e) { return; }
            if (r.url) { root.shareUrl = r.url; root._shareClosed = !!r.firewall; root.showShare(); }
            else if (r.open) root.note("dns", "A phone opened localhost:" + root.sharePort, "Close it in Control Center");
            else if (r.end) root.note("dns", "Not on your phone any more", r.end);
            else if (r.error) root.note("dns", "Couldn't put it on your phone", r.error);
        } }
        onExited: root._shareGo() }

    // ------------------------------------------------ what's only on this computer (the power menu)
    property var unpushed: []              // [{name, path, changed, commits}]
    property int unpushedOlder: 0
    function loadUnpushed() { if (Ui.opt("devUnpushed") !== false && !Theme.test && !unP.running) unP.running = true; }
    Connections { target: Ui; function onSessionChanged() { if (Ui.session) root.loadUnpushed(); } }
    Process { id: unP
        command: ["python3", "-I", root.scripts + "devgit.py", "unpushed"]
        stdout: StdioCollector { onStreamFinished: { try { const r = JSON.parse(text); root.unpushed = r.items; root.unpushedOlder = r.older; } catch (e) {} } } }

    // ------------------------------------------------ the last two copies, side by side
    property var compared: null
    function compare() { if (!cmpP.running) cmpP.running = true; }
    Process { id: cmpP
        command: ["python3", "-I", root.scripts + "devcompare.py"]
        stdout: StdioCollector { onStreamFinished: {
            let r = {}; try { r = JSON.parse(text); } catch (e) {}
            if (!r.ok) { root.note("difference", "Nothing to compare", r.error || "Couldn't read what you copied"); return; }
            root.compared = r; Ui.closeAll(); Ui.picker = "compare";
        } } }

    // ------------------------------------------------ time per project and branch
    // Counted while a window of the project is in front and you were there in the last 3 minutes.
    // {day: {root: {n: name, b: {branch: seconds}}}}, 60 days, in ~/.local/state/quickshell
    property var times: ({})
    property int timesRev: 0               // the lists follow it (the map itself is changed in place)
    readonly property bool counting: timeOn && !Theme.test && !Ui.locked && !away.isIdle && !!ctx.root
    property var _cur: null
    property real _mark: 0
    property bool _timesDirty: false
    IdleMonitor { id: away; enabled: root.timeOn; timeout: 180; respectInhibitors: false }
    onCountingChanged: credit()
    onCtxChanged: credit()
    Timer { interval: 15000; repeat: true; running: root.counting; onTriggered: root.credit() }
    function credit() {
        const now = Date.now(), c = root._cur;
        if (c && now > root._mark) {
            const s = Math.min(40, (now - root._mark) / 1000), day = Qt.formatDate(new Date(), "yyyy-MM-dd");   // (asleep in between: not counted)
            const d = root.times[day] ?? (root.times[day] = {}), p = d[c.root] ?? (d[c.root] = { n: c.name, b: {} });
            p.b[c.branch] = Math.round(((p.b[c.branch] ?? 0) + s) * 10) / 10;
            root._timesDirty = true; if (!saveT.running) saveT.start();
        }
        root._mark = now;
        root._cur = root.counting ? { root: root.ctx.root, name: root.ctx.name, branch: root.ctx.branch || "" } : null;
    }
    Timer { id: saveT; interval: 30000; onTriggered: root.saveTimes() }
    function saveTimes() {
        if (!root._timesDirty || !root._timesLoaded) return;
        root._timesDirty = false;
        for (const k of Object.keys(root.times).sort().slice(0, -60)) delete root.times[k];
        timesF.setText(JSON.stringify(root.times)); root.timesRev++;
    }
    function clearTimes() { root.times = ({}); root._cur = null; root._timesDirty = false; saveT.stop(); timesF.setText("{}"); root.timesRev++; root.credit(); }
    function timesFor(days) {              // [{name, root, secs, branches: [[branch, secs]]}], longest first
        root.timesRev;
        const from = new Date(); from.setHours(12, 0, 0, 0); from.setDate(from.getDate() - days + 1);
        const first = Qt.formatDate(from, "yyyy-MM-dd"), sum = {};
        for (const day in root.times) if (day >= first) for (const r in root.times[day]) {
            const p = root.times[day][r], o = sum[r] ?? (sum[r] = { name: p.n, root: r, secs: 0, b: {} });
            for (const b in p.b) { o.secs += p.b[b]; o.b[b] = (o.b[b] ?? 0) + p.b[b]; }
        }
        return Object.values(sum).filter(o => o.secs >= 60).sort((a, b) => b.secs - a.secs)
                     .map(o => ({ name: o.name, root: o.root, secs: o.secs, branches: Object.entries(o.b).sort((a, b) => b[1] - a[1]) }));
    }
    function span(s) { const m = Math.round(s / 60); return m < 60 ? Math.max(1, m) + " min" : Math.floor(m / 60) + " h" + (m % 60 ? " " + m % 60 + " min" : ""); }
    property bool _timesLoaded: false
    FileView { id: timesF
        path: Quickshell.env("HOME") + "/.local/state/quickshell/daimler-devtime.json"; printErrors: false
        onLoaded: { if (root._timesLoaded) return;
            try { const had = root.times; root.times = JSON.parse(text()) || ({}); for (const d in had) if (!root.times[d]) root.times[d] = had[d]; } catch (e) {}
            root._timesLoaded = true; root.timesRev++; }
        onLoadFailed: root._timesLoaded = true }

    // the test desktop: qs ipc call dev fake
    IpcHandler { target: "dev"; enabled: Theme.test
        function fake(): void {
            root.ctx = { name: "harbor", root: "/tmp/harbor", branch: "feature/docks", dirty: 3, ahead: 1, behind: 0 };
            root.ports = [{ port: 5173, addr: "127.0.0.1", proc: "node", label: "vite", pid: 4242, dev: true, local: true },
                          { port: 5000, addr: "127.0.0.1", proc: "dotnet", label: "dotnet", pid: 4343, dev: true, local: true },
                          { port: 8384, addr: "0.0.0.0", proc: "helper", label: "helper", pid: 4444, dev: false, local: false }];
            root.prsOk = true;
            root.prs = [{ id: "sam/harbor#12", num: 12, title: "Faster docking", repo: "sam/harbor", url: "https://example.com", state: "SUCCESS" },
                        { id: "sam/harbor#9", num: 9, title: "Save files in the cloud", repo: "sam/harbor", url: "https://example.com", state: "PENDING" }];
            root.projects = [{ name: "harbor", path: "/tmp/harbor", kind: "godot", git: true }, { name: "harbor-site", path: "/tmp/harbor-site", kind: "node", git: true }];
        }
        function more(): void {
            root.reviews = [{ id: "sam/harbor#14", num: 14, title: "Night lights on the pier", repo: "sam/harbor", url: "https://example.com", by: "alex" },
                            { id: "sam/harbor#11", num: 11, title: "Quieter seagulls", repo: "sam/harbor", url: "https://example.com", by: "kim" }];
            root.tried = [{ id: "sam/harbor#11", dir: "/tmp/harbor-pr-11", title: "Quieter seagulls" }, { id: "sam/harbor#8", dir: "/tmp/harbor-pr-8", title: "Longer days" }];
            root.unpushed = [{ name: "harbor", path: "/tmp/harbor", changed: 3, commits: 2 }, { name: "harbor-site", path: "/tmp/harbor-site", changed: 0, commits: 1 },
                             { name: "notes", path: "/tmp/notes", changed: 1, commits: 0 }]; root.unpushedOlder = 2;
            const d = Qt.formatDate(new Date(), "yyyy-MM-dd");
            root.times = { [d]: { "/tmp/harbor": { n: "harbor", b: { main: 5400, "feature/docks": 9300 } }, "/tmp/harbor-site": { n: "harbor-site", b: { main: 2700 } } } };
            root.timesRev++;
        }
        function error(): void { root.clipHint({ kind: "error", title: "Open Player.cs, line 42", sub: "System.NullReferenceException: Object reference not set to an instance", file: "/tmp/harbor/Player.cs", line: 42 }); }
        function review(): void { root.reviewAsked(root.reviews[0]); }
        function share(): void { root.share(5173); }
        function compare(): void { root.compare(); }
        function port(): void { root.portReady(root.ports[0]); }
        function pr(): void { root.prDone({ id: "sam/harbor#9", num: 9, title: "Save files in the cloud", repo: "sam/harbor", url: "https://example.com", state: "FAILURE" }); }
        function clip(): void { root.clipHint({ kind: "json", title: "Copied JSON", sub: "3 keys · click to format it", act: "Format", copy: "{}" }); }
    }
    Component.onCompleted: { loadProjects(false); info(); loadTried(); }
}
