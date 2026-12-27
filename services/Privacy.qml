pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Pipewire
import qs

// Is anything using the microphone, the camera or sharing the screen right now? The top bar shows a dot
// (orange: mic, green: camera, blue: screen), like a phone; Settings › Privacy & security turns them off. Atlas's own wake-word listening doesn't count (it's always on and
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
    // screen sharing: the portal's screen-cast stream (xdg-desktop-portal-hyprland) and who reads it
    readonly property var videoNodes: Pipewire.nodes.values.filter(n => !n.audio && !n.isSink)
    PwObjectTracker { objects: root.videoNodes }
    readonly property bool sharing: root.videoNodes.some(n => { const p = n.properties ?? {};
        return (p["media.class"] ?? "") === "Video/Source" && /xdph|xdg-desktop-portal|hyprland|screencast/i.test((n.name ?? "") + " " + (p["application.name"] ?? "")); })
    readonly property var screenApps: {
        if (!root.sharing) return [];
        const out = [];
        for (const n of root.videoNodes) {
            const p = n.properties ?? {};
            if ((p["media.class"] ?? "") !== "Stream/Input/Video") continue;
            const app = p["application.name"] || n.description || n.name || "";
            if (app && !out.includes(app)) out.push(app);
        }
        return out.length ? out : ["An app"];
    }
    readonly property bool mic: micApps.length > 0
    readonly property bool cam: camApps.length > 0
    readonly property bool screen: Ui.opt("privacyScreen") && sharing
    signal started(string what, string app)   // a new app turned on the mic / camera / screen sharing

    // who used them, for Settings › Privacy & security (this week, kept on this laptop only)
    property var history: []          // newest first: {app, what: "mic"|"cam", t}
    property var _micWas: []
    property var _camWas: []
    function _log(now, was, what) {
        const fresh = now.filter(a => !was.includes(a));
        if (!fresh.length) return;
        for (const a of fresh) root.started(what, a);
        const week = Date.now() - 7 * 86400000;
        root.history = [...fresh.map(a => ({ app: a, what: what, t: Date.now() })), ...root.history.filter(h => h.t > week)].slice(0, 300);
        histFile.setText(JSON.stringify(root.history));
    }
    onMicAppsChanged: { _log(micApps, _micWas, "mic"); _micWas = micApps.slice(); }
    onCamAppsChanged: { _log(camApps, _camWas, "cam"); _camWas = camApps.slice(); }
    property var _scrWas: []
    onScreenAppsChanged: { if (Ui.opt("privacyScreen")) _log(screenApps, _scrWas, "screen"); _scrWas = screenApps.slice(); }
    function clearHistory() { root.history = []; histFile.setText("[]"); }
    FileView {
        id: histFile
        path: Theme.test ? "" : Quickshell.env("HOME") + "/.local/state/quickshell/daimler-privacy.json"
        onLoaded: { try { root.history = JSON.parse(text()); } catch (e) {} }
    }
    Process {
        running: !Theme.test
        command: ["setpriv", "--pdeathsig", "TERM", "sh", Quickshell.shellDir + "/scripts/camwatch.sh"]
        stdout: SplitParser { onRead: (line) => root.camApps = line.trim() ? line.trim().split(/\s+/) : [] }
    }
}
