import QtQuick
import QtMultimedia
import qs
import qs.components

// Quick Look's player for videos and music. Its own file so the media libraries only load when
// you actually look at a video or a song.
Item {
    id: m
    property string path
    property bool video: true
    property string poster: ""
    MediaPlayer {
        id: player
        source: m.path ? "file://" + m.path : ""
        audioOutput: AudioOutput {}
        videoOutput: m.video ? vo : null
    }
    VideoOutput { id: vo; anchors.fill: parent; visible: m.video && player.playbackState !== MediaPlayer.StoppedState }
    Image { anchors.fill: parent; visible: m.video && !vo.visible; source: m.poster ? "file://" + m.poster : ""; fillMode: Image.PreserveAspectFit; asynchronous: true }
    Sym { visible: !m.video; anchors.centerIn: parent; anchors.verticalCenterOffset: -30; icon: "music_note"; size: 120; color: Theme.sub }
    MouseArea { anchors.fill: parent; onClicked: player.playbackState === MediaPlayer.PlayingState ? player.pause() : player.play() }
    Rectangle {   // play / pause
        anchors.centerIn: parent; anchors.verticalCenterOffset: m.video ? 0 : 70
        width: 64; height: 64; radius: 32; color: Qt.rgba(0, 0, 0, 0.55)
        visible: player.playbackState !== MediaPlayer.PlayingState || pm.containsMouse
        Sym { anchors.centerIn: parent; icon: player.playbackState === MediaPlayer.PlayingState ? "pause" : "play_arrow"; size: 36; fill: true; color: "white" }
        MouseArea { id: pm; anchors.fill: parent; hoverEnabled: true; onClicked: player.playbackState === MediaPlayer.PlayingState ? player.pause() : player.play() }
    }
    Rectangle {   // how far along
        visible: player.duration > 0
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: 12 }
        height: 4; radius: 2; color: Qt.rgba(1, 1, 1, 0.25)
        Rectangle { height: parent.height; radius: Theme.r(2); color: "white"; width: parent.width * player.position / Math.max(1, player.duration) }
        MouseArea { anchors.fill: parent; anchors.margins: -8; onClicked: (e) => player.position = player.duration * e.x / width }
    }
}
