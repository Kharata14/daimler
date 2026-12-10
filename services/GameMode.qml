pragma Singleton
import QtQuick
import Quickshell
import qs

// Game mode: while a game is fullscreen (Steam games, Minecraft, Lutris/Heroic/Wine games), the
// laptop runs in Performance and notifications wait (Do not disturb). Everything goes back to how
// it was when the game leaves fullscreen or closes. Automatic unless turned off in Settings;
// can also be switched on by hand.
Singleton {
    id: root
    property bool manual: false
    function isGame(c) {
        const k = ((c.class || "") + " " + (c.initialClass || "")).toLowerCase();
        return /steam_app_\d+|minecraft|gamescope|\.exe\b|cs2|dota2|hl2_linux|factorio|terraria|stardew|lutris|heroic|retroarch|osu/.test(k)
            && !/^steam\b|steamwebhelper/.test(k);
    }
    readonly property var game: Hypr.clients.find(c => (c.fullscreen ?? 0) > 0 && isGame(c)) ?? null
    readonly property bool active: manual || (Ui.gameAuto && !!game)
    property var saved: null
    signal switched(bool on, string name)
    onActiveChanged: {
        if (active) {
            saved = { profile: Sys.profile, dnd: Ui.dnd };
            if (Sys.profile !== "performance") Sys.setProfile("performance");
            Ui.dnd = true;
        } else if (saved) {
            if (saved.profile && saved.profile !== Sys.profile) Sys.setProfile(saved.profile);
            Ui.dnd = saved.dnd;
            saved = null;
        }
        switched(active, game?.title || game?.class || "");
    }
}
