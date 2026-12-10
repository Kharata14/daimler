pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs

// Teams you follow (scripts/sports.py, ESPN's scoreboards): the island counts down to kick-off,
// keeps the live score up while they play, and says goals and the final result.
//   "follow arsenal" / "unfollow arsenal" in the app library, or qs -c daimler ipc call follow add arsenal
Singleton {
    id: root
    property var teams: []                 // [{ name, sport, league, id, logo }]
    property var games: ({})               // team id -> latest game
    property var checked: ({})             // team id -> when we last asked
    signal said(string icon, string title, string sub)

    function icon(sport) { return ({ soccer: "sports_soccer", basketball: "sports_basketball", football: "sports_football", hockey: "sports_hockey",
                                     baseball: "sports_baseball", tennis: "sports_tennis", rugby: "sports_rugby", cricket: "sports_cricket" })[sport] ?? "sports_score"; }
    function line(g) { return g.home?.score !== null && g.home?.score !== undefined ? (g.home.abbr || g.home.name) + " " + g.home.score + "–" + g.away.score + " " + (g.away.abbr || g.away.name)
                                                                                      : (g.home?.name ?? "") + " vs " + (g.away?.name ?? ""); }
    // the next game of anyone you follow, for the hover card
    readonly property var next: {
        let best = null;
        for (const t of teams) {
            const g = games[t.id];
            if (!g || g.state === "none" || g.state === "post") continue;
            if (!best || g.state === "in" || new Date(g.start) < new Date(best.g.start)) best = { t: t, g: g };
        }
        return best;
    }

    function add(q) { finder.command = ["python3", "-I", Quickshell.shellDir + "/scripts/sports.py", "find", q]; finder.running = true; }
    function remove(q) {
        const t = teams.find(x => x.name.toLowerCase().includes(String(q).toLowerCase().trim()));
        if (!t) return false;
        root.teams = teams.filter(x => x !== t); Activities.drop("score-" + t.id); save();
        root.said("sports_score", "Stopped following " + t.name, "");
        return true;
    }
    Process { id: finder
        stdout: StdioCollector { onStreamFinished: {
            let r = []; try { r = JSON.parse(text); } catch (e) {}
            if (!Array.isArray(r) || !r.length) { root.said("search_off", "Couldn't find that team", ""); return; }
            const t = r[0];
            if (!root.teams.some(x => x.id === t.id && x.league === t.league)) { root.teams = [...root.teams, t]; root.save(); }
            root.said(root.icon(t.sport), "Following " + t.name, "Scores come to the island");
            root.ask(t);
        } } }

    // who to ask about: playing or about to (every minute), otherwise every 3 hours
    property var queue: []
    function ask(t) { if (!queue.some(x => x.id === t.id)) root.queue = [...queue, t]; pump(); }
    function pump() {
        if (asker.running || !queue.length) return;
        const t = queue[0]; root.queue = queue.slice(1);
        asker.team = t;
        asker.command = ["python3", "-I", Quickshell.shellDir + "/scripts/sports.py", "game", t.sport, t.league, t.id];
        asker.running = true;
    }
    Process { id: asker
        property var team
        onRunningChanged: if (!running) root.pump()
        stdout: StdioCollector { onStreamFinished: { try { root.update(asker.team, JSON.parse(text)); } catch (e) {} } } }
    Timer {
        running: root.teams.length > 0 && !Theme.test
        repeat: true; interval: 60000; triggeredOnStart: true
        onTriggered: {
            const now = Date.now();
            for (const t of root.teams) {
                const g = root.games[t.id];
                const start = g?.start ? new Date(g.start).getTime() : 0;
                const hot = g?.state === "in" || (start && now > start - 20 * 60000 && now < start + 4 * 3600000 && g.state !== "post");
                if (hot || now - (root.checked[t.id] ?? 0) > 3 * 3600000) root.ask(t);
            }
        }
    }
    function update(t, g) {
        if (!g || g.error) return;
        const was = games[t.id];
        const c = Object.assign({}, checked); c[t.id] = Date.now(); root.checked = c;
        const gs = Object.assign({}, games); gs[t.id] = g; root.games = gs;
        const ic = icon(t.sport);
        if (g.state === "in") {
            Activities.set({ id: "score-" + t.id, kind: "score", title: line(g), sub: g.clock || g.detail, progress: -1, icon: ic });
            if (was?.state === "pre") root.said(ic, "Kick-off", line(g));
            else if (was?.state === "in" && (was.home?.score !== g.home?.score || was.away?.score !== g.away?.score)) {
                const ours = (g.home.id === t.id ? g.home.score > (was.home.score ?? 0) : g.away.score > (was.away.score ?? 0));
                root.said(ic, ours ? t.name + " scored!" : "Score", line(g));
            }
        } else {
            Activities.drop("score-" + t.id);
            if (g.state === "post" && was?.state === "in") root.said(ic, "Full time", line(g));
            if (g.state === "pre" && g.start) {
                const m = (new Date(g.start).getTime() - Date.now()) / 60000;
                if (m > 0 && m <= 16 && !(was?.warned)) { g.warned = true; root.said(ic, "Starts in " + Math.round(m) + " min", line(g)); }
                else if (was?.warned && was.start === g.start) g.warned = true;
            }
        }
    }

    function save() { file.setText(JSON.stringify(root.teams)); }
    FileView {
        id: file
        path: Quickshell.env("HOME") + "/.local/state/quickshell/daimler-follow" + (Theme.test ? "-test" : "") + ".json"
        blockLoading: true; printErrors: false
        onLoaded: { try { root.teams = JSON.parse(text()) || []; } catch (e) {} }
    }
    IpcHandler {
        target: "follow"
        function add(team: string): void { root.add(team); }
        function remove(team: string): string { return root.remove(team) ? "ok" : "not following that"; }
        function list(): string { return root.teams.map(t => t.name + " (" + t.league + ")").join(", "); }
    }
}
