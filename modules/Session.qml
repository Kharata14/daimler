import QtQuick
import Quickshell
import qs
import qs.services
import qs.components

// Ctrl+Alt+Delete. Restart, shut down and log out ask for a second press, so nothing you can't
// undo happens from one stray click.
Overlay {
    id: ov
    open: Ui.session
    dim: 0.4
    onCloseRequested: Ui.session = false
    onOpenChanged: { armed = ""; sel = 0; }
    property string armed: ""
    property int sel: 0
    readonly property var items: [
        { id: "lock", label: "Lock", icon: "lock", confirm: false, run: () => Ui.locked = true },
        { id: "sleep", label: "Sleep", icon: "bedtime", confirm: false, run: () => Quickshell.execDetached(["bash", "-c", "systemctl suspend || loginctl suspend"]) },
        { id: "logout", label: "Log out", icon: "logout", confirm: true, run: () => Quickshell.execDetached(["bash", "-c", Recall.leaveCmd("hyprctl dispatch 'hl.dsp.exit()'")]) },
        { id: "reboot", label: "Restart", icon: "restart_alt", confirm: true, run: () => Quickshell.execDetached(["bash", "-c", Recall.leaveCmd("systemctl reboot || loginctl reboot")]) },
        { id: "off", label: "Shut down", icon: "power_settings_new", confirm: true, run: () => Quickshell.execDetached(["bash", "-c", Recall.leaveCmd("systemctl poweroff || loginctl poweroff")]) }
    ]
    function press(i) {
        const it = items[i];
        if (it.confirm && armed !== it.id) { armed = it.id; disarm.restart(); return; }
        Ui.session = false; it.run();
    }
    Timer { id: disarm; interval: 3500; onTriggered: ov.armed = "" }
    onKeyPressed: (e) => {
        if (e.key === Qt.Key_Right || e.key === Qt.Key_Tab) sel = Math.min(sel + 1, items.length - 1);
        else if (e.key === Qt.Key_Left || e.key === Qt.Key_Backtab) sel = Math.max(sel - 1, 0);
        else if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter || e.key === Qt.Key_Space) press(sel);
    }

    // for programmers: what a shut-down laptop would keep to itself (Settings › Developer)
    Glass {
        id: left
        readonly property var items: Ui.opt("devUnpushed") !== false ? Dev.unpushed : []
        visible: items.length > 0
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: buttons.bottom; anchors.topMargin: 56
        width: 500; height: lcol.implicitHeight + 32; radius: Theme.r(24)
        MouseArea { anchors.fill: parent }          // a click on the card doesn't close the menu
        Column {
            id: lcol
            anchors { left: parent.left; right: parent.right; top: parent.top; margins: 16 }
            spacing: 4
            Row {
                spacing: 10; leftPadding: 4; bottomPadding: 6
                Sym { icon: "cloud_upload"; size: 20; anchors.verticalCenter: parent.verticalCenter }
                Txt { text: "Only on this computer so far"; font.pixelSize: 15; font.weight: Font.DemiBold; anchors.verticalCenter: parent.verticalCenter }
            }
            Repeater {
                model: left.items.slice(0, 4)
                Item {
                    id: lrow
                    required property var modelData
                    width: lcol.width; height: 44
                    Column {
                        anchors { left: parent.left; leftMargin: 6; right: lbtns.left; rightMargin: 10; verticalCenter: parent.verticalCenter }
                        Txt { width: parent.width; text: lrow.modelData.name; font.weight: Font.Medium }
                        Txt { width: parent.width; font.pixelSize: 12; color: Theme.sub
                              readonly property int c: lrow.modelData.changed
                              readonly property int n: lrow.modelData.commits
                              text: [c ? c + (c === 1 ? " file" : " files") + " not committed" : "", n ? n + (n === 1 ? " commit" : " commits") + " not pushed" : ""].filter(x => x).join(" · ") }
                    }
                    Row {
                        id: lbtns
                        anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                        spacing: 8
                        Repeater {
                            model: [["Open", "editor"], ["Terminal", "terminal"]]
                            Rectangle {
                                required property var modelData
                                width: lbt.implicitWidth + 26; height: 30; radius: Theme.r(15)
                                color: lbm.containsMouse ? Theme.tileHover : Theme.tile
                                Txt { id: lbt; anchors.centerIn: parent; text: parent.modelData[0]; font.pixelSize: 13; font.weight: Font.DemiBold }
                                MouseArea { id: lbm; anchors.fill: parent; hoverEnabled: true
                                            onClicked: { Ui.session = false; Dev.open(lrow.modelData.path, parent.modelData[1]); } }
                            }
                        }
                    }
                }
            }
            Txt { readonly property int more: Math.max(0, left.items.length - 4) + Dev.unpushedOlder
                  visible: more > 0; leftPadding: 6; topPadding: 4; font.pixelSize: 12; color: Theme.sub; text: "and " + more + " more" + (Dev.unpushedOlder ? ", some from weeks ago" : "") }
        }
    }
    Row {
        id: buttons
        anchors.centerIn: parent
        spacing: 22
        Repeater {
            model: ov.items
            Column {
                id: btn
                required property var modelData
                required property int index
                readonly property bool isArmed: ov.armed === modelData.id
                spacing: 12
                property bool armed: false
                Connections { target: ov; function onOpenChanged() { if (ov.open) armT.restart(); else { armT.stop(); btn.armed = false; } } }
                Timer { id: armT; running: ov.open; interval: 1 + btn.index * 45; onTriggered: btn.armed = true }
                Spring { id: cSp; target: btn.armed ? 1 : 0; k: 240; c: 22; precision: 0.002 }
                opacity: Math.max(0, Math.min(1, cSp.value))
                transform: Translate { y: 30 * (1 - cSp.value) }
                Glass {
                    width: 96; height: 96; radius: 48
                    color: btn.isArmed ? "#e5484d" : (m.containsMouse || ov.sel === btn.index ? Theme.tileHover : Theme.glass)
                    border.width: ov.sel === btn.index ? 1.5 : 0      // keyboard selection ring
                    border.color: Theme.text
                    Spring { id: bs; target: m.pressed ? 0.9 : (m.containsMouse ? 1.06 : 1); k: 300; c: 24; precision: 0.0005 }
                    scale: bs.value
                    Behavior on color { ColorAnimation { duration: 200 } }
                    Sym { anchors.centerIn: parent; icon: btn.modelData.icon; size: 38; fill: true }
                    MouseArea { id: m; anchors.fill: parent; hoverEnabled: true; onEntered: ov.sel = btn.index; onClicked: ov.press(btn.index) }
                }
                Txt {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: btn.isArmed ? "Press again" : btn.modelData.label
                    font.pixelSize: 15; font.weight: Font.Medium
                    color: btn.isArmed ? "#ff8a8d" : Theme.text
                }
            }
        }
    }
}
