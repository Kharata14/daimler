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
    property real lastAt: 0
    function refresh() { if (!ls.running && !Theme.test) { root.lastAt = Date.now(); ls.running = true; } }
    function freshen() { if (Date.now() - root.lastAt > 20000) root.refresh(); }   // opening a panel: unless just looked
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
    Timer { running: !!root.active; repeat: true; interval: 120000; onTriggered: root.refresh() }   // safety net: changes come as network events
    Timer { running: !Theme.test; interval: 8000; onTriggered: root.refresh() }      // once after start
    Connections { target: Ui; function onCcChanged() { if (Ui.cc) root.freshen(); } function onSettingsChanged() { if (Ui.settings) root.freshen(); } }
    // a VPN going up or down (here or by another tool) is a NetworkManager change
    Timer { id: netSoon; interval: 1200; onTriggered: root.refresh() }
    Connections { target: Sys; function onNetEvent() { if (root.list.length) netSoon.restart(); } }
}
