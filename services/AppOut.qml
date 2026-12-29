pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Pipewire
import qs

// A speaker for each app (Control Center › Sound, Settings › Sound): music on the speakers, the call in
// the headset. The sound system itself (WirePlumber) remembers the choice for that app.
Singleton {
    id: root
    property var pins: ({})                // stream id -> the output's serial, for the ones you chose
    function look() { if (!getP.running) getP.running = true; }
    Process { id: getP; command: ["pw-metadata", "-n", "default"]
        stdout: StdioCollector { onStreamFinished: { const o = {};
            for (const l of text.split("\n")) { const m = l.match(/id:(\d+) key:'target\.object' value:'([^']*)'/); if (m && m[2] !== "-1") o[m[1]] = m[2]; }
            root.pins = o; } } }
    function serial(n) { return String(n?.properties?.["object.serial"] ?? ""); }
    function pinned(stream, sink) { const v = root.pins[stream.id]; return v !== undefined && (v === serial(sink) || v === sink.name); }
    // every sound of the same app moves together (a browser has one per tab)
    function set(streams, sink) {
        const v = sink ? serial(sink) : "";
        if (sink && !/^\d+$/.test(v)) return;
        const o = Object.assign({}, root.pins);
        for (const s of streams) { Quickshell.execDetached(sink ? ["pw-metadata", String(s.id), "target.object", v, "Spa:Id"] : ["pw-metadata", "-d", String(s.id), "target.object"]); if (sink) o[s.id] = v; else delete o[s.id]; }
        root.pins = o; soon.restart();
    }
    Timer { id: soon; interval: 600; onTriggered: root.look() }
}
