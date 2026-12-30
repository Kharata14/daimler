pragma Singleton
import QtQuick
import QtQml
import Quickshell
import Quickshell.Io
import Quickshell.Bluetooth
import Quickshell.Hyprland
import Quickshell.Services.UPower

// Wi-Fi, Bluetooth, battery, power profile, night light, airplane mode.
Singleton {
    id: root
    property bool wifi: true
    property string ssid: ""
    readonly property bool bt: Bluetooth.defaultAdapter?.enabled ?? false
    readonly property bool hasBattery: UPower.displayDevice?.isLaptopBattery ?? false
    readonly property real battery: UPower.displayDevice?.percentage ?? 1
    readonly property bool plugged: !UPower.onBattery        // the charger is connected (also when the battery is full)
    readonly property bool charging: UPower.displayDevice?.state === UPowerDeviceState.Charging
    property string profile: "balanced"
    property bool night: false
    property bool airplane: false

    function toggleWifi() { run(["nmcli", "radio", "wifi", root.wifi ? "off" : "on"]); root.wifi = !root.wifi; }
    function toggleBt() { if (Bluetooth.defaultAdapter) Bluetooth.defaultAdapter.enabled = !root.bt; }
    function setProfile(p) { run(["powerprofilesctl", "set", p]); root.profile = p; }
    function toggleNight() { root.night = !root.night; }
    function toggleAirplane() {
        root.airplane = !root.airplane;
        run(["rfkill", root.airplane ? "block" : "unblock", "all"]);
        root.wifi = !root.airplane;
    }

    // keep awake: no dimming, locking or sleeping while it's on (hypridle honours this)
    property bool awake: false
    // (setpriv --pdeathsig: it ends with Daimler, so a restart can't leave the laptop unable to sleep)
    Process { running: root.awake; command: ["setpriv", "--pdeathsig", "KILL", "systemd-inhibit", "--what=idle:sleep", "--who=Daimler", "--why=Keep awake is on",
                                            "setpriv", "--pdeathsig", "KILL", "sleep", "infinity"] }
    // staying awake while a copy, download or install runs (Settings › Power): only the idle dimming,
    // locking and sleeping wait; closing the lid still sleeps. Not on a nearly empty battery.
    readonly property bool busyAwake: Ui.opt("awakeBusy") && Activities.busy && !root.awake && !(UPower.onBattery && root.battery < 0.1)
    Process { running: root.busyAwake; command: ["setpriv", "--pdeathsig", "KILL", "systemd-inhibit", "--what=idle", "--who=Daimler", "--why=Waiting for a copy or download to finish",
                                                "setpriv", "--pdeathsig", "KILL", "sleep", "infinity"] }

    // screen recording: start a region recording (scripts/record.sh), or stop the running one
    function toggleRecording() {
        if (root.recording) stopRecording();
        else Quickshell.execDetached([Quickshell.shellDir + "/scripts/record.sh"]);
    }
    function screenshot() { Quickshell.execDetached(["bash", "-c", "touch \"${XDG_RUNTIME_DIR:-/tmp}/daimler-shot\"; sleep 0.35; pidof slurp || hyprshot --freeze --clipboard-only --mode region --silent"]); }
    readonly property string home: Quickshell.env("HOME")
    function run(cmd) { Quickshell.execDetached(cmd); poll.restart(); }
    function refresh() { poll.restart(); }
    signal netEvent()                    // NetworkManager said something changed (Vpn follows it)

    // night light: hyprsunset runs while it's on
    Process { running: root.night; command: ["setpriv", "--pdeathsig", "TERM", "hyprsunset", "-t", "4300"] }

    Process {
        id: netProc
        command: ["sh", "-c", "echo W=$(nmcli -t -f WIFI g); echo S=$(nmcli -t -f active,ssid dev wifi | grep '^yes' | head -1 | cut -d: -f2-); echo P=$(powerprofilesctl get); echo A=$(rfkill list | grep -c 'Soft blocked: no'); echo R=$(rfkill list | grep -c 'Soft blocked')"]
        stdout: StdioCollector {
            onStreamFinished: {
                const v = {};
                for (const line of text.split("\n")) { const i = line.indexOf("="); if (i > 0) v[line.slice(0, i)] = line.slice(i + 1).trim(); }
                root.wifi = v.W === "enabled";
                root.ssid = root.wifi ? (v.S || "") : "";
                if (v.P) root.profile = v.P;
                root.airplane = v.R !== undefined && v.R !== "0" && v.A === "0";   // there are radios, and every one is soft-blocked
            }
        }
    }
    Timer { id: poll; interval: 400; onTriggered: netProc.running = true }
    // NetworkManager says when something changes (nmcli monitor), so there's no need to ask every
    // few seconds. The watchers stop with the shell (parent-death signal).
    Process {
        id: netWatch
        running: true
        command: ["setpriv", "--pdeathsig", "KILL", "nmcli", "monitor"]
        stdout: SplitParser { onRead: { poll.restart(); root.netEvent(); } }
        onExited: netWatchRetry.restart()
    }
    Timer { id: netWatchRetry; interval: 10000; onTriggered: netWatch.running = true }
    // the power mode and the radios (airplane mode) also say when they change, so the slow poll is only a safety net
    Connections { target: PowerProfiles; function onProfileChanged() { poll.restart(); } }
    Process {
        id: radioWatch
        running: true
        command: ["setpriv", "--pdeathsig", "KILL", "rfkill", "event"]
        stdout: SplitParser { onRead: poll.restart() }
        onExited: radioWatchRetry.restart()
    }
    Timer { id: radioWatchRetry; interval: 30000; onTriggered: radioWatch.running = true }
    Timer { running: true; repeat: true; interval: 300000; triggeredOnStart: true; onTriggered: netProc.running = true }

    // ---------------------------------------------------------------- things the island announces
    // (only after the first seconds, so nothing pops up just because the shell started)
    property bool ready: false
    Timer { running: true; interval: 3000; onTriggered: root.ready = true }

    // keyboard layout: Hyprland reports "keyboard,Layout name" when it changes
    property string layout: ""
    signal layoutSwitched(string name)
    // your layouts and the shortcut that switches them (scripts/keyboard.py), for Settings and the island
    property var keyboard: ({ layouts: [], switch: "", grp: "" })
    // Settings › Keyboard › Languages: add, remove, put first, the keys that switch (scripts/keyboard.py set)
    property string keyboardMsg: ""
    readonly property bool keyboardBusy: kbSet.running
    function setLanguages(list, grp) {     // [[code, variant]], "" = the keys as they are
        if (kbSet.running) return;
        root.keyboardMsg = ""; kbSet.req = JSON.stringify({ layouts: list, grp: grp || "" }); kbSet.running = true;
    }
    Process { id: kbSet
        property string req: ""
        stdinEnabled: true
        command: ["python3", "-I", Quickshell.shellDir + "/scripts/keyboard.py", "set"]
        onStarted: { Recall.kbAt = Date.now() + 2000; write(req); stdinEnabled = false; }      // the island stays quiet meanwhile
        onExited: { stdinEnabled = true; Recall.kbAt = Date.now(); }
        stdout: StdioCollector { onStreamFinished: {
            let r; try { r = JSON.parse(text); } catch (e) { root.keyboardMsg = "It didn't work"; return; }
            root.keyboardMsg = r.error || "";
            root.keyboard = r; if (r.active) root.layout = r.active;
            if (!r.map) return;
            const l = {};                  // "language per app" remembers places in the list: move them along
            for (const k in Ui.appLayouts) { const to = r.map[String(Ui.appLayouts[k])]; if (to !== undefined) l[k] = to; }
            Ui.appLayouts = l; Ui.save(); Recall.curIdx = -1;
        } } }
    function layoutInfo(name) { return root.keyboard.layouts.find(l => l.name === name) || null; }
    Process { id: kbInfo; running: true; command: ["python3", "-I", Quickshell.shellDir + "/scripts/keyboard.py"]
              stdout: StdioCollector { onStreamFinished: { try { root.keyboard = JSON.parse(text); if (!root.layout) root.layout = root.keyboard.active || ""; } catch (e) {} } } }
    Connections {
        target: Hyprland
        function onRawEvent(ev) {
            if (ev.name !== "activelayout") return;
            const name = ev.data.slice(ev.data.lastIndexOf(",") + 1).trim();
            if (!name || name === "error" || name === root.layout) return;      // "error": a typing tool's own keyboard, not yours
            root.layout = name;
            if (!root.layoutInfo(name) && !kbInfo.running) kbInfo.running = true;   // layouts changed: read them again
            if (root.ready) root.layoutSwitched(name);
        }
    }

    // charger plugged in / out
    signal chargingSwitched(bool on)
    onChargingChanged: if (ready) { if (charging) { stopped.stop(); chargingSwitched(true); } else stopped.restart(); }
    Timer { id: stopped; interval: 300; onTriggered: if (!root.charging) root.chargingSwitched(false) }     // unplugged, or full? `plugged` knows a moment later

    // Bluetooth device connected (headphones etc.), with its battery when it reports one
    signal deviceConnected(string name, string icon, real battery)
    Instantiator {
        model: Bluetooth.devices
        delegate: QtObject {
            required property var modelData
            readonly property bool on: modelData.connected
            onOnChanged: if (on && root.ready) root.deviceConnected(modelData.name || modelData.deviceName || "Device", modelData.icon || "", modelData.batteryAvailable ? modelData.battery : -1)
        }
    }

    // screen recording (scripts/record.sh runs wf-recorder): a live timer on the island
    property bool recording: false
    property real recSince: 0
    onRecordingChanged: if (recording) recSince = Date.now()
    function stopRecording() { Quickshell.execDetached(["pkill", "-INT", "wf-recorder"]); }
    // one small watcher instead of starting pgrep from the shell every 1.5 s; it only speaks
    // when recording starts or stops, and quits by itself if the shell is gone
    // Hyprland says when any screen capture starts or stops (a recording, a screenshot, screen sharing);
    // only then is it checked whether that's wf-recorder: no polling while nothing happens
    property bool _capturing: false
    property int _recChecks: 0
    Process {
        id: recCheck
        command: ["pgrep", "-x", "wf-recorder"]
        onExited: (code) => {
            root.recording = code === 0;
            // capture over but wf-recorder still finishing the file: look again for a little while
            if (code === 0 && !root._capturing && root._recChecks++ < 30) { recSoon.interval = 1000; recSoon.restart(); }
        }
    }
    Timer { id: recSoon; interval: 400; onTriggered: { if (recCheck.running) restart(); else recCheck.running = true; } }
    Connections {
        target: Hyprland
        function onRawEvent(ev) {
            if (ev.name !== "screencast") return;
            root._capturing = String(ev.data).startsWith("1"); root._recChecks = 0;
            recSoon.interval = 400; recSoon.restart();
        }
    }
    Component.onCompleted: recCheck.running = true
}
