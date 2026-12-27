import QtQuick
import QtQuick.Layouts
import Quickshell
import qs
import qs.services

// Atlas's whole conversation: typed, spoken (mic mark) and instant commands, newest at the
// bottom; type to him at the bottom. Lives in the Atlas widget when it's expanded.
ColumnLayout {
    id: chat
    property bool active: false
    signal close()
    spacing: 10
    onActiveChanged: if (active) { Qt.callLater(chatList.positionViewAtEnd); chatInput.forceActiveFocus(); }

    RowLayout {   // header: back, Atlas, clear, talk
        Layout.fillWidth: true; Layout.preferredHeight: 44
        spacing: 10
        Rectangle {
            Layout.preferredWidth: 36; Layout.preferredHeight: 36; radius: Theme.r(18)
            color: bk.pressed ? Theme.ink(0.26) : bk.containsMouse ? Theme.ink(0.2) : Theme.ink(0.12)
            Sym { anchors.centerIn: parent; icon: "close_fullscreen"; size: 18 }
            MouseArea { id: bk; anchors.fill: parent; hoverEnabled: true; onClicked: chat.close() }
        }
        Orb { size: 34; active: Atlas.mode !== "" || Atlas.asking }
        Column {
            Layout.fillWidth: true
            Txt { text: "Atlas"; font.pixelSize: 18; font.weight: Font.DemiBold }
            Txt { text: Atlas.asking ? "Answering…" : Atlas.mode !== "" ? "Listening" : Atlas.chat.length + " messages"; color: Theme.sub; font.pixelSize: 12 }
        }
        Rectangle {   // clear the conversation: tap twice
            id: clr
            property bool armed: false
            visible: Atlas.chat.length > 0
            Layout.preferredWidth: armed ? clrTxt.implicitWidth + 24 : 36; Layout.preferredHeight: 36; radius: Theme.r(18)
            color: armed ? "#ff453a" : cm.containsMouse ? Theme.ink(0.2) : Theme.ink(0.12)
            Behavior on Layout.preferredWidth { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
            Sym { visible: !clr.armed; anchors.centerIn: parent; icon: "delete_sweep"; size: 20 }
            Txt { id: clrTxt; visible: clr.armed; anchors.centerIn: parent; text: "Clear history"; color: "white"; font.pixelSize: 13; font.weight: Font.DemiBold }
            MouseArea { id: cm; anchors.fill: parent; hoverEnabled: true
                        onClicked: { if (clr.armed) { Atlas.clearChat(); clr.armed = false; } else { clr.armed = true; disarm.restart(); } } }
            Timer { id: disarm; interval: 3000; onTriggered: clr.armed = false }
        }
        Rectangle {   // talk instead (not when his voice is off in Settings)
            visible: Atlas.voice
            Layout.preferredWidth: 36; Layout.preferredHeight: 36; radius: Theme.r(18)
            color: Atlas.mode !== "" ? Theme.accent : tk.containsMouse ? Theme.ink(0.2) : Theme.ink(0.12)
            Sym { anchors.centerIn: parent; icon: Atlas.mode !== "" ? "mic_off" : "mic"; size: 19; fill: true; color: Atlas.mode !== "" ? Theme.onAccent : Theme.text }
            MouseArea { id: tk; anchors.fill: parent; hoverEnabled: true; onClicked: Quickshell.execDetached([Theme.home + "/.local/bin/atlas", "--toggle"]) }
        }
    }
        ListView {
            id: chatList
            Layout.fillWidth: true; Layout.fillHeight: true
            clip: true; spacing: 6
            boundsBehavior: Flickable.StopAtBounds
            model: !chat.active ? [] : Atlas.chat.concat(
                Atlas.pending ? [{ who: "you", text: Atlas.pending, via: "typed", t: Date.now() / 1000 }] : [],
                Atlas.asking ? [{ who: "atlas", text: "…", via: "typed", t: Date.now() / 1000, typing: true }] : [])
            onCountChanged: Qt.callLater(positionViewAtEnd)
            Rectangle {   // where you are in a long conversation
                visible: chatList.contentHeight > chatList.height
                anchors.right: parent.right; width: 3; radius: 1.5; color: Theme.ink(0.3)
                height: Math.max(24, chatList.height * chatList.visibleArea.heightRatio)
                y: chatList.visibleArea.yPosition * chatList.height
            }
            delegate: Item {
                id: msg
                required property var modelData
                required property int index
                readonly property bool me: modelData.who === "you"
                readonly property var prev: index > 0 ? chatList.model[index - 1] : null
                readonly property bool stamped: !prev || modelData.t - prev.t > 900
                width: ListView.view.width
                implicitHeight: (stamped ? stamp.implicitHeight + 8 : 0) + bubble.height + (prev && prev.who !== modelData.who && !stamped ? 4 : 0)
                Txt {
                    id: stamp
                    visible: msg.stamped
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: {
                        const d = new Date(msg.modelData.t * 1000), today = new Date();
                        return (d.toDateString() === today.toDateString() ? "Today " : Qt.formatDate(d, "d MMM ")) + Qt.formatTime(d, "HH:mm");
                    }
                    font.pixelSize: 11; color: Theme.sub
                }
                TextMetrics { id: natural; font.family: Theme.font; font.pixelSize: 14; text: msg.modelData.text }
                Rectangle {
                    id: bubble
                    anchors.bottom: parent.bottom
                    anchors.right: msg.me ? parent.right : undefined
                    anchors.left: msg.me ? undefined : parent.left
                    anchors.rightMargin: 6
                    width: Math.min(natural.advanceWidth + 30, msg.width * 0.84)
                    height: body.implicitHeight + 18
                    radius: Theme.r(18)
                    color: msg.me ? Theme.accent : Theme.ink(0.12)
                    TextEdit {
                        id: body
                        x: 14; y: 9; width: bubble.width - 28
                        text: msg.modelData.text
                        readOnly: true; selectByMouse: true; wrapMode: TextEdit.Wrap
                        color: msg.me ? Theme.onAccent : Theme.text; selectionColor: msg.me ? Theme.ink(0.4) : Theme.accent
                        font.family: Theme.font; font.pixelSize: 14
                        opacity: msg.modelData.typing ? 0.6 : 1
                    }
                    Sym {   // spoken, not typed
                        visible: msg.modelData.via === "voice"
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.right: msg.me ? parent.left : undefined; anchors.rightMargin: 4
                        anchors.left: msg.me ? undefined : parent.right; anchors.leftMargin: 4
                        icon: "mic"; size: 13; color: Theme.sub
                    }
                }
            }
            Txt {
                anchors.centerIn: parent; width: parent.width - 40
                visible: chatList.count === 0
                horizontalAlignment: Text.AlignHCenter; wrapMode: Text.WordWrap; elide: Text.ElideNone
                text: "Nothing yet. What you ask Atlas, typed or spoken, and his answers show up here."
                color: Theme.sub; font.pixelSize: 13
            }
        }
        Rectangle {   // type to him right here
            Layout.fillWidth: true; Layout.preferredHeight: 44; radius: Theme.r(22)
            color: chatInput.activeFocus ? Theme.tileHover : Theme.tile
            border.width: chatInput.activeFocus ? 1 : 0; border.color: Theme.ink(0.3)
            function send() { if (Atlas.asking || !chatInput.text.trim()) return; Atlas.ask(chatInput.text); chatInput.text = ""; }
            TextInput {
                id: chatInput
                anchors.left: parent.left; anchors.leftMargin: 18; anchors.right: chatSend.left; anchors.rightMargin: 8
                anchors.verticalCenter: parent.verticalCenter
                color: Theme.text; selectionColor: Theme.accent; clip: true
                font.family: Theme.font; font.pixelSize: 14
                Keys.onReturnPressed: parent.send()
                Keys.onEnterPressed: parent.send()
                Keys.onEscapePressed: { if (text) text = ""; else chat.close(); }
                Txt { visible: !chatInput.text; text: Atlas.asking ? "Atlas is answering…" : "Message Atlas…"; color: Theme.sub; font.pixelSize: 14; anchors.verticalCenter: parent.verticalCenter }
            }
            Rectangle {
                id: chatSend
                width: 34; height: 34; radius: 17
                anchors.right: parent.right; anchors.rightMargin: 5; anchors.verticalCenter: parent.verticalCenter
                color: chatInput.text.trim() && !Atlas.asking ? Theme.accent : "transparent"
                Behavior on color { ColorAnimation { duration: 150 } }
                Sym { anchors.centerIn: parent; icon: "arrow_upward"; size: 20
                      color: chatInput.text.trim() && !Atlas.asking ? Theme.onAccent : Theme.sub }
                MouseArea { anchors.fill: parent; onClicked: parent.parent.send() }
            }
            MouseArea { anchors.fill: parent; anchors.rightMargin: 44; cursorShape: Qt.IBeamCursor
                        onPressed: (m) => { chatInput.forceActiveFocus(); m.accepted = false; } }
        }
}
