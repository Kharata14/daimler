import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Io
import qs
import qs.services
import qs.components

// Right-click on the empty desktop: a small menu where you clicked. Its own overlay layer (like
// the app menu) plus a see-through layer behind it, so a click anywhere else closes it.
Scope {
    id: root
    property var screen: null
    property bool shown: false
    property real px: 0
    property real py: 0
    function popup(x, y) { px = x; py = y; shown = true; }
    function close() { shown = false; }
    IpcHandler { target: "desktopmenu"; function popup(x: int, y: int): void { root.popup(x, y); } }

    Spring { id: ms; target: root.shown ? 1 : 0; k: root.shown ? 340 : 700; c: root.shown ? 27 : 54; precision: 0.004 }
    readonly property bool up: root.shown || ms.value > 0.01

    readonly property var items: [
        { label: "App library", icon: "apps", run: () => Ui.open("search") },
        { label: "Files", icon: "folder", run: () => Quickshell.execDetached(["xdg-open", Theme.home]) },
        { label: "Terminal", icon: "terminal", run: () => Quickshell.execDetached(["sh", "-c", "exec ${TERMINAL:-kitty}"]) },
        { sep: true },
        { label: "Change wallpaper", icon: "wallpaper", run: () => Ui.openSettings("look") },
        { label: (Ui.opt("deskWidgets") || []).length ? "Edit widgets" : "Add widgets", icon: "widgets", run: () => { Ui.closeAll(); Ui.deskEdit = true; } },
        { label: Theme.light ? "Dark mode" : "Light mode", icon: Theme.light ? "dark_mode" : "light_mode", run: () => Theme.setLight(!Theme.light) },
        { label: "Display", icon: "desktop_windows", run: () => Ui.openSettings("display") },
        { sep: true },
        { label: "Take a screenshot", icon: "screenshot_region", run: () => Sys.screenshot() },
        { label: "Keyboard shortcuts", icon: "keyboard", run: () => Ui.open("keys") },
        { label: "Store", icon: "storefront", run: () => { Ui.closeAll(); Ui.store = true; } },
        { label: "Settings", icon: "settings", run: () => Ui.openSettings("") }
    ]

    PanelWindow {   // catches the click that closes it
        screen: root.screen
        visible: root.shown
        anchors { top: true; bottom: true; left: true; right: true }
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.layer: WlrLayer.Top
        WlrLayershell.namespace: "daimler-catcher"
        color: "transparent"
        MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons; onPressed: root.close() }
    }

    PanelWindow {
        id: mw
        screen: root.screen
        visible: root.up && root.screen !== null
        anchors { top: true; left: true }
        // keep it on screen near the pointer
        margins {
            left: Math.max(4, Math.min(root.px - 4, (root.screen?.width ?? 1920) - box.width - 12))
            top: Math.max(4, Math.min(root.py - 4, (root.screen?.height ?? 1080) - box.height - 12))
        }
        exclusionMode: ExclusionMode.Ignore
        implicitWidth: box.width + 8; implicitHeight: box.height + 8
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "daimler-menu"
        color: "transparent"
        Glass {
            id: box
            x: 4; y: 4
            width: 240; height: col.implicitHeight + 16
            radius: Theme.r(18)
            strong: true
            transformOrigin: Item.TopLeft
            scale: 0.92 + 0.08 * ms.value
            opacity: root.shown ? Math.min(1, ms.value * 1.4) : ms.value * ms.value
            Column {
                id: col
                x: 8; y: 8; width: parent.width - 16
                Repeater {
                    model: root.items
                    Item {
                        id: it
                        required property var modelData
                        width: col.width; height: modelData.sep ? 9 : 34
                        Rectangle { visible: !!it.modelData.sep; anchors.centerIn: parent; width: parent.width - 16; height: 1; color: Theme.ink(0.14) }
                        Rectangle {
                            visible: !it.modelData.sep
                            anchors.fill: parent; radius: Theme.r(11)
                            color: rm.containsMouse ? Theme.ink(0.14) : "transparent"
                            Row {
                                x: 10; anchors.verticalCenter: parent.verticalCenter; spacing: 10
                                Sym { icon: it.modelData.icon ?? ""; size: 17; anchors.verticalCenter: parent.verticalCenter }
                                Txt { text: it.modelData.label ?? ""; font.pixelSize: 13; anchors.verticalCenter: parent.verticalCenter }
                            }
                            MouseArea { id: rm; anchors.fill: parent; hoverEnabled: true; enabled: !it.modelData.sep
                                        onClicked: { root.close(); it.modelData.run(); } }
                        }
                    }
                }
            }
        }
    }
}
