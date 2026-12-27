pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// Wi-Fi networks for the Control Center's Wi-Fi menu (hold the Wi-Fi tile): scan, join (with a
// password for a new secured network), disconnect, forget. All through nmcli.
Singleton {
    id: root
    property var networks: []        // [{ ssid, signal, secure, active, known, band: "2.4"|"5"|"6"|"2.4 & 5"… }], best first
    property bool scanning: false
    property string busy: ""         // the network being joined right now
    property string failed: ""       // the network the last join failed for
    property string error: ""

    function scan(fresh) {
        if (scanProc.running) return;
        root.scanning = true;
        scanProc.command = ["sh", "-c", "nmcli -t -f NAME,TYPE con show; echo ---; nmcli -t -e yes -f IN-USE,SSID,SIGNAL,SECURITY,FREQ dev wifi list --rescan " + (fresh ? "yes" : "no")];
        scanProc.running = true;
    }

    // known network or open one: just join. New secured network: needs the password.
    function needsPassword(n) { return n.secure && !n.known; }
    function join(ssid, password) {
        if (connProc.running) return;
        const n = root.networks.find(x => x.ssid === ssid);
        root.busy = ssid; root.failed = ""; root.error = "";
        connProc.wasNew = !(n?.known);
        connProc.ssid = ssid;
        connProc.command = n?.known ? ["nmcli", "--wait", "25", "con", "up", "id", ssid]
            : password ? ["nmcli", "--wait", "25", "dev", "wifi", "connect", ssid, "password", password]
            : ["nmcli", "--wait", "25", "dev", "wifi", "connect", ssid];
        connProc.running = true;
    }
    function disconnect(ssid) { Quickshell.execDetached(["nmcli", "con", "down", "id", ssid]); later.restart(); }
    function forget(ssid) { Quickshell.execDetached(["nmcli", "con", "delete", "id", ssid]); later.restart(); }

    // nmcli -t escapes ':' inside fields as '\:'
    function fields(line) {
        const out = []; let cur = "";
        for (let i = 0; i < line.length; i++) {
            const c = line[i];
            if (c === "\\" && i + 1 < line.length) { cur += line[++i]; continue; }
            if (c === ":") { out.push(cur); cur = ""; continue; }
            cur += c;
        }
        out.push(cur);
        return out;
    }

    Process {
        id: scanProc
        stdout: StdioCollector {
            onStreamFinished: {
                const [conPart, listPart] = text.split("\n---\n");
                const known = new Set();
                for (const line of (conPart || "").split("\n")) {
                    const i = line.lastIndexOf(":");
                    if (i > 0 && line.slice(i + 1) === "802-11-wireless") known.add(line.slice(0, i).replace(/\\:/g, ":"));
                }
                const best = {}, bands = {};
                for (const line of (listPart || "").split("\n")) {
                    if (!line) continue;
                    const [inUse, ssid, signal, security, freq] = root.fields(line);
                    if (!ssid) continue;
                    const mhz = parseInt(freq) || 0;      // which bands this network is on (one name can be on both)
                    (bands[ssid] = bands[ssid] || new Set()).add(mhz >= 5925 ? "6" : mhz >= 5000 ? "5" : mhz > 0 ? "2.4" : "");
                    const n = { ssid: ssid, signal: parseInt(signal) || 0, secure: !!security && security !== "--",
                                active: inUse === "*", known: known.has(ssid) };
                    const old = best[ssid];
                    if (!old || n.active || (!old.active && n.signal > old.signal)) best[ssid] = n;
                }
                for (const k in best) best[k].band = ["2.4", "5", "6"].filter(b => bands[k].has(b)).join(" & ");
                root.networks = Object.values(best).sort((a, b) =>
                    (b.active - a.active) || (b.known - a.known) || (b.signal - a.signal));
                root.scanning = false;
            }
        }
        onExited: root.scanning = false
    }

    Process {
        id: connProc
        property string ssid
        property bool wasNew
        stderr: StdioCollector { id: connErr }
        stdout: StdioCollector {}
        onExited: (code) => {
            if (code !== 0) {
                root.failed = ssid;
                const e = connErr.text.toLowerCase();
                root.error = e.includes("secrets") || e.includes("password") || e.includes("802-1x") ? "Wrong password"
                           : e.includes("timeout") || e.includes("timed out") ? "Couldn't connect in time"
                           : e.includes("no network") ? "Network not found" : "Couldn't connect";
                // a failed first join leaves a half-made profile behind that would never work
                if (wasNew) Quickshell.execDetached(["nmcli", "con", "delete", "id", ssid]);
            }
            root.busy = "";
            Sys.refresh();
            later.restart();
        }
    }
    Timer { id: later; interval: 900; onTriggered: root.scan(false) }
}
