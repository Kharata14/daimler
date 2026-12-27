pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.UPower
import qs

// Small things Daimler does by itself, each with a switch in Settings:
//  - 60 Hz on battery: the laptop screen at its lowest refresh rate while unplugged (not during a game),
//    back when plugged in (scripts/refresh.py; Settings › Battery & power)
//  - Do not disturb while the screen is shared; the notifications that came in wait in Control Center
//    (Settings › Notifications)
//  - copied passwords clear themselves after a while (scripts/clipguard.sh; Settings › Privacy & security)
Singleton {
    id: root
    // ------------------------------------------------------------- refresh rate
    readonly property bool lowHz: Ui.loaded && !Theme.test && Ui.opt("lowHzOnBattery") && UPower.onBattery && !GameMode.active
    onLowHzChanged: hz.go(lowHz ? "low" : "restore")
    Process {
        id: hz
        property string want: ""
        function go(w) { hz.want = w; if (!hz.running) { hz.command = ["python3", "-I", Quickshell.shellDir + "/scripts/refresh.py", w]; hz.running = true; } }
        onExited: if ((root.lowHz ? "low" : "restore") !== hz.want) hz.go(root.lowHz ? "low" : "restore")   // changed meanwhile
    }
    // once after start too: Daimler may have restarted while the screen was slowed (restore does nothing otherwise)
    Timer { running: Ui.loaded && !Theme.test; interval: 4000; onTriggered: hz.go(root.lowHz ? "low" : "restore") }

    // ------------------------------------------------------------- do not disturb while sharing
    property bool shareDnd: false        // Daimler turned it on for the sharing (and turns it off after)
    readonly property bool sharingNow: Ui.loaded && Ui.opt("shareDnd") && Privacy.sharing
    signal shareQuiet(bool on)
    onSharingNowChanged: {
        if (sharingNow && !Ui.dnd) { root.shareDnd = true; Ui.setFocus("dnd"); root.shareQuiet(true); }
        else if (!sharingNow && root.shareDnd) { root.shareDnd = false; if (Ui.focus === "dnd") Ui.setFocus(""); root.shareQuiet(false); }
    }

    // ------------------------------------------------------------- copied passwords
    signal passwordCleared()
    Process {
        running: Ui.loaded && !Theme.test && Ui.opt("clearPasswords")
        command: ["wl-paste", "--watch", "sh", Quickshell.shellDir + "/scripts/clipguard.sh", String(Ui.opt("clearAfter"))]
        stdout: SplitParser { onRead: (l) => { if (l.trim() === "cleared") root.passwordCleared(); } }
    }
}
