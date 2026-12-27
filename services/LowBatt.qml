pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs

// Battery almost empty (3% and not charging): instead of the laptop just dying, a 30-second
// countdown on the island, then it hibernates (everything saved to the disk, comes back as it was)
// or, if hibernation isn't set up, sleeps (work kept while the battery lasts). Plugging in or
// clicking the island cancels it. Settings › Battery & power: what to do, and setting up hibernation
// (scripts/hibernate.py).
Singleton {
    id: root
    // "save": hibernate if it's ready, else sleep · "sleep" · "off": do nothing (the system turns off at 2%)
    readonly property string action: Ui.opt("lowBattAction")
    readonly property int at: Ui.opt("lowBattAt")
    property var hib: ({ ready: false, reason: "" })
    property bool busy: setupP.running
    property string msg: ""
    property int left: 0                 // seconds of the countdown; 0: none running
    property bool done: false            // once per time on battery
    signal tick()
    readonly property string py: Quickshell.shellDir + "/scripts/hibernate.py"
    readonly property bool hibernates: action === "save" && hib.ready
    function check() { if (!chk.running) chk.running = true; }
    function setup(remove) { if (setupP.running) return; root.msg = ""; setupP.command = ["python3", "-I", root.py, remove ? "remove" : "setup"]; setupP.running = true; }
    function cancel() { if (left > 0) { left = 0; done = true; tick(); } }

    readonly property bool low: Sys.hasBattery && !Sys.charging && Sys.battery * 100 <= at && Sys.battery > 0
    onLowChanged: if (low && !done && action !== "off" && !Theme.test) { check(); left = 30; tick(); }
    Connections { target: Sys; function onChargingChanged() { if (Sys.charging) { root.done = false; if (root.left > 0) { root.left = 0; root.tick(); } } } }
    Timer {
        running: root.left > 0; repeat: true; interval: 1000
        onTriggered: {
            root.left -= 1; root.tick();
            if (root.left > 0) return;
            root.done = true;
            Quickshell.execDetached(["systemctl", root.hibernates ? "hibernate" : "suspend"]);
        }
    }

    Process { id: chk; command: ["python3", "-I", root.py, "check"]
              stdout: StdioCollector { onStreamFinished: { try { root.hib = JSON.parse(text); } catch (e) {} } } }
    Process { id: setupP
              stdout: StdioCollector { onStreamFinished: { try { const r = JSON.parse(text); if (r.check) root.hib = r.check;
                                                                   root.msg = r.ok || r.error === "cancelled" ? "" : (r.error || "It didn't work"); } catch (e) {} } } }
    Timer { running: !Theme.test; interval: 60000; onTriggered: root.check() }
}
