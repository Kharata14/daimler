pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs

// Notes for when you're back in a project or an app. In search: "later fix the save bug first" (the
// project or app you're in) or "later harbor: fix the save bug first" (any other). The note shows on
// the island the next time you come to it after a break, and stays on the hover card while you're
// there, until you tick it off. The list: Settings › Island. Kept only on this computer.
Singleton {
    id: root
    property var notes: []                 // [{ id, text, kind: "project" | "app", key: folder | desktop id, name, t, seen, shown }]
    property bool asking: false            // search is on "later …"
    readonly property bool on: _loaded
    readonly property real gap: 20 * 60000          // away from it this long: you're "back"
    readonly property real again: 3 * 3600000       // already shown, not ticked off: not at every coffee
    signal noted(string title, string sub)
    Binding { target: Dev; property: "ctxWanted"; value: root.asking || root.notes.some(n => n.kind === "project") }

    // ------------------------------------------------ where you are
    readonly property bool present: !Ui.locked && !Away.idle
    readonly property string appId: { const c = Dev.focused; return c ? Pins.entry(c.class || c.initialClass || "")?.id ?? "" : ""; }
    function clean(p) { return (p || "").replace(/\/+$/, ""); }
    readonly property string here: root.clean(Dev.ctx.root)
    readonly property var hereNotes: root.present ? root.notes.filter(n => root.at(n)) : []
    function at(n) { return n.kind === "project" ? n.key === root.here && root.here !== "" : n.key === root.appId && root.appId !== ""; }
    readonly property string hereIds: hereNotes.map(n => n.id).join(" ")
    property var _in: []                   // the notes whose place you're in
    onHereIdsChanged: Qt.callLater(root.sync)
    function sync() {
        const ids = root.hereIds ? root.hereIds.split(" ") : [], now = Date.now() - (Away.idle ? 300000 : 0);
        const left = root._in.filter(i => !ids.includes(i));
        root._in = ids;
        if (left.length) { root.notes = root.notes.map(n => left.includes(n.id) ? Object.assign({}, n, { seen: now }) : n); root.save(); }
        if (ids.length) come.restart(); else { come.stop(); Suggest.withdraw("later"); }
    }
    function due(n) { const d = Date.now() - n.seen; return d >= root.gap && (!n.shown || Date.now() - n.shown >= root.again); }
    Timer { id: come; interval: 2500; onTriggered: root.tell() }     // not while only passing by
    function tell() {
        const l = root.hereNotes.filter(n => root.due(n));
        if (!l.length) return;
        const n = l[0], now = Date.now();
        root.notes = root.notes.map(x => l.some(y => y.id === x.id) ? Object.assign({}, x, { shown: now, seen: now }) : x); root.save();
        Suggest.withdraw("later"); Suggest.rearm("later");
        Suggest.offer({ id: "later", icon: "sticky_note_2", title: "Back in " + n.name + (l.length > 1 ? " · " + l.length + " notes" : ""), sub: n.text, lines: 3, urgent: true,
                        action: "Done", run: () => root.done(n.id), second: "Keep", runSecond: () => {} });
    }

    // ------------------------------------------------ writing one
    // what "later …" can mean: "harbor: text" names the place, otherwise it's where you are now
    function targets(raw) {
        const t = (raw || "").trim();
        const m = t.match(/^([^:]{2,40}):\s*(.*)$/);
        if (m) {
            const q = m[1].trim().toLowerCase(), fits = (n) => { const s = (n || "").toLowerCase(); return s === q ? 2 : q.length >= 3 && s.startsWith(q) ? 1 : 0; };
            const best = (l, name) => l.map(x => ({ x: x, s: fits(name(x)) })).filter(o => o.s).sort((a, b) => b.s - a.s || name(a.x).length - name(b.x).length)[0]?.x;
            const p = best(Dev.projects, x => x.name), a = best(Pins.apps, x => x.name), out = [];
            if (p) out.push({ kind: "project", key: root.clean(p.path), name: p.name, text: m[2].trim() });
            if (a) out.push({ kind: "app", key: a.id, name: a.name, text: m[2].trim() });
            if (out.length) return out;
        }
        if (root.here) return [{ kind: "project", key: root.here, name: Dev.ctx.name, text: t }];
        const e = root.appId ? Pins.entry(root.appId) : null;
        return e ? [{ kind: "app", key: e.id, name: e.name, text: t }] : [];
    }
    function add(o) {
        const text = (o.text || "").replace(/\s+/g, " ").trim().slice(0, 300);
        if (!text || !o.key) return;
        const now = Date.now(), n = { id: "n" + now.toString(36), text: text, kind: o.kind, key: o.key, name: o.name, t: now, seen: 0, shown: 0 };
        const inIt = root.at(n);           // you're there now: after a break. Somewhere else: as soon as you get there
        if (inIt) n.seen = now;
        root.notes = [...root.notes, n].slice(-100); root.save();
        root.noted("Noted", inIt ? "For when you're back in " + o.name : "For when you open " + o.name);
    }
    function done(id) { root.notes = root.notes.filter(n => n.id !== id); root.save(); }

    property bool _loaded: false
    function save() { if (root._loaded) f.setText(JSON.stringify(root.notes)); }
    FileView { id: f
        path: Quickshell.env("HOME") + "/.local/state/quickshell/daimler-later.json"; printErrors: false
        onLoaded: { if (root._loaded) return; try { const l = JSON.parse(text()); if (Array.isArray(l)) root.notes = [...l.filter(n => n && n.id && n.text && n.key), ...root.notes]; } catch (e) {} root._loaded = true; }
        onLoadFailed: { root._loaded = true; if (root.notes.length) root.save(); } }

    IpcHandler { target: "later"; enabled: Theme.test
        function add(text: string): string { const t = root.targets(text); if (t.length) root.add(t[0]); return JSON.stringify(t); }
        function age(minutes: int): void { root.notes = root.notes.map(n => Object.assign({}, n, { seen: n.seen - minutes * 60000, shown: n.shown ? n.shown - minutes * 60000 : 0 })); }
        function state(): string { return JSON.stringify({ here: root.here, app: root.appId, _in: root._in, notes: root.notes.map(n => [n.name, n.kind, n.text.slice(0, 20), Math.round((Date.now() - n.seen) / 60000), !!n.shown]) }); }
    }
}
