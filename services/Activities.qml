pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// Things in progress, shown live on the island: browser downloads and Steam installs
// (scripts/activities.py), apps that send progress notifications (the standard "value" hint),
// and long terminal commands when they finish (a fish hook calls `activity command`).
//   qs -c daimler ipc call activity progress <id> "<title>" <percent>   (any script; percent -1 = unknown)
//   qs -c daimler ipc call activity finish <id> "<title>" "<sub>"
Singleton {
    id: root
    property var items: []                // [{ id, kind, title, sub, progress, icon }], newest first
    readonly property var top: items.length ? items[0] : null
    signal finished(var item)             // { title, sub, icon, path, ok } -> the island says so

    function set(it) {
        const i = root.items.findIndex(x => x.id === it.id);
        if (i < 0) root.items = [it, ...root.items];
        else { const l = root.items.slice(); l[i] = Object.assign({}, l[i], it); root.items = l; }
    }
    function drop(id) { root.items = root.items.filter(x => x.id !== id); }
    function finish(it) { drop(it.id); root.finished(it); }

    function handle(line) {
        let m;
        try { m = JSON.parse(line); } catch (e) { return; }
        if (m.op === "set") set({ id: m.id, kind: m.kind, title: m.title, sub: m.sub, progress: m.progress, icon: m.icon });
        else if (m.op === "done") finish({ id: m.id, title: m.title, sub: m.sub, icon: m.icon, path: m.path || "", ok: true });
        else if (m.op === "drop") drop(m.id);
    }

    Process {
        id: proc
        running: true
        command: ["python3", "-I", Quickshell.shellDir + "/scripts/activities.py"]
        stdout: SplitParser { onRead: (line) => root.handle(line) }
        onExited: retry.restart()
    }
    Timer { id: retry; interval: 10000; onTriggered: proc.running = true }

    // ------------------------------------------------------------- progress notifications
    // apps that report progress by replacing one notification (hint "value", 0..100)
    function fromNotification(n) {
        const id = "n" + n.id;
        const upd = () => {
            const v = Number(n.hints?.value);
            if (!(v >= 0)) return;
            if (v >= 100) finish({ id: id, title: n.summary || n.appName, sub: n.body || "Done", icon: "task_alt", path: "", ok: true });
            else set({ id: id, kind: "app", title: n.summary || n.appName, sub: n.body || n.appName, progress: v / 100, icon: "progress_activity" });
        };
        upd();
        n.hintsChanged.connect(upd);
        n.closed.connect(() => root.drop(id));
    }

    // ------------------------------------------------------------- terminal commands
    function command(cmd, ms, status) {
        const s = Math.round(ms / 1000);
        const took = s >= 3600 ? Math.floor(s / 3600) + "h " + Math.floor(s % 3600 / 60) + "m"
                   : s >= 60 ? Math.floor(s / 60) + "m " + (s % 60) + "s" : s + "s";
        const short = cmd.length > 48 ? cmd.slice(0, 46) + "…" : cmd;
        root.finished({ title: short, sub: (status === 0 ? "Finished · " : "Failed (" + status + ") · ") + took,
                        icon: status === 0 ? "check_circle" : "error", path: "", ok: status === 0, kind: "command" });
    }

    IpcHandler {
        target: "activity"
        function command(cmd: string, ms: int, status: int): void { root.command(cmd, ms, status); }
        function progress(id: string, title: string, percent: int): void {
            root.set({ id: id, kind: "script", title: title, sub: percent >= 0 ? percent + "%" : "", progress: percent >= 0 ? percent / 100 : -1, icon: "progress_activity" });
        }
        function finish(id: string, title: string, sub: string): void { root.finish({ id: id, title: title, sub: sub, icon: "task_alt", path: "", ok: true }); }
        function list(): string { return JSON.stringify(root.items); }
        // a one-off "done" on the island (instant commands use it)
        function flash(icon: string, title: string, sub: string): void { root.finished({ title: title, sub: sub, icon: icon, path: "", ok: true }); }
    }
}
