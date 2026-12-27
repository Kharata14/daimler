pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs

// Voice typing: Super+H (or the Control Center button) starts listening, Super+H again (or a pause,
// or a minute) stops; scripts/dictate.py turns it into text with Gemini and it's typed into the app
// you were in (wtype). Settings › Keyboard › Voice typing.
Singleton {
    id: root
    property string stage: ""            // "" | "listening" | "working"
    property string error: ""
    property real startedAt: 0
    readonly property string wav: (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/daimler-dictate.wav"
    signal done(string text)
    onStageChanged: {
        if (root.stage === "listening") Activities.set({ id: "dictate", kind: "dictate", title: "Listening…", sub: "Super+H when you're done", progress: -1, icon: "mic" });
        else if (root.stage === "working") Activities.set({ id: "dictate", kind: "dictate", title: "Writing it down…", sub: "", progress: -1, icon: "edit_note" });
        else Activities.drop("dictate");
    }
    signal failed(string why)

    function toggle() {
        if (!Ui.opt("dictate")) { root.failed("Voice typing is off (Settings › Keyboard)"); return; }
        if (root.stage === "listening") stop();
        else if (root.stage === "") start();
    }
    function start() {
        root.error = ""; root.stage = "listening"; root.startedAt = Date.now();
        rec.running = true; maxT.restart();
    }
    function stop() { if (rec.running) rec.signal(2); }      // SIGINT: pw-record closes the file properly
    function cancel() { root.stage = ""; if (rec.running) { rec.cancelled = true; rec.signal(2); } }

    Process {
        id: rec
        property bool cancelled: false
        command: ["sh", "-c", "umask 077; exec pw-record --rate 16000 --channels 1 --format s16 -P '{ application.name = \"Voice typing\" media.name = \"Voice typing\" }' \"$0\"", root.wav]
        onExited: {
            maxT.stop();
            if (rec.cancelled) { rec.cancelled = false; Quickshell.execDetached(["rm", "-f", root.wav]); return; }
            root.stage = "working";
            const a = ["python3", "-I", Quickshell.shellDir + "/scripts/dictate.py", root.wav, "--lang", Ui.opt("dictateLang")];
            if (Ui.opt("dictateTidy")) a.push("--tidy");
            ask.command = a; ask.running = true;
        }
    }
    Timer { id: maxT; interval: 60000; onTriggered: root.stop() }
    Process {
        id: ask
        stdout: StdioCollector { onStreamFinished: {
            root.stage = "";
            let r = {}; try { r = JSON.parse(text); } catch (e) { r = { error: "Something went wrong" }; }
            if (r.error) { root.error = r.error; root.failed(r.error); return; }
            if (!r.text) { root.failed("Didn't hear anything"); return; }
            typer.text = r.text + (Ui.opt("dictateSpace") ? " " : "");
            typer.running = true;
            root.done(r.text);
        } }
    }
    // typed from stdin, so the words never show up in a process list
    Process {
        id: typer
        property string text: ""
        stdinEnabled: true
        command: ["wtype", "-"]
        onStarted: { typer.write(typer.text); typer.stdinEnabled = false; }
        onExited: typer.stdinEnabled = true
    }
}
