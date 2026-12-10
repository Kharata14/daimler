pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs

// The words of the song that's playing, line by line on the island (scripts/lyrics.py, lrclib.net).
// Only the artist and title are looked up; nothing runs when no music plays or lyrics are off.
Singleton {
    id: root
    property var lines: []
    property string key: ""
    readonly property bool on: Ui.lyrics && lines.length > 0 && Media.has
    readonly property string current: {
        if (!on || !Media.playing) return "";
        const t = Media.position * 1000 + 300;   // a hair early, like karaoke
        let l = "";
        for (const x of lines) { if (x[0] <= t) l = x[1]; else break; }
        return l;
    }
    readonly property string want: Ui.lyrics && Media.has ? Media.artist + "\u0001" + Media.title : ""
    onWantChanged: { root.lines = []; if (want) soon.restart(); }
    Timer { id: soon; interval: 900; onTriggered: {
        if (!root.want || root.want === root.key && root.lines.length) return;
        root.key = root.want;
        p.command = ["python3", "-I", Quickshell.shellDir + "/scripts/lyrics.py", Media.artist, Media.title, String(Math.round(Media.length))];
        p.running = true;
    } }
    Process { id: p
              stdout: StdioCollector { onStreamFinished: { try { if (root.key === root.want) root.lines = JSON.parse(text); } catch (e) {} } } }
}
