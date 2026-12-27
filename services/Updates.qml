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

    // a new version of Daimler itself (scripts/update.py): it only tells you, once per version;
    // Settings › About shows what's new and updates when you press Update
    property var daimler: ({})
    property string updating: ""              // progress while updating, or the result
    readonly property bool daimlerBusy: upProc.running
    signal newVersion(string v)
    function checkDaimler(now) { if (!dcProc.running) { dcProc.command = ["python3", "-I", Quickshell.shellDir + "/scripts/update.py", "check"].concat(now ? ["--now"] : []); dcProc.running = true; } }
    function updateDaimler() { if (upProc.running) return; root.updating = "Starting…"; upProc.running = true; }
    Process {
        id: dcProc
        stdout: StdioCollector { onStreamFinished: {
            try { root.daimler = JSON.parse(text); } catch (e) { return; }
            if (root.daimler.newer && toldFile.loaded && toldFile.text().trim() !== root.daimler.latest) {
                toldFile.setText(root.daimler.latest);
                root.newVersion(root.daimler.latest);
            }
        } }
    }
    FileView { id: toldFile; path: Quickshell.env("HOME") + "/.local/state/daimler/update-told"; printErrors: false
               property bool loaded: false; onLoaded: loaded = true; onLoadFailed: { loaded = true; } }
    Process {
        id: upProc
        command: ["python3", "-I", Quickshell.shellDir + "/scripts/update.py", "update"]
        stdout: SplitParser { onRead: (l) => {
            let r = null; try { r = JSON.parse(l); } catch (e) { root.updating = l.trim(); return; }
            root.updating = r.ok ? (r.same ? "You have the newest version" : "Updated to " + r.version + ". It restarts by itself in a moment") : r.error;
            root.checkDaimler(false);
        } }
    }
    Timer { running: !Theme.test && Ui.updateCheck; interval: 2 * 60 * 1000; onTriggered: { root.checkDaimler(false); daily.running = true; } }
    Timer { id: daily; interval: 12 * 3600 * 1000; repeat: true; onTriggered: if (Ui.updateCheck) root.checkDaimler(false) }
    Process { running: true; command: ["mkdir", "-p", Quickshell.env("HOME") + "/.local/state/daimler"] }
}
