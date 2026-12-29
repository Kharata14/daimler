pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Services.Pipewire
import qs

Singleton {
    id: root
    property PwNode sink: Pipewire.defaultAudioSink
    readonly property real volume: sink?.audio?.volume ?? 0
    readonly property bool muted: sink?.audio?.muted ?? false
    property bool ready: false
    signal bump()          // volume or mute changed: show it on the island

    property PwNode source: Pipewire.defaultAudioSource
    readonly property bool micMuted: source?.audio?.muted ?? false
    PwObjectTracker { objects: [root.sink, root.source] }
    // Each output keeps its own volume (PipeWire remembers it). Headphones that were left loud would start
    // loud again: when they become the output, they start at the limit at most (Settings › Accessibility).
    // Turning them up yourself afterwards is up to you.
    readonly property real earMax: (Ui.opt("earMax") ?? 70) / 100
    readonly property bool ears: /head(phone|set)|earbud|earphone|airpod|\bbuds?\b/i.test([sink?.properties?.["device.form-factor"], sink?.properties?.["device.icon-name"], sink?.name, sink?.description, sink?.nickname].join(" "))
    signal eased(string name, int percent)
    property string _earFor: "-"
    property int _earLeft: 0
    readonly property string sinkName: sink?.name ?? ""
    onSinkNameChanged: { root._earLeft = root._earFor === "-" ? 0 : 8; root._earFor = sinkName; root.ease(); }   // (not at login: nothing was plugged in)
    Timer { interval: 200; repeat: true; running: root._earLeft > 0; onTriggered: { root._earLeft--; root.ease(); } }   // its volume arrives a moment later
    function ease() {
        if (root._earLeft <= 0 || !root.ears || !root.sink?.ready || !root.sink?.audio || root.earMax <= 0 || root.volume <= root.earMax + 0.005) return;
        root.sink.audio.volume = root.earMax; root._earLeft = 0;
        root.eased(root.sink.description || "Headphones", Math.round(root.earMax * 100));
    }
    function toggleMic() { if (root.source?.audio) root.source.audio.muted = !root.source.audio.muted; }
    function set(v) { if (root.sink?.audio) root.sink.audio.volume = Math.max(0, Math.min(1, v)); }
    function toggleMute() { if (root.sink?.audio) root.sink.audio.muted = !root.sink.audio.muted; }
    onVolumeChanged: if (ready) bump()
    onMutedChanged: if (ready) bump()
    // don't announce the initial value at login
    Timer { running: true; interval: 2500; onTriggered: root.ready = true }
}
