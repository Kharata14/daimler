pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs

// Files no app can open (scripts/openwith.py): Daimler is the app for common file types that have
// none of their own, and offers the right one on the island ("LibreOffice can · click to install");
// once it's installed the file opens. Windows programs run with Wine (installed first if needed).
Singleton {
    id: root
    signal offered(string path, var info)
    readonly property string py: Quickshell.shellDir + "/scripts/openwith.py"
    function refresh() { if (!rp.running) rp.running = true; }
    function name(p) { return p.split("/").pop(); }
    function act(path, w) {
        if (w.wine && w.hasWine)
            Quickshell.execDetached(w.msi ? ["wine", "msiexec", "/i", path] : ["wine", "start", "/unix", path]);
        else if (w.wine) Ui.installApp("repo", "wine", "Wine", path);
        else if (w.app) Ui.installApp("repo", w.app.pkg, w.app.name, path);
        else { Ui.closeAll(); Ui.store = true; }
    }
    IpcHandler {
        target: "openwith"
        function offer(path: string, info: string): void { let w; try { w = JSON.parse(info); } catch (e) { return; } root.offered(path, w); }
    }
    Process { id: rp; command: ["python3", "-I", root.py, "refresh"] }
    Timer { running: Ui.loaded; interval: 30000; onTriggered: root.refresh() }
    Timer { running: Ui.loaded; repeat: true; interval: 3600000; onTriggered: root.refresh() }
}
