import QtQuick
import Quickshell
import Quickshell.Services.Polkit
import qs
import qs.services
import qs.components

// Password prompts for installs and system settings. Off in the test desktop so
// it can't intercept real requests.
LazyLoader {
    active: !Theme.test
    Scope {
        PolkitAgent { id: agent }
        Connections {
            target: agent.flow
            function onAuthenticationFailed() { pass.text = ""; shake.restart(); ov.busy = false; }
        }

        Overlay {
            id: ov
            open: agent.isActive && !!agent.flow
            keyCatcher: false
            dim: 0.4
            property bool busy: false
            onCloseRequested: agent.flow?.cancelAuthenticationRequest()
            onOpenChanged: if (open) { pass.text = ""; busy = false; pass.forceActiveFocus(); }

            Glass {
                id: card
                strong: true
                width: 420; height: col.implicitHeight + 48
                radius: Theme.r(30)
                x: (parent.width - width) / 2
                y: (parent.height - height) / 2 - 40
                transform: Translate { id: sx }
                SequentialAnimation {
                    id: shake
                    NumberAnimation { target: sx; property: "x"; to: -14; duration: 60 }
                    NumberAnimation { target: sx; property: "x"; to: 12; duration: 70 }
                    NumberAnimation { target: sx; property: "x"; to: -8; duration: 70 }
                    SpringAnimation { target: sx; property: "x"; to: 0; spring: 4; damping: 0.25 }
                }
                MouseArea { anchors.fill: parent }
                Column {
                    id: col
                    anchors { left: parent.left; right: parent.right; top: parent.top; margins: 24 }
                    spacing: 16
                    Rectangle { width: 56; height: 56; radius: 28; color: Theme.accent; anchors.horizontalCenter: parent.horizontalCenter
                        Sym { anchors.centerIn: parent; icon: "lock"; size: 28; fill: true; color: Theme.onAccent } }
                    Txt { width: parent.width; horizontalAlignment: Text.AlignHCenter; text: "Authentication required"; font.pixelSize: 19; font.weight: Font.DemiBold }
                    Txt { width: parent.width; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.Wrap; elide: Text.ElideNone; color: Theme.sub
                          text: (agent.flow?.message ?? "").replace(/\.$/, "") }
                    Rectangle {
                        width: parent.width; height: 50; radius: Theme.r(25)
                        color: Theme.tile; border.width: 1; border.color: pass.activeFocus ? Theme.accent : Theme.line
                        TextInput {
                            id: pass
                            anchors.fill: parent; anchors.leftMargin: 20; anchors.rightMargin: 20
                            verticalAlignment: TextInput.AlignVCenter
                            echoMode: agent.flow?.responseVisible ? TextInput.Normal : TextInput.Password
                            passwordCharacter: "●"
                            color: Theme.text; font.family: Theme.font; font.pixelSize: 17
                            enabled: !ov.busy
                            Keys.onReturnPressed: submit()
                            Keys.onEnterPressed: submit()
                            Keys.onEscapePressed: agent.flow?.cancelAuthenticationRequest()
                            function submit() { if (!text) return; ov.busy = true; agent.flow.submit(text); }
                            Txt { visible: !pass.text; anchors.verticalCenter: parent.verticalCenter; color: Theme.sub; font.pixelSize: 16
                                  text: ((agent.flow?.inputPrompt ?? "").trim().replace(/:$/, "")) || "Password" }
                        }
                    }
                    Row {
                        anchors.horizontalCenter: parent.horizontalCenter
                        spacing: 12
                        Repeater {
                            model: [["Cancel", false], ["Allow", true]]
                            Rectangle {
                                required property var modelData
                                width: 150; height: 46; radius: Theme.r(23)
                                color: modelData[1] ? Theme.fill : (bm.containsMouse ? Theme.tileHover : Theme.tile)
                                Txt { anchors.centerIn: parent; text: parent.modelData[0]; font.weight: Font.DemiBold; color: parent.modelData[1] ? Theme.inverse : Theme.text }
                                MouseArea { id: bm; anchors.fill: parent; hoverEnabled: true
                                    onClicked: parent.modelData[1] ? pass.submit() : agent.flow?.cancelAuthenticationRequest() }
                            }
                        }
                    }
                }
            }
        }
    }
}
