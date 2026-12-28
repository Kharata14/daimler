pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs

// 4-finger touchpad swipes that the panels follow, like a phone (Daimler's own; you can choose others):
//   up    opens the app library  (or closes the Control Center if it's open)
//   down  opens the Control Center (or closes the app library if it's open)
// scripts/touchgest.py streams the fingers; while one is going, `target` names the panel and
// `follow` is how open it should be drawn right now (0..1). On release it opens or closes with the
// speed of the fingers (`velocity`, in panel-openness per second).
Singleton {
    id: root
    property string target: ""        // "search" | "cc" while a swipe drives it
    property bool opening: true
    property real follow: -1           // -1 = not following
    property real velocity: 0          // handed to the panel's spring on release
    property real endedAt: 0
    // Hyprland's own 4-finger up/down (overview toggle) fires during these swipes: ignore it then
    function recent() { return target !== "" || Date.now() - endedAt < 900; }

    // what 4 fingers up / down do (Settings › Mouse & touchpad › Gestures, scripts/gestures.py):
    // the app library or Control Center follow the fingers here; anything else is Hyprland's to do
    property var picks: ({})
    function pick(dir) { return picks[dir === "up" ? "4up" : "4down"] ?? (dir === "up" ? "library" : "cc"); }
    FileView {
        path: (Quickshell.env("XDG_CONFIG_HOME") || (Quickshell.env("HOME") + "/.config")) + "/hypr/custom/daimler-gestures.json"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: { try { root.picks = JSON.parse(text()); } catch (e) { root.picks = {}; } }
        onLoadFailed: root.picks = {}
    }

    function begin(dir) {
        if (Ui.locked) return;
        const a = pick(dir);
        if (a !== "library" && a !== "cc") return;
        const panel = a === "library" ? "search" : "cc", other = panel === "search" ? "cc" : "search";
        const isOpen = (p) => p === "search" ? Ui.search : Ui.cc;
        // the other panel open: this swipe closes it (up closes Control Center, down the app library)
        if (isOpen(other)) { target = other; opening = false; }
        else if (!isOpen(panel)) { Ui.closeAll(); target = panel; opening = true; }
        if (target) follow = opening ? 0 : 1;
    }
    function move(p) {
        if (!target) return;
        const v = Math.max(0, Math.min(1.08, p));   // a little give past fully open
        follow = opening ? v : 1 - v;
    }
    function end(p, vel) {
        if (!target) return;
        const done = p > 0.32 || (vel > 1.2 && p > 0.06);      // far enough, or flicked
        const t = target, open = opening ? done : !done;
        velocity = (opening ? 1 : -1) * Math.max(0, Math.min(6, vel));
        if (t === "search") Ui.search = open; else Ui.cc = open;
        target = ""; follow = -1; endedAt = Date.now();
    }

    // replay a swipe without a touchpad (testing): qs -c daimler ipc call gesture begin up / move 0.5 / end 0.5 0
    IpcHandler {
        target: "gesture"
        function begin(dir: string): void { root.begin(dir); }
        function move(p: real): void { root.move(p); }
        function end(p: real, vel: real): void { root.end(p, vel); }
    }

    Process {
        id: proc
        running: !Theme.test && Ui.opt("gestures")
        command: ["python3", "-I", Quickshell.shellDir + "/scripts/touchgest.py"]
        stdout: SplitParser {
            onRead: (line) => {
                const f = line.split(" ");
                if (f[0] === "move") root.move(parseFloat(f[1]));
                else if (f[0] === "begin") root.begin(f[1]);
                else if (f[0] === "end") root.end(parseFloat(f[1]), parseFloat(f[2]));
            }
        }
        // no touchpad / it went away (suspend): try again later, quietly
        onExited: retry.start()
    }
    Timer { id: retry; interval: 5000; onTriggered: proc.running = !Theme.test }
}
