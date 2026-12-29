pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs

// Settings › Storage › Files you forgot (scripts/forgotten.py): identical copies, and big files nothing
// has changed in a year. It looks when you ask, ticks nothing by itself, and only moves things to the
// Trash; of identical files one always stays.
Singleton {
    id: root
    property var found: null               // { copies: [{ size, files }], old: [], opened, more }
    property var ticked: ({})              // path -> its size
    property string doing: ""              // what it's busy with
    property string msg: ""
    readonly property bool busy: scanP.running || trashP.running
    readonly property var paths: Object.keys(ticked)
    readonly property real bytes: paths.reduce((a, k) => a + ticked[k], 0)
    readonly property string py: Quickshell.shellDir + "/scripts/forgotten.py"

    function look() { if (busy) return; root.msg = ""; root.ticked = ({}); root.doing = "Starting…"; scanP.running = true; }
    function stop() { scanP.running = false; root.doing = ""; }
    function tick(path, size, group) {
        const t = Object.assign({}, root.ticked);
        if (t[path] !== undefined) delete t[path];
        else {
            if (group && group.files.every(f => f.path === path || t[f.path] !== undefined)) { root.msg = "One of the copies has to stay"; return; }
            t[path] = size;
        }
        root.msg = ""; root.ticked = t;
    }
    function tickExtras() {                // every copy except the one most worth keeping
        const t = Object.assign({}, root.ticked);
        for (const g of root.found?.copies ?? []) for (const f of g.files) if (f.extra) t[f.path] = g.size; else delete t[f.path];
        root.msg = ""; root.ticked = t;
    }
    function trash() {
        if (busy || !paths.length) return;
        const seen = {};
        for (const g of root.found.copies) for (const f of g.files) seen[f.path] = [g.size, f.m];
        for (const f of root.found.old) seen[f.path] = [f.size, f.m];
        trashP.req = JSON.stringify({ paths: root.paths, seen: seen, copies: root.found.copies.map(g => g.files.map(f => f.path)) });
        root.doing = "Moving to the Trash…"; trashP.running = true;
    }
    Process { id: scanP
        command: ["setpriv", "--pdeathsig", "TERM", "python3", "-I", root.py, "scan"]
        stdout: SplitParser { onRead: (l) => { let r; try { r = JSON.parse(l); } catch (e) { return; } if (r.doing) root.doing = r.doing; else if (r.copies) root.found = r; } }
        onExited: (code) => { if (code !== 0 && root.doing) root.msg = "It couldn't finish looking"; root.doing = ""; } }
    Process { id: trashP
        property string req: ""
        stdinEnabled: true
        command: ["python3", "-I", root.py, "trash"]
        onStarted: { write(req); stdinEnabled = false; }
        onExited: { stdinEnabled = true; root.doing = ""; }
        stdout: StdioCollector { onStreamFinished: { let r; try { r = JSON.parse(text); } catch (e) { root.msg = "It couldn't be moved"; return; }
            const gone = new Set(r.moved);
            root.found = Object.assign({}, root.found, { old: root.found.old.filter(f => !gone.has(f.path)),
                copies: root.found.copies.map(g => ({ size: g.size, files: g.files.filter(f => !gone.has(f.path)) })).filter(g => g.files.length > 1) });
            root.ticked = ({});
            root.msg = (r.moved.length ? NetUse.size(r.bytes) + " moved to the Trash. The space is free once the Trash is emptied" : "Nothing was moved") + (r.kept ? " · " + r.kept + " stayed: changed since, or the last copy" : ""); } } }
    IpcHandler { target: "forgotten"
        function look(): void { root.look(); }
        function extras(): void { root.tickExtras(); }
        function trash(): void { root.trash(); }
        function state(): string { return JSON.stringify({ doing: root.doing, msg: root.msg, ticked: root.paths.length, copies: root.found?.copies.length ?? -1, old: root.found?.old.length ?? -1 }); } }
}
