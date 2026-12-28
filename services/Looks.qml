pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs

// Looks (Settings › Style): everything about how the desktop looks (wallpaper, light or dark, accent,
// colour style, island, panels, corners, font, windows) saved under a name, put on in one click,
// shared as a .daimler-look file. A day look and a night look can take turns by themselves.
// scripts/theme.py does the work; kept in ~/.config/daimler/looks.json.
Singleton {
    id: root
    readonly property string py: Quickshell.shellDir + "/scripts/theme.py"
    property var list: []
    property var auto: ({ on: false, day: "", night: "", dayAt: 7, nightAt: 19 })
    property string msg: ""
    signal used(string name)
    signal added(string name)

    function refresh() { if (!listP.running) listP.running = true; }
    function run(args, then) { const p = actP.createObject(root, { command: ["python3", "-I", root.py, ...args] }); p.then = then || null; p.running = true; }
    function save(name) { root.run(["look-save", name || "My look"]); }
    function update(id) { root.run(["look-save", "", id]); }
    function use(id) { root.run(["look-use", id], (r) => { if (r.ok) root.used(r.look || ""); }); }
    function rename(id, name) { if (name.trim()) root.run(["look-rename", id, name.trim()]); }
    function remove(id) { root.run(["look-remove", id]); }
    function share(id) { root.run(["look-export", id]); }
    function importFile() { root.run(["look-import"], (r) => { if (r.ok) root.added(r.name || ""); }); }
    function setAuto(on, day, night, dayAt, nightAt) {
        root.run(["look-auto", on ? "on" : "off", day || "", night || "", String(dayAt ?? ""), String(nightAt ?? "")], (r) => { if (r.auto) root.auto = r.auto; root.autoCheck(true); });
    }
    // ready-made looks (they keep your wallpaper) and the icon packs you have
    property var starters: []
    property var packs: ({ packs: [], now: "", papirus: false })
    function useStarter(id) { root.run(["starter-use", id], (r) => { if (r.ok) root.used(r.look || ""); }); }
    property bool packRestart: false     // a new icon pack: Daimler's own icons need a restart
    // restart Daimler on purpose (daimler-watchdog knows; the same way an update does)
    function restartDesktop() {
        Quickshell.execDetached(["setsid", "sh", "-c", 'touch "${XDG_RUNTIME_DIR:-/tmp}/daimler-watchdog.deploy"; pkill -f "qs -c daimler$"; sleep 4; '
                                 + 'pgrep -f "qs -c daimler$" >/dev/null || { cd "$HOME" && exec setsid qs -c daimler; }']);
    }
    function refreshPacks() { if (!packP.running) packP.running = true; }
    Process { running: true; command: ["python3", "-I", root.py, "starters"]
              stdout: StdioCollector { onStreamFinished: { try { root.starters = JSON.parse(text); } catch (e) {} } } }
    Process { id: packP; running: true; command: ["python3", "-I", root.py, "icon-packs"]
              stdout: StdioCollector { onStreamFinished: { try { root.packs = JSON.parse(text); } catch (e) {} } } }
    function name(id) { return (root.list.find(l => l.id === id) || {}).name || ""; }
    // "Dark · Vivid · square corners": what a look is, in a few words
    function describe(l) {
        const st = { auto: "", soft: "Soft", vivid: "Vivid", playful: "Playful", muted: "Muted", grey: "Grey" }[l.style || "auto"];
        return [l.mode === "light" ? "Light" : "Dark", st, /^#/.test(l.accent || "") ? "own colour" : "",
                l.corners && l.corners !== "round" ? l.corners + " corners" : "", l.font ? l.font : "",
                l.island === "tinted" ? "tinted island" : ""].filter(x => x).join(" · ");
    }

    Connections { target: Ui; function onSettingsChanged() { if (Ui.settings) root.refresh(); } }
    Process { id: listP; running: true; command: ["python3", "-I", root.py, "looks"]
        stdout: StdioCollector { onStreamFinished: { try { const d = JSON.parse(text); root.list = d.looks || []; root.auto = Object.assign({ on: false, day: "", night: "", dayAt: 7, nightAt: 19 }, d.auto || {}); } catch (e) {} } } }
    Component {
        id: actP
        Process {
            id: ap
            property var then: null
            stdout: StdioCollector { onStreamFinished: { try { const r = JSON.parse(text); root.msg = r.ok || r.error === "cancelled" ? "" : (r.error || ""); if (ap.then) ap.then(r); } catch (e) {} } }
            onExited: { root.refresh(); ap.destroy(); }
        }
    }

    // ---- day and night: at the hour you chose, the other look goes on (once; a look you put on
    // yourself in between stays until the next turn)
    function period() {
        const h = new Date().getHours(), a = root.auto;
        const night = a.dayAt < a.nightAt ? (h >= a.nightAt || h < a.dayAt) : (h >= a.nightAt && h < a.dayAt);
        return night ? "night" : "day";
    }
    function autoCheck(force) {
        const a = root.auto;
        if (!a.on || Theme.test) return;
        const p = root.period(), id = a[p];
        if (!id || !root.list.some(l => l.id === id)) return;
        const d = new Date(); if (p === "night" && d.getHours() < a.dayAt) d.setDate(d.getDate() - 1);
        const key = Qt.formatDate(d, "yyyy-MM-dd") + "-" + p + "-" + id;
        stamp.reload();
        if (!force && stamp.text().trim() === key) return;
        stamp.setText(key);
        root.use(id);
    }
    FileView { id: stamp; path: Quickshell.env("HOME") + "/.local/state/quickshell/daimler-look-auto"; blockLoading: true; printErrors: false }
    Timer { running: root.auto.on; repeat: true; interval: 60000; triggeredOnStart: true; onTriggered: root.autoCheck(false) }
}
