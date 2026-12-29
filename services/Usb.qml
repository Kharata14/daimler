pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs

// USB sticks and memory cards on the island (scripts/usb.py): Open and Eject when one is plugged in,
// and on the hover card as long as it's there. Eject finishes writing first; if a file is still open
// it says which app has it. Nothing is ever forced. Settings › Island.
Singleton {
    id: root
    readonly property bool on: Ui.loaded && Ui.opt("usbIsland") !== false
    property var list: []              // [{ dev, name, size, free, mount, parts, locked }]
    property var _had: null            // the ones that were there at the last look
    property string ejecting: ""       // the device being let go
    signal safe(string name)
    signal inUse(string name, string apps)
    signal problem(string name, string why)
    readonly property string py: Quickshell.shellDir + "/scripts/usb.py"

    function gb(n) { return n >= 1e12 ? (n / 1e12).toFixed(1) + " TB" : n >= 1e10 ? Math.round(n / 1e9) + " GB" : n >= 1e9 ? (n / 1e9).toFixed(1) + " GB" : Math.round(n / 1e6) + " MB"; }
    function line(s) { return s.mount && s.free !== null ? gb(s.free) + " free of " + gb(s.size) : gb(s.size) + (s.locked ? " · encrypted" : ""); }
    onOnChanged: if (!on) { root.list = []; root._had = null; }
    Process {
        running: root.on
        command: ["setpriv", "--pdeathsig", "TERM", "python3", "-I", root.py, "watch"]
        stdout: SplitParser { onRead: (l) => { let v; try { v = JSON.parse(l); } catch (e) { return; } root.take(v); } }
    }
    function take(v) {
        const had = root._had;
        root._had = new Set(v.map(s => s.dev));
        root.list = v;
        if (had) for (const s of v) if (!had.has(s.dev)) {
            Suggest.rearm("usb " + s.dev);
            Suggest.offer({ id: "usb " + s.dev, icon: "usb", title: s.name, sub: root.line(s), action: "Open", run: () => root.open(s.dev),
                            second: "Eject", runSecond: () => root.eject(s.dev) });
        }
        for (const d of had ?? []) if (!root._had.has(d)) Suggest.withdraw("usb " + d);
    }
    function named(dev) { return root.list.find(s => s.dev === dev)?.name ?? "USB stick"; }
    function open(dev) { if (openP.running) return; openP.name = named(dev); openP.command = ["python3", "-I", root.py, "open", dev]; openP.running = true; }
    function eject(dev) {
        if (root.ejecting) return;
        root.ejecting = dev; ejP.name = named(dev);
        Suggest.withdraw("usb " + dev);
        ejP.command = ["python3", "-I", root.py, "eject", dev]; ejP.running = true;
        slow.restart();
    }
    // it only takes time when there's still something to write
    Timer { id: slow; interval: 700; onTriggered: if (root.ejecting) Activities.set({ id: "usb", kind: "usb", title: "Finishing writing to " + ejP.name + "…", sub: "Keep it in", progress: -1, icon: "usb" }) }
    Process { id: openP; property string name: ""
        stdout: StdioCollector { onStreamFinished: { let r = {}; try { r = JSON.parse(text); } catch (e) {}
            if (r.ok) Quickshell.execDetached(["xdg-open", r.path]); else root.problem(openP.name, r.error || "It couldn't be opened"); } } }
    Process { id: ejP; property string name: ""
        stdout: StdioCollector { onStreamFinished: { let r = {}; try { r = JSON.parse(text); } catch (e) {}
            slow.stop(); Activities.drop("usb"); root.ejecting = "";
            if (r.ok) root.safe(ejP.name);
            else if (r.error === "busy") root.inUse(ejP.name, (r.apps ?? []).slice(0, 3).map(a => DesktopEntries.heuristicLookup(a)?.name ?? a).join(", "));
            else root.problem(ejP.name, r.error || "It couldn't be ejected"); } }
        onExited: { slow.stop(); Activities.drop("usb"); root.ejecting = ""; } }
    IpcHandler { target: "usb"
        function list(): string { return JSON.stringify(root.list); }
        function eject(dev: string): void { root.eject(dev); }
        function open(dev: string): void { root.open(dev); } }
}
