pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// One countdown timer, shown on the island. It works from the wall clock (endsAt), so it stays
// right across a suspend, and it's saved to disk, so a shell restart doesn't lose it.
//   qs -c daimler ipc call timer start 10m "Tea"      (also 90s, 1h30m, 1:30, or a bare number = minutes)
//   qs -c daimler ipc call timer toggle | add 60 | cancel | stop
Singleton {
    id: root
    property real endsAt: 0          // ms since epoch while running
    property real left: 0            // ms left while paused
    property real total: 0           // ms, for the progress ring
    property string label: ""
    property bool ringing: false     // finished, waiting to be dismissed
    readonly property bool active: total > 0
    readonly property bool paused: active && endsAt === 0
    // ticks only while there's something to count, and only once a second
    property real now: Date.now()
    readonly property real remaining: !active ? 0 : paused ? left : Math.max(0, endsAt - now)
    readonly property real progress: active ? Math.min(1, Math.max(0, 1 - remaining / total)) : 0

    function fmt(ms) {
        const s = Math.ceil(ms / 1000), h = Math.floor(s / 3600), m = Math.floor(s % 3600 / 60), x = s % 60;
        return (h ? h + ":" + String(m).padStart(2, "0") : m) + ":" + String(x).padStart(2, "0");
    }
    // "10m", "90s", "1h30m", "1:30", "2.5" (minutes) -> ms, or 0
    function parse(spec) {
        spec = String(spec ?? "").trim().toLowerCase().replace(/\s+/g, "");
        if (!spec) return 0;
        let m = spec.match(/^(\d+):(\d{1,2})(?::(\d{1,2}))?$/);
        if (m) return (m[3] !== undefined ? (+m[1] * 3600 + +m[2] * 60 + +m[3]) : (+m[1] * 60 + +m[2])) * 1000;
        if (/^\d+(\.\d+)?$/.test(spec)) return Math.round(parseFloat(spec) * 60000);
        let ms = 0, any = false;
        const re = /(\d+(?:\.\d+)?)(hours?|hrs|hr|h|minutes?|mins|min|m|seconds?|secs|sec|s)/g;
        let rest = spec;
        while ((m = re.exec(spec)) !== null) {
            any = true;
            const v = parseFloat(m[1]), u = m[2][0];
            ms += v * (u === "h" ? 3600000 : u === "m" ? 60000 : 1000);
            rest = rest.replace(m[0], "");
        }
        return any && rest === "" ? Math.round(ms) : 0;
    }

    function start(ms, name) {
        if (!(ms >= 1000)) return false;
        ms = Math.min(ms, 24 * 3600000);
        stopRing();
        root.now = Date.now();
        root.total = ms; root.left = 0; root.endsAt = root.now + ms; root.label = name ?? "";
        save();
        return true;
    }
    function pause() { if (!active || paused) return; root.left = Math.max(0, endsAt - Date.now()); root.endsAt = 0; save(); }
    function resume() { if (!paused) return; root.now = Date.now(); root.endsAt = root.now + left; root.left = 0; save(); }
    function toggle() { if (ringing) stopRing(); else if (paused) resume(); else pause(); }
    function add(ms) {
        if (!active) { start(ms, ""); return; }
        root.total += ms;
        if (paused) root.left += ms; else root.endsAt += ms;
        save();
    }
    function cancel() { stopRing(); root.total = 0; root.endsAt = 0; root.left = 0; root.label = ""; save(); }
    function stopRing() { if (!ringing) return; root.ringing = false; chime.running = false; ringFor.stop(); }

    // focus sessions, in rounds: focus (notifications wait) → 5 min break (they come through) →
    // focus… every 4th break is 15 min. The dots on the island are the rounds done in this set of 4.
    property bool focus: false
    property bool focusDnd: false       // what Do not disturb was before, to put it back
    property string phase: ""           // focus | break
    property int round: 0               // focus rounds finished
    property int focusMin: 25
    function dots() { const d = round % 4; return "●".repeat(d) + "○".repeat(4 - d); }
    function focusStart(min) {
        if (focus) cancel();
        root.focusMin = Math.max(1, min || 25);
        root.round = 0; root.phase = "focus";
        root.focusDnd = Ui.dnd;
        if (!start(focusMin * 60000, "Focus " + dots())) return false;
        root.focus = true; Ui.dnd = true;
        save();
        return true;
    }
    onActiveChanged: if (!active && focus) { focus = false; phase = ""; Ui.dnd = focusDnd; save(); }
    function nextPhase() {
        Quickshell.execDetached(["pw-play", "/usr/share/sounds/freedesktop/stereo/complete.oga"]);
        if (phase === "focus") {
            root.round++;
            root.phase = "break"; Ui.dnd = focusDnd;
            const long = round % 4 === 0;
            start((long ? 15 : 5) * 60000, (long ? "Long break " : "Break ") + "●●●●".slice(0, round % 4 || 4) + "○○○○".slice(0, 4 - (round % 4 || 4)));
            root.focus = true;
            root.phased("break", long ? 15 : 5);
        } else {
            root.phase = "focus"; Ui.dnd = true;
            start(focusMin * 60000, "Focus " + dots());
            root.focus = true;
            root.phased("focus", focusMin);
        }
        save();
    }
    signal phased(string phase, int minutes)
    function finish() {
        if (focus) { nextPhase(); return; }
        const name = root.label;
        root.total = 0; root.endsAt = 0; root.left = 0;
        save();
        root.ringing = true;
        root.label = name;
        chime.running = true;
        ringFor.restart();
        if (!Quickshell.env("DAIMLER_TEST")) Quickshell.execDetached(["notify-send", "-a", "Clock", "-i", "alarm-symbolic", "-u", "normal",
                                 name ? "Timer done · " + name : "Timer done", "Tap the island to stop it."]);
    }

    Timer {
        id: tick
        running: root.active && !root.paused
        repeat: true
        // land each tick just after the second flips, so the display never skips a number
        interval: Math.max(50, ((root.endsAt - Date.now()) % 1000) + 20)
        triggeredOnStart: true
        onTriggered: {
            root.now = Date.now();
            if (root.endsAt - root.now <= 0) root.finish();
            else interval = Math.max(50, ((root.endsAt - root.now) % 1000) + 20);
        }
    }
    // the alarm repeats for up to 30 s unless it's dismissed
    Timer { id: ringFor; interval: 30000; onTriggered: root.stopRing() }
    Timer {
        id: chime
        repeat: true; interval: 2600; triggeredOnStart: true
        onTriggered: Quickshell.execDetached(["pw-play", "/usr/share/sounds/freedesktop/stereo/alarm-clock-elapsed.oga"])
    }

    function save() {
        file.setText(JSON.stringify({ endsAt: root.endsAt, left: root.left, total: root.total, label: root.label,
                                      focus: root.focus, phase: root.phase, round: root.round, focusMin: root.focusMin, focusDnd: root.focusDnd }));
    }
    FileView {
        id: file
        path: Quickshell.env("HOME") + "/.local/state/quickshell/daimler-timer" + (Quickshell.env("DAIMLER_TEST") ? "-test" : "") + ".json"
        onLoaded: {
            try {
                const s = JSON.parse(text());
                if (!(s.total > 0)) return;
                root.label = s.label ?? ""; root.left = s.left ?? 0; root.endsAt = s.endsAt ?? 0; root.total = s.total;
                root.focus = !!s.focus; root.phase = s.phase ?? ""; root.round = s.round ?? 0; root.focusMin = s.focusMin ?? 25; root.focusDnd = !!s.focusDnd;
                root.now = Date.now();
                // it ran out while the shell wasn't there: say so, briefly
                if (root.endsAt > 0 && root.endsAt <= root.now) root.finish();
            } catch (e) {}
        }
    }

    IpcHandler {
        target: "timer"
        function start(spec: string, name: string): string {
            const ms = root.parse(spec);
            if (!root.start(ms, name)) return "can't read '" + spec + "' (try 10m, 90s, 1h30m, 1:30)";
            return "started " + root.fmt(ms);
        }
        function toggle(): void { root.toggle(); }
        function focus(minutes: string): string { return root.focusStart(parseInt(minutes) || 25) ? "focus " + (parseInt(minutes) || 25) + " min" : "no"; }
        function pause(): void { root.pause(); }
        function resume(): void { root.resume(); }
        function add(seconds: int): void { root.add(seconds * 1000); }
        function cancel(): void { root.cancel(); }
        function stop(): void { root.stopRing(); }
        function status(): string {
            return JSON.stringify({ active: root.active, paused: root.paused, ringing: root.ringing,
                                    remaining: Math.round(root.remaining / 1000), total: Math.round(root.total / 1000), label: root.label });
        }
    }
}
