pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs

// Memory nearly used up (scripts/memwatch.py): the island names the app that has the most and offers
// to close it, before the computer gets stuck. Windows are closed the normal way, so the app can still
// ask to save. Nothing is closed by itself. Settings › Health.
// In a game it shows over the game and offers the next biggest app, never the game or Steam. If the system
// stopped something because memory ran out, it says so: it looks like a crash, but isn't one.
Singleton {
    id: root
    readonly property bool on: Ui.loaded && Ui.opt("memWarn") !== false
    readonly property string py: Quickshell.shellDir + "/scripts/memwatch.py"
    function gb(n) { return (n / 1073741824).toFixed(1) + " GB"; }
    function nameOf(a) { return a.window ? DesktopEntries.heuristicLookup(a.cls)?.name ?? a.name : a.name; }
    Process {
        running: root.on && !Theme.test
        command: ["setpriv", "--pdeathsig", "TERM", "python3", "-I", root.py, "watch"]
        stdout: SplitParser { onRead: (l) => { let v; try { v = JSON.parse(l); } catch (e) { return; } root.take(v); } }
    }
    function gone(k) {
        const name = k.game ? k.name : DesktopEntries.heuristicLookup(k.app)?.name ?? k.name;
        const tip = k.game ? "Close your browser and other apps before you play, or lower the game's texture quality"
                           : "Close apps you don't need before you open it again";
        Suggest.withdraw("memory"); Suggest.rearm("killed");
        Suggest.offer({ id: "killed", urgent: true, over: true, icon: "memory_alt", title: name + " was stopped: memory ran out",
                        sub: "It didn't crash. " + tip, lines: 3, action: "OK", run: () => {} });
        Notifs.add({ app: "Daimler", summary: name + " was stopped: memory ran out", body: "The computer had no memory left, so the system stopped it. " + tip + ".",
                     icon: "dialog-warning", time: Date.now() }, true);
    }
    function take(v) {
        if (v.killed) { root.gone(v.killed); return; }
        Suggest.rearm("memory");
        if (v.ok) { Suggest.withdraw("memory"); return; }
        const a = v.app;
        Suggest.withdraw("memory");
        if (v.game) {
            Suggest.offer({ id: "memory", urgent: true, over: true, icon: "memory_alt", title: "Memory is almost full", lines: 3,
                            sub: a ? nameOf(a) + " uses " + gb(a.mem) + ". " + (a.window ? "Close it" : "Stop it (unsaved work in it is lost)") + " so " + v.game + " can keep running"
                                   : v.game + " may be stopped soon. Lower its texture quality or restart it",
                            action: a ? a.window ? "Close it" : "Stop it" : "OK", run: () => { if (a) root.close(a); } });
            return;
        }
        Suggest.offer({ id: "memory", urgent: true, over: true, icon: "memory_alt", title: "Memory is almost full",
                        sub: a ? nameOf(a) + " uses " + gb(a.mem) + (a.window ? "" : " · unsaved work in it is lost") : gb(v.left) + " left · close something you don't need",
                        action: a ? a.window ? "Close it" : "Stop it" : "OK", run: () => { if (a) root.close(a); } });
    }
    function close(a) {
        if (a.window) for (const w of a.windows) Hypr.dispatch(`hl.dsp.window.close({ window = "address:0x${String(w).replace(/^0x/, "")}" })`);
        else Quickshell.execDetached(["python3", "-I", root.py, "stop", String(a.pid), a.start]);
    }
    IpcHandler { target: "memory"
        function fake(json: string): void { root.take(JSON.parse(json)); } }
}
