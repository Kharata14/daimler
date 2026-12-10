pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland

// Windows and workspaces from Hyprland, refreshed on its events. Commands use the 0.55+ Lua syntax.
Singleton {
    id: root
    property var clients: []
    readonly property int activeWs: Hyprland.focusedMonitor?.activeWorkspace?.id ?? 1
    // which workspaces have windows. Only replaced when that actually changes, so the workspace
    // dots aren't rebuilt every time some window's title ticks
    readonly property string occupiedKey: {
        const s = new Set(root.clients.filter(c => c.workspace?.id > 0).map(c => c.workspace.id));
        s.add(root.activeWs);
        return [...s].sort((a, b) => a - b).join(",");
    }
    property var occupied: []
    onOccupiedKeyChanged: occupied = occupiedKey.split(",").map(Number)
    Component.onCompleted: { occupied = occupiedKey.split(",").map(Number); refresh(); }

    function dispatch(cmd) { Hyprland.dispatch(cmd); }
    // several monitors: each screen shows its own workspace (the focused one is only one of them)
    function monOf(screen) { return screen ? Hyprland.monitorFor(screen) : null; }
    // each monitor has its own 10 workspaces (laptop 1-10, second screen 11-20; set in ~/.config/hypr/custom/rules.lua),
    // shown to you as 1-10 on each: the same groups the Super+number keys already use
    function groupBase(ws) { return Math.floor((Math.max(1, ws) - 1) / 10) * 10; }
    function wsLabel(ws) { return ws - groupBase(ws); }
    function wsOn(screen) { return monOf(screen)?.activeWorkspace?.id ?? root.activeWs; }
    // the screen the pointer / focus is on now (panels open there and then stay put while open)
    function focusedScreen() { return Quickshell.screens.find(s => s.name === Hyprland.focusedMonitor?.name) ?? Quickshell.screens[0]; }
    function focusWs(n) { dispatch(`hl.dsp.focus({ workspace = ${n} })`); }
    function focusAddr(a) { dispatch(`hl.dsp.focus({ window = "address:${a}" })`); }
    function windowsOf(cls) {
        const c = (cls || "").toLowerCase();
        return root.clients.filter(w => (w.class || "").toLowerCase() === c || (w.initialClass || "").toLowerCase() === c)
                           .sort((a, b) => a.focusHistoryID - b.focusHistoryID);
    }
    function refresh() { proc.running = true; }

    Process {
        id: proc
        command: ["hyprctl", "clients", "-j"]
        stdout: StdioCollector {
            onStreamFinished: { try { root.clients = JSON.parse(text); } catch (e) {} }
        }
    }
    Timer { id: soon; interval: 60; onTriggered: root.refresh() }
    Connections {
        target: Hyprland
        function onRawEvent(ev) {
            if (["openwindow", "closewindow", "movewindow", "movewindowv2", "activewindowv2",
                 "changefloatingmode", "workspacev2", "fullscreen", "urgent"].includes(ev.name)) soon.restart();
            // titles change all the time (browsers, terminals, players) and only the overview shows them
            else if (ev.name === "windowtitlev2" && Ui.overview) soon.restart();
        }
    }
    // the overview shows titles: bring them up to date when it opens
    Connections { target: Ui; function onOverviewChanged() { if (Ui.overview) root.refresh(); } }
}
