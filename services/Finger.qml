pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs

// Fingerprint login (scripts/fingerprint.py): Settings › Privacy & security. The lock screen side is
// in modules/Lock.qml (Ui opt "fingerLock").
Singleton {
    id: root
    property var st: ({ reader: false, installed: false, fingers: [], prompts: false })
    readonly property bool ready: st.installed && (st.fingers?.length ?? 0) > 0
    property bool busy: p.running || en.running
    property bool enrolling: en.running
    property string stage: ""
    property string msg: ""
    readonly property string py: Quickshell.shellDir + "/scripts/fingerprint.py"
    function refresh() { if (!p.running) { p.command = ["python3", "-I", root.py, "status"]; p.running = true; } }
    function act(args) { if (p.running) return; root.msg = ""; p.command = ["sh", "-c", "python3 -I \"$0\" \"$@\" >&2; python3 -I \"$0\" status", root.py].concat(args); p.running = true; }
    function install() { act(["install"]); }
    function remove() { act(["remove"]); }
    function prompts(on) { act(["prompts", on ? "on" : "off"]); }
    function enroll() { if (en.running) return; root.msg = ""; root.stage = "touch"; en.running = true; }
    Process {
        id: p
        stdout: StdioCollector { onStreamFinished: { try { root.st = JSON.parse(text.trim().split("\n").pop()); } catch (e) {} } }
        stderr: StdioCollector { onStreamFinished: { try { const r = JSON.parse(text.trim()); if (!r.ok && r.error !== "cancelled") root.msg = r.error; } catch (e) {} } }
    }
    Timer { running: !Theme.test; interval: 5000; onTriggered: root.refresh() }   // the lock screen needs to know
    Process {
        id: en
        command: ["python3", "-I", root.py, "enroll"]
        stdout: SplitParser { onRead: (l) => { try { const m = JSON.parse(l); root.stage = m.stage; root.msg = m.text; } catch (e) {} } }
        onExited: { if (root.stage !== "done" && root.stage !== "error") root.msg = "Stopped before it finished: try again"; root.refresh(); }
    }
}
