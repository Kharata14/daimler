pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs

// Your phone's internet over a USB cable (scripts/tether.py). Daimler notices the phone, says where
// the internet comes from (bar, Control Center), and when the cable connection keeps stalling while
// Wi-Fi works, it moves the internet to Wi-Fi for as long as the cable stays in (Settings › Phone).
Singleton {
    id: root
    readonly property string py: Quickshell.shellDir + "/scripts/tether.py"
    property var devs: []                  // [{dev, driver, phone, up, metric}]
    property string main: ""               // where the internet goes through now
    property var wifi: ({})
    readonly property bool plugged: devs.length > 0
    readonly property bool connected: devs.some(d => d.metric !== null && d.metric !== undefined)   // has internet through it
    property bool connecting: false
    function connect() { if (connP.running) return; root.connecting = true; connP.running = true; }
    Process { id: connP; command: ["python3", "-I", root.py, "connect"]; onExited: { root.connecting = false; root.refresh(); } }
    readonly property bool usbMain: plugged && devs.some(d => d.dev === main)
    readonly property string phone: devs[0]?.phone ?? ""
    readonly property bool wifiPreferred: plugged && devs.every(d => d.metric === 700)
    property int stalls: 0                 // since the cable went in
    property var stallTimes: []
    property bool fellBack: false          // Daimler moved the internet to Wi-Fi by itself
    property real holdUntil: 0             // "Use the phone again": no switching for a while
    signal arrived(string phone)
    signal switched(string phone)

    function refresh() { if (!statP.running) statP.running = true; }
    function prefer(which, auto) {
        if (!plugged) return;
        if (!auto) { root.fellBack = false; if (which === "usb") root.holdUntil = Date.now() + 30 * 60000; }
        prefP.command = ["python3", "-I", root.py, "prefer", which]; prefP.running = true;
    }

    // the test desktop: qs ipc call tether fake  (a phone on the cable, carrying the internet)
    IpcHandler { target: "tether"; enabled: Theme.test
        function fake(): void { root.devs = [{ dev: "usb0", driver: "rndis_host", phone: "Samsung phone", up: true, metric: 100 }]; root.main = "usb0"; root.arrived(root.phone); }
        function stall(): void { root.fellBack = true; root.switched(root.phone); } }

    property bool _first: true
    Process {
        id: statP
        command: ["python3", "-I", root.py, "status"]
        stdout: StdioCollector { onStreamFinished: {
            let s; try { s = JSON.parse(text); } catch (e) { return; }
            const before = root.devs.map(d => d.dev).join(" ");
            root.devs = s.devs ?? []; root.main = s.main ?? ""; root.wifi = s.wifi ?? {};
            const now = root.devs.map(d => d.dev).join(" ");
            if (now !== before) {
                root.stalls = 0; root.stallTimes = []; root.fellBack = false;
                if (root.plugged) {
                    if (!root._first) root.arrived(root.phone);
                    // your choice in Settings › Phone (NetworkManager starts every cable "phone first")
                    if ((Ui.opt("tetherPrefer") ?? "usb") === "wifi") root.prefer("wifi", true);
                }
            }
            root._first = false;
        } }
    }
    Process { id: prefP; onExited: root.refresh() }
    Component.onCompleted: if (!Theme.test) refresh()

    // the links and routes changing (a cable in or out, Wi-Fi joining …): look again, once things settle
    Process {
        running: !Theme.test
        command: ["setpriv", "--pdeathsig", "KILL", "ip", "-o", "monitor", "link", "route"]
        stdout: SplitParser { onRead: (line) => {
            const link = line.match(/^(?:Deleted )?\d+: ([^:@\s]+)[:@]/);
            if (link ? link[1] === root.wifi.dev : !/default/.test(line)) return;   // Wi-Fi's own chatter, other routes
            settle.restart();
        } }
    }
    Timer { id: settle; interval: 1500; onTriggered: root.refresh() }

    // the kernel saying the cable's connection stalled ("NETDEV WATCHDOG … transmit queue timed out")
    Process {
        running: !Theme.test && root.plugged
        command: ["setpriv", "--pdeathsig", "KILL", "journalctl", "-k", "-f", "-n0", "-o", "cat", "--grep", "NETDEV WATCHDOG|transmit queue"]
        stdout: SplitParser { onRead: (line) => {
            if (!root.devs.some(d => line.includes(d.dev))) return;
            const now = Date.now();
            root.stalls++;
            root.stallTimes = [...root.stallTimes.filter(t => now - t < 180000), now];
            // twice in 3 minutes, Wi-Fi is there, and you haven't said otherwise: Wi-Fi it is
            if (root.stallTimes.length >= 2 && root.usbMain && !!Sys.ssid && Ui.opt("tetherFallback") !== false && now > root.holdUntil) {
                root.fellBack = true; root.stallTimes = [];
                root.prefer("wifi", true);
                root.switched(root.phone);
            }
        } }
    }
    // the choice changed in Settings: use it now
    Connections {
        target: Ui
        function onOptsChanged() {
            const want = Ui.opt("tetherPrefer") ?? "usb";
            if (!root.plugged || root.fellBack) return;
            if (want === "wifi" && !root.wifiPreferred) root.prefer("wifi", true);
            else if (want === "usb" && root.wifiPreferred) root.prefer("usb", true);
        }
    }
}
