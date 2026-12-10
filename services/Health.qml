pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs

// How the laptop is doing (scripts/health.py): disks, battery wear, temperatures, crashing apps.
// Checks every 5 minutes (sysfs + UDisks, ~0.1 s); a problem is said once on the island, then
// again only after a quiet time. Details: Settings › Health.
Singleton {
    id: root
    property var data: null
    signal alert(var a)      // {kind, title, sub}
    function check() { if (!p.running) { p.command = ["python3", "-I", Quickshell.shellDir + "/scripts/health.py", "check", "--alerts"]; p.running = true; } }
    function refresh() { if (!p.running) { p.command = ["python3", "-I", Quickshell.shellDir + "/scripts/health.py", "check"]; p.running = true; } }
    Process {
        id: p
        stdout: StdioCollector { onStreamFinished: {
            try { const d = JSON.parse(text); root.data = d; for (const a of (d.alerts ?? [])) root.alert(a); } catch (e) {}
        } }
    }
    Timer { interval: 5 * 60 * 1000; repeat: true; running: !Quickshell.env("DAIMLER_TEST"); onTriggered: root.check() }
    Timer { interval: 90 * 1000; running: !Quickshell.env("DAIMLER_TEST"); onTriggered: root.check() }
}
