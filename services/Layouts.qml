pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs

// Layouts: a named set of apps on their workspaces ("Work": browser, code editor and terminal on 1,
// chat on 2), saved from what's open and opened in one go from search or Settings › Layouts.
// scripts/session.py does the work; they're kept in ~/.config/daimler/layouts.json.
Singleton {
    id: root
    readonly property string py: Quickshell.shellDir + "/scripts/session.py"
    property var list: []            // [{id, name, apps: [names], windows, spaces, t}]
    property string msg: ""
    function refresh() { if (!listP.running) listP.running = true; }
    function run(args) { const p = actP.createObject(root, { command: ["python3", "-I", root.py, ...args] }); p.running = true; }
    function save(name) { root.run(["layout-save", name || "Layout"]); }
    function update(id) { root.run(["layout-save", "", id]); }
    function open(id) { root.run(["layout-open", id]); }
    function rename(id, name) { if (name.trim()) root.run(["layout-rename", id, name.trim()]); }
    function remove(id) { root.run(["layout-remove", id]); }
    Process { id: listP; running: !Theme.test; command: ["python3", "-I", root.py, "layouts"]
              stdout: StdioCollector { onStreamFinished: { try { root.list = JSON.parse(text); } catch (e) {} } } }
    Component {
        id: actP
        Process {
            id: ap
            stdout: StdioCollector { onStreamFinished: { try { const r = JSON.parse(text); root.msg = r.ok ? "" : (r.error || ""); } catch (e) {} } }
            onExited: { root.refresh(); ap.destroy(); }
        }
    }
}
