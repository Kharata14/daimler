pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.UPower
import qs

// Search inside files (scripts/textindex.py): keeps the words in your documents and screenshots
// up to date for the app library, a little at a time in the background, at the lowest priority.
// Not on battery under 40% or during games. Settings › Privacy & security turns it off / forgets it.
Singleton {
    id: root
    property var st: ({ files: 0, size: 0 })
    readonly property bool on: Ui.loaded && Ui.opt("textIndex")
    readonly property string py: Quickshell.shellDir + "/scripts/textindex.py"
    property bool more: false            // the last run didn't finish everything
    function status() { if (!sp.running) sp.running = true; }
    // off = what was read is deleted too (search then finds files by name only)
    function forget() { ip.running = false; Quickshell.execDetached(["python3", "-I", root.py, "forget"]); root.st = { files: 0, size: 0 }; }
    function setOn(v) { Ui.setOpt("textIndex", v); if (!v) forget(); }
    function run() {
        if (!root.on || ip.running || GameMode.active || Theme.test) return;
        if (UPower.onBattery && Sys.battery < 0.4) return;
        ip.running = true;
    }
    Process {
        id: ip
        command: ["nice", "-n", "19", "ionice", "-c", "3", "python3", "-I", root.py, "index"]
        stdout: StdioCollector { onStreamFinished: { try { root.more = JSON.parse(text).left > 0; } catch (e) { root.more = false; } } }
        onExited: { root.status(); if (root.more) again.restart(); }
    }
    Timer { id: again; interval: 60000; onTriggered: root.run() }
    Timer { running: root.on; interval: 90000; onTriggered: root.run() }                      // a while after login
    Timer { running: root.on; repeat: true; interval: 20 * 60000; onTriggered: root.run() }   // then every 20 minutes
    onOnChanged: if (on) run()
    Process { id: sp; command: ["python3", "-I", root.py, "status"]
              stdout: StdioCollector { onStreamFinished: { try { root.st = JSON.parse(text); } catch (e) {} } } }
}
