import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Widgets
import Quickshell.Hyprland
import qs
import qs.services
import qs.components

// Super+Tab: every workspace as a card with live window previews. Click a window to go to it,
// a card to switch to that workspace, or drag a window onto another card to move it there.
Overlay {
    id: ov
    open: Ui.overview
    onCloseRequested: Ui.overview = false
    onOpenChanged: if (open) Hypr.refresh()

    readonly property var mon: Hyprland.focusedMonitor
    readonly property real mw: (mon?.width ?? 1920) / (mon?.scale || 1)
    readonly property real mh: (mon?.height ?? 1080) / (mon?.scale || 1)
    readonly property var spaces: {
        // this monitor's workspaces only (each monitor has its own)
        const base = Hypr.groupBase(Hypr.activeWs);
        const ids = Hypr.occupied.filter(w => Hypr.groupBase(w) === base);
        const next = (ids.length ? Math.max(...ids) : base) + 1;  // plus one empty to drop windows onto
        return next <= base + 10 ? [...ids, next] : ids;
    }
    readonly property int perRow: Math.min(4, spaces.length)
    readonly property real cardW: Math.min(360, (width - 80 - (perRow - 1) * 22) / perRow)
    readonly property real cardH: cardW * mh / mw
    readonly property real k: cardW / mw          // screen px -> card px
    property string dragAddr: ""
    property int hoverWs: -1

    onKeyPressed: (e) => {
        const i = spaces.indexOf(Hypr.activeWs);
        if (e.key === Qt.Key_Right || e.key === Qt.Key_Tab) Hypr.focusWs(spaces[Math.min(i + 1, spaces.length - 1)]);
        else if (e.key === Qt.Key_Left || e.key === Qt.Key_Backtab) Hypr.focusWs(spaces[Math.max(i - 1, 0)]);
        else if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter) Ui.overview = false;
    }
    function toplevelFor(addr) { return ToplevelManager.toplevels.values.find(t => "0x" + t.HyprlandToplevel?.address === addr) ?? null; }

    Flow {
        id: flow
        width: ov.perRow * ov.cardW + (ov.perRow - 1) * 22
        x: (parent.width - width) / 2
        y: Math.max(70, (parent.height - height) / 2 - 20)
        spacing: 22
        Repeater {
            model: ov.spaces
            Column {
                id: card
                required property int modelData
                required property int index
                spacing: 10
                readonly property bool active: modelData === Hypr.activeWs
                readonly property var wins: Hypr.clients.filter(c => c.workspace?.id === modelData && c.monitor === ov.mon?.id)
                property bool armed: false
                Timer { running: true; interval: 1 + card.index * 40; onTriggered: card.armed = true }
                Spring { id: cardSp; target: card.armed ? 1 : 0; k: 240; c: 24; precision: 0.002 }
                opacity: Math.max(0, Math.min(1, cardSp.value))
                transform: Translate { y: 26 * (1 - cardSp.value) }

                ClippingRectangle {
                    width: ov.cardW; height: ov.cardH; radius: Theme.r(18)
                    color: Qt.rgba(0, 0, 0, 0.35)
                    border.width: card.active || ov.hoverWs === card.modelData ? 2 : 1
                    border.color: card.active ? Theme.accent : ov.hoverWs === card.modelData ? Theme.text : Theme.line
                    Spring { id: hoverS; target: wsMouse.containsMouse && !ov.dragAddr ? 1.03 : 1; k: 300; c: 26; precision: 0.0005 }
                    scale: hoverS.value
                    Image { anchors.fill: parent; source: Theme.wallpaper ? "file://" + Theme.wallpaper : ""; fillMode: Image.PreserveAspectCrop; opacity: 0.55; sourceSize.width: 480; asynchronous: true }
                    MouseArea { id: wsMouse; anchors.fill: parent; hoverEnabled: true; onClicked: { Hypr.focusWs(card.modelData); Ui.overview = false; } }
                    DropArea {
                        anchors.fill: parent
                        onEntered: ov.hoverWs = card.modelData
                        onExited: if (ov.hoverWs === card.modelData) ov.hoverWs = -1
                        onDropped: { if (ov.dragAddr) Hypr.dispatch(`hl.dsp.window.move({ workspace = ${card.modelData}, follow = false, window = "address:${ov.dragAddr}" })`); ov.hoverWs = -1; }
                    }
                    Sym { visible: card.wins.length === 0; anchors.centerIn: parent; icon: "add"; size: 34; color: Theme.sub }

                    Repeater {
                        model: card.wins
                        Item {
                            id: w
                            required property var modelData
                            readonly property real rx: (modelData.at[0] - (ov.mon?.x ?? 0)) * ov.k
                            readonly property real ry: (modelData.at[1] - (ov.mon?.y ?? 0)) * ov.k
                            x: rx; y: ry
                            width: Math.max(24, modelData.size[0] * ov.k); height: Math.max(18, modelData.size[1] * ov.k)
                            z: winMouse.drag.active ? 10 : 1
                            Drag.active: winMouse.drag.active
                            Drag.hotSpot.x: width / 2; Drag.hotSpot.y: height / 2
                            ClippingRectangle {
                                anchors.fill: parent; radius: Theme.r(8)
                                color: Qt.rgba(0.12, 0.12, 0.15, 0.9)
                                border.width: 1; border.color: winMouse.containsMouse ? Theme.text : Theme.ink(0.12)
                                ScreencopyView {
                                    anchors.fill: parent
                                    captureSource: ov.open ? ov.toplevelFor(w.modelData.address) : null
                                    live: true
                                }
                            }
                            IconImage {
                                implicitSize: Math.min(30, w.width * 0.4)
                                anchors.horizontalCenter: parent.horizontalCenter
                                anchors.bottom: parent.bottom; anchors.bottomMargin: -implicitSize / 3
                                source: Quickshell.iconPath(Pins.entry(w.modelData.class)?.icon || (w.modelData.class || "").toLowerCase(), "application-x-executable")
                            }
                            Row {   // a browser with several profiles: whose window it is
                                readonly property var profile: Browsers.of(w.modelData)
                                visible: profile !== null
                                x: 6; y: 6; spacing: 0
                                ProfilePill { visible: parent.visible && w.width > 90; profile: parent.profile; textSize: 11; maxWidth: w.width - 12 }
                                ProfileBadge { visible: parent.visible && w.width <= 90; profile: parent.profile; size: 18 }
                            }
                            MouseArea {
                                id: winMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                drag.target: w
                                property bool moved: false
                                onPressed: { moved = false; ov.dragAddr = w.modelData.address; }
                                onPositionChanged: moved = true
                                onReleased: {
                                    if (moved) w.Drag.drop();
                                    else { Hypr.focusAddr(w.modelData.address); Ui.overview = false; }
                                    w.x = Qt.binding(() => w.rx); w.y = Qt.binding(() => w.ry);
                                    ov.dragAddr = "";
                                }
                            }
                        }
                    }
                }
                Txt {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: card.wins.length ? `Workspace ${Hypr.wsLabel(card.modelData)}` : "New workspace"
                    font.pixelSize: 13; font.weight: card.active ? Font.DemiBold : Font.Normal
                    color: card.active ? Theme.text : Theme.sub
                }
            }
        }
    }
}
