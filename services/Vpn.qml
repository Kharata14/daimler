pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs

// VPN connections from NetworkManager (scripts/vpn.py): a Control Center button and Settings › Wi-Fi.
// Looked at when the Control Center or Settings opens, after a change, and every 30 s while one is on.
Singleton {
    id: root
    property var list: []                // [{name, uuid, kind, active}]
    property string busy: ""             // uuid being switched
    property string error: ""
    readonly property var active: list.find(v => v.active) ?? null
    readonly property var main: active ?? list[0] ?? null      // what the Control Center button switches
    readonly property string py: Quickshell.shellDir + "/scripts/vpn.py"
    function refresh() { if (!ls.running && !Theme.test) ls.running = true; }
    function toggle(v) {
        v = v ?? root.main; if (!v || sw.running) return;
        root.busy = v.uuid; root.error = "";
        sw.command = ["python3", "-I", root.py, v.active ? "down" : "up", v.uuid]; sw.running = true;
    }
    function importFile() { if (!im.running) { root.error = ""; im.running = true; } }
    function remove(v) { sw.command = ["python3", "-I", root.py, "remove", v.uuid]; sw.running = true; }

    Process { id: ls; command: ["python3", "-I", root.py, "list"]
              stdout: StdioCollector { onStreamFinished: { try { root.list = JSON.parse(text); } catch (e) {} } } }
    Process { id: sw
              stdout: StdioCollector { onStreamFinished: { let r = {}; try { r = JSON.parse(text); } catch (e) {}
                                                           root.error = r.ok ? "" : (r.error || "That didn't work"); root.busy = ""; root.refresh(); } } }
    Process { id: im; command: ["python3", "-I", root.py, "import"]
              stdout: StdioCollector { onStreamFinished: { let r = {}; try { r = JSON.parse(text); } catch (e) {}
                                                           root.error = r.ok ? "" : (r.error || ""); root.refresh(); } } }
    Timer { running: !!root.active; repeat: true; interval: 30000; onTriggered: root.refresh() }
    Timer { running: !Theme.test; interval: 8000; onTriggered: root.refresh() }      // once after start
    Connections { target: Ui; function onCcChanged() { if (Ui.cc) root.refresh(); } function onSettingsChanged() { if (Ui.settings) root.refresh(); } }
}
