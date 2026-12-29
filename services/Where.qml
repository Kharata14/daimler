pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs

// "Where was I?": when you come back after a few hours (or the next day, also after a restart), one
// card on the island with what you had in front last: the project and its branch, the file, the web
// page's title. A button brings those windows back to the front. Only the latest is kept, on this
// computer, readable only by you; private browser windows are left out. Settings › Island.
Singleton {
    id: root
    readonly property bool on: Ui.loaded && Ui.opt("whereWas") !== false
    readonly property real gap: (Ui.opt("whereHours") ?? 3) * 3600000
    property var last: null            // { t, project: {name, root, branch, a}, file, page: {title, a}, app }
    property var shown: null           // the one on the card
    property var _proj: null           // the project you were in last: Dev.ctx only knows the window in front
    signal show()

    readonly property var browsers: /chrome|chromium|brave|firefox|librewolf|vivaldi|edge|zen|opera|epiphany|falkon|floorp|waterfox/i
    readonly property var hidden: /private browsing|\bprivate\b|incognito|inprivate|new tab|about:blank/i
    Connections { target: Dev; function onCtxChanged() {
        if (Dev.ctx.root) root._proj = { name: Dev.ctx.name, root: Dev.ctx.root, branch: Dev.ctx.branch || "", a: Dev.focused?.address ?? "" }; } }

    function fileIn(title) {
        for (const p of (title || "").split(/\s+[–—|·-]\s+|\s*[●•*]\s*/)) {
            const m = p.trim().match(/^(?:.*[\\/])?([\w@+.() -]*[\w)]\.[A-Za-z][A-Za-z0-9]{0,9})(?:\s*[\[(].*[\])])?$/);
            if (m && !/^(www\.|.*\.(com|org|net|io|dev)$)/i.test(m[1])) return m[1].trim();
        }
        return "";
    }
    function pageIn(title) { return (title || "").replace(/\s+[–—-]\s+(Google Chrome|Chromium|Brave|Mozilla Firefox|Firefox|LibreWolf|Vivaldi|Microsoft.*Edge|Zen Browser|Opera)\s*$/i, "").replace(/^\(\d+\)\s*/, "").trim(); }
    function capture(t) {
        const ws = Hypr.clients.filter(c => (c.workspace?.id ?? 0) > 0 && c.mapped !== false).sort((a, b) => a.focusHistoryID - b.focusHistoryID);
        if (!ws.length) return null;
        const cls = c => c.class || c.initialClass || "";
        const web = ws.find(c => root.browsers.test(cls(c))), code = ws.find(c => Dev.devApps.test(cls(c)) && root.fileIn(c.title));
        const s = { t: t, project: root._proj, file: code ? root.fileIn(code.title) : "", page: null, app: "" };
        if (s.project && !ws.some(c => c.address === s.project.a)) s.project = null;      // closed since: not what you were doing
        if (web && !root.hidden.test(web.title || "") && root.pageIn(web.title)) s.page = { title: root.pageIn(web.title).slice(0, 120), a: web.address };
        if (!s.project && !s.file && !s.page) s.app = Pins.entry(cls(ws[0]))?.name ?? "";
        return s.project || s.file || s.page || s.app ? s : null;
    }
    function keep(t) { if (!root.on || !root._loaded) return; const s = capture(t); if (s) { root.last = s; f.setText(JSON.stringify(s)); } }

    // away: idle for 5 minutes, or locked
    readonly property bool away: Ui.locked || Away.idle
    onAwayChanged: {
        if (away) { Hypr.refresh(); settle.t = Date.now() - (Ui.locked ? 0 : 300000); settle.restart(); }
        else { settle.stop(); root.back(); }
    }
    Timer { id: settle; property real t: 0; interval: 400; onTriggered: root.keep(t) }
    // and now and then while you're here, for a restart in between
    Timer { interval: 120000; repeat: true; running: root.on && !root.away && !Theme.test; onTriggered: { Hypr.refresh(); live.restart(); } }
    Timer { id: live; interval: 400; onTriggered: if (!root.away) root.keep(Date.now()) }

    function back() {
        const l = root.last;
        if (!root.on || !l || Date.now() - l.t < root.gap || Date.now() - l.t > 14 * 86400000) return;
        root.shown = l; root.last = null;
        root.show();
    }
    property bool _loaded: false
    FileView {
        id: f
        path: Quickshell.env("HOME") + "/.local/state/quickshell/daimler-where.json"; printErrors: false
        onLoaded: { if (root._loaded) return; root._loaded = true; try { root.last = JSON.parse(text()); } catch (e) {} first.start(); }
        onLoadFailed: root._loaded = true
    }
    Timer { id: first; interval: 7000; onTriggered: if (!root.away) root.back() }     // just logged in
    onOnChanged: if (Ui.loaded && !on) { root.last = null; root.shown = null; f.setText("null"); }   // off: forget it

    // when that was, in words
    function when(t) {
        const d = new Date(t), n = new Date(), time = Qt.formatTime(d, Ui.timeFmt);
        const days = Math.round((new Date(n.getFullYear(), n.getMonth(), n.getDate()) - new Date(d.getFullYear(), d.getMonth(), d.getDate())) / 86400000);
        return days === 0 ? "Today at " + time : days === 1 ? "Yesterday at " + time : Qt.formatDate(d, days < 7 ? "dddd" : "d MMMM") + " at " + time;
    }
    function there(a) { return !!a && Hypr.clients.some(c => c.address === a); }
    readonly property bool canBring: !!shown && (!!shown.project || there(shown.page?.a))
    // the project last, so it ends up in front. After a restart its window is gone: open the project again
    function bring() {
        const s = root.shown;
        if (!s) return;
        if (there(s.page?.a)) Hypr.focusAddr(s.page.a);
        if (there(s.project?.a)) Hypr.focusAddr(s.project.a);
        else if (s.project) Dev.open(s.project.root, "editor");
    }
    IpcHandler { target: "where"; enabled: Theme.test
        function capture(): string { return JSON.stringify(root.capture(Date.now())); }
        function file(t: string): string { return root.fileIn(t); }
        function page(t: string): string { return root.hidden.test(t) ? "(left out)" : root.pageIn(t); }
        function fake(hours: int): void { root.last = { t: Date.now() - hours * 3600000, project: { name: "harbor", root: "/tmp/harbor", branch: "save-files", a: "" }, file: "Player.cs", page: { title: "Saving games: the manual", a: "" }, app: "" }; root.back(); } }
}
