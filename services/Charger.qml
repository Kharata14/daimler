pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.UPower
import qs

// Plugged in, but the battery still goes down: the charger is too small for what the laptop is doing
// (a phone's USB-C charger, or a game on a weak one). Said once per time plugged in, after the battery
// fell 3% within an hour. A laptop set to stop charging at 80% going down to it isn't that.
// Settings › Battery & power.
Singleton {
    id: root
    readonly property bool on: Ui.loaded && Ui.opt("chargerWarn") !== false
    readonly property var d: UPower.displayDevice
    readonly property bool plugged: fake ? fake.plugged : Sys.hasBattery && !UPower.onBattery
    readonly property int pct: fake ? fake.pct : Math.round(Sys.battery * 100)
    property var fake: null                // tests: { plugged, pct }
    property bool weak: false              // for the hover card
    property bool saving: false            // you chose power saver because of it: don't offer Balanced back
    property bool told: false
    property var seen: []                  // [[time, percent]], the last hour

    onPluggedChanged: { root.seen = plugged ? [[Date.now(), pct]] : []; root.weak = false; root.told = false; root.saving = false; Suggest.withdraw("charger"); }
    onPctChanged: look()
    function look() {
        if (!root.plugged || pct <= 0) return;
        const now = Date.now(), last = root.seen[root.seen.length - 1];
        if (!last || last[1] - pct > 2 || pct > last[1]) {       // it was asleep in between, or it's charging: start again
            root.seen = [[now, pct]]; if (last && pct > last[1]) { root.weak = false; Suggest.withdraw("charger"); } return;
        }
        root.seen = [...root.seen, [now, pct]].filter(s => now - s[0] < 3600000);
        if (Math.max(...root.seen.map(s => s[1])) - pct >= 3 && !root.weak && !limP.running) limP.running = true;
    }
    Process { id: limP                     // the laptop's own charge limit, when it has one
        command: ["sh", "-c", "cat /sys/class/power_supply/BAT*/charge_control_end_threshold /sys/class/power_supply/BAT*/charge_behaviour 2>/dev/null; true"]
        stdout: StdioCollector { onStreamFinished: {
            if (!root.plugged || /\[force-discharge\]/.test(text) || text.split("\n").some(l => /^\d+$/.test(l) && Number(l) > 0 && Number(l) < root.pct)) return;
            root.weak = true;
            if (root.on && !root.told) { root.told = true; root.tell(); }
        } } }
    function tell() {
        const s = root.d?.timeToEmpty ?? 0, h = Math.floor(s / 3600), m = Math.round(s % 3600 / 60);
        const left = s > 600 ? ", about " + (h ? h + " h" : m + " min") + " left" : "";
        const o = { id: "charger", icon: "electrical_services", title: "Charger too weak", sub: "Plugged in, but down to " + root.pct + "%" + left, urgent: true };
        Suggest.rearm("charger");
        if (Sys.profile !== "power-saver") Suggest.offer(Object.assign(o, { action: "Save power", run: () => { root.saving = true; Sys.setProfile("power-saver"); } }));
        else Suggest.offer(Object.assign(o, { action: "OK", run: () => {} }));
    }
    IpcHandler { target: "charger"; enabled: Theme.test
        function set(plugged: bool, pct: int): void { root.fake = { plugged: plugged, pct: pct }; }
        function stopped(): void { Sys.chargingSwitched(false); }
        function age(minutes: int): void { root.seen = root.seen.map(s => [s[0] - minutes * 60000, s[1]]); }
        function state(): string { return JSON.stringify({ plugged: root.plugged, pct: root.pct, weak: root.weak, told: root.told, saving: root.saving, seen: root.seen.length }); }
    }
}
