pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs

// Waiting updates (system, community, Flatpak), checked 10 min after login and then every 6 hours.
// The island mentions them at most once a day; the Store shows the list. scripts/store.py updates.
Singleton {
    id: root
    property var list: []
    readonly property int count: list.length
    property real checkedAt: 0
    signal remind(int n)
    property real lastReminded: 0
    function check() { if (!proc.running) proc.running = true; }
    Process {
        id: proc
        command: ["python3", "-I", Quickshell.shellDir + "/scripts/store.py", "updates"]
        stdout: StdioCollector { onStreamFinished: {
            try { root.list = JSON.parse(text); root.checkedAt = Date.now(); } catch (e) { return; }
            if (root.count > 0 && Date.now() - root.lastReminded > 20 * 3600 * 1000) { root.lastReminded = Date.now(); root.remind(root.count); }
        } }
    }
    Timer { running: !Theme.test; interval: 10 * 60 * 1000; onTriggered: { root.check(); again.running = true; } }
    Timer { id: again; interval: 6 * 3600 * 1000; repeat: true; onTriggered: root.check() }
}
