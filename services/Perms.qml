pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs

// What each Flatpak app may use (scripts/perms.py): Settings › Privacy & security › App permissions.
Singleton {
    id: root
    property var apps: []
    property bool loading: lp.running
    readonly property string py: Quickshell.shellDir + "/scripts/perms.py"
    readonly property var labels: ({ network: "Internet", files: "Your files", mic: "Sound & mic", camera: "Camera & devices" })
    function refresh() { if (!lp.running) lp.running = true; }
    function set(app, what, on) {
        // show it straight away, the script confirms
        root.apps = root.apps.map(a => a.id !== app ? a : Object.assign({}, a, { changed: true,
            on: on ? a.on.concat([what]) : a.on.filter(k => k !== what) }));
        Quickshell.execDetached(["python3", "-I", root.py, "set", app, what, on ? "on" : "off"]);
    }
    function reset(app) { rp.command = ["python3", "-I", root.py, "reset", app]; rp.running = true; }
    Process { id: lp; command: ["python3", "-I", root.py, "list"]
              stdout: StdioCollector { onStreamFinished: { try { root.apps = JSON.parse(text); } catch (e) {} } } }
    Process { id: rp; onExited: root.refresh() }
}
