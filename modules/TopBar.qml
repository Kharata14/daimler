import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Widgets
import Quickshell.Services.SystemTray
import qs
import qs.services
import qs.components

// Top of every screen: workspace dots (left), the island (centre), status + tray (right).
Variants {
    model: Quickshell.screens
    PanelWindow {
        id: win
        required property var modelData
        screen: modelData
        // this screen's workspace and the ones with windows on this screen
        readonly property int wsHere: Hypr.wsOn(modelData)
        readonly property string myWsKey: {
            if (Quickshell.screens.length < 2) return Hypr.occupiedKey;
            const mid = Hypr.monOf(modelData)?.id;
            const s = new Set(Hypr.clients.filter(c => c.monitor === mid && c.workspace?.id > 0).map(c => c.workspace.id));
            s.add(wsHere);
            return [...s].sort((a, b) => a - b).join(",");
        }
        property var myWs: []
        onMyWsKeyChanged: myWs = myWsKey.split(",").map(Number)
        Component.onCompleted: myWs = myWsKey.split(",").map(Number)
        anchors { top: true; left: true; right: true }
        implicitHeight: 380
        exclusiveZone: Ui.barHidden ? 0 : 48
        WlrLayershell.layer: WlrLayer.Top
        WlrLayershell.namespace: "daimler-top"
        // replying to a phone message on the island: it takes the keyboard until you send or press Esc
        WlrLayershell.keyboardFocus: Ui.islandTyping && island.focusedScreen ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
        color: "transparent"
        visible: !Ui.locked
        // only the drawn parts take clicks; everything else falls through to your windows
        mask: Region {
            item: island
            Region { item: pager }
            Region { item: status }
            Region { item: appBar.present ? appBar : null }
            Region { item: Ui.barHidden ? null : dropZone }
            Region { item: privacy.visible ? privacy : null }
            Region { item: bubble.visible ? bubble : null }
            Region { item: phoneBtn.visible ? phoneBtn : null }
        }

        // While the island is expanded (music controls, timer): clicking anywhere else collapses it,
        // like tapping outside an iPhone's island. A transparent full-screen layer with a hole
        // where the island is, so the island itself still gets its clicks.
        PanelWindow {
            screen: win.screen
            anchors { top: true; bottom: true; left: true; right: true }
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.layer: WlrLayer.Top
            WlrLayershell.namespace: "daimler-catcher"
            color: "transparent"
            visible: (Ui.mediaBig || Ui.timerBig || appBar.menu.shown || island.shelfOpen) && !Ui.locked && !Ui.islandDrag
            mask: Region {
                x: 0; y: 0; width: 100000; height: 100000
                Region { intersection: Intersection.Subtract; item: island }
                Region { intersection: Intersection.Subtract; item: appBar.menu.shown ? appBar : null }
            }
            MouseArea {
                anchors.fill: parent
                acceptedButtons: Qt.AllButtons
                onPressed: { Ui.mediaBig = false; Ui.timerBig = false; Ui.shelf = false; appBar.menu.shown = false; }
            }
        }

        // ---------------------------------------------------------------- workspace dots
        Glass {
            id: pager
            visible: Ui.opt("barDots")        // Settings › Top bar
            x: 12
            Spring { id: pagerY; target: Ui.barHidden ? -50 : 8; k: 220; c: 22; precision: 0.2 }
            y: pagerY.value
            height: 34; radius: Theme.r(17)
            width: dots.implicitWidth + 26
            Row {
                id: dots
                anchors.centerIn: parent
                spacing: 6
                Repeater {
                    model: win.myWs
                    Rectangle {
                        id: pip
                        required property int modelData
                        readonly property bool on: modelData === win.wsHere
                        Spring { id: pw; target: pip.on ? 26 : 8; k: 300; c: 26; precision: 0.05 }
                        width: pw.value; height: 8; radius: 4
                        anchors.verticalCenter: parent.verticalCenter
                        color: on ? Theme.accent : Theme.ink(0.45)
                        Behavior on color { ColorAnimation { duration: 250 } }
                        MouseArea { anchors.fill: parent; anchors.margins: -8; onClicked: Hypr.focusWs(parent.modelData) }
                    }
                }
            }
            MouseArea {
                anchors.fill: parent; z: -1
                onWheel: (w) => Hypr.dispatch(`hl.dsp.focus({ workspace = "${w.angleDelta.y > 0 ? "r-1" : "r+1"}" })`)
            }
        }

        // ---------------------------------------------------------------- the focused app
        AppBar {
            id: appBar
            visible: Ui.opt("barApp")
            x: pager.visible ? pager.x + pager.width + 8 : 12
            y: pagerY.value
            maxWidth: Math.max(0, island.x - 16 - x)
            screenRef: win.screen
        }

        // ---------------------------------------------------------------- island
        Spring { id: islandY; target: Ui.barHidden ? -60 : 8; k: 220; c: 22; precision: 0.2 }
        Island { id: island; screenWin: win; y: islandY.value }
        // mic / camera in use: a dot beside the island, like a phone (orange mic, green camera)
        // the second thing going on (music while a timer runs…): its own little bubble, click to open it
        Rectangle {
            id: bubble
            readonly property string what: island.second
            property string shownWhat: ""
            onWhatChanged: if (what) shownWhat = what
            visible: !Ui.barHidden && bs.value > 0.02
            Spring { id: bs; target: bubble.what ? 1 : 0; k: 260; c: 24; precision: 0.01 }
            scale: 0.4 + 0.6 * bs.value; opacity: bs.value
            width: 34; height: 34; radius: 17
            x: island.x + island.width + 8 - (1 - bs.value) * 30
            y: island.y
            color: Theme.island
            border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.08)
            ClippingRectangle {   // music: the cover
                visible: bubble.shownWhat === "media"
                anchors.centerIn: parent; width: 24; height: 24; radius: 12; color: "#333"
                Image { anchors.fill: parent; source: Media.art; fillMode: Image.PreserveAspectCrop; asynchronous: true }
                Sym { anchors.centerIn: parent; visible: !Media.art; icon: "music_note"; size: 15; color: "#ffffff" }
            }
            Txt {   // a timer: minutes left
                visible: bubble.shownWhat === "timer"
                anchors.centerIn: parent; color: "#ff9f0a"; font.pixelSize: 11; font.weight: Font.DemiBold
                text: { const m = Math.ceil(Countdown.remaining / 60000); return m >= 60 ? Math.floor(m / 60) + "h" : m + "m"; }
            }
            Sym {   // something in progress
                visible: bubble.shownWhat === "act"
                anchors.centerIn: parent; icon: Activities.top?.icon || "downloading"; size: 17; color: Theme.accent
            }
            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                onClicked: { if (bubble.shownWhat === "media") { Ui.timerBig = false; Ui.mediaBig = true; } else if (bubble.shownWhat === "timer") { Ui.mediaBig = false; Ui.timerBig = true; } } }
        }
        Row {
            id: privacy
            visible: Ui.opt("privacyDots") && (Privacy.mic || Privacy.cam || Privacy.screen) && !Ui.barHidden
            x: (bubble.visible ? bubble.x + bubble.width : island.x + island.width) + 8
            y: island.y + Math.min(island.height, 34) / 2 - height / 2
            spacing: 5
            Rectangle { visible: Privacy.cam; width: 9; height: 9; radius: 4.5; color: "#30d158" }
            Rectangle { visible: Privacy.mic; width: 9; height: 9; radius: 4.5; color: "#ff9f0a" }
            Rectangle { visible: Privacy.screen; width: 9; height: 9; radius: 4.5; color: "#0a84ff" }
            HoverHandler { id: privHov }
            TapHandler { onTapped: island.showFlash("info", Privacy.cam ? "videocam" : Privacy.mic ? "mic" : "screen_share",
                                                    [Privacy.cam ? "Camera" : "", Privacy.mic ? "Microphone" : "", Privacy.screen ? "Screen sharing" : ""].filter(x => x).join(", ") + " in use",
                                                    [...new Set([...Privacy.camApps, ...Privacy.micApps, ...(Privacy.screen ? Privacy.screenApps : [])])].join(", "), -1, 4000) }
        }
        // drop things on the island to keep them on the shelf: a target a bit bigger than the island
        Item {
            id: dropZone
            z: -1
            width: Math.max(460, island.width + 40); height: Math.max(50, island.y + island.height + 10)
            x: (win.width - width) / 2
            DropArea {
                anchors.fill: parent
                keys: ["text/uri-list", "text/plain"]
                onEntered: (d) => { if (Ui.islandDrag) { d.accepted = false; return; } island.dropHover = true; }
                onExited: island.dropHover = false
                onDropped: (drop) => island.takeDrop(drop)
            }
        }

        // ---------------------------------------------------------------- your phone, beside Control Center
        // click: the phone's screen in a window (use it from here) · right-click: the island's Phone page
        Glass {
            id: phoneBtn
            visible: Phone.paired
            anchors.right: status.left; anchors.rightMargin: 8
            y: statusY.value
            height: 34; radius: Theme.r(17)
            width: phRow.implicitWidth + 24
            color: Phone.mirroring || phDrop.containsDrag ? Theme.accent : phM.containsMouse ? Theme.tileHover : Theme.glass
            Behavior on color { ColorAnimation { duration: 200 } }
            scale: phDrop.containsDrag ? 1.12 : 1
            Behavior on scale { NumberAnimation { duration: 260; easing.type: Easing.OutBack } }
            // drop files (or text) on it: they go to the phone
            DropArea {
                id: phDrop
                anchors.fill: parent; anchors.margins: -6
                keys: ["text/uri-list", "text/plain"]
                onDropped: (d) => {
                    if (!Phone.near) { island.showFlash("info", "mobile_off", Phone.name + " isn't nearby", "Turn on its Wi-Fi and KDE Connect", -1, 2600); return; }
                    let k = 0, first = "";
                    if (d.hasUrls) for (const u of d.urls) { const s = String(u); if (s.startsWith("file://")) { const p = decodeURIComponent(s.slice(7)); Phone.share(p); k++; if (!first) first = p.split("/").pop(); } }
                    if (!k && d.hasText && d.text.trim()) { Phone.shareText(d.text); first = d.text.trim().split("\n")[0].slice(0, 50); k = -1; }
                    if (!k) return;
                    d.acceptProposedAction();
                    island.showFlash("info", "send_to_mobile", "Sent to " + Phone.name, k > 1 ? k + " files" : first, -1, 2200);
                }
            }
            Row {
                id: phRow
                anchors.centerIn: parent
                spacing: 5
                Sym { icon: phDrop.containsDrag ? "send_to_mobile" : Phone.mirroring ? "cast_connected" : Phone.near ? "smartphone" : "mobile_off"; size: 17; fill: Phone.mirroring
                      color: Phone.mirroring || phDrop.containsDrag ? Theme.onAccent : Theme.text; anchors.verticalCenter: parent.verticalCenter }
                Txt { visible: Phone.near && Phone.info.battery >= 0; text: phDrop.containsDrag ? "Send" : Phone.info.battery + "%"; font.pixelSize: 12; font.weight: Font.DemiBold
                      color: Phone.mirroring || phDrop.containsDrag ? Theme.onAccent : Theme.text; anchors.verticalCenter: parent.verticalCenter }
            }
            MouseArea { id: phM; anchors.fill: parent; hoverEnabled: true; acceptedButtons: Qt.LeftButton | Qt.RightButton
                onClicked: (m) => {
                    if (m.button === Qt.RightButton) { Ui.closeAll(); Ui.shelfTab = "phone"; Ui.shelfScreen = win.screen.name; Ui.shelf = true; return; }
                    Phone.mirror();
                } }
        }
        // ---------------------------------------------------------------- status + tray
        Glass {
            id: status
            anchors.right: parent.right; anchors.rightMargin: 12
            Spring { id: statusY; target: Ui.barHidden ? -50 : 8; k: 220; c: 22; precision: 0.2 }
            y: statusY.value
            height: 34; radius: Theme.r(17)
            width: statusRow.implicitWidth + 28
            color: statusMouse.containsMouse || Ui.cc ? Theme.tileHover : Theme.glass
            Behavior on color { ColorAnimation { duration: 200 } }
            MouseArea { id: statusMouse; anchors.fill: parent; hoverEnabled: true; onClicked: Ui.open("cc") }
            Component { id: trayC
                Row { spacing: 10
                    Repeater {
                        model: SystemTray.items
                        IconImage {
                            required property var modelData
                            anchors.verticalCenter: parent.verticalCenter
                            implicitSize: 16
                            source: modelData.icon
                            MouseArea {
                                anchors.fill: parent
                                acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
                                onClicked: (m) => {
                                    const it = parent.modelData;
                                    if (m.button === Qt.LeftButton && !it.onlyMenu) it.activate();
                                    else if (m.button === Qt.MiddleButton) it.secondaryActivate();
                                    else if (it.hasMenu) {
                                        const p = parent.mapToItem(null, 0, parent.height + 10);
                                        it.display(win, p.x, p.y);
                                    }
                                }
                            }
                        }
                    }
                } }
            Component { id: gitC; Row { property bool want: !!Dev.ctx.branch; spacing: 4   // the git branch of the window you're in
                Sym { icon: "commit"; size: 16; anchors.verticalCenter: parent.verticalCenter }
                Txt { text: (Dev.ctx.branch || "").length > 22 ? Dev.ctx.branch.slice(0, 21) + "…" : (Dev.ctx.branch || ""); font.pixelSize: 12; font.weight: Font.DemiBold; anchors.verticalCenter: parent.verticalCenter }
                Rectangle { visible: Dev.ctx.dirty > 0; width: 6; height: 6; radius: 3; color: Theme.accent; anchors.verticalCenter: parent.verticalCenter }
                Txt { visible: Dev.ctx.ahead > 0 || Dev.ctx.behind > 0; text: (Dev.ctx.ahead > 0 ? "↑" + Dev.ctx.ahead : "") + (Dev.ctx.behind > 0 ? "↓" + Dev.ctx.behind : ""); font.pixelSize: 11; color: Theme.sub; anchors.verticalCenter: parent.verticalCenter } } }
            Component { id: vpnC; Sym { property bool want: Ui.opt("vpnBar") && !!Vpn.active; icon: "vpn_lock"; size: 16 } }   // a VPN is on
            Component { id: wifiC; Sym { icon: Sys.airplane ? "flight" : Tether.usbMain ? "usb" : Sys.wifi ? (Sys.ssid ? "wifi" : "signal_wifi_bad") : "wifi_off"; size: 17 } }
            Component { id: btC; Sym { property bool want: Sys.bt; icon: "bluetooth"; size: 16 } }
            Component { id: dndC; Sym { property bool want: Ui.dnd; icon: "do_not_disturb_on"; size: 16 } }
            Component { id: volC; Sym { icon: Audio.muted || Audio.volume === 0 ? "volume_off" : Audio.volume < 0.4 ? "volume_down" : "volume_up"; size: 17 } }
            Component { id: kbdC; Txt { property bool want: text !== ""; font.pixelSize: 12; font.weight: Font.DemiBold
                                        text: (Sys.layout || "").replace(/\s*\(.*\)$/, "").slice(0, 2).toUpperCase() } }
            Component { id: weatherC; Row { property bool want: Weather.now.temp !== undefined; spacing: 3
                Sym { icon: Weather.now.icon || "partly_cloudy_day"; size: 16; anchors.verticalCenter: parent.verticalCenter }
                Txt { text: (Weather.now.temp ?? "") + "°"; font.pixelSize: 13; font.weight: Font.DemiBold; anchors.verticalCenter: parent.verticalCenter } } }
            Component { id: battC; Row {
                property bool want: Sys.hasBattery
                spacing: 4
                Sym {
                    size: 17; anchors.verticalCenter: parent.verticalCenter
                    icon: Sys.charging ? "battery_charging_full" : ["battery_0_bar", "battery_1_bar", "battery_2_bar", "battery_3_bar", "battery_4_bar", "battery_5_bar", "battery_6_bar", "battery_full"][Math.min(7, Math.floor(Sys.battery * 8))]
                    color: Sys.battery < 0.15 && !Sys.charging ? "#ff6b6b" : Theme.text
                }
                Txt { visible: Ui.opt("barBattPct"); text: Math.round(Sys.battery * 100) + "%"; font.pixelSize: 13; font.weight: Font.DemiBold; font.features: { "tnum": 1 }
                      anchors.verticalCenter: parent.verticalCenter; anchors.verticalCenterOffset: 1 }   // digits have no descenders: nudge to the icons' optical centre
            } }
            Component { id: clockC; Txt {
                id: bclk
                font.pixelSize: 13; font.weight: Font.DemiBold; font.features: { "tnum": 1 }
                function tick() { const d = new Date(); bclk.text = (Ui.opt("clockDate") ? Qt.formatDate(d, "ddd d MMM") + "  " : "") + Qt.formatTime(d, Ui.clockFmt); }
                Timer { running: true; repeat: true; triggeredOnStart: true; interval: Ui.opt("clockSeconds") ? 1000 : 5000; onTriggered: bclk.tick() }
                Connections { target: Ui; function onOptsChanged() { bclk.tick(); } function onClock24Changed() { bclk.tick(); } }
            } }
            Row {
                id: statusRow
                anchors.centerIn: parent
                spacing: 10
                // what the pill shows, in the order chosen in Settings › Top bar
                Repeater {
                    model: Ui.barList
                    Loader {
                        required property var modelData
                        active: modelData.on
                        visible: active && !!item && (item.want ?? true)    // (item.visible would follow ours: never back)
                        anchors.verticalCenter: parent.verticalCenter
                        sourceComponent: ({ tray: trayC, git: gitC, vpn: vpnC, wifi: wifiC, bt: btC, dnd: dndC, battery: battC, volume: volC,
                                            keyboard: kbdC, weather: weatherC, clock: clockC })[modelData.id] ?? null
                    }
                }
            }
        }
    }
}
