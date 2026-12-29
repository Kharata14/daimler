pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Notifications
import qs

// The notification daemon. New ones pop out of the island; the list lives in
// Control Center. In the test desktop it stays off so it can't take your real notifications.
Singleton {
    id: root
    // some apps send tags anyway: shown as text without them (never as markup, see components/Txt.qml)
    function plain(t) {
        return String(t ?? "").replace(/<br\s*\/?>/gi, "\n").replace(/<\/?(b|i|u|a|p|span|font|img|strong|em)(\s[^<>]*)?\/?>/gi, "")
            .replace(/&lt;/g, "<").replace(/&gt;/g, ">").replace(/&quot;/g, "\"").replace(/&(apos|#39);/g, "'").replace(/&amp;/g, "&");
    }
    property var list: []           // newest first: {id, app, summary, body, icon, image, time, n}
    signal popup(var item)

    function dismiss(id) {
        const it = root.list.find(x => x.id === id);
        try { it?.n?.dismiss(); } catch (e) {}
        root.list = root.list.filter(x => x.id !== id);
    }
    function clear() { for (const it of root.list) { try { it.n.dismiss(); } catch (e) {} } root.list = []; }
    function add(item, quiet) { root.list = [item, ...root.list].slice(0, 100); if (!quiet && (!Ui.dnd || item.urgent || Ui.allowedNow(item.app))) root.popup(item); }
    function dismissApp(app) { for (const it of root.list.filter(x => x.app === app)) { try { it.n?.dismiss(); } catch (e) {} } root.list = root.list.filter(x => x.app !== app); }

    // history: what's in Control Center stays after a restart (Settings › Notifications), for a week
    property bool histLoaded: false
    FileView {
        id: histFile
        path: Theme.test ? "" : Quickshell.env("HOME") + "/.local/state/quickshell/daimler-notifs.json"
        onLoaded: {
            try {
                const week = Date.now() - 7 * 86400000;
                const old = Ui.notifHistory ? JSON.parse(text()).filter(x => x.time > week) : [];
                root.list = [...root.list, ...old.map(x => Object.assign(x, { n: null }))].slice(0, 100);
            } catch (e) {}
            root.histLoaded = true;
        }
        onLoadFailed: root.histLoaded = true
    }
    Timer { id: histSave; interval: 3000; onTriggered: {
        const keep = Ui.notifHistory ? root.list.map(x => ({ id: "h" + x.time + "_" + String(x.id).slice(-6), app: x.app, summary: x.summary, body: x.body,
                                                              icon: x.icon, image: /^(\/|file:)/.test(x.image || "") ? x.image : "", time: x.time, urgent: !!x.urgent }))
                                     : [];
        histFile.setText(JSON.stringify(keep));
    } }
    onListChanged: if (root.histLoaded && !Theme.test) histSave.restart()

    // the test desktop only (it has no notification server): pretend one arrived
    IpcHandler { target: "notifs"; enabled: Theme.test
        function fake(app: string, summary: string, body: string, minsAgo: int): void {
            root.add({ id: Date.now() + Math.random(), app: app, summary: summary, body: body, icon: "", image: "", time: Date.now() - minsAgo * 60000, n: null, urgent: false }, true); } }

    LazyLoader {
        active: !Theme.test
        NotificationServer {
            actionsSupported: true
            inlineReplySupported: true
            bodySupported: true
            bodyMarkupSupported: false
            imageSupported: true
            persistenceSupported: true
            keepOnReload: false
            onNotification: (n) => {
                n.tracked = true;
                // progress reports (hint "value") live on the island as an activity, not as popups
                if (n.hints && n.hints.value !== undefined) { Activities.fromNotification(n); return; }
                const item = { id: n.id, app: n.appName || "", summary: n.summary || "", body: root.plain(n.body),
                               icon: n.appIcon || "", image: n.image || "", time: Date.now(), n: n,
                               urgent: n.urgency === NotificationUrgency.Critical };
                n.closed.connect(() => { root.list = root.list.filter(x => x.n !== n); });
                // your phone's (KDE Connect): the island shows them its own way
                if (/kde ?connect/i.test(n.appName || "") || /kdeconnect/i.test(n.desktopEntry || "")) { Phone.fromDesktop(item); return; }
                // an iPhone's (ancs-client, over Bluetooth)
                if ((n.appName === "ancs-client" || n.desktopEntry === "de.christianfochler.AncsClient") && Phone.fromIPhone(item)) return;
                // Settings › Notifications: per app "show" (default) / "quiet" (kept, no pop-up) / "off"
                Ui.noteSeen(item.app);
                const rule = Ui.notifRules[item.app] ?? "show";
                if (rule === "off" && !item.urgent) { try { n.dismiss(); } catch (e) {} return; }
                root.add(item, rule === "quiet" && !item.urgent);
            }
        }
    }
}
