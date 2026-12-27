pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs

// Long screenshots (scripts/longshot.py): pick an area, scroll down through it, click the island
// (or press the shortcut again) to finish. The joined picture is saved and copied, so the island
// then shows it like any screenshot.
Singleton {
    id: root
    property bool running: proc.running
    property bool capturing: false
    property int height: 0
    property string hint: ""
    signal changed()
    readonly property string py: Quickshell.shellDir + "/scripts/longshot.py"
    function toggle() { running ? stop() : start(); }
    function start() {
        if (proc.running) return;
        root.capturing = false; root.height = 0; root.hint = "";
        proc.running = true;
    }
    function stop() { if (proc.running) Quickshell.execDetached(["python3", "-I", root.py, "stop"]); }
    Process {
        id: proc
        command: ["python3", "-I", root.py, "run"]
        stdout: SplitParser { onRead: (line) => {
            let m; try { m = JSON.parse(line); } catch (e) { return; }
            if (m.state === "capturing") { root.capturing = true; root.height = m.height; root.hint = ""; }
            else if (m.state === "warn") root.hint = m.text;
            else root.capturing = false;
            root.changed();
        } }
        onExited: { root.capturing = false; root.changed(); }
    }
}
