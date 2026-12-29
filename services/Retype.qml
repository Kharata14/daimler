pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs

// Typed with the keyboard in the wrong language: select it, Super+Backspace, and it's typed again in
// the other one (scripts/relayout.py), with the keyboard switched too. Settings › Keyboard.
Singleton {
    id: root
    signal failed(string why)
    property real lastAt: 0            // the clipboard changes a few times meanwhile: not something you copied
    readonly property bool busy: p.running
    function quiet() { return p.running || Date.now() - lastAt < 2500; }
    function go() {
        if (Ui.opt("retype") === false) { root.failed("It's off (Settings › Keyboard)"); return; }
        if (!p.running) p.running = true;
    }
    Process {
        id: p
        command: ["python3", "-I", Quickshell.shellDir + "/scripts/relayout.py", "go"]
        stdout: StdioCollector { onStreamFinished: {
            let r = {}; try { r = JSON.parse(text); } catch (e) {}
            if (!r.ok) root.failed(r.error || "It didn't work");     // (when it works, the island shows the new language)
        } }
        onExited: root.lastAt = Date.now()
    }
    IpcHandler { target: "retype"; function go(): void { root.go(); } }
}
