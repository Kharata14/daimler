pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs

// Overheating warning: the processor's temperature is read every 15 s (one sysfs file, no tools).
// Very hot for about a minute (90 °C; 96 °C during a game, where heat is normal), and the island
// says which app is working it hardest and offers Quiet mode. At most once every 30 minutes.
// Settings › Battery & power turns it off.
Singleton {
    id: root
    readonly property bool on: Ui.loaded && Ui.opt("heatWarn") && !Theme.test
    property real temp: 0
    property int hotFor: 0               // readings in a row over the limit
    property real told: 0
    property string app: ""
    signal hot(real temp, string app)
    readonly property int limit: GameMode.active ? 96 : 90
    // the processor's sensor (AMD k10temp / Intel coretemp / zenpower), found once
    property string sensor: ""
    Process {
        running: root.on && root.sensor === ""
        command: ["sh", "-c", "for h in /sys/class/hwmon/hwmon*; do case $(cat $h/name) in k10temp|coretemp|zenpower|cpu_thermal) echo $h/temp1_input; exit;; esac; done"]
        stdout: StdioCollector { onStreamFinished: root.sensor = text.trim() || "-" }
    }
    FileView { id: tf; path: root.sensor.startsWith("/") ? root.sensor : ""; printErrors: false; blockLoading: true }
    Timer {
        running: root.on && root.sensor.startsWith("/"); repeat: true; interval: 15000
        onTriggered: {
            tf.reload(); root.temp = Number(tf.text().trim()) / 1000;
            root.hotFor = root.temp >= root.limit ? root.hotFor + 1 : 0;
            if (root.hotFor >= 4 && Date.now() - root.told > 30 * 60000) { root.told = Date.now(); top.running = true; }
        }
    }
    // which app is using the most processor right now
    Process {
        id: top
        // a one-second sample (ps would give each app's average since it started)
        command: ["sh", "-c", "LC_ALL=C top -b -n 2 -d 1 -o %CPU -w 200 | awk '/^top -/{n++} n==2 && $1 ~ /^[0-9]+$/ && $12 != \"top\" {print $9, $12; exit}'"]
        stdout: StdioCollector { onStreamFinished: {
            const m = text.trim().match(/^([\d.]+)\s+(.+)$/);
            root.app = m && Number(m[1]) >= 25 ? (m[2] === "qs" ? "Daimler" : m[2]) : "";
            root.hot(root.temp, root.app);
        } }
    }
}
