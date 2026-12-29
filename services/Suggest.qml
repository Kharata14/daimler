pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs

// Small, tappable suggestions on the island, never done automatically. Each one is offered once
// per situation (it comes back only after the situation has passed and returned):
//   battery low on battery power     -> power saver?
//   plugged in while on power saver  -> back to balanced?
//   headphones connected, music paused -> resume it?
//   late evening, night light off    -> turn it on? (once a night)
// The island shows `current`; tap a button to do it, the x (or nothing for 12 s) to let it go.
Singleton {
    id: root
    property var current: null            // { id, icon, title, sub, action, run }
    property var queue: []
    property var spent: ({})              // ids offered in the current situation

    readonly property var optFor: ({ saver: "sugSaver", balanced: "sugBalanced", resume: "sugResume", night: "sugNight" })   // Settings › Island
    function offer(s) {
        if (root.optFor[s.id] && !Ui.opt(root.optFor[s.id])) return;
        if (root.spent[s.id] || (root.current && root.current.id === s.id) || root.queue.some(q => q.id === s.id)) return;
        const sp = Object.assign({}, root.spent); sp[s.id] = true; root.spent = sp;
        if (s.urgent && root.current) { root.queue = [root.current, ...root.queue]; root.current = s; life.restart(); }
        else if (!root.current) { root.current = s; life.restart(); } else root.queue = [...root.queue, s];
    }
    function rearm(id) { if (root.spent[id]) { const sp = Object.assign({}, root.spent); delete sp[id]; root.spent = sp; } }
    function withdraw(id) {
        root.queue = root.queue.filter(q => q.id !== id);
        if (root.current?.id === id) next();
    }
    function accept() { const s = root.current; next(); try { s?.run(); } catch (e) {} }
    function acceptSecond() { const s = root.current; next(); try { s?.runSecond(); } catch (e) {} }      // (some offer two things: Open / Eject)
    function next() {
        root.current = root.queue.length ? root.queue[0] : null;
        root.queue = root.queue.slice(1);
        if (root.current) life.restart(); else life.stop();
    }
    property bool hovered: false          // the island holds it while the pointer is on it
    Timer { id: life; interval: root.current?.urgent ? 30000 : 12000; onTriggered: if (root.hovered) restart(); else root.next() }

    // ------------------------------------------------------------- the situations
    // wait a little after startup, so nothing is offered just because the shell started
    property bool ready: false
    Timer { running: true; interval: 8000; onTriggered: { root.ready = true; root.check(); } }

    readonly property bool lowBattery: Sys.battery <= 0.2 && !Sys.charging
    readonly property bool pluggedSaver: Sys.charging && Sys.profile === "power-saver"
    onLowBatteryChanged: check()
    onPluggedSaverChanged: check()
    Connections { target: Sys; function onProfileChanged() { root.check(); } }

    function check() {
        if (!ready) return;
        if (lowBattery && Sys.profile !== "power-saver")
            offer({ id: "saver", icon: "battery_alert", title: "Battery " + Math.round(Sys.battery * 100) + "%",
                    sub: "Switch to power saver?", action: "Save power", run: () => Sys.setProfile("power-saver") });
        else withdraw("saver");
        if (Sys.battery > 0.3 || Sys.charging) rearm("saver");

        if (pluggedSaver && !Charger.saving)
            offer({ id: "balanced", icon: "power", title: "Plugged in",
                    sub: "Back to Balanced?", action: "Balanced", run: () => Sys.setProfile("balanced") });
        else { withdraw("balanced"); if (!Sys.charging) rearm("balanced"); }
    }

    // headphones: right after the island's "Connected" flash
    Connections {
        target: Sys
        function onDeviceConnected(name, icon, battery) {
            if (!/head|audio|ear|bud|pod/i.test(icon + " " + name)) return;
            root.rearm("resume");
            if (Media.has && !Media.playing)
                resumeLater.start();
        }
    }
    Timer {
        id: resumeLater; interval: 2800
        onTriggered: if (Media.has && !Media.playing)
            root.offer({ id: "resume", icon: "headphones", title: "Headphones connected",
                         sub: "Resume “" + Media.title + "”?", action: "Play", run: () => Media.toggle() })
    }
    Connections { target: Media; function onPlayingChanged() { if (Media.playing) root.withdraw("resume"); } }

    // late evening: night light (asked once a night, from 22:00 until 4:00)
    property string nightAsked: ""
    Timer {
        running: root.ready; repeat: true; interval: 60000; triggeredOnStart: true
        onTriggered: {
            const d = new Date(), h = d.getHours();
            const night = h >= 22 || h < 4;
            const key = Qt.formatDate(new Date(d.getTime() - 4 * 3600000), "yyyy-MM-dd");   // one key per night
            if (night && !Sys.night && root.nightAsked !== key && !Theme.test) {
                root.nightAsked = key;
                root.offer({ id: "night", icon: "nightlight", title: "It's late",
                             sub: "Turn on Night light? Easier on the eyes", action: "Turn on", run: () => { if (!Sys.night) Sys.toggleNight(); } });
            }
            if (Sys.night) root.withdraw("night");
        }
    }

    IpcHandler {   // for testing: qs -c daimler ipc call suggest offer "title" "sub"
        target: "suggest"
        function offer(title: string, sub: string): void {
            root.rearm("test");
            root.offer({ id: "test", icon: "lightbulb", title: title, sub: sub, action: "OK", run: () => {} });
        }
        function dismiss(): void { root.next(); }
    }
}
