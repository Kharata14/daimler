import QtQuick
import QtQuick.Layouts
import QtQuick.Shapes
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Widgets
import Quickshell.Hyprland
import Quickshell.Bluetooth
import qs
import qs.services
import qs.components

// Control Center (status pill, right-click the island, or Super+N): toggles, sliders, system
// stats, music, power mode, notifications. The screen behind it blurs (daimler-scrim rule).
// Motion is the design's: panel spring k 240 / c 23 from the top-right corner, then each tile
// springs in 22 ms after the one before.
PanelWindow {
    id: win
    // opens on the screen you're on and stays there while open: following the focused monitor
    // live moved the whole panel between screens as the pointer crossed over (the flicker)
    property var openOn: Hypr.focusedScreen()
    screen: openOn
    anchors { top: true; bottom: true; left: true; right: true }
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "daimler-overlay"
    WlrLayershell.keyboardFocus: Ui.cc ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
    readonly property HoldsKeys holdsKeys: HoldsKeys { on: Ui.cc }
    color: "transparent"
    visible: Ui.cc || pp.value > 0.004

    // shown: open, or a 4-finger swipe is drawing it (Gesture): then the spring tracks the fingers
    readonly property bool live: Ui.cc || Gesture.target === "cc"
    readonly property real follow: Gesture.target === "cc" ? Gesture.follow : -1
    property bool following: false
    onFollowChanged: {
        if (follow >= 0) { following = true; pp.jump(follow); }
        else if (following) { following = false; pp.velocity = Gesture.velocity; pp.running = true; }
    }
    Spring { id: pp; target: win.follow >= 0 ? win.follow : Ui.cc ? 1 : 0; k: 240; c: 23; precision: 0.002 }
    readonly property real p: Math.max(0, Math.min(1, pp.value))
    Binding { target: Stats; property: "watchers"; value: win.live ? 1 : 0 }

    // detail page (hold / right-click Wi-Fi, Bluetooth, the mic, or the volume arrow)
    property string page: ""
    // notifications, grouped by app: one card per app, newest app first. A card shows its newest
    // two; "Show N more" opens the rest.
    property var openGroups: ({})
    function toggleGroup(app) { const g = Object.assign({}, win.openGroups); if (g[app]) delete g[app]; else g[app] = true; win.openGroups = g; }
    readonly property var notifGroups: {
        const order = [], by = {};
        for (const it of Notifs.list) { const k = it.app || it.summary || "?"; if (!by[k]) { by[k] = []; order.push(k); } by[k].push(it); }
        return order.map(k => ({ app: k, items: by[k] }));
    }
    property real nowMs: Date.now()
    Timer { running: Ui.cc; repeat: true; interval: 30000; triggeredOnStart: true; onTriggered: win.nowMs = Date.now() }
    function ago(t) {
        const m = Math.floor((win.nowMs - t) / 60000);
        if (m < 1) return "now"; if (m < 60) return m + "m"; if (m < 24 * 60) return Math.floor(m / 60) + "h";
        const d = new Date(t), y = new Date(win.nowMs); y.setDate(y.getDate() - 1);
        return d.toDateString() === y.toDateString() ? "Yesterday" : Qt.formatDate(d, "d MMM");
    }
    property string shownPage: ""          // stays while the page slides away
    onPageChanged: if (page) shownPage = page
    Spring { id: pg; target: win.page ? 1 : 0; k: 260; c: 26; precision: 0.002 }
    IpcHandler { target: "cc"; function page(name: string): void { if (!Ui.cc) Ui.cc = true; Qt.callLater(() => win.page = name); } }
    Connections { target: Ui; function onCcPageChanged() { if (Ui.ccPage) { const p = Ui.ccPage; Ui.ccPage = ""; Qt.callLater(() => win.page = p); } } }
    onLiveChanged: {
        if (live && pp.value < 0.01) openOn = Hypr.focusedScreen();   // not while it's still closing
        if (live && !following) { win.page = ""; pg.snap(); ph.snap(); }
    }
    Connections { target: Gesture; function onTargetChanged() { if (Gesture.target === "cc") { win.page = ""; pg.snap(); ph.snap(); } } }

    Backdrop { id: bd; screen: win.screen; active: win.live; progress: win.p }   // the blurred screen, fading with the panel
    Rectangle {
        anchors.fill: parent
        color: Theme.light ? Qt.rgba(1, 1, 1, 0.12) : Qt.rgba(0, 0, 0, 0.18)
        opacity: win.p
        MouseArea { anchors.fill: parent; onClicked: Ui.cc = false }
    }
    Widgets { anchors.fill: parent; open: win.live; property Item glassBackdrop: bd.texture }   // clock, calendar, Atlas, battery, music on the blur
    Item { anchors.fill: parent; focus: Ui.cc; Keys.onEscapePressed: { if (win.page) win.page = ""; else Ui.cc = false; } }

    component Tile: Rectangle {
        id: t
        property int idx: 0
        property bool on: false
        property bool armed: false
        property bool holdable: false       // hold / right-click opens a detail page
        property bool heldFired: false
        signal clicked()
        signal held()
        Connections { target: win; function onLiveChanged() { if (win.live) arm.restart(); else { arm.stop(); t.armed = false; } } }
        Timer { id: arm; interval: 30 + t.idx * 22; onTriggered: t.armed = true }
        Spring { id: tp; target: t.armed ? 1 : 0; k: 220; c: 20; precision: 0.001 }
        Spring { id: press; target: tm.pressed ? 0.95 : 1; k: 300; c: 26; precision: 0.001 }
        radius: Theme.r(22)
        property color onColor: Theme.fill
        color: on ? onColor : (tm.containsMouse ? Theme.tileHover : Theme.tile)
        Behavior on color { ColorAnimation { duration: 200 } }
        opacity: Math.max(0, Math.min(1, tp.value))
        scale: (0.94 + 0.06 * tp.value) * press.value
        transform: Translate { y: -14 * (1 - tp.value) }
        MouseArea {
            id: tm; anchors.fill: parent; hoverEnabled: true
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            pressAndHoldInterval: 380
            onPressed: t.heldFired = false
            onPressAndHold: if (t.holdable) { t.heldFired = true; press.kick(2.2); t.held(); }
            onClicked: (m) => { if (m.button === Qt.RightButton) { if (t.holdable) t.held(); } else if (!t.heldFired) t.clicked(); }
        }
    }
    component BigTile: Tile {
        id: bt
        property string icon
        property string label
        property string sub
        Layout.columnSpan: 2; Layout.fillWidth: true; Layout.preferredHeight: 66
        Layout.preferredWidth: 100   // same for both big tiles: they split the row exactly in half
        Row {
            anchors.fill: parent; anchors.leftMargin: 14; spacing: 12
            Rectangle { width: 38; height: 38; radius: 19; anchors.verticalCenter: parent.verticalCenter
                color: bt.on ? (Theme.light ? Qt.rgba(1, 1, 1, 0.24) : Theme.accent) : Theme.ink(0.14)
                Sym { anchors.centerIn: parent; icon: bt.icon; size: 20; fill: true; color: bt.on ? Theme.onAccent : Theme.text } }
            Column { anchors.verticalCenter: parent.verticalCenter; width: parent.width - 66 - (bt.holdable ? 22 : 0)
                Txt { width: parent.width; text: bt.label; font.weight: Font.DemiBold; color: bt.on ? Theme.inverse : Theme.text }
                Txt { width: parent.width; text: bt.sub; font.pixelSize: 12; color: bt.on ? Theme.inverseSub : Theme.sub } }
        }
        Item {   // the arrow: a visible way into the page (holding works anywhere on the tile)
            visible: bt.holdable
            anchors.right: parent.right; width: 34; height: parent.height
            Sym { anchors.centerIn: parent; anchors.horizontalCenterOffset: -4; icon: "chevron_right"; size: 20; color: bt.on ? Theme.inverseSub : Theme.sub }
            MouseArea { anchors.fill: parent; onClicked: bt.held() }
        }
    }
    // a quick toggle: rounded button + its name (and state) under it, One UI style
    component Toggle: Item {
        id: tg
        property int idx: 0
        property bool on: false
        property bool warn: false          // "on" means something's off (mic muted): red, not white
        property bool holdable: false
        property string icon
        property string label
        signal clicked()
        signal held()
        Layout.fillWidth: true; Layout.preferredHeight: 78
        Tile {
            id: tb
            idx: tg.idx; on: tg.on; holdable: tg.holdable
            anchors.horizontalCenter: parent.horizontalCenter
            width: 58; height: 58; radius: Theme.r(20)
            onColor: tg.warn ? "#ff453a" : Theme.fill
            onClicked: tg.clicked()
            onHeld: tg.held()
            Sym { anchors.centerIn: parent; icon: tg.icon; size: 25; fill: tg.on; color: tg.on ? (tg.warn ? "white" : Theme.inverse) : Theme.text }
            Rectangle {   // hold hint: a tiny dot under the icon for buttons with a page
                visible: tg.holdable
                anchors.horizontalCenter: parent.horizontalCenter; anchors.bottom: parent.bottom; anchors.bottomMargin: 6
                width: 4; height: 4; radius: 2; color: tg.on ? Theme.inverseSub : Theme.sub
            }
        }
        Txt {
            anchors.top: tb.bottom; anchors.topMargin: 5
            width: parent.width; horizontalAlignment: Text.AlignHCenter
            text: tg.label; font.pixelSize: 11; font.weight: Font.DemiBold
            color: Theme.sub
            opacity: tb.opacity
        }
    }
    component Slider: Tile {
        id: sl
        property real value: 0
        property string icon
        property string label
        property bool hasMore: false
        signal moved(real v)
        signal more()
        Layout.columnSpan: 4; Layout.fillWidth: true; Layout.preferredHeight: 56
        radius: Theme.r(20); clip: true
        color: Theme.tile
        Spring { id: fillS; target: sl.value; k: 300; c: 26; precision: 0.0005 }
        readonly property real shownValue: drag.pressed ? sl.value : fillS.value
        Row { x: 16; anchors.verticalCenter: parent.verticalCenter; spacing: 10
            Sym { icon: sl.icon; size: 20; fill: true } Txt { text: sl.label; font.weight: Font.DemiBold } }
        Rectangle {
            width: Math.max(sl.radius * 2, sl.width * sl.shownValue); height: parent.height; radius: sl.radius
            color: Theme.fill; clip: true
            Row { x: 16; anchors.verticalCenter: parent.verticalCenter; spacing: 10   // same label, dark, only where the fill is
                Sym { icon: sl.icon; size: 20; fill: true; color: Theme.inverse } Txt { text: sl.label; font.weight: Font.DemiBold; color: Theme.inverse } }
        }
        MouseArea {
            id: drag
            anchors.fill: parent
            preventStealing: true
            onPressed: (m) => sl.moved(Math.max(0, Math.min(1, m.x / width)))
            onPositionChanged: (m) => { if (pressed) sl.moved(Math.max(0, Math.min(1, m.x / width))); }
            onReleased: fillS.jump(sl.value)
            onWheel: (w) => sl.moved(Math.max(0, Math.min(1, sl.value + (w.angleDelta.y > 0 ? 0.05 : -0.05))))
        }
        Item {   // arrow into the Sound page
            visible: sl.hasMore
            anchors.right: parent.right; width: 44; height: parent.height
            Sym { anchors.centerIn: parent; icon: "chevron_right"; size: 22
                  color: sl.shownValue * sl.width > sl.width - 30 ? "#333" : Theme.sub }
            MouseArea { anchors.fill: parent; onClicked: sl.more() }
        }
    }
    component Meter: Column {
        id: m
        property real value: 0
        property string label
        property string sub
        property bool dim: false
        width: (meters.width - 3 * meters.spacing) / 4
        spacing: 3
        Item {
            width: 58; height: 58
            anchors.horizontalCenter: parent.horizontalCenter
            Spring { id: mv; target: m.dim ? 0 : m.value; k: 180; c: 22; precision: 0.0005 }
            Shape {
                anchors.fill: parent
                preferredRendererType: Shape.CurveRenderer
                ShapePath {
                    strokeColor: Theme.ink(0.14); strokeWidth: 6; fillColor: "transparent"; capStyle: ShapePath.RoundCap
                    PathAngleArc { centerX: 29; centerY: 29; radiusX: 25; radiusY: 25; startAngle: 0; sweepAngle: 360 }
                }
                ShapePath {
                    strokeColor: mv.value > 0.85 ? "#ff7070" : Theme.accent; strokeWidth: 6; fillColor: "transparent"; capStyle: ShapePath.RoundCap
                    PathAngleArc { centerX: 29; centerY: 29; radiusX: 25; radiusY: 25; startAngle: -90; sweepAngle: 360 * Math.max(0.002, Math.min(1, mv.value)) }
                }
            }
            Txt { anchors.centerIn: parent; text: m.dim ? "zZ" : Math.round(m.value * 100) + "%"; font.pixelSize: 13; font.weight: Font.DemiBold; color: m.dim ? Theme.sub : Theme.text }
        }
        Txt { anchors.horizontalCenter: parent.horizontalCenter; text: m.label; font.pixelSize: 12; font.weight: Font.DemiBold }
        Txt { anchors.horizontalCenter: parent.horizontalCenter; text: m.sub; font.pixelSize: 11; color: Theme.sub }
    }

    Glass {
        id: panel
        backdrop: bd.texture
        x: parent.width - width - 12
        y: 52
        width: 392
        clip: true
        Spring { id: ph; target: (win.page ? detail.implicitHeight : grid.implicitHeight) + 28; k: 260; c: 26; precision: 0.3 }
        height: ph.value
        radius: Theme.r(30)
        transformOrigin: Item.TopRight
        opacity: Math.min(1, win.p * 1.6)
        scale: 0.9 + 0.1 * pp.value
        transform: Translate { y: -18 * (1 - pp.value) }
        MouseArea { anchors.fill: parent; z: -1 }   // clicks on the panel don't close it

        CcDetail {
            id: detail
            anchors { left: parent.left; right: parent.right; top: parent.top; margins: 14 }
            page: win.shownPage
            active: Ui.cc && win.page !== ""
            visible: pg.value > 0.01
            opacity: Math.max(0, Math.min(1, pg.value * 1.5 - 0.3))
            transform: Translate { x: 40 * (1 - pg.value) }
            onBack: win.page = ""
        }
        GridLayout {
            id: grid
            anchors { left: parent.left; right: parent.right; top: parent.top; margins: 14 }
            enabled: win.page === ""
            visible: pg.value < 0.99
            opacity: Math.max(0, Math.min(1, 1 - pg.value * 1.5))
            transform: Translate { x: -40 * pg.value }
            columns: 4
            rowSpacing: 10; columnSpacing: 10

            BigTile { idx: 0; holdable: true; on: Sys.wifi && !Sys.airplane; icon: on ? "wifi" : "wifi_off"; label: "Wi-Fi"; sub: Tether.usbMain ? "Phone over USB" : on ? (Sys.ssid || "Not connected") : "Off"; onClicked: Sys.toggleWifi(); onHeld: win.page = "wifi" }
            BigTile { idx: 1; holdable: true; on: Sys.bt; icon: "bluetooth"; label: "Bluetooth"; onClicked: Sys.toggleBt(); onHeld: win.page = "bt"
                      readonly property var conn: (Bluetooth.devices?.values ?? []).filter(d => d.connected)
                      sub: !on ? "Off" : conn.length === 1 ? (conn[0].name || conn[0].deviceName) + (conn[0].batteryAvailable ? " · " + Math.round(conn[0].battery * 100) + "%" : "")
                         : conn.length > 1 ? conn.length + " devices" : "On" }

            GridLayout {
                Layout.columnSpan: 4; Layout.fillWidth: true
                columns: 4; rowSpacing: 4; columnSpacing: 0
                Toggle { idx: 2; holdable: true; on: Ui.dnd
                         icon: Ui.focus === "work" ? "work" : Ui.focus === "sleep" ? "bedtime" : "do_not_disturb_on"
                         label: Ui.focus === "work" ? "Work" : Ui.focus === "sleep" ? "Sleep" : Ui.dnd ? "Do not disturb" : "Focus"
                         onClicked: Ui.setFocus(Ui.dnd ? "" : "dnd"); onHeld: win.page = "focus" }
                Toggle { idx: 3; on: Sys.night; icon: "nightlight"; label: "Night light"; onClicked: Sys.toggleNight() }
                Toggle { idx: 4; holdable: true; on: Audio.micMuted; warn: true; icon: Audio.micMuted ? "mic_off" : "mic"
                         label: Audio.micMuted ? "Mic muted" : "Mic on"; onClicked: Audio.toggleMic(); onHeld: win.page = "sound" }
                Toggle { idx: 5; holdable: true; on: !Theme.light; icon: Theme.light ? "light_mode" : "dark_mode"
                         label: Theme.light ? "Light mode" : "Dark mode"; onClicked: Theme.setLight(!Theme.light); onHeld: win.page = "look" }
                Toggle { idx: 6; on: Sys.awake; icon: "coffee"; label: Sys.awake ? "Staying awake" : "Keep awake"; onClicked: Sys.awake = !Sys.awake }
                Toggle { idx: 7; on: Sys.airplane; icon: "flight"; label: "Airplane"; onClicked: Sys.toggleAirplane() }
                Toggle { idx: 8; icon: "screenshot_region"; label: "Screenshot"; onClicked: { Ui.cc = false; Sys.screenshot(); } }
                Toggle { idx: 9; on: Sys.recording; warn: true; icon: Sys.recording ? "stop_circle" : "screen_record"
                         label: Sys.recording ? "Stop recording" : "Record"; onClicked: { Ui.cc = false; Sys.toggleRecording(); } }
                // the third row (Settings › Desktop & dock › Control Center chooses which)
                Toggle { idx: 9; visible: Ui.opt("ccVpn") && Vpn.list.length > 0; on: !!Vpn.active
                         icon: Vpn.active ? "vpn_lock" : "vpn_key"; label: Vpn.busy ? "Connecting…" : Vpn.active ? Vpn.active.name : "VPN"
                         onClicked: Vpn.toggle() }
                Toggle { idx: 9; visible: Ui.opt("ccDev") !== false && (Dev.devPorts.length > 0 || waiting > 0); on: true; icon: Dev.devPorts.length ? "dns" : "rate_review"
                         readonly property int waiting: Dev.reviewsOn ? Dev.reviews.length : 0
                         label: Dev.devPorts.length === 1 ? ":" + Dev.devPorts[0].port : Dev.devPorts.length ? Dev.devPorts.length + " dev servers"
                              : waiting === 1 ? "1 to review" : waiting + " to review"
                         onClicked: { Dev.refreshPorts(); if (Dev.prsOn || Dev.reviewsOn) Dev.refreshPrs(); Dev.loadTried(); Dev.tryMsg = ""; win.page = "dev"; } }
                Toggle { idx: 9; visible: Ui.opt("ccQr") && Sys.wifi && !!Sys.ssid; icon: "qr_code"; label: "Share Wi-Fi"
                         onClicked: Qr.wifi() }
                Toggle { idx: 9; visible: Ui.opt("ccDictate") && Ui.opt("dictate"); on: Dictate.stage !== ""; icon: "mic"; label: Dictate.stage === "listening" ? "Listening…" : "Voice typing"
                         onClicked: { Ui.cc = false; Dictate.toggle(); } }
                Toggle { idx: 9; visible: Ui.opt("ccScan") && Ui.opt("qrScan"); icon: "qr_code_scanner"; label: "Scan QR"
                         onClicked: { Ui.cc = false; Qr.scan(); } }
            }

            Slider { idx: 10; icon: "light_mode"; label: "Brightness"; value: Bright.value; onMoved: (v) => Bright.set(v) }
            Slider { idx: 11; icon: Audio.muted ? "volume_off" : "volume_up"; label: "Volume"; value: Audio.volume; onMoved: (v) => Audio.set(v)
                     hasMore: true; onMore: win.page = "sound"; holdable: true; onHeld: win.page = "sound" }

            Tile {   // system stats
                idx: 12
                Layout.columnSpan: 4; Layout.fillWidth: true; Layout.preferredHeight: 112
                Row {
                    id: meters
                    anchors.fill: parent; anchors.margins: 12
                    spacing: 6
                    Meter { label: "CPU"; value: Stats.cpu; sub: Stats.cpuTemp ? Math.round(Stats.cpuTemp) + "°C" : "" }
                    Meter { label: "RAM"; value: Stats.ramUsed / Stats.ramTotal; sub: Stats.ramUsed.toFixed(1) + " / " + Math.round(Stats.ramTotal) + " GB" }
                    Meter { label: "GPU"; value: Stats.gpu; sub: Stats.gpuTemp ? Math.round(Stats.gpuTemp) + "°C" : "integrated" }
                    Meter { label: "RTX 4050"; visible: Stats.nvState !== ""; dim: Stats.nvState !== "active"; value: Stats.nv
                            sub: Stats.nvState === "active" ? Math.round(Stats.nvTemp) + "°C · " + Stats.nvMem.toFixed(1) + " GB" : "asleep" }
                }
            }

            Tile {   // music
                idx: 13
                visible: Media.has
                Layout.columnSpan: 4; Layout.fillWidth: true; Layout.preferredHeight: 76
                RowLayout {
                    anchors.fill: parent; anchors.leftMargin: 12; anchors.rightMargin: 8
                    spacing: 12
                    ClippingRectangle { Layout.preferredWidth: 52; Layout.preferredHeight: 52; radius: Theme.r(12); color: "#333"
                        Image { anchors.fill: parent; source: Media.art; fillMode: Image.PreserveAspectCrop }
                        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: { Media.open(); Ui.cc = false; } } }   // open the player
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 2
                        Txt { Layout.fillWidth: true; text: Media.title; font.weight: Font.DemiBold }
                        Txt { Layout.fillWidth: true; text: Media.artist; font.pixelSize: 12; color: Theme.sub }
                        Rectangle {   // progress; click to jump
                            Layout.fillWidth: true; Layout.preferredHeight: 4; Layout.topMargin: 5
                            visible: Media.length > 0
                            radius: Theme.r(2); color: Theme.ink(0.16)
                            Rectangle { width: parent.width * Math.min(1, Media.position / Math.max(1, Media.length)); height: 4; radius: 2; color: Theme.text }
                            MouseArea { anchors.fill: parent; anchors.margins: -6; enabled: Media.canSeek; onClicked: (m) => Media.seek(Math.max(0, Math.min(1, (m.x - 6) / (width - 12)))) }
                        }
                    }
                    Repeater {
                        model: [["skip_previous", () => Media.prev()], [Media.playing ? "pause" : "play_arrow", () => Media.toggle()], ["skip_next", () => Media.next()]]
                        Item { required property var modelData; Layout.preferredWidth: 34; Layout.preferredHeight: 52
                            Sym { anchors.centerIn: parent; icon: parent.modelData[0]; size: 26; fill: true }
                            MouseArea { anchors.fill: parent; onClicked: parent.modelData[1]() } }
                    }
                }
            }

            RowLayout {   // power mode + Settings: their own row, so they don't skew the grid's columns
            Layout.columnSpan: 4; Layout.fillWidth: true
            spacing: 10
            Tile {   // power mode: a pill that slides between the three
                idx: 14
                Layout.fillWidth: true; Layout.preferredHeight: 46
                radius: Theme.r(16)
                Item {
                    id: seg
                    anchors.fill: parent; anchors.margins: 4
                    readonly property var modes: [["power-saver", "Quiet"], ["balanced", "Balanced"], ["performance", "Performance"]]
                    readonly property int cur: Math.max(0, modes.findIndex(m => m[0] === Sys.profile))
                    Spring { id: segX; target: seg.cur * seg.width / 3; k: 300; c: 26; precision: 0.2 }
                    Rectangle { x: segX.value; width: seg.width / 3; height: seg.height; radius: Theme.r(12); color: Theme.fill }
                    Row {
                        anchors.fill: parent
                        Repeater {
                            model: seg.modes
                            Item {
                                required property var modelData
                                required property int index
                                width: seg.width / 3; height: seg.height
                                Txt { anchors.centerIn: parent; text: parent.modelData[1]; font.pixelSize: 13; font.weight: Font.DemiBold
                                      color: seg.cur === parent.index ? Theme.inverse : Theme.sub
                                      Behavior on color { ColorAnimation { duration: 200 } } }
                                MouseArea { anchors.fill: parent; onClicked: Sys.setProfile(parent.modelData[0]) }
                            }
                        }
                    }
                }
            }

            Tile {   // Daimler Settings
                idx: 15
                Layout.preferredWidth: 46; Layout.preferredHeight: 46
                radius: Theme.r(16)
                onClicked: Ui.openSettings("")
                Sym { anchors.centerIn: parent; icon: "settings"; size: 22; fill: true }
            }
            }

            Item {   // notifications header (grouped by app, newest app first; tap a stack to open it)
                Layout.columnSpan: 4; Layout.fillWidth: true; Layout.preferredHeight: 26
                visible: Notifs.list.length > 0
                Txt { anchors.left: parent.left; anchors.leftMargin: 6; anchors.verticalCenter: parent.verticalCenter; text: "Notifications"; font.weight: Font.DemiBold; color: Theme.sub }
                Txt { anchors.right: parent.right; anchors.rightMargin: 6; anchors.verticalCenter: parent.verticalCenter; text: "Clear all"; color: Theme.accent; font.pixelSize: 13
                      MouseArea { anchors.fill: parent; anchors.margins: -6; onClicked: { Notifs.clear(); win.openGroups = ({}); } } }
            }
            ListView {
                Layout.columnSpan: 4; Layout.fillWidth: true
                Layout.preferredHeight: Math.min(contentHeight, 340)
                visible: Notifs.list.length > 0
                clip: true; spacing: 10
                boundsBehavior: Flickable.StopAtBounds
                model: win.notifGroups
                add: Transition { NumberAnimation { property: "opacity"; from: 0; to: 1; duration: 200 } }
                displaced: Transition { NumberAnimation { property: "y"; duration: 240; easing.type: Easing.OutCubic } }
                delegate: Rectangle {
                    id: gr
                    required property var modelData
                    readonly property var items: modelData.items
                    readonly property bool open: !!win.openGroups[modelData.app]
                    readonly property var shown: open ? items : items.slice(0, 2)
                    width: ListView.view.width; height: gcol.implicitHeight + 6
                    radius: Theme.r(18); color: Theme.tile
                    Column {
                        id: gcol
                        y: 2; width: parent.width
                        // the app: icon, name, how many; show all / less; clear them
                        Item {
                            width: parent.width; height: 34
                            IconImage { id: gIcon; x: 14; anchors.verticalCenter: parent.verticalCenter; implicitSize: 18
                                        source: Quickshell.iconPath(gr.items[0]?.icon || (gr.modelData.app || "").toLowerCase(), "dialog-information") }
                            Txt { anchors.left: gIcon.right; anchors.leftMargin: 8; anchors.right: gTools.left; anchors.rightMargin: 8
                                  anchors.verticalCenter: parent.verticalCenter; elide: Text.ElideRight
                                  text: (gr.modelData.app || "Notifications") + (gr.items.length > 1 ? "  ·  " + gr.items.length : "")
                                  font.pixelSize: 12; font.weight: Font.DemiBold; color: Theme.sub }
                            Row {
                                id: gTools
                                anchors.right: parent.right; anchors.rightMargin: 12; anchors.verticalCenter: parent.verticalCenter; spacing: 14
                                Txt { visible: gr.open && gr.items.length > 2; text: "Show less"; color: Theme.accent; font.pixelSize: 12; anchors.verticalCenter: parent.verticalCenter
                                      MouseArea { anchors.fill: parent; anchors.margins: -6; onClicked: win.toggleGroup(gr.modelData.app) } }
                                Sym { icon: "close"; size: 16; color: Theme.sub; anchors.verticalCenter: parent.verticalCenter
                                      MouseArea { anchors.fill: parent; anchors.margins: -6; onClicked: Notifs.dismissApp(gr.modelData.app) } }
                            }
                        }
                        Repeater {
                            model: gr.shown
                            Item {
                                id: row
                                required property var modelData
                                required property int index
                                readonly property bool pic: /^(\/|file:|image:)/.test(modelData.image || "")
                                width: gcol.width; height: rc.implicitHeight + 16
                                Rectangle { visible: row.index > 0; x: 14; width: parent.width - 28; height: 1; color: Theme.ink(0.08) }
                                Rectangle { anchors.fill: parent; anchors.leftMargin: 4; anchors.rightMargin: 4; radius: Theme.r(14)
                                            color: rm.containsMouse ? Theme.ink(0.05) : "transparent" }
                                MouseArea {   // what clicking the popup does (open the chat …)
                                    id: rm; anchors.fill: parent; hoverEnabled: true
                                    onClicked: { try { (row.modelData.n?.actions ?? []).find(a => a.identifier === "default")?.invoke(); } catch (e) {}
                                                 Notifs.dismiss(row.modelData.id); }
                                }
                                ClippingRectangle {
                                    id: rPic
                                    visible: row.pic
                                    x: 14; y: 9; width: 32; height: 32; radius: 16; color: Theme.ink(0.06)
                                    Image { anchors.fill: parent; source: row.pic ? row.modelData.image : ""; fillMode: Image.PreserveAspectCrop; asynchronous: true }
                                }
                                Column {
                                    id: rc
                                    x: row.pic ? 56 : 14; y: 8; width: parent.width - x - 14
                                    spacing: 1
                                    Item { width: parent.width; height: rSum.implicitHeight
                                        Txt { id: rSum; width: parent.width - rAgo.width - 8; text: row.modelData.summary || row.modelData.app || ""
                                              font.weight: Font.DemiBold; font.pixelSize: 13; elide: Text.ElideRight }
                                        Txt { id: rAgo; anchors.right: parent.right; visible: !rm.containsMouse; text: win.ago(row.modelData.time); font.pixelSize: 11; color: Theme.sub }
                                        Sym { anchors.right: parent.right; visible: rm.containsMouse; icon: "close"; size: 16; color: Theme.sub
                                              MouseArea { anchors.fill: parent; anchors.margins: -8; onClicked: Notifs.dismiss(row.modelData.id) } } }
                                    Txt { visible: text !== ""; width: parent.width; text: row.modelData.body || ""; font.pixelSize: 12; color: Theme.sub
                                          wrapMode: Text.Wrap; maximumLineCount: 2; elide: Text.ElideRight }
                                }
                            }
                        }
                        Item {   // the rest of this app's
                            visible: !gr.open && gr.items.length > 2
                            width: parent.width; height: 30
                            Rectangle { x: 14; width: parent.width - 28; height: 1; color: Theme.ink(0.08) }
                            Txt { x: 14; anchors.verticalCenter: parent.verticalCenter; text: "Show " + (gr.items.length - 2) + " more"; color: Theme.accent; font.pixelSize: 12 }
                            MouseArea { anchors.fill: parent; onClicked: win.toggleGroup(gr.modelData.app) }
                        }
                    }
                }
            }
        }
    }
}
