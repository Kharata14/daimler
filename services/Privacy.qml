pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Pipewire
import qs

// Is anything using the microphone or the camera right now? The island shows a dot (orange: mic,
// green: camera), like a phone. Atlas's own wake-word listening doesn't count (it's always on and
// never leaves the laptop).
Singleton {
    id: root
    readonly property var streams: Pipewire.nodes.values.filter(n => n.isStream && !n.isSink && n.audio)
    PwObjectTracker { objects: root.streams }
    readonly property var micApps: {
        const out = [];
        for (const n of root.streams) {
            const p = n.properties ?? {};
            if ((p["media.class"] ?? "") !== "Stream/Input/Audio") continue;
            const name = n.name ?? "";
            if (/^atlas/.test(name) || /^atlas/.test(p["target.object"] ?? "") || /^(cava|glass|daimler)/i.test(name)) continue;
            const app = p["application.name"] || n.description || name || "An app";
            if (!out.includes(app)) out.push(app);
        }
        return out;
    }
    property var camApps: []
    readonly property bool mic: micApps.length > 0
    readonly property bool cam: camApps.length > 0

    // who used them, for Settings › Privacy & security (this week, kept on this laptop only)
    property var history: []          // newest first: {app, what: "mic"|"cam", t}
    property var _micWas: []
    property var _camWas: []
    function _log(now, was, what) {
        const fresh = now.filter(a => !was.includes(a));
        if (!fresh.length) return;
        const week = Date.now() - 7 * 86400000;
        root.history = [...fresh.map(a => ({ app: a, what: what, t: Date.now() })), ...root.history.filter(h => h.t > week)].slice(0, 300);
        histFile.setText(JSON.stringify(root.history));
    }
    onMicAppsChanged: { _log(micApps, _micWas, "mic"); _micWas = micApps.slice(); }
    onCamAppsChanged: { _log(camApps, _camWas, "cam"); _camWas = camApps.slice(); }
    function clearHistory() { root.history = []; histFile.setText("[]"); }
    FileView {
        id: histFile
        path: Theme.test ? "" : Quickshell.env("HOME") + "/.local/state/quickshell/daimler-privacy.json"
        onLoaded: { try { root.history = JSON.parse(text()); } catch (e) {} }
    }
    Process {
        running: !Theme.test
        command: ["sh", Quickshell.shellDir + "/scripts/camwatch.sh"]
        stdout: SplitParser { onRead: (line) => root.camApps = line.trim() ? line.trim().split(/\s+/) : [] }
    }
}
