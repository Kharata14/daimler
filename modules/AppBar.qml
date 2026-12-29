import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import Quickshell.Wayland
import Quickshell.Widgets
import qs
import qs.services
import qs.components

// Top bar, left of the island: the focused app's name (click = its menu: the app's own
// actions, window controls, quit) and a few buttons for that app. The buttons press the app's
// own keyboard shortcuts for you (Hyprland send_shortcut to that window), so they work for
// every app. Edit `presets` to change or add apps; `keys` is "MODS, KEY" as Hyprland writes it.
Item {
    id: root
    property real maxWidth: 600
    property alias menu: menuBox
    readonly property bool menuOpen: menuBox.shown || ms.value > 0.01

    // ---------------------------------------------------------------- the focused window
    // from `hyprctl clients` (Hypr.clients, refreshed on every focus change): the one focused last
    readonly property var win: Hypr.clients.find(c => c.focusHistoryID === 0) ?? null
    readonly property string addr: win ? String(win.address).replace(/^0x/, "") : ""
    readonly property string cls: win ? (win.class || win.initialClass || "") : ""
    // nothing focused on this workspace (empty desktop): show nothing
    readonly property int wsHere: Hypr.wsOn(screenRef)
    readonly property bool present: !!win && cls !== "" && (win.workspace?.id ?? -1) === wsHere && !Ui.locked
    readonly property var entry: cls ? Pins.entry(cls) : null   // (follows the app list, which is still filling right after a start)
    // the other windows on this workspace, one click away (left to right, at most 5)
    readonly property var others: !present ? [] : Hypr.clients
        .filter(c => (c.workspace?.id ?? -1) === root.wsHere && c.address !== win.address && c.mapped !== false && !c.hidden)
        .sort((a, b) => a.at[0] - b.at[0] || a.at[1] - b.at[1]).slice(0, 5)
    readonly property string appName: cls === "org.quickshell" ? (win?.title || "Daimler").replace(/^Daimler /, "") : entry?.name || cls.replace(/^.*\./, "").replace(/^\w/, c => c.toUpperCase())
    readonly property var profile: Browsers.of(win)      // a browser with several profiles: whose window this is
    readonly property var preset: {
        for (const p of presets) if (p.match.test(cls)) return p;
        return null;
    }
    onClsChanged: menuBox.shown = false
    // for testing / scripts: qs -c daimler ipc call appbar menu | press <n>
    IpcHandler {
        target: "appbar"
        function menu(): void { if (root.present) menuBox.shown = !menuBox.shown; }
        function press(n: int): string { const b = root.buttons[n]; if (!b) return "no button " + n; root.run(b); return b.label || b.icon; }
    }

    function keys(k) {
        const i = k.lastIndexOf(",");
        const mods = i < 0 ? "" : k.slice(0, i).trim(), key = (i < 0 ? k : k.slice(i + 1)).trim();
        Hypr.dispatch(`hl.dsp.send_shortcut({ mods = "${mods}", key = "${key}", window = "address:0x${root.addr}" })`);
    }
    function run(b) {
        if (b.keys) keys(b.keys);
        else if (b.exec) Quickshell.execDetached(b.exec);
        else if (b.fn) b.fn();
    }
    function onWin(lua) { Hypr.dispatch(lua.replace("$W", `"address:0x${root.addr}"`)); }

    readonly property var presets: [
        { match: /jetbrains-rider/i, buttons: [
            { label: "Build", icon: "construction", keys: "CTRL SHIFT, B" },
            { label: "Run", icon: "play_arrow", keys: "CTRL, F5" },
            { label: "Debug", icon: "bug_report", keys: ", F5" },
            { label: "Stop", icon: "stop", keys: "SHIFT, F5" },
            { label: "Search", icon: "search", keys: "CTRL, T" },
            { label: "Terminal", icon: "terminal", keys: "ALT, F12" } ] },
        { match: /^(code|code-oss|codium|vscodium|code-url-handler|cursor)$/i, buttons: [
            { label: "Build", icon: "construction", keys: "CTRL SHIFT, B" },
            { label: "Run", icon: "play_arrow", keys: "CTRL, F5" },
            { label: "Debug", icon: "bug_report", keys: ", F5" },
            { label: "Commands", icon: "keyboard_command_key", keys: "CTRL SHIFT, P" },
            { label: "Search", icon: "search", keys: "CTRL SHIFT, F" },
            { label: "Terminal", icon: "terminal", keys: "CTRL, grave" } ] },
        { match: /brave|chrom|firefox|zen|librewolf|vivaldi/i, buttons: [
            { label: "New tab", icon: "add", keys: "CTRL, T" },
            { label: "Private", icon: "visibility_off", keys: "CTRL SHIFT, N" },
            { label: "Downloads", icon: "download", keys: "CTRL, J" },
            { label: "History", icon: "history", keys: "CTRL, H" },
            { label: "Bookmarks", icon: "bookmarks", keys: "CTRL SHIFT, O" } ] },
        { match: /dolphin|nautilus|thunar|nemo/i, buttons: [
            { label: "New folder", icon: "create_new_folder", keys: ", F10" },
            { label: "Split", icon: "vertical_split", keys: ", F3" },
            { label: "Hidden files", icon: "visibility", keys: "CTRL, H" },
            { label: "Search", icon: "search", keys: "CTRL, F" },
            { label: "Info", icon: "info", keys: ", F11" } ] },
        { match: /alacritty/i, buttons: [
            { label: "New window", icon: "add", keys: "CTRL SHIFT, N" },
            { label: "Find", icon: "search", keys: "CTRL SHIFT, F" },
            { label: "Copy", icon: "content_copy", keys: "CTRL SHIFT, C" },
            { label: "Paste", icon: "content_paste", keys: "CTRL SHIFT, V" } ] },
        { match: /kitty/i, buttons: [
            { label: "New tab", icon: "add", keys: "CTRL SHIFT, T" },
            { label: "Split", icon: "vertical_split", keys: "CTRL SHIFT, Return" },
            { label: "Copy", icon: "content_copy", keys: "CTRL SHIFT, C" },
            { label: "Paste", icon: "content_paste", keys: "CTRL SHIFT, V" } ] },
        { match: /konsole|foot|ghostty|wezterm/i, buttons: [
            { label: "New tab", icon: "add", keys: "CTRL SHIFT, T" },
            { label: "Copy", icon: "content_copy", keys: "CTRL SHIFT, C" },
            { label: "Paste", icon: "content_paste", keys: "CTRL SHIFT, V" } ] },
        { match: /discord|vesktop|webcord|equibop/i, buttons: [
            { label: "Find chat", icon: "search", keys: "CTRL, K" },
            { label: "Mute", icon: "mic_off", keys: "CTRL SHIFT, M" },
            { label: "Deafen", icon: "headset_off", keys: "CTRL SHIFT, D" },
            { label: "Mark read", icon: "done_all", keys: "SHIFT, Escape" } ] },
        { match: /spotify/i, buttons: [
            { label: "", icon: "skip_previous", exec: ["playerctl", "-p", "spotify", "previous"] },
            { label: "", icon: "play_pause", exec: ["playerctl", "-p", "spotify", "play-pause"] },
            { label: "", icon: "skip_next", exec: ["playerctl", "-p", "spotify", "next"] },
            { label: "Search", icon: "search", keys: "CTRL, K" },
            { label: "Like", icon: "favorite", keys: "ALT SHIFT, B" } ] },
        { match: /^steam$/i, buttons: [
            { label: "Library", icon: "sports_esports", exec: ["xdg-open", "steam://open/games"] },
            { label: "Store", icon: "storefront", exec: ["xdg-open", "steam://store"] },
            { label: "Downloads", icon: "download", exec: ["xdg-open", "steam://open/downloads"] },
            { label: "Friends", icon: "group", exec: ["xdg-open", "steam://open/friends"] } ] }
    ]

    // buttons that fit before the island (rough width: text + icon + padding)
    readonly property var buttons: {
        const all = preset ? preset.buttons : [];
        let w = nameRow.implicitWidth + 40 + root.others.length * 30, out = [];
        for (const b of all) {
            w += (b.label ? b.label.length * 7.2 + 44 : 34) + 2;
            if (w > maxWidth) break;
            out.push(b);
        }
        return out;
    }

    Spring { id: shown; target: root.present ? 1 : 0; k: 260; c: 24; precision: 0.002 }
    visible: shown.value > 0.01
    opacity: shown.value
    width: pill.width; height: pill.height

    Glass {
        id: pill
        height: 34; radius: Theme.r(17)
        width: bar.implicitWidth + 10
        transform: Translate { x: -10 * (1 - shown.value) }
        Behavior on width { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
        Row {
            id: bar
            x: 5; anchors.verticalCenter: parent.verticalCenter
            spacing: 2
            Rectangle {   // the app: click for its menu
                width: nameRow.implicitWidth + 22; height: 28; radius: Theme.r(14)
                color: menuBox.shown ? Theme.ink(0.2) : nm.containsMouse ? Theme.ink(0.12) : "transparent"
                Behavior on color { ColorAnimation { duration: 140 } }
                Row {
                    id: nameRow
                    anchors.centerIn: parent
                    spacing: 7
                    IconImage { implicitSize: 17; source: Quickshell.iconPath(root.entry?.icon || root.cls, "application-x-executable"); anchors.verticalCenter: parent.verticalCenter }
                    Txt { text: root.appName; font.pixelSize: 13; font.weight: Font.Bold; anchors.verticalCenter: parent.verticalCenter }
                    ProfilePill { profile: root.profile; textSize: 11; anchors.verticalCenter: parent.verticalCenter }
                    Sym { icon: "expand_more"; size: 16; color: Theme.sub; anchors.verticalCenter: parent.verticalCenter
                          rotation: menuBox.shown ? 180 : 0; Behavior on rotation { NumberAnimation { duration: 180 } } }
                }
                MouseArea { id: nm; anchors.fill: parent; hoverEnabled: true; onClicked: menuBox.shown = !menuBox.shown }
            }
            Repeater {   // the other apps here: click to switch
                model: root.others
                Rectangle {
                    id: oth
                    required property var modelData
                    readonly property var e: Pins.entry(modelData.class || modelData.initialClass || "")
                    width: 28; height: 28; radius: 14
                    anchors.verticalCenter: parent.verticalCenter
                    color: om.containsMouse ? Theme.ink(0.14) : "transparent"
                    IconImage { anchors.centerIn: parent; implicitSize: 17; opacity: om.containsMouse ? 1 : 0.7
                                source: Quickshell.iconPath(oth.e?.icon || oth.modelData.class || "", "application-x-executable") }
                    ProfileBadge { profile: Browsers.of(oth.modelData); size: 13; x: 16; y: 15 }
                    MouseArea { id: om; anchors.fill: parent; hoverEnabled: true; onClicked: Hypr.focusAddr(oth.modelData.address) }
                }
            }
            Rectangle { visible: root.buttons.length > 0; width: 1; height: 16; color: Theme.ink(0.18); anchors.verticalCenter: parent.verticalCenter }
            Repeater {
                model: root.buttons
                Rectangle {
                    id: btn
                    required property var modelData
                    width: modelData.label ? bRow.implicitWidth + 18 : 30; height: 28; radius: Theme.r(14)
                    anchors.verticalCenter: parent.verticalCenter
                    color: bm.pressed ? Theme.ink(0.24) : bm.containsMouse ? Theme.ink(0.12) : "transparent"
                    Behavior on color { ColorAnimation { duration: 120 } }
                    scale: bm.pressed ? 0.94 : 1
                    Behavior on scale { NumberAnimation { duration: 120 } }
                    Row {
                        id: bRow
                        anchors.centerIn: parent
                        spacing: 5
                        Sym { icon: btn.modelData.icon; size: 16; anchors.verticalCenter: parent.verticalCenter }
                        Txt { visible: !!btn.modelData.label; text: btn.modelData.label; font.pixelSize: 13; anchors.verticalCenter: parent.verticalCenter }
                    }
                    MouseArea { id: bm; anchors.fill: parent; hoverEnabled: true; onClicked: root.run(btn.modelData) }
                }
            }
        }
    }

    // ---------------------------------------------------------------- the app menu
    // The menu is its own small layer above everything (and above the click-catcher), so opening
    // and closing it never resizes the top bar: resizing a blurred full-width layer at the end of
    // the close animation was the stutter.
    property var screenRef: null
    PanelWindow {
        id: menuWin
        screen: root.screenRef
        visible: root.menuOpen && root.screenRef !== null
        anchors { top: true; left: true }
        margins { top: root.y + pill.height + 4; left: root.x - 4 }
        exclusionMode: ExclusionMode.Ignore
        implicitWidth: menuBox.width + 8; implicitHeight: menuBox.height + 8
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "daimler-menu"
        color: "transparent"
        Glass {
            id: menuBox
            property bool shown: false
            // opens with a little spring, closes quick and clean (critically damped, ~150 ms)
            Spring { id: ms; target: menuBox.shown ? 1 : 0; k: menuBox.shown ? 320 : 700; c: menuBox.shown ? 26 : 54; precision: 0.004 }
            opacity: menuBox.shown ? Math.min(1, ms.value * 1.4) : ms.value * ms.value
            x: 4; y: 4
            width: 260; height: menuCol.implicitHeight + 16
            radius: Theme.r(20)
            strong: true   // menus need to stay readable over any window
            transformOrigin: Item.TopLeft
            scale: 0.92 + 0.08 * ms.value
            readonly property var items: {
                const out = [];
                for (const a of (root.entry?.actions ?? [])) out.push({ label: a.name, icon: "bolt", fn: () => a.execute() });
                if (root.entry) out.push({ label: "New window", icon: "add_box", fn: () => Browsers.launch(root.entry.id, root.profile?.id ?? "") });
                out.push({ sep: true });
                out.push({ label: "Fullscreen", icon: "fullscreen", fn: () => root.onWin(`hl.dsp.window.fullscreen({ mode = "fullscreen", action = "toggle", window = $W })`) });
                out.push({ label: "Maximize", icon: "open_in_full", fn: () => root.onWin(`hl.dsp.window.fullscreen({ mode = "maximized", action = "toggle", window = $W })`) });
                out.push({ label: "Float / tile", icon: "picture_in_picture", fn: () => root.onWin(`hl.dsp.window.float({ action = "toggle", window = $W })`) });
                out.push({ snap: true });
                out.push({ label: "Pin on all workspaces", icon: "push_pin", fn: () => root.onWin(`hl.dsp.window.pin({ window = $W })`) });
                // other monitors: send the window to what that screen is showing
                for (const m of Hyprland.monitors.values.filter(m => m.id !== root.win?.monitor && m.activeWorkspace))
                    out.push({ label: "Move to " + (m.name.startsWith("eDP") ? "laptop screen" : (m.description || m.name).replace(/ [A-Z0-9]{6,}$/, "").replace(/^Dell Inc\./, "Dell")),
                               icon: "move_up", fn: () => root.onWin(`hl.dsp.window.move({ workspace = ${m.activeWorkspace.id}, window = $W })`) });
                out.push({ ws: true });
                out.push({ sep: true });
                out.push({ label: "Close window", icon: "close", fn: () => root.onWin(`hl.dsp.window.close({ window = $W })`) });
                out.push({ label: "Quit " + root.appName + (root.profile ? " · " + root.profile.name : ""), icon: "power_settings_new", danger: true, fn: () => {
                    for (const c of Browsers.windows(root.win)) Hypr.dispatch(`hl.dsp.window.close({ window = "address:0x${String(c.address).replace(/^0x/, "")}" })`);
                } });
                return out;
            }
            Column {
                id: menuCol
                x: 8; y: 8; width: parent.width - 16
                Repeater {
                    model: menuBox.items
                    Item {
                        id: it
                        required property var modelData
                        width: menuCol.width
                        height: modelData.sep ? 9 : modelData.ws || modelData.snap ? 40 : 34
                        Rectangle { visible: !!it.modelData.sep; anchors.centerIn: parent; width: parent.width - 16; height: 1; color: Theme.ink(0.14) }
                        Rectangle {   // a menu row
                            visible: !it.modelData.sep && !it.modelData.ws && !it.modelData.snap
                            anchors.fill: parent; radius: Theme.r(12)
                            color: rm.containsMouse ? (it.modelData.danger ? "#ff453a" : Theme.ink(0.14)) : "transparent"
                            Row {
                                anchors.verticalCenter: parent.verticalCenter; x: 10; spacing: 10
                                Sym { icon: it.modelData.icon ?? ""; size: 17; anchors.verticalCenter: parent.verticalCenter
                                      color: rm.containsMouse && it.modelData.danger ? "white" : Theme.text }
                                Txt { text: it.modelData.label ?? ""; font.pixelSize: 13; width: menuCol.width - 50; anchors.verticalCenter: parent.verticalCenter
                                      color: rm.containsMouse && it.modelData.danger ? "white" : Theme.text }
                            }
                            MouseArea { id: rm; anchors.fill: parent; hoverEnabled: true; enabled: !it.modelData.sep && !it.modelData.ws && !it.modelData.snap
                                        onClicked: { menuBox.shown = false; it.modelData.fn(); } }
                        }
                        Row {   // place it: to the left / right / top / bottom of the screen (your windows tile, so it takes that side)
                            visible: !!it.modelData.snap
                            anchors.verticalCenter: parent.verticalCenter; x: 10; spacing: 6
                            Txt { text: "Place it"; font.pixelSize: 13; color: Theme.sub; anchors.verticalCenter: parent.verticalCenter; width: 62 }
                            Repeater {
                                model: [["west", "l"], ["east", "r"], ["north", "u"], ["south", "d"]]
                                Rectangle {
                                    required property var modelData
                                    width: 30; height: 22; radius: Theme.r(11)
                                    anchors.verticalCenter: parent.verticalCenter
                                    color: snm.containsMouse ? Theme.ink(0.2) : Theme.ink(0.1)
                                    Sym { anchors.centerIn: parent; icon: parent.modelData[0]; size: 15 }
                                    MouseArea { id: snm; anchors.fill: parent; hoverEnabled: true
                                                onClicked: root.onWin(`hl.dsp.window.move({ direction = "${parent.modelData[1]}", window = $W })`) }
                                }
                            }
                        }
                        Row {   // move to workspace 1-6
                            visible: !!it.modelData.ws
                            anchors.verticalCenter: parent.verticalCenter; x: 10; spacing: 6
                            Txt { text: "Move to"; font.pixelSize: 13; color: Theme.sub; anchors.verticalCenter: parent.verticalCenter; width: 62 }
                            Repeater {
                                model: 6
                                Rectangle {
                                    required property int index
                                    readonly property int ws: Hypr.groupBase(root.wsHere) + index + 1   // this screen's workspace N
                                    readonly property bool here: ws === root.wsHere
                                    width: 22; height: 22; radius: 11
                                    anchors.verticalCenter: parent.verticalCenter
                                    color: here ? Theme.accent : wm.containsMouse ? Theme.ink(0.2) : Theme.ink(0.1)
                                    Txt { anchors.centerIn: parent; text: parent.index + 1; font.pixelSize: 12; font.weight: Font.DemiBold
                                          color: parent.here ? Theme.onAccent : Theme.text }
                                    MouseArea { id: wm; anchors.fill: parent; hoverEnabled: true
                                                onClicked: { menuBox.shown = false; root.onWin(`hl.dsp.window.move({ workspace = ${parent.ws}, follow = false, window = $W })`); } }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
