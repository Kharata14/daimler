pragma Singleton
import QtQuick
import Quickshell
import qs

// Eye breaks (Settings › Island): after a stretch of using the laptop without a pause, the island
// suggests looking away for 20 seconds. Stepping away for 5 minutes (idle or locked) starts the
// count again. Quiet during games, fullscreen video, calls, screen sharing and Do not disturb.
Singleton {
    id: root
    property int busyMin: 0              // minutes used since the last real pause
    property int idleMin: 0
    property int snoozedUntil: 0         // busyMin to wait for after "Later"
    signal due()
    readonly property bool quiet: GameMode.active || Privacy.mic || Privacy.cam || Privacy.sharing || Ui.dnd
                                  || Hypr.clients.some(c => c.fullscreen && c.workspace?.id === Hypr.activeWs)

    Timer {
        running: Ui.loaded && Ui.opt("breaks") && !Theme.test
        repeat: true; interval: 60000
        onTriggered: {
            if (Ui.locked || Ui.still) { root.idleMin++; if (root.idleMin >= 5) { root.busyMin = 0; root.snoozedUntil = 0; } return; }
            root.idleMin = 0; root.busyMin++;
            const every = Ui.opt("breakEvery");
            if (root.busyMin >= Math.max(every, root.snoozedUntil) && !root.quiet) { root.due(); root.busyMin = 0; root.snoozedUntil = 0; }
        }
    }
    function later() { root.snoozedUntil = 10; root.busyMin = 0; }   // ask again in 10 minutes
}
