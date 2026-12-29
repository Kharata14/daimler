pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs

// After a screen recording: cut its start and end and save a small video or a GIF that fits in a chat
// (modules/TrimView.qml, scripts/trimrec.py). The recording itself stays as it is; the short one is a
// new file beside it, copied so you can paste it. Settings › Island.
Singleton {
    id: root
    readonly property bool on: Ui.opt("recTrim") !== false
    property string path: ""
    property real length: 0                // seconds
    property int w: 0
    property int h: 0
    property var pics: []
    property real from: 0
    property real to: 0
    property bool looking: false
    property string error: ""
    property string saving: ""             // "" | video | gif
    property real progress: 0
    signal saved(string path, string kind, real size, bool fits)
    readonly property string py: Quickshell.shellDir + "/scripts/trimrec.py"
    function clock(s) { const t = Math.max(0, s); return Math.floor(t / 60) + ":" + String(Math.floor(t % 60)).padStart(2, "0") + (root.length < 60 ? "." + Math.floor(t * 10 % 10) : ""); }
    function mb(n) { return n >= 1e6 ? (n / 1e6).toFixed(1) + " MB" : Math.max(1, Math.round(n / 1e3)) + " KB"; }

    Connections { target: Sys; function onRecordingChanged() { if (!Sys.recording) lastP.running = true; } }
    Process { id: lastP       // (record.sh leaves the file's name)
        command: ["sh", "-c", 'm="${XDG_RUNTIME_DIR:-/tmp}/daimler-recording"; f=$(cat "$m" 2>/dev/null) || exit 0; rm -f "$m"; [ -s "$f" ] && printf %s "$f"']
        stdout: StdioCollector { onStreamFinished: if (text) root.offer(text) } }
    function offer(f) {
        Suggest.withdraw("recording"); Suggest.rearm("recording");
        const show = () => Quickshell.execDetached(["xdg-open", f.replace(/\/[^\/]*$/, "")]);
        Suggest.offer(root.on ? { id: "recording", icon: "movie", title: "Recording saved", sub: "Make it short to send it", action: "Trim", run: () => root.start(f), second: "Show", runSecond: show }
                              : { id: "recording", icon: "movie", title: "Recording saved", sub: f.split("/").pop(), action: "Show", run: show });
    }
    function start(f) {
        if (root.saving) return;
        root.path = f; root.pics = []; root.length = root.from = root.to = 0; root.error = ""; root.looking = true;
        Ui.closeAll(); Ui.picker = "trim";
        infoP.running = false; infoP.command = ["python3", "-I", root.py, "info", f]; infoP.running = true;
    }
    function close() { if (Ui.picker === "trim") Ui.picker = ""; }     // (saving goes on; the island shows it)
    Process { id: infoP
        stdout: StdioCollector { onStreamFinished: { if (!text) return; let r = {}; try { r = JSON.parse(text); } catch (e) { r = { error: "This recording can't be read" }; }
            root.looking = false; root.error = r.error ?? ""; root.w = r.w ?? 0; root.h = r.h ?? 0; root.length = root.to = r.length ?? 0; root.pics = r.pics ?? []; } } }
    function save(kind) {
        if (root.saving || root.looking || root.length <= 0) return;
        root.saving = kind; root.progress = 0;
        saveP.command = ["python3", "-I", root.py, "save", root.path, root.from.toFixed(2), root.to.toFixed(2), kind]; saveP.running = true;
        root.close(); tell();
    }
    function tell() { Activities.set({ id: "trim", kind: "trim", title: root.saving === "gif" ? "Making the GIF" : "Making the video small", sub: "", progress: root.progress, icon: "movie" }); }
    Process { id: saveP
        property var last: ({})
        onStarted: last = {}
        stdout: SplitParser { onRead: (l) => { let r; try { r = JSON.parse(l); } catch (e) { return; }
            if (r.progress !== undefined) { root.progress = r.progress; root.tell(); } else saveP.last = r; } }
        onExited: { const kind = root.saving, r = last; root.saving = "";
            if (r.ok) {
                Activities.drop("trim");
                Quickshell.execDetached(["wl-copy", "--type", "text/uri-list", "file://" + encodeURI(r.path).replace(/#/g, "%23").replace(/\?/g, "%3F") + "\r\n"]);
                root.saved(r.path, kind, r.size, r.fits);
            } else Activities.finish({ id: "trim", kind: "trim", ok: false, icon: "error", title: "Not saved", sub: r.error || "Something went wrong" }); }
    }
    IpcHandler { target: "trim"
        function offer(path: string): void { root.offer(path); }
        function start(path: string): void { root.start(path); }
        function range(from: real, to: real): void { root.from = from; root.to = to; }
        function save(kind: string): void { root.save(kind); }
        function state(): string { return JSON.stringify({ path: root.path, length: root.length, from: root.from, to: root.to, pics: root.pics.length, saving: root.saving, error: root.error }); } }
}
