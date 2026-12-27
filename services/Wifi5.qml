pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs

// 5 GHz Wi-Fi (scripts/wifi5.py): many laptops don't see 5 GHz networks until a Wi-Fi country is set.
// Checked a little after login and whenever the Wi-Fi list opens; the island says so once, and
// Settings › Wi-Fi sets it (your password, through the desktop's own prompt).
Singleton {
    id: root
    property var info: ({ state: "ok" })
    property bool fixing: false
    property string msg: ""
    signal needsCountry(string suggestName)
    readonly property string py: Quickshell.shellDir + "/scripts/wifi5.py"
    function check() { if (!chk.running) chk.running = true; }
    function fix(cc) { if (fixP.running || !cc) return; root.fixing = true; root.msg = ""; fixP.command = ["python3", "-I", root.py, "fix", cc]; fixP.running = true; }
    Process {
        id: chk
        command: ["python3", "-I", root.py, "check"]
        stdout: StdioCollector { onStreamFinished: {
            try { root.info = JSON.parse(text); } catch (e) { return; }
            // once per computer: the island offers the fix
            if (root.info.state === "no-country" && root.info.suggest && told.done && told.text().trim() !== "told") {
                told.setText("told"); root.needsCountry(root.info.suggestName || root.info.suggest);
            }
        } }
    }
    Process {
        id: fixP
        stdout: StdioCollector { onStreamFinished: {
            try { const r = JSON.parse(text); root.msg = r.ok ? "" : r.error === "cancelled" ? "" : (r.error || "It didn't work"); } catch (e) {}
        } }
        onExited: { root.fixing = false; root.check(); Net.scan(true); }
    }
    FileView { id: told; path: Quickshell.env("HOME") + "/.local/state/daimler/wifi5-told"; printErrors: false
               property bool done: false; onLoaded: done = true; onLoadFailed: done = true }
    Timer { running: !Theme.test; interval: 45000; onTriggered: root.check() }
}
