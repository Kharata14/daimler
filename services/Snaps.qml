pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs

// Screenshots and copied pictures, for the island (scripts/snapwatch.sh).
Singleton {
    id: root
    signal snapped(string path, string kind)   // kind: shot (screenshot) | pic (a copied picture) | file (saved screenshot)
    Process {
        running: true   // fine in the test desktop too: it has its own clipboard
        command: ["setpriv", "--pdeathsig", "TERM", "sh", Quickshell.shellDir + "/scripts/snapwatch.sh"]
        stdout: SplitParser { onRead: (line) => {
            const p = line.split(" ");
            if (p[0] === "clip" && p.length >= 3) root.snapped(p[1], p[2] ?? "pic");
            else if (p[0] === "file" && p[1]) root.snapped(line.slice(5), "file");
        } }
    }
}
