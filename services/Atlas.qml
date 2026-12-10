pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs

// What Atlas (the voice assistant) is doing, so the island can show it live. Atlas reports it:
//   qs -c daimler ipc call atlas state <mode> "<text>"
// modes: awake (listening, nothing said yet) | heard (what you're saying, live) | doing (a tool
// he's running) | said (his spoken reply) | done | sleep
// Also watches Atlas's reminders file for the island's countdown.
Singleton {
    id: root
    property string mode: ""        // "" = asleep
    property string text: ""
    property string lastHeard: ""
    property string lastDid: ""
    property var reminders: []
    property real now: Date.now()
    readonly property var next: {
        const up = root.reminders.filter(r => r.due_at * 1000 > root.now).sort((a, b) => a.due_at - b.due_at);
        return up.length ? up[0] : null;
    }
    readonly property int nextMinutes: next ? Math.max(1, Math.ceil((next.due_at * 1000 - now) / 60000)) : -1

    // Settings › Atlas (scripts/atlasctl.py): is he installed / on / talking, is there a key
    property var conf: ({ installed: false, enabled: true, voice: true, wake: false, key: "none", running: false, dir: "" })
    readonly property bool enabled: conf.installed && conf.enabled
    readonly property bool voice: enabled && conf.voice
    function refreshConf() { confP.running = true; }
    Process { id: confP; running: !Theme.test; command: ["python3", "-I", Quickshell.shellDir + "/scripts/atlasctl.py", "status"]
              stdout: StdioCollector { onStreamFinished: { try { root.conf = JSON.parse(text); } catch (e) {} } } }

    IpcHandler {
        target: "atlas"
        // voice off: clicking him (dock, Super+F12) opens the typed conversation instead
        function chat(): void { Ui.open("cc"); Ui.atlasChat = true; }
        function state(mode: string, text: string): void {
            root.mode = mode === "sleep" ? "" : mode;
            root.text = text;
            if (mode === "heard" && text) root.lastHeard = text;
            if (mode === "doing" && text) root.lastDid = text;
            stale.restart();
        }
    }
    // if Atlas ever stops reporting (crashed mid-sentence), don't leave the island stuck on him
    Timer { id: stale; interval: 90000; onTriggered: root.mode = "" }
    Timer { running: true; repeat: true; interval: 15000; onTriggered: root.now = Date.now() }

    // ------------------------------------------------------------- chat history
    // Atlas (and instant commands asked through him) append to chat.jsonl: {t, who, text, via}
    property var chat: []
    property bool asking: false
    property string pending: ""          // what you just typed, until it shows up in the file
    function ask(text) {
        text = String(text ?? "").trim();
        if (!text || asking) return;
        pending = text; asking = true;
        askProc.command = [Theme.home + "/.local/bin/atlas", "--ask", text];
        askProc.running = true;
    }
    function clearChat() { chatFile.setText(""); root.chat = []; }
    Process {
        id: askProc
        onExited: { root.asking = false; root.pending = ""; chatFile.reload(); }
    }
    FileView {
        id: chatFile
        path: Theme.home + "/.local/state/atlas/chat.jsonl"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            const out = [];
            for (const l of text().split("\n").slice(-200)) {
                if (!l) continue;
                try { out.push(JSON.parse(l)); } catch (e) {}
            }
            root.chat = out;
            if (root.pending && out.some(m => m.who === "you" && m.text === root.pending)) root.pending = "";
        }
    }

    FileView {
        path: Theme.home + "/.local/state/atlas/reminders.json"
        watchChanges: true
        onFileChanged: reload()
        onLoaded: { try { root.reminders = JSON.parse(text()); root.now = Date.now(); } catch (e) {} }
    }
}
