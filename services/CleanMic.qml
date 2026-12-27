pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs

// Cleaner microphone (scripts/cleanmic.py): a noise filter between your mic and apps. The switch is
// in the Sound page (Control Center and Settings); it stays on across restarts (Ui opt "cleanMic").
Singleton {
    id: root
    property var st: ({ installed: false, on: false, mic: "" })
    property bool busy: p.running
    property string msg: ""
    readonly property bool on: st.on
    readonly property string node: "daimler_clean_mic"
    readonly property string py: Quickshell.shellDir + "/scripts/cleanmic.py"
    function sh(cmd) { if (p.running) return; root.msg = ""; p.command = ["sh", "-c", cmd + "; python3 -I \"$0\" status", root.py]; p.running = true; }
    function refresh() { if (!p.running) sh("true"); }
    function set(v) {
        Ui.setOpt("cleanMic", v);
        sh(v ? (st.installed ? "python3 -I \"$0\" on >/dev/null" : "r=$(python3 -I \"$0\" install) && echo \"$r\" | grep -q '\"ok\": true' && python3 -I \"$0\" on >/dev/null || echo \"$r\" >&2")
             : "python3 -I \"$0\" off >/dev/null");
    }
    // another mic picked while it's on: filter that one instead
    function use(name) { sh("python3 -I \"$0\" off >/dev/null; pactl set-default-source '" + name.replace(/'/g, "") + "'; python3 -I \"$0\" on >/dev/null"); }
    Process {
        id: p
        stdout: StdioCollector { onStreamFinished: { try { root.st = JSON.parse(text.trim().split("\n").pop()); } catch (e) {} } }
        stderr: StdioCollector { onStreamFinished: { try { const r = JSON.parse(text.trim()); if (r.error && r.error !== "cancelled") root.msg = r.error; if (r.error === "cancelled") Ui.setOpt("cleanMic", false); } catch (e) {} } }
    }
    // back on after logging in, if it was on
    Timer { running: Ui.loaded && !Theme.test; interval: 4000; onTriggered: Ui.opt("cleanMic") ? root.sh("python3 -I \"$0\" on >/dev/null") : root.refresh() }
}
