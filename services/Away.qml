pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Services.UPower
import qs

// Two quiet things that only care whether you're here:
//  - "remind me when I'm back" (Atlas saves those to ~/.local/state/atlas/back-reminders.json):
//    shown on the island when you come back after 5+ minutes away or unlock;
//  - which apps use the battery: every 5 minutes, scripts/drain.py adds up processor time per app
//    while unplugged (Settings › Battery shows today's list).
Singleton {
    id: root
    signal back(var items)
    signal morning()                 // the first time you're at the laptop each day
    function morningCheck() {
        const d = new Date();
        const today = Qt.formatDate(d, "yyyy-MM-dd");
        if (d.getHours() < 5 || mFile.text().trim() === today || Ui.locked) return;
        mFile.setText(today);
        root.morning();
    }
    FileView { id: mFile; path: Quickshell.env("HOME") + "/.local/state/quickshell/daimler-morning" + (Theme.test ? "-test" : ""); blockLoading: true; printErrors: false }
    Timer { running: true; interval: 6000; onTriggered: root.morningCheck() }   // just logged in
    property bool wasAway: false
    readonly property bool idle: idle5.isIdle
    IdleMonitor { id: idle5; timeout: 300; respectInhibitors: false
                  onIsIdleChanged: if (isIdle) root.wasAway = true; else if (root.wasAway) root.check() }
    Connections { target: Ui; function onLockedChanged() { if (Ui.locked) root.wasAway = true; else if (root.wasAway) root.check(); } }
    function check() {
        root.wasAway = false;
        morningT.restart();
        file.reload();
        let l = [];
        try { l = JSON.parse(file.text()) || []; } catch (e) {}
        if (!l.length) return;
        file.setText("[]");
        root.back(l);
    }
    Timer { id: morningT; interval: 1500; onTriggered: root.morningCheck() }
    FileView { id: file; path: Quickshell.env("HOME") + "/.local/state/atlas/back-reminders.json"; blockLoading: true; printErrors: false }

    Timer {
        running: !Theme.test; repeat: true; interval: 300000; triggeredOnStart: true
        onTriggered: Quickshell.execDetached(["python3", "-I", Quickshell.shellDir + "/scripts/drain.py", "sample", UPower.onBattery ? "1" : "0"])
    }
    IpcHandler { target: "away"; function test(): void { root.check(); } function morning(): void { root.morning(); } }
}
