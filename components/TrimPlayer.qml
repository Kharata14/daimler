import QtQuick
import QtMultimedia

// The recording in the trim window, playing only the part that's kept, round and round. Its own file
// so the media libraries only load while that window is open.
Item {
    id: m
    property string path
    property real from: 0                 // seconds
    property real to: 0
    readonly property real at: player.position / 1000
    readonly property bool playing: player.playbackState === MediaPlayer.PlayingState
    function toggle() { if (playing) player.pause(); else { if (at < from || at >= to - 0.05) seek(from); player.play(); } }
    function seek(s) { player.position = Math.round(s * 1000); }
    MediaPlayer {
        id: player
        source: m.path ? "file://" + encodeURI(m.path).replace(/#/g, "%23").replace(/\?/g, "%3F") : ""
        audioOutput: AudioOutput {}
        videoOutput: vo
        onMediaStatusChanged: if (mediaStatus === MediaPlayer.LoadedMedia) pause()      // the first picture
        onPositionChanged: if (m.playing && m.to > 0 && position >= m.to * 1000) position = Math.round(m.from * 1000)
        onPlaybackStateChanged: if (playbackState === MediaPlayer.StoppedState && position > 0) { position = Math.round(m.from * 1000); play(); }
    }
    VideoOutput { id: vo; anchors.fill: parent }
}
