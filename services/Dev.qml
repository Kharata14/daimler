pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs

// For programmers (scripts/dev.py, Settings › Developer):
//  - the git branch of the window you're in, in the bar
//  - your open pull requests' checks, on the island when they pass or fail (your own `gh` login)
//  - what your programs serve on localhost: Control Center › Dev servers, and "localhost:5173 is ready"
//  - your projects in search
//  - copied JSON, tokens, timestamps, base64: the island offers to format or decode them (here, nothing sent)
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

    readonly property bool gitOn: Ui.barList.some(x => x.id === "git" && x.on)
    readonly property bool portsOn: Ui.opt("devPorts") !== false
    readonly property bool prsOn: Ui.opt("devPrs") !== false
    readonly property bool clipOn: Ui.opt("devClip") !== false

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
    onFocusKeyChanged: if (gitOn) ctxSoon.restart()
    onGitOnChanged: if (gitOn) ctxSoon.restart(); else root.ctx = ({})
    Timer { id: ctxSoon; interval: 350; onTriggered: root.askCtx() }
    Timer { interval: 8000; repeat: true; running: root.gitOn && !Ui.locked && !!root.ctx.root; onTriggered: root.askCtx() }   // commits, edits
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
    Timer { interval: 180000; repeat: true; triggeredOnStart: true; running: !Theme.test && root.prsOn && !Ui.locked; onTriggered: root.refreshPrs() }
    Process { id: prP
        command: ["python3", "-I", root.py, "prs"]
        stdout: StdioCollector { onStreamFinished: {
            let r; try { r = JSON.parse(text); } catch (e) { return; }
            root.prsOk = !!r.ok; root.prsWhy = r.why ?? ""; root.prs = r.prs ?? [];
            if (!r.ok) return;
            const st = {};
            for (const p of root.prs) {
                st[p.id] = p.state;
                if (!root._prState) continue;
                const was = root._prState[p.id];
                const done = p.state === "SUCCESS" || p.state === "FAILURE" || p.state === "ERROR";
                // finished since the last look, or a new one that already failed
                if (done && (was === "PENDING" || was === "EXPECTED" || (was === undefined && p.state !== "SUCCESS"))) root.prDone(p);
            }
            root._prState = st;
        } } }

    // ------------------------------------------------ the clipboard
    // each copy: its text on stdin to dev.py (not kept anywhere); password managers' copies are skipped
    property real _clipStart: 0          // it also tells about what was copied before it started: not news
    Process {
        running: !Theme.test && root.clipOn
        onRunningChanged: if (running) root._clipStart = Date.now()
        command: ["setpriv", "--pdeathsig", "KILL", "wl-paste", "-t", "text", "--watch", "sh", "-c",
                  '[ "$CLIPBOARD_STATE" = sensitive ] && { cat >/dev/null; exit 0; }; t=$(head -c 500000); ' +
                  'case "$t" in "{"*|"["*|http*%*) ;; *[!0-9]*) case "$t" in *[!A-Za-z0-9+/=_.-]*) exit 0;; esac; [ ${#t} -ge 16 ] || exit 0;; "") exit 0;; esac; ' +
                  'printf %s "$t" | python3 -I "$1" clip', "_", root.py]
        stdout: SplitParser { onRead: (line) => {
            let h; try { h = JSON.parse(line); } catch (e) { return; }
            if (h && h.kind && Date.now() - root._clipStart > 2500) root.clipHint(h);
        } }
    }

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
        function port(): void { root.portReady(root.ports[0]); }
        function pr(): void { root.prDone({ id: "sam/harbor#9", num: 9, title: "Save files in the cloud", repo: "sam/harbor", url: "https://example.com", state: "FAILURE" }); }
        function clip(): void { root.clipHint({ kind: "json", title: "Copied JSON", sub: "3 keys · click to format it", act: "Format", copy: "{}" }); }
    }
    Component.onCompleted: { loadProjects(false); info(); }
}
