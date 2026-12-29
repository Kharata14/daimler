import QtQuick
import QtQuick.Shapes
import Quickshell
import Quickshell.Wayland
import Quickshell.Widgets
import qs
import qs.services
import qs.components

// The dock: pinned + running apps, magnifying around the pointer. All motion uses the design's
// springs: magnification k 300/c 26, launch bounce = an impulse of -650 px/s on a k 320/c 12
// spring (so it really bounces), slide in/out k 220/c 22.
// Auto-hide (default, toggle in Control Center): it slides away while windows are open; push the
// pointer to the bottom edge to bring it back. On an empty workspace it stays visible.
Variants {
    model: Quickshell.screens
    PanelWindow {
        id: win
        required property var modelData
        screen: modelData
        anchors { bottom: true; left: true; right: true }
        implicitHeight: 200
        exclusiveZone: Ui.dockAutoHide || Ui.barHidden ? 0 : 84
        WlrLayershell.layer: WlrLayer.Top
        WlrLayershell.namespace: "daimler-dock"
        color: "transparent"
        // Settings > Display can keep the dock to one screen (if that screen is connected)
        readonly property bool here: Ui.dockOn === "all" || modelData.name === Ui.dockOn || !Quickshell.screens.some(s => s.name === Ui.dockOn)
        visible: !Ui.locked && here
        mask: Region {
            item: hit
            Region { item: edge }
        }

        readonly property real base: 50
        readonly property real gap: 10
        property real mx: -1e4                      // pointer x relative to the dock's centre
        readonly property bool hovering: dockMouse.containsMouse
        property string menuFor: ""
        property real menuX: 0                      // screen x the menu points at
        property bool hold: false                   // the pointer is (or just was) on the dock / edge
        // drag an app along the dock to move it: the others slide out of the way
        property string dragKey: ""
        property int dragFrom: -1
        property real dragDx: 0
        readonly property real slot: base + gap
        readonly property int appCount: items.filter(it => it.kind === "app").length
        readonly property int dragTo: dragKey === "" ? -1 : Math.max(0, Math.min(appCount - 1, dragFrom + Math.round(dragDx / slot)))
        function dropDrag() {
            if (dragKey === "") return;
            const apps = items.filter(it => it.kind === "app");
            const pinnedBefore = apps.filter(it => it.pin).length;
            const k = dragKey, to = dragTo, moved = apps[dragFrom];
            apps.splice(dragFrom, 1); apps.splice(to, 0, moved);
            // dropped among the pinned apps: it's pinned (a running app becomes a pinned one)
            const keep = [];
            for (const it of apps) {
                const p = it.pin || (it.key === k && to <= pinnedBefore ? it.key : "");
                if (p && !keep.includes(p)) keep.push(p);
            }
            const hiddenPins = Pins.list.filter(x => !keep.includes(x));   // pins with no entry right now stay
            dragKey = ""; dragFrom = -1; dragDx = 0;
            Pins.setList([...keep, ...hiddenPins]);
        }

        // a browser with several profiles: "<app>#<profile>", an icon for each (services/Browsers.qml)
        function keyOf(c) {
            const id = Pins.entry(c.class || c.initialClass || "")?.id ?? (c.class || "").toLowerCase(), p = Browsers.of(c);
            return p ? id + "#" + p.id : id;
        }
        readonly property var running: {
            const m = {};
            for (const c of Hypr.clients) { if (!c.mapped && c.mapped !== undefined) continue; const k = keyOf(c); (m[k] = m[k] || []).push(c); }
            return m;
        }
        readonly property bool emptyWs: { const ws = Hypr.wsOn(modelData); return !Hypr.clients.some(c => c.workspace?.id === ws); }
        readonly property bool shown: !Ui.barHidden && (!Ui.dockAutoHide || hold || menuFor !== "" || dragKey !== "" || emptyWs)
        // the dock's apps: pinned, then running ones. Rebuilt only when that list really changes
        // (not on every window event), so the icons aren't torn down and made again each time
        // Each line is "key<tab>the pin it stands for". A pinned browser with several profiles gives its
        // place to the profiles that are open; pinning a profile keeps that one there for good.
        readonly property string itemsKey: {
            const open = Object.keys(running), out = [], done = new Set();
            const add = (k, pin) => { if (!done.has(k)) { done.add(k); out.push(k + "\t" + pin); } };
            for (const k of Pins.list) {
                const [id, p] = Browsers.split(k);
                if (p) { if (Browsers.ofKey(k) || running[k]) add(k, k); continue; }
                const mine = open.filter(o => o.startsWith(id + "#")).sort(), own = Pins.list.some(x => x.startsWith(id + "#") && Browsers.ofKey(x));
                if (running[k] || (!mine.length && !own)) add(k, k);
                if (!own) for (const o of mine) add(o, k);
            }
            for (const k of open) add(k, "");
            return out.join("\n");
        }
        property var items: []
        function buildItems() {
            const out = (itemsKey ? itemsKey.split("\n") : []).map(l => { const [k, pin] = l.split("\t"); return { kind: "app", key: k, pin: pin }; });
            out.push({ kind: "sep", key: "|" });
            if (Atlas.enabled) out.push({ kind: "atlas", key: "atlas" });
            out.push({ kind: "search", key: "search" });
            items = out;
        }
        onItemsKeyChanged: buildItems()
        Connections { target: Atlas; function onEnabledChanged() { win.buildItems(); } }
        Component.onCompleted: buildItems()
        // where each item's centre sits when nothing is magnified (so magnification can't feed back on itself)
        readonly property var rests: {
            const w = items.map(it => it.kind === "sep" ? 1 : base);
            const total = w.reduce((a, b) => a + b, 0) + gap * (w.length - 1);
            let x = -total / 2; const r = [];
            for (const ww of w) { r.push(x + ww / 2); x += ww + gap; }
            return r;
        }
        function start(key) { const [id, p] = Browsers.split(key); Browsers.launch(id, p); }
        function activate(it, cell) {
            const wins = (running[it.key] || []).slice().sort((a, b) => a.focusHistoryID - b.focusHistoryID);
            if (!wins.length) { win.start(it.key); cell.bounce(); return; }
            if (wins[0].focusHistoryID === 0 && wins.length > 1) Hypr.focusAddr(wins[wins.length - 1].address);
            else Hypr.focusAddr(wins[0].address);
        }

        Spring { id: rv; target: win.shown ? 1 : 0; k: 220; c: 22; precision: 0.001 }
        Timer { id: hideTimer; interval: 450; onTriggered: win.hold = false }

        Item {   // the bottom edge: touching it brings the dock back
            id: edge
            visible: Ui.dockAutoHide && !Ui.barHidden
            x: (win.width - width) / 2; width: Math.max(body.width + 200, win.width * 0.5)
            y: win.height - 4; height: 4
            HoverHandler { onHoveredChanged: if (hovered) { hideTimer.stop(); win.hold = true; } }
        }

        Item {   // what takes the pointer: the dock body, plus room above it while icons are magnified
            id: hit
            x: body.x; width: body.width
            y: body.y - (win.hovering || win.dragKey !== "" ? 84 : 0)
            height: body.height + (win.hovering || win.dragKey !== "" ? 84 : 0) + 10
        }

        Glass {
            id: body
            height: 72; radius: Theme.r(26)
            width: row.width + 24
            x: (win.width - width) / 2
            readonly property real shownY: win.height - height - 10
            y: (win.height + 10) + (shownY - (win.height + 10)) * rv.value
        }

        MouseArea {
            id: dockMouse
            anchors.fill: hit
            hoverEnabled: true
            acceptedButtons: Qt.NoButton
            onEntered: { hideTimer.stop(); win.hold = true; }
            onPositionChanged: (m) => win.mx = m.x + hit.x - win.width / 2
            onExited: { win.mx = -1e4; if (Ui.dockAutoHide) hideTimer.restart(); }
        }

        Row {
            id: row
            spacing: win.gap
            anchors.horizontalCenter: body.horizontalCenter
            anchors.bottom: body.bottom; anchors.bottomMargin: 11
            Repeater {
                model: win.items
                Item {
                    id: cell
                    required property var modelData
                    required property int index
                    readonly property bool sep: modelData.kind === "sep"
                    readonly property real d: Math.abs(win.mx - (win.rests[index] ?? 0))
                    readonly property var entry: modelData.kind === "app" ? Pins.entry(modelData.key) : null
                    readonly property var profile: modelData.kind === "app" ? Browsers.ofKey(modelData.key) : null
                    readonly property int nwin: (win.running[modelData.key] || []).length
                    readonly property real s: sc.value
                    // the design's magnification: a gaussian bump around the pointer
                    Spring { id: sc; target: cell.sep ? 1 : 1 + 0.62 * Math.exp(-Math.pow(cell.d / 88, 2)); k: 300; c: 26; precision: 0.0005 }
                    Spring { id: lift; target: 0; k: 320; c: 12; precision: 0.05 }
                    Timer { id: secondHop; interval: 520; onTriggered: lift.kick(-520) }
                    function bounce() { lift.kick(-650); secondHop.restart(); }
                    width: sep ? 1 : win.base * s
                    height: win.base
                    readonly property bool isApp: modelData.kind === "app"
                    readonly property bool dragged: win.dragKey !== "" && win.dragKey === modelData.key
                    readonly property real shift: !isApp || win.dragKey === "" || dragged ? 0
                        : (win.dragFrom < index && index <= win.dragTo) ? -win.slot
                        : (win.dragTo <= index && index < win.dragFrom) ? win.slot : 0
                    Spring { id: sh; target: cell.shift; k: 380; c: 34; precision: 0.2 }
                    z: dragged ? 10 : 0
                    transform: Translate { x: cell.dragged ? win.dragDx : sh.value }

                    Rectangle { visible: cell.sep; width: 1; height: 42; anchors.centerIn: parent; color: Theme.ink(0.25) }

                    Item {
                        id: icon
                        visible: !cell.sep
                        width: win.base; height: win.base
                        anchors.horizontalCenter: parent.horizontalCenter
                        anchors.bottom: parent.bottom
                        transformOrigin: Item.Bottom
                        scale: cell.s
                        transform: Translate { y: -(cell.s - 1) * 20 + lift.value }

                        AppIcon {
                            visible: cell.modelData.kind === "app"
                            anchors.fill: parent
                            source: Quickshell.iconPath(cell.entry?.icon || cell.modelData.key, "application-x-executable")
                        }
                        ProfileBadge { profile: cell.profile; size: 22; anchors.right: parent.right; anchors.bottom: parent.bottom; anchors.margins: -3 }
                        Item {   // Atlas: the design's dark tile with a soft light, and the glowing orb
                            visible: cell.modelData.kind === "atlas"
                            anchors.fill: parent
                            Shape {
                                anchors.fill: parent
                                preferredRendererType: Shape.CurveRenderer
                                ShapePath {
                                    strokeWidth: -1
                                    fillGradient: RadialGradient {
                                        centerX: 25; centerY: 20; centerRadius: 42; focalX: 25; focalY: 20; focalRadius: 0
                                        GradientStop { position: 0; color: "#2d2d38" }
                                        GradientStop { position: 1; color: "#09090d" }
                                    }
                                    PathRectangle { x: 0; y: 0; width: 50; height: 50; radius: Theme.r(14) }
                                }
                            }
                            Orb { anchors.centerIn: parent; size: 26; active: Atlas.mode !== ""; animate: rv.value > 0.01 }
                        }
                        Rectangle {   // search / all apps
                            visible: cell.modelData.kind === "search"
                            anchors.fill: parent; radius: Theme.r(14)
                            gradient: Gradient { GradientStop { position: 0; color: "#f3f3f7" } GradientStop { position: 1; color: "#b9bac5" } }
                            Sym { anchors.centerIn: parent; icon: "apps"; size: 28; color: "#24242c" }
                        }
                    }
                    Rectangle {   // running dot
                        visible: cell.nwin > 0
                        width: cell.nwin > 1 ? 10 : 4; height: 4; radius: 2
                        color: Theme.text; opacity: 0.85
                        anchors.horizontalCenter: parent.horizontalCenter
                        anchors.top: parent.bottom; anchors.topMargin: 4
                    }
                    MouseArea {
                        anchors.fill: parent
                        enabled: !cell.sep
                        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
                        preventStealing: true
                        property real pressX: 0
                        property bool moved: false
                        onPressed: (m) => { pressX = mapToItem(null, m.x, 0).x; moved = false; }
                        onPositionChanged: (m) => {
                            if (!cell.isApp || !(pressedButtons & Qt.LeftButton)) return;
                            const dx = mapToItem(null, m.x, 0).x - pressX;
                            if (!moved && Math.abs(dx) < 8) return;
                            if (!moved) { moved = true; win.mx = -1e4; win.hold = true; win.dragFrom = cell.index; win.dragKey = cell.modelData.key; }
                            win.dragDx = dx;
                        }
                        onReleased: if (moved) win.dropDrag()
                        onCanceled: { win.dragKey = ""; win.dragFrom = -1; win.dragDx = 0; }
                        onClicked: (m) => {
                            if (moved) return;
                            const k = cell.modelData.kind;
                            if (k === "atlas") { Quickshell.execDetached([Theme.home + "/.local/bin/atlas", "--toggle"]); cell.bounce(); return; }
                            if (k === "search") { Ui.open("search"); return; }
                            if (m.button === Qt.RightButton) { win.menuX = cell.mapToItem(null, cell.width / 2, 0).x; win.menuFor = win.menuFor === cell.modelData.key ? "" : cell.modelData.key; return; }
                            if (m.button === Qt.MiddleButton) { win.start(cell.modelData.key); cell.bounce(); return; }
                            win.activate(cell.modelData, cell);
                        }
                    }

                    Glass {   // name above the icon, rides on top of the magnified icon
                        id: tipBox
                        strong: true
                        sheen: false
                        readonly property bool on: win.hovering && cell.d < 30 && !cell.sep && win.menuFor === "" && win.dragKey === ""
                        Spring { id: tipY; target: tipBox.on ? 0 : 6; k: 300; c: 26; precision: 0.05 }
                        visible: opacity > 0.01
                        opacity: on ? 1 : 0
                        Behavior on opacity { NumberAnimation { duration: 200 } }
                        height: 28; radius: Theme.r(10)
                        width: tip.implicitWidth + 22
                        anchors.horizontalCenter: parent.horizontalCenter
                        y: (win.base - win.base * cell.s - (cell.s - 1) * 20) - 8 - height + tipY.value + lift.value
                        Txt { id: tip; anchors.centerIn: parent; font.pixelSize: 13; font.weight: Font.Medium
                              text: cell.modelData.kind === "atlas" ? "Atlas" : cell.modelData.kind === "search" ? "Search" : (cell.entry?.name ?? cell.modelData.key) + (cell.profile ? " · " + cell.profile.name : "") }
                    }
                }
            }
        }

        // ---------------------------------------------------------------- right-click menu
        // In its own small window on the overlay layer (the dock's window is too short for it, and
        // resizing a blurred layer stutters); a clear full-screen window under it closes it on any click.
        function closeMenu() { win.menuFor = ""; if (Ui.dockAutoHide) hideTimer.restart(); }
        property string menuShownFor: ""            // keeps the text while it fades out
        onMenuForChanged: if (menuFor !== "") menuShownFor = menuFor
        Spring { id: ms; target: win.menuFor !== "" ? 1 : 0; k: win.menuFor !== "" ? 340 : 700; c: win.menuFor !== "" ? 27 : 54; precision: 0.004 }
        readonly property bool menuUp: win.menuFor !== "" || ms.value > 0.01

        PanelWindow {   // catches the click that closes it
            screen: win.modelData
            visible: win.menuFor !== ""
            anchors { top: true; bottom: true; left: true; right: true }
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.layer: WlrLayer.Top
            WlrLayershell.namespace: "daimler-catcher"
            color: "transparent"
            MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons; onPressed: win.closeMenu() }
        }
        PanelWindow {
            id: menuWin
            screen: win.modelData
            visible: win.menuUp && !Ui.locked
            anchors { bottom: true; left: true }
            margins {
                left: Math.max(4, Math.min(win.width - menu.width - 12, win.menuX - menu.width / 2 - 4))
                bottom: win.height - body.shownY + 6
            }
            exclusionMode: ExclusionMode.Ignore
            implicitWidth: menu.width + 8; implicitHeight: menu.height + 8
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "daimler-menu"
            WlrLayershell.keyboardFocus: win.menuFor !== "" ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
            readonly property HoldsKeys holdsKeys: HoldsKeys { on: win.menuFor !== "" }
            color: "transparent"
            Glass {
                id: menu
                strong: true
                readonly property var entry: Pins.entry(win.menuShownFor)
                readonly property var profile: Browsers.ofKey(win.menuShownFor)
                // this profile's icon is here because its browser is in the dock
                readonly property string stand: { const it = win.items.find(x => x.key === win.menuShownFor); return it?.pin && it.pin !== it.key ? it.pin : ""; }
                readonly property bool running: (win.running[win.menuShownFor] || []).length > 0
                x: 4; y: 4
                radius: Theme.r(16)
                width: 200; height: col.implicitHeight + 12
                transformOrigin: Item.Bottom
                scale: 0.92 + 0.08 * ms.value
                opacity: win.menuFor !== "" ? Math.min(1, ms.value * 1.4) : ms.value * ms.value
                focus: true
                Keys.onEscapePressed: win.closeMenu()
                Column {
                    id: col
                    anchors.fill: parent; anchors.margins: 6
                    Txt { width: parent.width; leftPadding: 10; topPadding: 6; bottomPadding: 6; text: (menu.entry?.name ?? win.menuShownFor) + (menu.profile ? " · " + menu.profile.name : "")
                          font.pixelSize: 12; font.weight: Font.DemiBold; color: Theme.sub }
                    Repeater {
                        model: [
                            { t: Pins.has(win.menuShownFor) ? "Unpin from dock" : menu.profile ? "Keep this profile" : "Keep in dock", i: "keep", f: () => Pins.toggle(win.menuShownFor) },
                            ...(menu.stand ? [{ t: "Unpin the browser", i: "keep_off", f: () => Pins.toggle(menu.stand) }] : []),
                            { t: "New window", i: "add", f: () => win.start(win.menuShownFor) },
                            ...(menu.running ? [{ t: "Quit", i: "close", f: () => { for (const w of (win.running[win.menuShownFor] || [])) Hypr.dispatch(`hl.dsp.window.close({ window = "address:${w.address}" })`); } }] : [])
                        ]
                        Rectangle {
                            id: mi
                            required property var modelData
                            width: col.width; height: 36; radius: Theme.r(10)
                            color: mm.containsMouse ? Theme.tileHover : "transparent"
                            Row { anchors.fill: parent; anchors.leftMargin: 10; spacing: 10
                                Sym { icon: mi.modelData.i; size: 18; anchors.verticalCenter: parent.verticalCenter }
                                Txt { text: mi.modelData.t; anchors.verticalCenter: parent.verticalCenter } }
                            MouseArea { id: mm; anchors.fill: parent; hoverEnabled: true; onClicked: { mi.modelData.f(); win.closeMenu(); } }
                        }
                    }
                    Txt { width: parent.width; leftPadding: 10; topPadding: 4; bottomPadding: 4; text: "Tip: drag icons to move them"
                          font.pixelSize: 11; color: Theme.sub }
                }
            }
        }
    }
}
