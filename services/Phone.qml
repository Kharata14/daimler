pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Notifications
import qs

// Your phone through KDE Connect: a live link (scripts/phonewatch.py listens on D-Bus, nothing polls)
// and the things you can do with it (scripts/phone.py).
//   info: { name, id, reachable, battery, charging, net, signal }
//   notes: the phone's notifications, newest first, kept (daimler-phone.json) until you clear them
//   shots: the phone's newest screenshots, copied to ~/Pictures/Phone
Singleton {
    id: root
    property var info: ({})
    readonly property bool paired: !!info.id
    readonly property bool near: !!info.reachable
    readonly property string name: info.name || "Phone"
    property var notes: []
    property var shots: []
    property int unread: 0
    signal posted(var note)                 // a new notification arrived on the phone
    signal event(var item)                  // a call, a ping, a file… (KDE Connect's own desktop notifications)
    signal shot(string path)                // a new screenshot on the phone
    signal testReply()
    signal alert(string icon, string title, string sub)   // connected / gone / battery low / charged

    readonly property string py: Quickshell.shellDir + "/scripts/phone.py"
    function refresh() {}   // kept for callers: the watcher keeps everything current by itself
    function ring() { Quickshell.execDetached(["python3", "-I", py, "ring"]); }
    function share(path) { Quickshell.execDetached(["python3", "-I", py, "share", String(path).replace(/^file:\/\//, "")]); }
    function shareText(t) { Quickshell.execDetached(["python3", "-I", py, "text", String(t)]); }
    function sendClipboard() { Quickshell.execDetached(["python3", "-I", py, "clip"]); }
    function reply(note, text) {
        if (!note?.reply || !text.trim()) return;
        Quickshell.execDetached(["python3", "-I", py, "reply", note.id, text.trim()]);
        setNotes(notes.map(n => n.key === note.key ? Object.assign({}, n, { replied: text.trim() }) : n));
    }
    function dismiss(note) {   // off the phone too, and out of the list
        if (note.live) Quickshell.execDetached(["python3", "-I", py, "dismiss", note.id]);
        setNotes(notes.filter(n => n.key !== note.key));
    }
    function clearNotes() { setNotes([]); }
    function keep(note) { Shelf.addText((note.title ? note.title + ": " : "") + note.text); }
    // ---- hotspot: your phone's Wi-Fi hotspot as this computer saved it
    property string hotspotName: ""
    property bool joining: false
    signal hotspotOffer()
    signal hotspotResult(bool ok)
    function hotspot() { if (hsP.running) return; joining = true; hsP.command = ["python3", "-I", py, "hotspot", "up"]; hsP.running = true; }
    Process { id: hsP; stdout: StdioCollector { onStreamFinished: { root.joining = false; try { const r = JSON.parse(text); root.hotspotName = r.name; root.hotspotResult(!!r.ok); } catch (e) { root.hotspotResult(false); } } } }
    Process { id: hsName; running: true; command: ["python3", "-I", root.py, "hotspot"]
              stdout: StdioCollector { onStreamFinished: { try { root.hotspotName = JSON.parse(text).name; } catch (e) {} } } }
    // Wi-Fi went away and there's no other connection: offer the phone's hotspot
    property string lastSsid: ""
    Connections { target: Sys; function onSsidChanged() {
        if (Sys.ssid) { root.lastSsid = Sys.ssid; offerT.stop(); return; }
        if (root.lastSsid && Sys.wifi && root.hotspotName && root.lastSsid !== root.hotspotName) offerT.restart();
    } }
    Timer { id: offerT; interval: 9000; onTriggered: if (!Sys.ssid) onlineP.running = true }
    Process { id: onlineP; command: ["nmcli", "-t", "-f", "CONNECTIVITY", "general"]
              stdout: StdioCollector { onStreamFinished: if (text.trim() !== "full") root.hotspotOffer() } }

    // ---- the phone's camera / microphone on this computer (scripts/phonecam.sh, scrcpy)
    property var cam: ({ deps: null, device: "", cam: false, mic: false })   // deps null: not checked yet (checked when the phone page opens)
    property string camMsg: ""
    readonly property string pc: Quickshell.shellDir + "/scripts/phonecam.sh"
    function camStatus() { if (!camSt.running) camSt.running = true; }
    Process { id: camSt; command: ["bash", root.pc, "status"]
              stdout: StdioCollector { onStreamFinished: { try { root.cam = JSON.parse(text); } catch (e) {} } } }
    function camInstall() { root.camMsg = "Installing… (asks for your password)"; camJob.command = ["bash", pc, "install"]; camJob.running = true; }
    function camPair(addr, code) { root.camMsg = "Pairing…"; camJob.command = ["bash", pc, "pair", addr.trim(), code.trim()]; camJob.running = true; }
    Process { id: camJob
              onExited: (code) => { root.camMsg = code === 0 ? "Done" : code === 126 || code === 127 ? "Cancelled" : "That didn't work: check the address and code on your phone"; root.camStatus(); } }
    property string camFacing: "front"
    function camOn(facing) { root.camFacing = facing || "front"; camRun.command = ["bash", pc, "cam", root.camFacing]; camRun.running = true; root.camMsg = ""; }
    function camOff() { camRun.running = false; }
    function micOn() { micRun.running = true; root.camMsg = ""; }
    function micOff() { micRun.running = false; Quickshell.execDetached(["bash", pc, "unmic"]); }
    // the phone's screen on this computer (scrcpy): mouse, keyboard, clipboard both ways
    readonly property bool mirroring: mirRun.running
    function mirror() {
        if (mirRun.running) { mirRun.running = false; return; }
        if (cam.deps === false) { Ui.openSettings("phone"); return; }   // (unknown yet: just try; it says if the tools are missing)
        root.camMsg = ""; mirRun.running = true;
    }
    Process { id: mirRun; command: ["bash", root.pc, "screen"]
              onExited: (code) => { if (code === 4) { root.camMsg = "Can't reach the phone: is Wireless debugging on?"; Ui.openSettings("phone"); }
                                    else if (code === 3) Ui.openSettings("phone"); root.camStatus(); } }
    readonly property bool camLive: camRun.running
    readonly property bool micLive: micRun.running
    Process { id: camRun
              onRunningChanged: { root.camStatus(); if (running) Activities.set({ id: "phonecam", kind: "phonecam", title: "Phone camera on", sub: "", progress: -1, icon: "videocam" }); else Activities.drop("phonecam"); }
              onExited: (code) => { if (code === 4) root.camMsg = "Can't reach the phone: is Wireless debugging on?"; else if (code === 3) root.camMsg = "Set up the camera first"; else if (code === 5) root.camMsg = "Cancelled"; } }
    Process { id: micRun; command: ["bash", root.pc, "mic"]
              onRunningChanged: { root.camStatus(); if (running) Activities.set({ id: "phonemic", kind: "phonecam", title: "Phone microphone on", sub: "", progress: -1, icon: "mic" }); else Activities.drop("phonemic"); }
              onExited: (code) => { if (code === 4) root.camMsg = "Can't reach the phone: is Wireless debugging on?"; else if (code === 3) root.camMsg = "Set up the microphone first"; } }

    function getShots() { if (!sp.running) sp.running = true; }
    function plain(t) { return String(t ?? "").replace(/<br\s*\/?>/gi, "\n").replace(/<[^>]+>/g, "").replace(/&amp;/g, "&").replace(/&lt;/g, "<").replace(/&gt;/g, ">").replace(/&quot;/g, "\"").replace(/&#39;/g, "'").trim(); }

    // ---- KDE Connect's own desktop notifications (Notifs hands them over). The phone's app
    // notifications arrive here twice (D-Bus + desktop): the desktop copy is dropped. Calls, pings,
    // received files… only come this way and are shown as phone events.
    property real lastPosted: 0
    property var held: []
    function fromDesktop(item) { held = [...held, item]; holdT.restart(); }
    Timer { id: holdT; interval: 700; onTriggered: {
        for (const it of root.held) {
            if (Date.now() - root.lastPosted < 3000) continue;
            Notifs.add(it, true);
            root.event(it);
        }
        root.held = [];
    } }

    // ---------------------------------------------------------------- iPhone
    // iPhones can't be reached by KDE Connect for notifications. ancs-client (codeberg.org/chf/ancs-client)
    // receives them over Bluetooth the way a smartwatch does and sends them as desktop notifications:
    // app "ancs-client", title "App (iPhone name): title", the phone's own buttons as actions
    // ("negative-action" = Clear, or Decline for a call). The island shows them like your phone's.
    signal iphoneNote(var it)     // a notification from an iPhone, for the island
    signal iphoneGone(var it)     // it was cleared or answered on the iPhone
    function fromIPhone(item) {
        const n = item.n, cat = String(n?.hints?.category ?? "");
        const m = /^(.+?) \(([^()]+)\)(?:: ([\s\S]*))?$/.exec(item.summary);
        if (cat === "device" || !m) { item.app = "iPhone"; return false; }   // ancs-client's own (pairing PIN, reconnect): ordinary ones
        const app = m[1], from = m[2], title = m[3] ?? "";
        const call = cat === "call.incoming" || (!!n?.resident && n?.urgency === NotificationUrgency.Critical);
        const it = Object.assign({}, item, { app: app, summary: title || app, from: from, iphone: true, call: call,
                                             urgent: item.urgent || call });
        Ui.noteSeen(app);
        const rule = Ui.notifRules[app] ?? "show";
        if (rule === "off" && !it.urgent) return true;
        Notifs.add(it, true);                         // kept in Control Center; the island shows it its phone way
        n.closed.connect(() => root.iphoneGone(it));
        if (rule !== "quiet" || it.urgent) root.iphoneNote(it);
        return true;
    }

    // Settings › Phone › iPhone (scripts/iphone.sh)
    property var iphone: ({ installed: false, running: false, phones: [] })
    property string iphoneMsg: ""
    readonly property bool iphoneBusy: ipJob.running
    readonly property string ip: Quickshell.shellDir + "/scripts/iphone.sh"
    function iphoneStatus() { if (!ipSt.running) ipSt.running = true; }
    function iphoneRun(what) {
        if (ipJob.running) return;
        root.iphoneMsg = what === "install" ? "Setting up (it builds the iPhone helper: a few minutes)…"
            : what === "pair" ? "Visible for 2 minutes: on the iPhone, open Settings › Bluetooth and tap this computer" : "";
        ipJob.command = ["bash", root.ip, what];
        ipJob.running = true;
    }
    Process { id: ipSt; command: ["bash", root.ip, "status"]
              stdout: StdioCollector { onStreamFinished: { try { root.iphone = JSON.parse(text); } catch (e) {} } } }
    Process { id: ipJob
              stdout: SplitParser { onRead: (l) => { if (l.trim()) root.iphoneMsg = l.trim().slice(0, 200); } }
              stderr: SplitParser { onRead: (l) => { if (/error|fail|denied/i.test(l)) root.iphoneMsg = l.trim().slice(0, 200); } }
              onExited: (code) => { if (code !== 0 && root.iphoneMsg.endsWith("…")) root.iphoneMsg = "That didn't work"; root.iphoneStatus(); } }
    // only Settings › Phone shows it: looked at while Settings is open (and when it opens)
    Timer { running: Ui.settings; interval: root.iphone.installed ? 20000 : 600000; repeat: true; triggeredOnStart: true; onTriggered: root.iphoneStatus() }

    function setNotes(l) { root.notes = l.slice(0, 60); saveT.restart(); }
    Timer { id: saveT; interval: 800; onTriggered: store.setText(JSON.stringify(root.notes)) }
    FileView {
        id: store
        path: Quickshell.env("HOME") + "/.local/state/quickshell/daimler-phone.json"
        blockLoading: true
        printErrors: false
        onLoaded: { try { root.notes = (JSON.parse(text()) || []).map(n => Object.assign(n, { live: false })); } catch (e) {} }
    }

    Process {
        id: watch
        running: true   // read-only, fine in the test desktop too
        command: ["python3", "-I", Quickshell.shellDir + "/scripts/phonewatch.py", ...(Ui.phoneShots ? ["--shots"] : [])]
        stdinEnabled: true
        stdout: SplitParser { onRead: (line) => {
            let m; try { m = JSON.parse(line); } catch (e) { return; }
            if (m.t === "status") root.setInfo(m);
            else if (m.t === "note") root.addNote(m);
            else if (m.t === "gone") root.notes = root.notes.map(n => n.id === m.id && n.live ? Object.assign({}, n, { live: false }) : n);
            else if (m.t === "shot") { root.shots = [{ path: m.path, name: m.name, time: m.time }, ...root.shots.filter(s => s.path !== m.path)].slice(0, 12); root.shot(m.path); }
        } }
    }
    Connections { target: Ui; function onPhoneShotsChanged() { watch.running = false; restartT.restart(); } }
    Timer { id: restartT; interval: 300; onTriggered: watch.running = true }

    function setInfo(m) {
        const was = info;
        root.info = m;
        if (!was.id) { if (m.reachable) getShots(); return; }   // first report: nothing to announce, just fetch the screenshots
        if (m.reachable && !was.reachable) { root.alert("smartphone", root.name + " connected", m.battery >= 0 ? m.battery + "%" : ""); getShots(); }
        else if (!m.reachable && was.reachable) root.alert("mobile_off", root.name + " disconnected", "");
        else if (m.reachable && !m.charging && m.battery >= 0 && m.battery <= 15 && was.battery > 15) root.alert("battery_alert", root.name + " battery low", m.battery + "%");
        else if (m.reachable && m.charging && m.battery === 100 && was.battery < 100) root.alert("battery_full", root.name + " is charged", "100%");
    }
    function addNote(m) {
        const key = m.id + "|" + m.app + "|" + m.title + "|" + m.text;
        if (notes.some(n => n.key === key)) { root.notes = notes.map(n => n.key === key ? Object.assign({}, n, { live: true, id: m.id }) : n); return; }
        const n = { key: key, id: m.id, app: m.app, title: plain(m.title), text: plain(m.text), icon: m.icon, reply: m.reply,
                    dismissable: m.dismissable, live: true, time: Date.now() };
        setNotes([n, ...notes.filter(x => !(x.id === m.id && x.live && x.app === m.app))]);
        if (!m.old) { root.lastPosted = Date.now(); root.unread++; root.posted(n); }
    }
    Process { id: sp; command: ["python3", "-I", root.py, "shots", "10"]
              stdout: StdioCollector { onStreamFinished: { try { root.shots = JSON.parse(text); } catch (e) {} } } }

    IpcHandler {
        target: "phone"
        function ring(): void { root.ring(); }
        function shots(): void { root.getShots(); }
        function send(path: string): void { root.share(path); }
        function open(): void { Ui.closeAll(); Ui.shelfTab = "phone"; Ui.shelfScreen = ""; Ui.shelf = true; root.unread = 0; root.getShots(); }
        function testReply(): void { if (Theme.test) root.testReply(); }
        function test(): void {   // the test desktop only: pretend a message came in
            if (!Theme.test) return;
            root.addNote({ id: "t" + Date.now(), app: "Telegram", title: "Nino", text: "Are you coming tonight?<br/>Bring the charger", icon: "", reply: "x", dismissable: true, old: false });
        }
    }
}
