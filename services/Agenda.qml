pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs

// Your calendars (Settings › Calendar): the next events, for the island. scripts/calendar.py reads them
// (Google, Outlook, iCloud: any iCal address), every 10 minutes. The island mentions an event
// 10 minutes before it and when it starts; a video call gets "click to join".
Singleton {
    id: root
    property var events: []
    property var cals: []
    property string error: ""                 // from the last "add"
    readonly property bool busy: addProc.running
    property real now: Date.now()
    signal soon(var e, int minutes)
    signal starting(var e)

    readonly property string py: Quickshell.shellDir + "/scripts/calendar.py"
    // the next timed event that hasn't ended (one going on counts), and minutes until it starts
    readonly property var next: events.find(e => !e.allDay && !e.free && e.end > now) ?? null
    readonly property int minutes: next && next.start > now ? Math.ceil((next.start - now) / 60000) : next ? 0 : -1
    // the next one still to start (for the island's countdown, also while another is going on)
    readonly property var upcoming: events.find(e => !e.allDay && !e.free && e.start > now) ?? null
    readonly property int upMinutes: upcoming ? Math.ceil((upcoming.start - now) / 60000) : -1
    readonly property var today: events.filter(e => new Date(e.start).toDateString() === new Date(now).toDateString()
                                                    || (e.allDay && e.start <= now && e.end > now))

    function refresh(force) { if (!evProc.running) { evProc.command = ["python3", "-I", root.py, "events"].concat(force ? ["--refresh"] : []); evProc.running = true; } }
    function list() { if (!lsProc.running) lsProc.running = true; }
    function add(url) {
        if (addProc.running || !String(url).trim()) return;
        root.error = ""; root.pending = String(url).trim();
        addProc.running = true;
    }
    property string pending: ""
    function remove(id) { Quickshell.execDetached(["python3", "-I", root.py, "remove", id]); root.cals = root.cals.filter(c => c.id !== id); rmDone.restart(); }
    function join(e) { if (e?.join) Qt.openUrlExternally(e.join); }
    function when(e) {   // "14:00–15:00", "tomorrow 9:30", "all day"
        if (e.allDay) return "All day";
        const s = new Date(e.start), d = new Date(root.now);
        const tm = Qt.formatTime(s, Ui.timeFmt) + "–" + Qt.formatTime(new Date(e.end), Ui.timeFmt);
        const days = Math.round((new Date(s.toDateString()) - new Date(d.toDateString())) / 86400000);
        return days === 0 ? tm : days === 1 ? "Tomorrow " + tm : Qt.formatDate(s, "ddd d MMM") + " " + tm;
    }

    Process { id: evProc; stdout: StdioCollector { onStreamFinished: { try { root.events = JSON.parse(text); } catch (e) {} root.list(); } } }
    Process { id: lsProc; command: ["python3", "-I", root.py, "list"]
              stdout: StdioCollector { onStreamFinished: { try { root.cals = JSON.parse(text); } catch (e) {} } } }
    Process {
        id: addProc
        command: ["python3", "-I", root.py, "add"]
        stdinEnabled: true
        onStarted: { write(root.pending + "\n"); root.pending = ""; }   // through stdin: the address is private
        stdout: StdioCollector { onStreamFinished: {
            try { const r = JSON.parse(text); root.error = r.ok ? "" : r.error; } catch (e) { root.error = "That didn't work"; }
            root.refresh(false);
        } }
    }
    Timer { id: rmDone; interval: 600; onTriggered: root.refresh(false) }
    Timer { running: true; interval: 10 * 60 * 1000; repeat: true; triggeredOnStart: true; onTriggered: root.refresh(false) }

    // the reminders: once each, 10 minutes before and at the start
    property var told: ({})
    // which alerts were shown, so a restart doesn't show them again (kept for a day)
    FileView { id: toldF; path: Quickshell.env("HOME") + "/.local/state/daimler/calendar-told.json"; printErrors: false
               onLoaded: { try { root.told = JSON.parse(text()); } catch (e) {} } }
    function remember(k) {
        root.told[k] = Date.now();
        const day = Date.now() - 86400000, keep = {};
        for (const x in root.told) if (root.told[x] > day) keep[x] = root.told[x];
        root.told = keep; toldF.setText(JSON.stringify(keep));
    }
    Timer {
        running: root.events.length > 0; interval: 20000; repeat: true   // not at once: the island needs a moment to know the screen
        onTriggered: {
            root.now = Date.now();
            if (!Ui.calIsland) return;
            for (const e of root.events) {
                if (e.allDay || e.free) continue;
                const key = e.start + "|" + e.title, left = e.start - root.now;
                if (left > 0 && left <= 10 * 60000 && !root.told[key + "|soon"]) {
                    root.remember(key + "|soon");
                    root.soon(e, Math.ceil(left / 60000));
                    return;                            // one at a time: the next waits for the next tick
                } else if (left <= 0 && left > -3 * 60000 && !root.told[key + "|now"]) {
                    root.remember(key + "|soon"); root.remember(key + "|now");
                    root.starting(e);
                    return;
                }
            }
        }
    }
}
