pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs

// Reopen a closed window (Super+Shift+Z): the last ten app windows you closed (not dialogs, pop-ups or
// ones that were only there for a moment), opened again on the workspace they were on.
// Settings › Keyboard. Only kept while Daimler runs.
Singleton {
    id: root
    property var stack: []               // newest first: { cls, init, ws, title, t }
    property var known: ({})             // address -> { cls, init, ws, title, w, h, floating, since }
    signal reopened(string name)
    signal nothing(string why)
    readonly property var skip: /^(org\.quickshell|quickshell|scrcpy|xdg-desktop-portal.*|.*polkit.*|pinentry.*|zenity|kdialog|hyprland-share-picker|steam_app_\d+|gamescope|)$/i

    Connections {
        target: Hypr
        function onClientsChanged() {
            if (!Ui.opt("reopenClosed")) { root.known = ({}); return; }
            const now = Date.now(), next = {}, gone = [];
            for (const c of Hypr.clients) {
                const o = root.known[c.address];
                next[c.address] = { cls: c.class || c.initialClass || "", init: c.initialClass || "", ws: c.workspace?.id ?? 0, title: c.title || "",
                                    w: c.size?.[0] ?? 0, h: c.size?.[1] ?? 0, floating: !!c.floating, since: o ? o.since : now };
            }
            for (const a in root.known) if (!next[a]) gone.push(root.known[a]);
            root.known = next;
            const keep = gone.filter(g => g.ws > 0 && g.cls && !root.skip.test(g.cls) && now - g.since > 4000
                                          && !(g.floating && (g.w < 420 || g.h < 260)));
            if (keep.length) root.stack = [...keep.map(g => ({ cls: g.cls, init: g.init, ws: g.ws, title: g.title, t: now })), ...root.stack].slice(0, 10);
        }
    }
    function reopen() {
        if (!Ui.opt("reopenClosed")) { root.nothing("Reopening closed windows is off (Settings › Keyboard)"); return; }
        const fresh = root.stack.filter(s => Date.now() - s.t < 2 * 3600000);
        if (!fresh.length) { root.nothing("No window was closed lately"); return; }
        const s = fresh[0];
        root.stack = root.stack.filter(x => x !== s);
        rp.command = ["python3", "-I", Quickshell.shellDir + "/scripts/session.py", "reopen", s.cls, s.init || s.cls, String(s.ws)];
        rp.running = true;
    }
    Process {
        id: rp
        stdout: StdioCollector { onStreamFinished: { let r = {}; try { r = JSON.parse(text); } catch (e) {}
            if (r.ok) root.reopened(r.name); else root.nothing(r.error || "Couldn't open it again"); } }
    }
}
