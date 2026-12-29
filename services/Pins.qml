pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs

// Apps pinned to the dock (desktop-entry ids), saved between sessions.
Singleton {
    id: root
    property var list: []
    // until you change the dock: a browser, the file manager, a terminal and Settings, from what's installed
    property bool saved: false
    readonly property var starters: [
        ["brave-browser", "firefox", "org.mozilla.firefox", "chromium", "google-chrome", "zen", "librewolf", "vivaldi-stable", "microsoft-edge"],
        ["org.kde.dolphin", "org.gnome.Nautilus", "thunar", "nemo", "pcmanfm-qt"],
        ["kitty", "foot", "org.wezfurlong.wezterm", "Alacritty", "org.kde.konsole", "org.gnome.Console", "com.mitchellh.ghostty"],
        ["daimler-settings"]]
    function starterPins() {
        const ids = new Set(root.apps.map(e => e.id));
        return root.starters.map(g => g.find(id => ids.has(id))).filter(id => !!id);
    }
    function has(id) { return root.list.includes(id); }
    // Every installed app. Quickshell fills its list in the background after startup, one app at a
    // time; following each step rebuilt the dock and the whole app library dozens of times (it
    // cost ~100 MB of memory that never came back). So this only updates once the list settles.
    property var apps: []
    Connections { target: DesktopEntries.applications; function onValuesChanged() { settle.restart(); } }
    Timer { id: settle; interval: 250
            onTriggered: { root.apps = DesktopEntries.applications.values.slice(); if (!root.saved) root.list = root.starterPins(); } }
    Component.onCompleted: settle.restart()
    // exact desktop-file id first (brave-browser), then Quickshell's fuzzy match (window classes).
    // Reading root.apps makes every binding that calls this re-run when the app list changes.
    function entry(k) {
        const all = root.apps;
        if (!k) return null;
        if (k.includes("#")) k = k.slice(0, k.indexOf("#"));      // one profile of a browser (services/Browsers.qml)
        return all.find(e => e.id === k) ?? DesktopEntries.heuristicLookup(k);
    }
    function setList(ids) {
        root.list = ids; root.saved = true;
        file.setText(JSON.stringify(root.list));
    }
    function toggle(id) {
        root.list = has(id) ? root.list.filter(x => x !== id) : [...root.list, id]; root.saved = true;
        file.setText(JSON.stringify(root.list));
    }
    // app library folders: [{ id, name, apps: [desktop ids] }]. Drag an app onto another to make one.
    property var folders: []
    function folderOf(id) { return root.folders.find(f => f.apps.includes(id)) ?? null; }
    function saveFolders(list) { root.folders = list; folderFile.setText(JSON.stringify(list)); }
    function folderName(ids) {
        const names = { Game: "Games", Development: "Development", Office: "Office", AudioVideo: "Media", Audio: "Media", Video: "Media",
                        Graphics: "Graphics", Network: "Internet", WebBrowser: "Internet", Settings: "System", System: "System",
                        Utility: "Utilities", Education: "Education", Science: "Science" };
        const count = {};
        for (const id of ids) for (const c of (entry(id)?.categories ?? [])) if (names[c]) count[names[c]] = (count[names[c]] || 0) + 1;
        const best = Object.keys(count).sort((a, b) => count[b] - count[a])[0];
        return best ?? "Folder";
    }
    function makeFolder(a, b) {
        if (a === b) return;
        const fa = folderOf(a), fb = folderOf(b);
        if (fb) { addToFolder(fb.id, a); return; }
        const list = root.folders.map(f => Object.assign({}, f, { apps: f.apps.filter(x => x !== a) })).filter(f => f.apps.length > 1);
        list.push({ id: "f" + Date.now(), name: folderName([a, b]), apps: [b, a] });
        saveFolders(list);
    }
    function addToFolder(fid, id) {
        saveFolders(root.folders.map(f => f.id === fid ? Object.assign({}, f, { apps: f.apps.includes(id) ? f.apps : [...f.apps, id] })
                                                       : Object.assign({}, f, { apps: f.apps.filter(x => x !== id) }))
                                .filter(f => f.apps.length > 1));
    }
    // a folder with one app left dissolves (like a phone's)
    function removeFromFolder(id) {
        saveFolders(root.folders.map(f => Object.assign({}, f, { apps: f.apps.filter(x => x !== id) })).filter(f => f.apps.length > 1));
    }
    function renameFolder(fid, name) {
        saveFolders(root.folders.map(f => f.id === fid ? Object.assign({}, f, { name: name.trim() || f.name }) : f));
    }
    FileView {
        id: folderFile
        path: Theme.home + "/.local/state/quickshell/daimler-folders.json"
        onLoaded: { try { const l = JSON.parse(text()); if (Array.isArray(l)) root.folders = l; } catch (e) {} }
    }

    // how often each app was opened from the launcher: its "Frequently used" row
    property var usage: ({})
    function used(id) {
        if (!id) return;
        const u = Object.assign({}, root.usage); u[id] = (u[id] || 0) + 1; root.usage = u;
        usageFile.setText(JSON.stringify(u));
    }
    FileView {
        id: usageFile
        path: Theme.home + "/.local/state/quickshell/daimler-usage.json"
        onLoaded: { try { root.usage = JSON.parse(text()) || {}; } catch (e) {} }
    }
    FileView {
        id: file
        path: Theme.home + "/.local/state/quickshell/daimler-pins.json"
        onLoaded: { try { const l = JSON.parse(text()); if (Array.isArray(l)) { root.list = l; root.saved = true; } } catch (e) {} }
    }
}
