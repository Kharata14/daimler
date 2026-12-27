import QtQuick
import Quickshell
import Quickshell.Wayland
import qs
import qs.services
import qs.components

// Draws the wallpaper you chose (Settings › Appearance, Ctrl+Super+T, or scripts/theme.py).
// Like the design, it drifts a little with each workspace switch (spring k 120 / c 20), so the
// windows sliding over it feel like they're in front of it.
Variants {
    model: Quickshell.screens
    PanelWindow {
        id: w
        required property var modelData
        screen: modelData
        anchors { top: true; bottom: true; left: true; right: true }
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.layer: WlrLayer.Background
        WlrLayershell.namespace: "daimler-wallpaper"
        // keys only while editing desktop widgets (to type a note, Escape to finish)
        WlrLayershell.keyboardFocus: Ui.deskEdit ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None
        color: "black"
        readonly property real travel: 18                       // px per workspace
        // right-click on the empty desktop: the desktop menu
        DesktopMenu { id: dmenu; screen: w.screen }
        MouseArea { anchors.fill: parent; z: 10; acceptedButtons: Qt.RightButton; onClicked: (m) => dmenu.popup(m.x, m.y) }
        Spring { id: px; target: -((Hypr.wsOn(w.modelData) - 1) % 5) * w.travel; k: 120; c: 20; precision: 0.1 }
        Image {
            id: img
            x: -w.travel * 2 + px.value
            y: 0
            width: w.width + w.travel * 6
            height: w.height
            source: Theme.wallpaper && w.width > 0 ? "file://" + Theme.wallpaper : ""   // once the size is known
            fillMode: Image.PreserveAspectCrop
            // decode it at the size it's shown, not the file's (a 6614x4960 photo is 130 MB in
            // memory at full size, ~13 MB like this, and looks identical on this screen)
            readonly property real dpr: w.screen?.devicePixelRatio ?? 1
            sourceSize: Qt.size(Math.ceil(width * dpr), Math.ceil(height * dpr))
            asynchronous: true
            cache: false
            opacity: status === Image.Ready ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: 600; easing.type: Easing.OutCubic } }
        }
        DesktopWidgets {
            anchors.fill: parent
            screen: w.modelData
            backdrop: img
            focus: Ui.deskEdit
            Keys.onEscapePressed: Ui.deskEdit = false
        }
    }
}
