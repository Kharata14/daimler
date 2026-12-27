pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs

// The weather for the island (scripts/weather.py: Open-Meteo, cached 10 min). Settings › Weather:
//  - the temperature on the island when nothing else is there, and a warning before it rains: then it
//    looks every 15 minutes. With both off it's only asked for when you hover the island.
//  - °C / °F, and the place (empty: where your internet connection is)
Singleton {
    id: root
    property var now: ({})
    property real at: 0
    readonly property bool background: !Theme.test && Ui.loaded && (Ui.opt("weatherIsland") || Ui.opt("weatherRain"))
    readonly property int rainIn: now.rain && !now.rain.now ? now.rain.in : -1      // minutes until rain, -1: none coming
    readonly property bool raining: !!(now.rain && now.rain.now)
    readonly property bool badPlace: now.error === "place"
    signal rainSoon(int minutes)

    function args(fresh) {
        const a = ["python3", "-I", Quickshell.shellDir + "/scripts/weather.py", "--unit", Ui.opt("weatherUnit")];
        if (Ui.opt("weatherPlace")) a.push("--place", Ui.opt("weatherPlace"));
        if (fresh) a.push("--fresh");
        return a;
    }
    function refresh(force) {
        if (p.running || (!force && Date.now() - at < 10 * 60000)) return;
        p.command = root.args(!!force); p.running = true;
    }
    Process { id: p
              stdout: StdioCollector { onStreamFinished: { try { root.now = JSON.parse(text); root.at = Date.now(); root.checkRain(); } catch (e) {} } } }
    Timer { running: root.background; repeat: true; interval: 15 * 60000; triggeredOnStart: true; onTriggered: root.refresh(false) }
    // a new unit or place: ask again now
    property string _key: Ui.loaded ? Ui.opt("weatherUnit") + "|" + Ui.opt("weatherPlace") : ""
    on_KeyChanged: if (Ui.loaded && root.at > 0) { root.at = 0; root.refresh(true); }

    // once per shower: told again only after two dry hours
    property real _rainTold: 0
    function checkRain() {
        if (!Ui.opt("weatherRain")) return;
        if (root.raining) { root._rainTold = Date.now(); return; }
        if (root.rainIn < 0 || root.rainIn > Ui.opt("weatherRainLead")) return;
        if (Date.now() - root._rainTold < 2 * 3600000) return;
        root._rainTold = Date.now();
        root.rainSoon(Math.max(1, root.rainIn));
    }
}
