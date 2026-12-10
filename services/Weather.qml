pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// The weather for the island's hover card (scripts/weather.py, cached 30 min). Only asked for
// when you hover the island, so nothing runs in the background.
Singleton {
    id: root
    property var now: ({})
    property real at: 0
    function refresh() { if (!p.running && Date.now() - at > 10 * 60000) p.running = true; }
    Process { id: p; command: ["python3", "-I", Quickshell.shellDir + "/scripts/weather.py"]
              stdout: StdioCollector { onStreamFinished: { try { root.now = JSON.parse(text); root.at = Date.now(); } catch (e) {} } } }
}
