pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs

// The time zone follows you (scripts/timezone.py): after joining a different network, and every
// 3 hours, Daimler asks where the connection is (the weather's services). The same new zone twice
// in a row (5 minutes apart) and the clock switches, with an island note and Undo. Not while a VPN
// is on (it would say the VPN's country). Settings › Date & time.
Singleton {
    id: root
    readonly property bool on: Ui.loaded && Ui.opt("tzAuto") && !Theme.test
    property bool allowed: false          // can switch without asking for the password
    property string seen: ""              // the zone the last check found (needs to repeat)
    property string was: ""               // for Undo
    property string msg: ""
    signal moved(string zone, string from)
    signal ask(string zone)
    readonly property string py: Quickshell.shellDir + "/scripts/timezone.py"
    function check() { if (root.on && !det.running && !Vpn.active) det.running = true; }
    function setZone(z) { if (!sp.running) { sp.command = ["python3", "-I", root.py, "set", z]; sp.running = true; } }
    function allow(yes) { if (!ap.running) { root.msg = ""; ap.command = ["python3", "-I", root.py, yes ? "allow" : "disallow"]; ap.running = true; } }
    function refresh() { if (!al.running) al.running = true; }
    Process {
        id: det
        command: ["python3", "-I", root.py, "detect"]
        stdout: StdioCollector { onStreamFinished: {
            let r; try { r = JSON.parse(text); } catch (e) { return; }
            if (!r.zone || r.zone === r.current) { root.seen = ""; return; }
            if (root.seen !== r.zone) { root.seen = r.zone; confirm.restart(); return; }   // once more in 5 minutes
            root.seen = "";
            root.was = r.current;
            if (root.allowed) root.setZone(r.zone); else root.ask(r.zone);
        } }
    }
    Timer { id: confirm; interval: 5 * 60000; onTriggered: root.check() }
    Process {
        id: sp
        stdout: StdioCollector { onStreamFinished: { try { const r = JSON.parse(text); if (r.ok) root.moved(r.zone, root.was); } catch (e) {} } }
    }
    Process { id: ap; stdout: StdioCollector { onStreamFinished: { try { const r = JSON.parse(text); if (!r.ok && r.error !== "cancelled") root.msg = r.error || "It didn't work"; } catch (e) {} } }
              onExited: root.refresh() }
    Process { id: al; command: ["python3", "-I", root.py, "allowed"]
              stdout: StdioCollector { onStreamFinished: { try { root.allowed = JSON.parse(text).allowed; } catch (e) {} } } }
    // a different network: check soon; otherwise every 3 hours
    Connections { target: Sys; function onSsidChanged() { if (Sys.ssid) netT.restart(); } }
    Timer { id: netT; interval: 20000; onTriggered: root.check() }
    Timer { running: root.on; repeat: true; interval: 3 * 3600000; triggeredOnStart: true; onTriggered: { root.refresh(); root.check(); } }
}
