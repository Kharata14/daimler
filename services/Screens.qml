pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import qs

// Screens you plug in (Settings › Display › When a screen is plugged in): each one remembers
// whether your workspaces move to it and which layout opens there. A screen seen for the first
// time only gets a note on the island. Unplugging needs nothing: Hyprland brings the workspaces back.
// Kept in the settings file as opts.screens: { "<description or name>": { label, move: "all"|"none", layout: "<id>" } }
Singleton {
    id: root
    readonly property var known: Ui.opt("screens") || ({})
    signal plugIn(string label, string what)   // "new" (never seen: the island offers Settings), "known" (nothing to do), "setup"
    signal applied(string label)     // its workspaces / layout were set up

    function builtIn(name) { return /^(eDP|LVDS|DSI)/.test(name); }
    function label(name, desc) {
        // "Dell Inc. DELL U2720Q 1234ABC" -> "DELL U2720Q"; nothing to go on -> the connector name
        const d = String(desc || "").replace(/\s+\S*\d\S*$/, "").replace(/^\S+\s+(Inc\.|Co\.|Corporation|Ltd\.?)\s+/i, "").trim();
        return d || name;
    }
    function set(key, field, v) {
        const all = Object.assign({}, root.known);
        all[key] = Object.assign({}, all[key] || {}, { [field]: v });
        Ui.setOpt("screens", all);
    }
    function forget(key) { const all = Object.assign({}, root.known); delete all[key]; Ui.setOpt("screens", all); }

    // which known screens are connected right now (Settings shows it)
    function connected(key) { return Hyprland.monitors.values.some(m => (m.description || m.lastIpcObject?.description || m.name) === key || m.name === key); }

    property var _last: ({})         // key -> ms: suspend and wake can report the same screen twice
    function plugged(name, desc) {
        if (!Ui.opt("screenProfiles") || root.builtIn(name)) return;
        const key = desc || name;
        const now = Date.now();
        if (now - (root._last[key] || 0) < 20000) return;
        const l = Object.assign({}, root._last); l[key] = now; root._last = l;
        const p = root.known[key];
        if (!p) { root.set(key, "label", root.label(name, desc)); root.plugIn(root.label(name, desc), "new"); return; }
        root.plugIn(p.label || root.label(name, desc), p.move === "all" || p.layout ? "setup" : "known");
        if (p.move !== "all" && !p.layout) return;
        go.pending = [name, p.move === "all" ? "all" : "none", p.layout || "", p.label || root.label(name, desc)];
        go.restart();               // give the new screen a moment to settle
    }
    Timer {
        id: go
        property var pending: []
        interval: 1500
        onTriggered: {
            const a = pending;
            const p = runP.createObject(root, { command: ["python3", "-I", Quickshell.shellDir + "/scripts/session.py", "screen", a[0], a[1], ...(a[2] ? [a[2]] : [])] });
            p.label = a[3];
            p.running = true;
        }
    }
    Component {
        id: runP
        Process {
            id: rp
            property string label: ""
            stdout: StdioCollector { onStreamFinished: { try { if (JSON.parse(text).ok) root.applied(rp.label); } catch (e) {} } }
            onExited: rp.destroy()
        }
    }
    Connections {
        target: Hyprland
        function onRawEvent(ev) {
            if (ev.name !== "monitoraddedv2") return;
            const p = String(ev.data).split(",");      // id,name,description (the description may hold commas)
            root.plugged(p[1] || "", p.slice(2).join(",").trim());
        }
    }
}
