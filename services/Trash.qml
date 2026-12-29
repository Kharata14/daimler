pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs

// "3 files deleted · Undo" on the island, right after files go to the Trash (from any app).
// Undo puts them back where they were (scripts/trash.py) and never replaces anything.
// Files deleted for good don't pass through here. Settings › Island.
Singleton {
    id: root
    readonly property bool on: Ui.loaded && Ui.opt("trashUndo") !== false
    property var fresh: []                 // what just went in
    signal undone(string title, string sub)
    Process {
        running: root.on
        command: ["setpriv", "--pdeathsig", "TERM", "sh", "-c",
                  'd="${XDG_DATA_HOME:-$HOME/.local/share}/Trash"; (umask 077; mkdir -p "$d/info" "$d/files"); exec inotifywait -mq -e close_write,moved_to --format %f "$d/info"']
        stdout: SplitParser { onRead: (l) => { if (!l.endsWith(".trashinfo") || root.fresh.includes(l)) return; root.fresh = [...root.fresh, l]; batch.restart(); } }
    }
    Timer { id: batch; interval: 500; onTriggered: { if (aboutP.running) { restart(); return; } aboutP.names = root.fresh; root.fresh = []; aboutP.running = true; } }
    Process {
        id: aboutP
        property var names: []
        stdinEnabled: true
        command: ["python3", "-I", Quickshell.shellDir + "/scripts/trash.py", "about"]
        onStarted: { write(names.join("\n") + "\n"); stdinEnabled = false; }
        onExited: stdinEnabled = true
        stdout: StdioCollector { onStreamFinished: {
            let r = {}; try { r = JSON.parse(text); } catch (e) { return; }
            if (!r.count) return;
            Suggest.withdraw("trash"); Suggest.rearm("trash");
            const n = r.name.length > 26 ? r.name.slice(0, 16) + "…" + r.name.slice(-9) : r.name;
            Suggest.offer({ id: "trash", icon: "delete", title: r.count === 1 ? "“" + n + "” deleted" : r.count + " files deleted", sub: "In the Trash",
                            action: "Undo", run: () => root.undo(r.names) });
        } }
    }
    function undo(names) { if (undoP.running) return; undoP.names = names; undoP.running = true; }
    Process {
        id: undoP
        property var names: []
        stdinEnabled: true
        command: ["python3", "-I", Quickshell.shellDir + "/scripts/trash.py", "undo"]
        onStarted: { write(names.join("\n") + "\n"); stdinEnabled = false; }
        onExited: stdinEnabled = true
        stdout: StdioCollector { onStreamFinished: {
            let r = {}; try { r = JSON.parse(text); } catch (e) { return; }
            const left = r.taken + r.lost;
            if (!left) root.undone("Put back", (r.back === 1 ? "" : r.back + " files · ") + (r.where ? "in " + r.where : "where they were"));
            else root.undone(r.back ? r.back + " put back, " + left + " not" : "Not put back", r.taken ? "Something with that name is there again" : "No longer in the Trash");
        } }
    }
}
