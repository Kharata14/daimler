pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// Colours, fonts and motion for the whole Daimler desktop.
Singleton {
    id: root
    readonly property string fontDefault: "Google Sans Flex"
    property string fontChoice: ""                // Settings › Style › Font ("" = Daimler's own)
    readonly property string font: fontChoice && Qt.fontFamilies().includes(fontChoice) ? fontChoice : fontDefault
    readonly property string icons: "Material Symbols Rounded"
    readonly property string mono: "JetBrainsMono Nerd Font"

    // accent follows the wallpaper: scripts/theme.py writes this file (Ctrl+Super+T picks a wallpaper)
    property color accent: "#ffb4a9"
    Behavior on accent { ColorAnimation { duration: 450; easing.type: Easing.OutCubic } }   // a new colour fades in

    // Light / dark. The system's colour scheme (gsettings) is the truth: apps follow it too.
    // setLight() recolours everything (GTK, terminal, accent): scripts/theme.py.
    property bool light: false
    function setLight(on) {
        if (on === root.light) return;
        root.light = on;
        if (root.test) return;     // the test desktop doesn't recolour your real apps
        Quickshell.execDetached(["python3", "-I", Quickshell.shellDir + "/scripts/theme.py", "mode", on ? "light" : "dark"]);
    }
    IpcHandler { target: "theme"; function mode(m: string): void { root.setLight(m === "light"); } }   // qs -c daimler ipc call theme mode light|dark
    Process {
        running: true
        command: ["gsettings", "get", "org.gnome.desktop.interface", "color-scheme"]
        stdout: StdioCollector { onStreamFinished: root.light = text.includes("light") }
    }

    readonly property color text: light ? "#15151b" : "#ffffff"
    readonly property color sub: light ? Qt.rgba(0, 0, 0, 0.56) : Qt.rgba(1, 1, 1, 0.66)
    // a filled highlight (an "on" tile, the chosen row, the main button): white on dark glass, the accent on light
    readonly property color fill: light ? accent : text
    readonly property color inverse: light ? "#ffffff" : "#111111"      // text on a filled tile
    readonly property color inverseSub: light ? Qt.rgba(1, 1, 1, 0.72) : "#4a4a4a"
    readonly property color onAccent: light ? "#ffffff" : "#1a1110"     // text / icons on the accent colour
    // ink at some strength: tracks, rings, faint fills. White on dark glass, black on light glass.
    function ink(a) { return light ? Qt.rgba(0, 0, 0, a * 0.62) : Qt.rgba(1, 1, 1, a); }
    // the glass: a thin tint the blur behind does the work through
    // how see-through panels are (Appearance › Panels): clear, normal or solid
    readonly property real glassK: glassLevel === "clear" ? 0.62 : glassLevel === "solid" ? 1.5 : 1
    readonly property color glass: light ? Qt.rgba(0.97, 0.97, 0.99, Math.min(0.96, 0.62 * glassK)) : Qt.rgba(0.17, 0.17, 0.2, Math.min(0.94, 0.46 * glassK))
    readonly property color glassStrong: light ? Qt.rgba(0.97, 0.97, 0.99, Math.min(0.97, 0.84 * glassK)) : Qt.rgba(0.12, 0.12, 0.15, Math.min(0.96, 0.7 * glassK))
    readonly property color line: light ? Qt.rgba(0, 0, 0, 0.13) : Qt.rgba(1, 1, 1, 0.17)
    readonly property color tile: light ? Qt.rgba(1, 1, 1, 0.62) : Qt.rgba(1, 1, 1, 0.11)
    readonly property color tileHover: light ? Qt.rgba(1, 1, 1, 0.85) : Qt.rgba(1, 1, 1, 0.19)
    readonly property color island: islandStyle === "tinted" ? Qt.hsla(accent.hslHue, Math.min(0.45, accent.hslSaturation * 0.6), 0.12, 1) : "#000000"     // the island stays black in both, like a phone's
    // the accent on the black island: in light mode the accent is dark, so a light shade of it there
    readonly property color islandAccent: light ? Qt.hsla(accent.hslHue, Math.min(1, accent.hslSaturation + 0.1), 0.76, 1) : accent

    // DAIMLER_TEST=1: running inside the test desktop. Then nothing that would fight the real
    // desktop for system-wide jobs (notifications, password prompts) is started.
    readonly property bool test: Quickshell.env("DAIMLER_TEST") === "1"
    readonly property string home: Quickshell.env("HOME")

    property string wallpaper: ""
    property string live: ""                      // a video wallpaper (wallpaper is then its still frame)
    // Appearance choices (scripts/theme.py keeps them with the wallpaper)
    property string accentFrom: "wallpaper"      // wallpaper | wallpaper:N | #rrggbb
    property string colorStyle: "auto"           // auto | soft | vivid | playful | muted | grey
    property string islandStyle: "black"         // black | tinted
    property string glassLevel: "normal"         // clear | normal | solid
    property string corners: "round"             // round | softer | square (Settings › Style)
    property string iconShape: "asis"            // app icons: asis | circle | squircle | rounded
    property string anim: "smooth"               // how things move: smooth | snappy | bouncy | minimal
    property string lockClock: "classic"         // the lock screen clock: classic | bold | thin | stacked
    property string iconPack: ""
    property bool glow: false                    // the active window glows in the accent
    property string gaps: "normal"               // none | small | normal | large
    property int border: 1                       // window border, 0-3 px
    property string dim: "light"                 // off | light | medium | strong
    // every rounded corner in Daimler goes through this: radius: Theme.r(22)
    readonly property real roundK: corners === "square" ? 0.28 : corners === "softer" ? 0.6 : 1
    function r(px) { return Math.round(px * roundK); }

    FileView {
        path: root.home + "/.local/state/quickshell/daimler-colors/colors.json"
        watchChanges: true
        onFileChanged: reload()
        // (the mode too: a look or another program can switch light / dark without asking us)
        onLoaded: { try { const c = JSON.parse(text()); root.accent = c.primary; if (c.mode === "light" || c.mode === "dark") root.light = c.mode === "light"; } catch (e) {} }
    }
    FileView {
        path: root.home + "/.local/state/quickshell/daimler-theme.json"     // the wallpaper you chose
        watchChanges: true
        onFileChanged: reload()
        onLoaded: { try { const t = JSON.parse(text()); root.wallpaper = t.wallpaper || ""; root.live = t.live || ""; root.accentFrom = t.accent || "wallpaper";
                          root.colorStyle = t.style || "auto"; root.islandStyle = t.island || "black"; root.glassLevel = t.glass || "normal";
                          root.corners = t.corners || "round"; root.glow = !!t.glow; root.gaps = t.gaps || "normal"; root.border = t.border ?? 1;
                          root.dim = t.dim || "light"; root.fontChoice = t.font || "";
                          root.iconShape = t.icons || "asis"; root.anim = t.anim || "smooth"; root.lockClock = t.lockclock || "classic";
                          root.iconPack = t.iconpack || ""; } catch (e) {} }
    }
}
