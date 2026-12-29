pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs

// QR codes (scripts/qr.py): show one for a phone to scan (the Wi-Fi you're on, a link, the clipboard,
// or anything typed after "qr" in search), and read one off the screen (Super+Shift+Q).
// The picture lives in $XDG_RUNTIME_DIR and is removed when the window closes.
Singleton {
    id: root
    readonly property string py: Quickshell.shellDir + "/scripts/qr.py"
    readonly property string png: (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/daimler-qr.png"
    property string title: ""
    property string sub: ""
    property string text: ""             // what's in it (empty for Wi-Fi: the password stays in the picture)
    property int stamp: 0                // a new picture: the window reloads it
    signal scanned(var r)                // { ok, text, url, error }
    signal problem(string why)

    function show(text, title, sub) {
        if (!text) return;
        root.title = title || "QR code"; root.text = text;
        root.sub = sub ? sub : text.length > 70 ? text.slice(0, 68) + "…" : text;
        mk.command = ["python3", "-I", root.py, "make", root.png]; mk.input = text; mk.running = true;
    }
    function wifi() { wf.running = true; }
    function scan() { if (!sc.running) sc.running = true; }
    //   qs -c daimler ipc call qr open "<text>" | wifi | scan
    IpcHandler { target: "qr"
        function open(text: string): void { root.show(text, "QR code"); }
        function wifi(): void { root.wifi(); }
        function scan(): void { root.scan(); } }
    function close() { if (Ui.picker === "qr") Ui.picker = ""; Quickshell.execDetached(["rm", "-f", root.png]); }

    Process {
        id: mk
        property string input: ""
        stdinEnabled: true
        onStarted: { mk.write(mk.input); mk.stdinEnabled = false; }
        stdout: StdioCollector { onStreamFinished: { mk.stdinEnabled = true;
            let r = {}; try { r = JSON.parse(text); } catch (e) {}
            if (r.ok) { root.stamp++; Ui.closeAll(); Ui.picker = "qr"; } else root.problem("Couldn't make the QR code"); } }
    }
    Process {
        id: wf
        command: ["python3", "-I", root.py, "wifi", root.png]
        stdout: StdioCollector { onStreamFinished: {
            let r = {}; try { r = JSON.parse(text); } catch (e) {}
            if (!r.ok) { root.problem(r.error || "Couldn't make the QR code"); return; }
            root.title = r.ssid; root.sub = "Point the phone's camera at it to join this Wi-Fi"; root.text = "";
            root.stamp++; Ui.closeAll(); Ui.picker = "qr"; } }
    }
    Process {
        id: sc
        command: ["python3", "-I", root.py, "scan"]
        stdout: StdioCollector { onStreamFinished: { let r = {}; try { r = JSON.parse(text); } catch (e) {} root.scanned(r); } }
    }
}
