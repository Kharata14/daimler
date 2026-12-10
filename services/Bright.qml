pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root
    property real value: 1
    signal bump()

    function set(v) {
        root.value = Math.max(0.01, Math.min(1, v));
        setProc.command = ["brightnessctl", "--class", "backlight", "s", Math.round(root.value * 100) + "%", "--quiet"];
        setProc.running = true;
        root.bump();
    }
    function step(d) { root.set(root.value + d); }

    Process { id: setProc }
    Process {
        id: readProc
        running: true
        command: ["sh", "-c", "echo $(brightnessctl --class backlight g) $(brightnessctl --class backlight m)"]
        stdout: StdioCollector {
            onStreamFinished: { const [c, m] = text.trim().split(" ").map(Number); if (m > 0) root.value = c / m; }
        }
    }
}
