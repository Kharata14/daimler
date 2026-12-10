pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Services.Mpris

// The music player worth showing: the one playing, else the most recent one.
Singleton {
    id: root
    readonly property var player: {
        const ps = Mpris.players.values.filter(p => p.canControl !== false);
        return ps.find(p => p.isPlaying) ?? ps[0] ?? null;
    }
    readonly property bool playing: player?.isPlaying ?? false
    readonly property string title: player?.trackTitle || ""
    readonly property string artist: player?.trackArtist || ""
    readonly property string art: player?.trackArtUrl || ""
    readonly property bool has: !!player && title !== ""
    function toggle() { player?.togglePlaying(); }
    function next() { player?.next(); }
    function prev() { player?.previous(); }

    // progress (Mpris doesn't push the position: ask while someone is showing it)
    readonly property bool watched: Ui.cc || Ui.mediaBig || (Lyrics.lines.length > 0 && playing)
    readonly property real length: player?.length ?? 0
    property real position: 0
    readonly property bool canSeek: (player?.canSeek ?? false) && length > 0
    function seek(frac) { if (canSeek) { player.position = frac * length; position = frac * length; } }
    Timer {
        running: root.watched && !!root.player
        repeat: true; interval: 500; triggeredOnStart: true
        onTriggered: { root.player.positionChanged(); root.position = root.player.position; }
    }

    // bring the player's window up (Spotify, the browser tab's window ...)
    function open() {
        const p = root.player;
        if (!p) return;
        const w = Hypr.windowsOf(p.desktopEntry)[0] ?? Hypr.windowsOf(p.identity)[0];
        if (w) { Hypr.focusAddr(w.address); return; }
        if (p.canRaise) p.raise();
    }
}
