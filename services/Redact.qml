pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs

// Private things in a screenshot, covered before you send it (modules/RedactView.qml,
// scripts/redact.py): "Hide" on the island after a screenshot. The picture you took isn't changed; the
// covered copy goes on the clipboard, and the island shows it ready to drag.
Singleton {
    id: root
    property string path: ""
    property var boxes: []             // [{ x, y, w, h, what, on }] in the picture's own pixels
    property int w: 0
    property int h: 0
    property bool looking: false
    property string error: ""
    property bool fresh: false         // the next picture on the clipboard is the covered one
    readonly property int covered: boxes.filter(b => b.on).length

    function start(p) {
        root.path = p; root.boxes = []; root.error = ""; root.w = root.h = 0;
        Ui.closeAll(); Ui.picker = "redact";
        root.looking = true; findP.running = false; findP.command = ["python3", "-I", Quickshell.shellDir + "/scripts/redact.py", "find", p]; findP.running = true;
    }
    function close() { if (Ui.picker === "redact") Ui.picker = ""; findP.running = false; root.looking = false; }
    function toggle(i) { root.boxes = root.boxes.map((b, j) => j === i ? Object.assign({}, b, { on: !b.on }) : b); }
    function add(x, y, w, h) { root.boxes = [...root.boxes, { x: Math.round(x), y: Math.round(y), w: Math.round(w), h: Math.round(h), what: "", on: true }]; }
    function done() {
        if (!root.covered || coverP.running || root.looking) return;
        coverP.boxes = JSON.stringify(root.boxes.filter(b => b.on).map(b => [b.x, b.y, b.w, b.h]));
        coverP.running = true;
    }
    Process {
        id: findP
        stdout: StdioCollector { onStreamFinished: {
            if (!text) return;
            let r = {}; try { r = JSON.parse(text); } catch (e) { r = { error: "Couldn't read the picture" }; }
            root.looking = false; root.error = r.error ?? "";
            root.w = r.w ?? 0; root.h = r.h ?? 0;
            root.boxes = [...(r.boxes ?? []).map(b => Object.assign({ on: true }, b)), ...root.boxes];
        } }
    }
    Process {
        id: coverP
        property string boxes: "[]"
        stdinEnabled: true
        command: ["sh", "-c", 'umask 077; o=$(mktemp --suffix=.png) || exit 1; python3 -I "$1" cover "$2" "$o" >/dev/null && [ -s "$o" ] && wl-copy -t image/png < "$o" >/dev/null 2>&1; r=$?; rm -f "$o"; exit $r',
                  "_", Quickshell.shellDir + "/scripts/redact.py", root.path]
        onStarted: { root.fresh = true; freshT.restart(); write(boxes); stdinEnabled = false; }
        onExited: (code) => { stdinEnabled = true; if (code === 0) root.close(); else { root.fresh = false; root.error = "Couldn't save the picture"; } }
    }
    Timer { id: freshT; interval: 6000; onTriggered: root.fresh = false }
    IpcHandler { target: "redact"
        function start(path: string): void { root.start(path); }
        function state(): string { return JSON.stringify({ looking: root.looking, error: root.error, w: root.w, h: root.h, boxes: root.boxes }); }
        function add(x: int, y: int, w: int, h: int): void { root.add(x, y, w, h); }
        function toggle(i: int): void { root.toggle(i); }
        function done(): void { root.done(); } }
}
