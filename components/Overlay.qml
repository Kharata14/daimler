import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import qs
import qs.services

// A full-screen layer on the focused screen: everything behind it blurs (Backdrop, fading smoothly),
// clicking the dim area or pressing Esc closes it. Motion = the prototype's spotlight spring
// (k 260, c 25): fade, a 14px drop and 0.94 -> 1 scale. It only unmaps once fully faded, and
// Hyprland doesn't animate it (no_anim), so nothing lingers on screen after it closes.
PanelWindow {
    id: ov
    property bool open: false
    property real dim: 0.28
    property bool keyCatcher: true      // false when the content has its own text field
    default property alias content: holder.data
    readonly property real progress: Math.max(0, Math.min(1, sp.value))
    // a touchpad swipe drawing it (Gesture.follow): the spring tracks the fingers, and on release
    // carries on from there at the fingers' speed
    property real follow: -1
    property real releaseVelocity: 0
    property bool following: false
    onFollowChanged: {
        if (follow >= 0) { if (!following && sp.value < 0.01) openOn = Hypr.focusedScreen(); following = true; sp.jump(follow); }
        else if (following) { following = false; sp.velocity = releaseVelocity; sp.running = true; }
    }
    signal closeRequested()
    signal keyPressed(var event)

    property var openOn: Hypr.focusedScreen()    // fixed while open (see ControlCenter)
    screen: openOn
    onOpenChanged: if (open && sp.value < 0.01) openOn = Hypr.focusedScreen()
    anchors { top: true; bottom: true; left: true; right: true }
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "daimler-overlay"
    WlrLayershell.keyboardFocus: open ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
    readonly property HoldsKeys holdsKeys: HoldsKeys { on: open }
    color: "transparent"
    visible: open || sp.value > 0.004

    Spring { id: sp; target: ov.follow >= 0 ? ov.follow : ov.open ? 1 : 0; k: 260; c: 25; precision: 0.002 }

    Backdrop { id: bd; screen: ov.screen; active: ov.open; progress: ov.progress }   // the blurred screen, fading with the panel
    Rectangle {
        anchors.fill: parent
        color: Theme.light ? Qt.rgba(0.1, 0.11, 0.15, ov.dim * 0.3) : Qt.rgba(0, 0, 0, ov.dim)   // light: a faint shade, so the white glass stands out
        opacity: ov.progress
        MouseArea { anchors.fill: parent; onClicked: ov.closeRequested() }
    }
    Item {
        id: holder
        property Item glassBackdrop: bd.texture   // Daimler panes inside bend this
        anchors.fill: parent
        opacity: ov.progress
        scale: 0.94 + 0.06 * sp.value
        transform: Translate { y: -14 * (1 - sp.value) }
    }
    Item {
        focus: ov.open && ov.keyCatcher
        Keys.onPressed: (e) => { if (e.key === Qt.Key_Escape) { ov.closeRequested(); e.accepted = true; } else ov.keyPressed(e); }
    }
}
