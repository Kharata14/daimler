pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs

// Which app is using the internet (scripts/netuse.py). Looks only while Settings › Internet use is open,
// or while the internet comes from your phone: then the island says when an app has used a lot.
Singleton {
    id: root
    readonly property bool on: Ui.loaded && Ui.opt("netWarn") !== false
    property int watchers: 0               // pages showing it
    property var now: null                 // { dev, down, up, used, apps: [{ name, cls, down, up, used }], other }
    property bool metered: false           // NetworkManager: this connection is limited
    readonly property bool phone: Tether.usbMain || metered || (Phone.hotspotName !== "" && Sys.ssid === Phone.hotspotName)
    readonly property bool active: Ui.loaded && (watchers > 0 || (on && phone))
    readonly property string py: Quickshell.shellDir + "/scripts/netuse.py"
    function size(n) { return n >= 1e9 ? (n / 1e9).toFixed(1) + " GB" : n >= 1e6 ? Math.round(n / 1e6) + " MB" : n >= 1e3 ? Math.round(n / 1e3) + " KB" : "0 KB"; }
    function speed(n) { return n >= 1e6 ? (n / 1e6).toFixed(1) + " MB/s" : Math.round(n / 1e3) + " KB/s"; }
    function nameOf(a) { return a.cls ? DesktopEntries.heuristicLookup(a.cls)?.name ?? a.name : a.name; }
    function iconOf(a) { return DesktopEntries.heuristicLookup(a.cls || a.name)?.icon ?? ""; }

    onActiveChanged: { p.running = active; if (!active) root.now = null; }
    onPhoneChanged: { root._said = ({}); if (p.running) { p.running = false; again.restart(); } }     // count from here
    Timer { id: again; interval: 300; onTriggered: p.running = root.active }
    Process {
        id: p
        command: ["setpriv", "--pdeathsig", "TERM", "python3", "-I", root.py, "watch", "3"]
        stdout: SplitParser { onRead: (l) => { let v; try { v = JSON.parse(l); } catch (e) { return; } root.take(v); } }
        onExited: if (root.active) again.restart()
    }
    property var _said: ({})               // app -> what it had used when it was last said
    readonly property real step: 300e6
    function take(v) {
        root.now = v;
        if (!root.phone || !root.on || !v.dev) return;
        const all = [...v.apps, { name: "", cls: "", used: v.other.used }];
        for (const a of all) {
            const k = a.cls || a.name, was = root._said[k] ?? 0;
            if (a.used < (was ? was * 3 : root.step)) continue;      // 300 MB, then about 1 GB, 3 GB…
            const s = Object.assign({}, root._said); s[k] = a.used; root._said = s;
            Suggest.withdraw("net"); Suggest.rearm("net");
            Suggest.offer({ id: "net", icon: "data_usage", title: "On your phone's internet", sub: (a.name ? nameOf(a) + " has used " : "Used besides your apps: ") + size(a.used),
                            action: "Show", run: () => Ui.openSettings("net") });
            return;
        }
    }
    // is this connection limited? NetworkManager knows it for phones that say so
    Connections { target: Sys; function onNetEvent() { ask.restart(); } }
    Timer { id: ask; interval: 1500; running: true; onTriggered: if (!meterP.running) meterP.running = true }
    Process { id: meterP; command: ["busctl", "get-property", "org.freedesktop.NetworkManager", "/org/freedesktop/NetworkManager", "org.freedesktop.NetworkManager", "Metered"]
              stdout: StdioCollector { onStreamFinished: root.metered = /^u [13]\b/.test(text) } }     // yes, or most likely
    IpcHandler { target: "netuse"
        function fake(json: string): void { root.take(JSON.parse(json)); }
        function limited(on: bool): void { root.metered = on; }
        function state(): string { return JSON.stringify({ phone: root.phone, active: root.active, running: p.running, now: root.now }); } }
}
