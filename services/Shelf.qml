pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs

// The island's shelf: files, pictures, text and links you keep for later. Drop them on the island
// (or paste), take them back out by dragging, clicking or copying. Files stay where they are (the
// shelf remembers where); pasted pictures are saved under ~/.local/state/quickshell/daimler-shelf/.
//   qs -c daimler ipc call shelf add <path> | paste | open
Singleton {
    id: root
    readonly property string dir: Quickshell.env("HOME") + "/.local/state/quickshell/daimler-shelf"
    property var items: []            // [{ id, kind: file|image|text|link, path, text, name, added }]
    signal added(var item)

    function nameOf(p) { return p.replace(/\/+$/, "").split("/").pop(); }
    function newId() { return Date.now().toString(36) + Math.random().toString(36).slice(2, 6); }
    function isImage(p) { return /\.(png|jpe?g|gif|webp|avif|heic|jxl|bmp|svg|tiff?)$/i.test(p); }
    function put(it) {
        // the same thing twice: move it to the front instead
        const same = root.items.filter(x => (it.path && x.path === it.path) || (it.text && x.text === it.text));
        root.items = [it, ...root.items.filter(x => !same.includes(x))].slice(0, 40);
        save(); root.added(it);
    }
    function addPath(p, from) {
        p = String(p).replace(/^file:\/\//, "");
        try { p = decodeURIComponent(p); } catch (e) {}
        if (!p) return;
        put({ id: newId(), kind: isImage(p) ? "image" : "file", path: p, name: nameOf(p), added: Date.now(), from: from ?? "" });
    }
    // every finished download lands on the shelf (Settings › Desktop › Island)
    Process {
        running: Ui.shelfDownloads && !Quickshell.env("DAIMLER_TEST")
        command: ["setpriv", "--pdeathsig", "TERM", "sh", Quickshell.shellDir + "/scripts/dlwatch.sh"]
        stdout: SplitParser { onRead: (line) => { if (line) root.addPath(line, "download"); } }
    }
    // once a week: offer to tidy old installers and zips out of Downloads
    signal tidyOffer(real bytes, int count)
    Timer { interval: 6 * 3600 * 1000; repeat: true; running: !Quickshell.env("DAIMLER_TEST"); triggeredOnStart: true
            onTriggered: if (!tidyP.running) tidyP.running = true }
    Process { id: tidyP; command: ["python3", "-I", Quickshell.shellDir + "/scripts/cleanup.py", "offer"]
              stdout: StdioCollector { onStreamFinished: { try { const o = JSON.parse(text); root.tidyOffer(o.bytes, o.count); } catch (e) {} } } }
    function addText(t) {
        t = String(t).trim();
        if (!t) return;
        if (/^file:\/\//.test(t)) { for (const l of t.split(/\r?\n/)) if (l.trim()) addPath(l.trim()); return; }
        const link = /^https?:\/\/\S+$/.test(t);
        put({ id: newId(), kind: link ? "link" : "text", text: t, added: Date.now(),
              name: link ? t.replace(/^https?:\/\/(www\.)?/, "").split(/[/?#]/)[0] : t.split("\n")[0].slice(0, 60) });
    }
    // a sticky note ("note buy milk" in search)
    function addNote(t) {
        t = String(t).trim();
        if (!t) return;
        put({ id: newId(), kind: "note", text: t, name: t.split("\n")[0].slice(0, 60), added: Date.now() });
    }
    // clipboard history (cliphist): the shelf's Clipboard tab
    property var clips: []
    function loadClips() { if (!clipP.running) clipP.running = true; }
    function copyClip(c) { Quickshell.execDetached(["python3", "-I", Quickshell.shellDir + "/scripts/clip.py", "copy", c.id]); }
    function keepClip(c) { if (c.kind === "image") addPath(c.path); else addText(c.text); }
    Process { id: clipP; command: ["python3", "-I", Quickshell.shellDir + "/scripts/clip.py", "list", "24"]
              stdout: StdioCollector { onStreamFinished: { try { root.clips = JSON.parse(text); } catch (e) {} } } }
    function remove(id) {
        const it = root.items.find(x => x.id === id);
        if (it?.kind === "image" && it.path.startsWith(root.dir + "/")) Quickshell.execDetached(["rm", "-f", it.path]);
        root.items = root.items.filter(x => x.id !== id); save();
    }
    function clear() { for (const it of root.items.slice()) remove(it.id); }
    // the clipboard: a picture is saved as a file, text kept as it is
    function paste() { pasteP.running = true; }
    Process {
        id: pasteP
        command: ["sh", "-c", 'd="$1"; mkdir -p "$d"; t=$(wl-paste --list-types 2>/dev/null); ' +
                 'if echo "$t" | grep -q "^text/uri-list"; then echo U; wl-paste -t text/uri-list; ' +
                 'elif echo "$t" | grep -q "^image/"; then f="$d/pasted-$(date +%Y%m%d-%H%M%S).png"; wl-paste -t image/png > "$f" 2>/dev/null || wl-paste > "$f"; echo I; echo "$f"; ' +
                 'else echo T; wl-paste -n 2>/dev/null; fi', "_", root.dir]
        stdout: StdioCollector { onStreamFinished: {
            const kind = text.slice(0, 1), body = text.slice(2);
            if (kind === "U") { for (const l of body.split(/\r?\n/)) if (l.trim()) root.addPath(l.trim()); }
            else if (kind === "I") root.put({ id: root.newId(), kind: "image", path: body.trim(), name: "Pasted picture", added: Date.now() });
            else if (kind === "T") root.addText(body);
        } }
    }
    // take one out: a file opens in Quick Look, text and links are copied / opened
    function copy(it) {
        if (it.kind === "text" || it.kind === "note") Quickshell.execDetached(["wl-copy", "--", it.text]);
        else if (it.kind === "link") Quickshell.execDetached(["wl-copy", "--", it.text]);
        else Quickshell.execDetached(["sh", "-c", 'printf "file://%s\\n" "$1" | wl-copy -t text/uri-list', "_", it.path]);
    }
    function uri(it) { return it.kind === "text" || it.kind === "link" || it.kind === "note" ? "" : "file://" + encodeURI(it.path); }

    function save() { file.setText(JSON.stringify(root.items)); }
    FileView {
        id: file
        path: Quickshell.env("HOME") + "/.local/state/quickshell/daimler-shelf.json"
        onLoaded: { try { root.items = JSON.parse(text()); } catch (e) {} check.running = root.items.some(i => i.path) }
    }
    // files that were deleted or moved since: let them go
    Process {
        id: check
        command: ["sh", "-c", 'for f; do [ -e "$f" ] || echo "$f"; done', "_", ...root.items.filter(i => i.path).map(i => i.path)]
        stdout: StdioCollector { onStreamFinished: {
            const gone = text.split("\n").filter(Boolean);
            if (gone.length) { root.items = root.items.filter(i => !gone.includes(i.path)); root.save(); }
        } }
    }

    IpcHandler {
        target: "shelf"
        function add(path: string): void { root.addPath(path); }
        function paste(): void { root.paste(); }
        function open(): void { Ui.closeAll(); Ui.shelfTab = "shelf"; Ui.shelf = true; }
        function note(text: string): void { root.addNote(text); }
        function clipboard(): void { Ui.closeAll(); Ui.shelfTab = "clip"; root.loadClips(); Ui.shelf = true; }
    }
}
