pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs

// Around system updates (scripts/sysupdate.py): Arch news that asks for something by hand before you
// update, settings files an update left beside yours, and when a restart is really needed.
// Looked at after login, every 6 hours, and right after pacman finishes. Settings › Health.
Singleton {
    id: root
    readonly property bool on: Ui.loaded
    property var news: []                  // [{ title, link, t, package }]
    property var files: []                 // [{ file, name, mine, theirs, why, same, t }]
    property var restart: null             // { why, text }
    property bool looked: false
    property string busy: ""               // the settings file being changed
    property string msg: ""
    signal leftBehind(int n)
    readonly property string py: Quickshell.shellDir + "/scripts/sysupdate.py"

    function check() { if (statP.running) again.restart(); else statP.running = true; }
    Timer { id: again; interval: 3000; onTriggered: root.check() }
    Timer { running: !Theme.test; interval: 3 * 60 * 1000; onTriggered: root.check() }
    Timer { running: !Theme.test; interval: 6 * 3600 * 1000; repeat: true; onTriggered: root.check() }
    Process {   // pacman takes its lock away: something was installed, updated or removed
        running: root.on && !Theme.test
        command: ["setpriv", "--pdeathsig", "TERM", "inotifywait", "-mq", "-e", "delete", "--format", "%f", "/var/lib/pacman"]
        stdout: SplitParser { onRead: (l) => { if (l === "db.lck") settle.restart(); } }
    }
    Timer { id: settle; interval: 5000; onTriggered: root.check() }
    Process {
        id: statP
        command: ["python3", "-I", root.py, "status"].concat(Ui.opt("archNews") !== false ? [] : ["--no-news"])
        stdout: StdioCollector { onStreamFinished: { let r; try { r = JSON.parse(text); } catch (e) { return; } root.take(r); } }
    }
    function take(r) {
        root.news = r.news ?? []; root.files = r.files ?? []; root.restart = r.restart ?? null; root.looked = true;
        for (const n of root.news)
            Suggest.offer({ id: "news " + n.link, icon: "campaign", title: n.package ? "Before you update " + n.package : "Before you update", sub: n.title,
                            action: "Read", run: () => root.read(n) });
        if (root.restart && Ui.opt("restartNote") !== false)
            Suggest.offer({ id: "restart", icon: "restart_alt", title: "Restart when you can", sub: root.restart.text, action: "Restart…", run: () => Ui.open("session") });
        else Suggest.withdraw("restart");
        if (!known.done) return;
        const now = root.files.map(f => f.file + " " + f.t), fresh = now.filter(f => !root._known.includes(f));
        if (now.join("\n") !== root._known.join("\n")) { root._known = now; known.setText(JSON.stringify(now)); }
        if (fresh.length && Ui.opt("pacnewNote") !== false) root.leftBehind(root.files.length);
    }
    property var _known: []                // the ones you've been told about
    FileView { id: known; path: Quickshell.env("HOME") + "/.local/state/daimler/pacnew-told.json"; printErrors: false
               property bool done: false
               onLoaded: { try { root._known = JSON.parse(text()); } catch (e) {} done = true; } onLoadFailed: done = true }
    function read(n) { Quickshell.execDetached(["xdg-open", n.link]); }
    function readDone(n) {                 // done with it: the Store and the island stop mentioning it
        root.news = root.news.filter(x => x.link !== n.link); Suggest.withdraw("news " + n.link);
        Quickshell.execDetached(["python3", "-I", root.py, "read", n.link]);
    }

    // ---- one settings file: what's different, keep yours, take the new one
    property string shown: ""
    property var lines: []
    property string linesNote: ""
    function show(f) {
        if (root.shown === f.file) { root.shown = ""; root.lines = []; return; }
        root.shown = f.file; root.lines = []; root.linesNote = "";
        diffP.running = false; diffP.command = ["python3", "-I", root.py, "diff", f.file]; diffP.running = true;
    }
    Process { id: diffP
        stdout: StdioCollector { onStreamFinished: { if (!text) return; let r = {}; try { r = JSON.parse(text); } catch (e) { return; }
            root.lines = r.lines ?? []; root.linesNote = r.error ?? (r.more ? "and " + r.more + " more lines" : root.lines.length ? "" : "The two are the same"); } } }
    function swap(what, f) {
        if (swapP.running) return;
        root.busy = f.file; root.msg = ""; swapP.what = what; swapP.command = ["python3", "-I", root.py, what, f.file]; swapP.running = true;
    }
    Process { id: swapP; property string what: ""
        stdout: StdioCollector { onStreamFinished: { let r = {}; try { r = JSON.parse(text); } catch (e) {}
            const n = root.busy.split("/").pop().replace(/\.pacnew$/, "");
            root.msg = r.ok ? (swapP.what === "keep" ? "Kept your " + n : "Took the new " + n) + ". The other one is in " + r.backup : r.error === "Cancelled" ? "" : r.error || "It couldn't be changed";
            if (r.ok) root.shown = "";
            root.busy = ""; root.check(); } } }
    IpcHandler { target: "sysupdate"
        function check(): void { root.check(); }
        function fake(json: string): void { root.take(JSON.parse(json)); }
        function compare(i: int): void { root.show(root.files[i]); }
        function state(): string { return JSON.stringify({ news: root.news, files: root.files, restart: root.restart, shown: root.shown, lines: root.lines.length, note: root.linesNote }); } }
}
