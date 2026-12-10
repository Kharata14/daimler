pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Services.Pipewire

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
    function toggleMic() { if (root.source?.audio) root.source.audio.muted = !root.source.audio.muted; }
    function set(v) { if (root.sink?.audio) root.sink.audio.volume = Math.max(0, Math.min(1, v)); }
    function toggleMute() { if (root.sink?.audio) root.sink.audio.muted = !root.sink.audio.muted; }
    onVolumeChanged: if (ready) bump()
    onMutedChanged: if (ready) bump()
    // don't announce the initial value at login
    Timer { running: true; interval: 2500; onTriggered: root.ready = true }
}
