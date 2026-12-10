import QtQuick
import QtQuick.Effects

// Daimler login screen (SDDM, Qt 6): your wallpaper, frosted; the clock; you; a password pill.
// Installed by Daimler Settings > Desktop & dock > Login screen (sddm/install.sh).
Rectangle {
    id: root
    width: 1920; height: 1080
    color: "black"
    readonly property string font: config.font || "Google Sans Flex"
    readonly property color accent: config.accent || "#a9c7ff"
    property int userIndex: userModel.lastIndex >= 0 ? userModel.lastIndex : 0
    property int sessionIndex: sessionModel.lastIndex >= 0 ? sessionModel.lastIndex : 0
    property string userName: userModel.lastUser || ""
    property bool busy: false

    // the people on this computer: name / realName / icon
    Repeater { model: userModel; Item { required property int index; required property string name; required property string realName; required property string icon
        Component.onCompleted: if (index === root.userIndex) { root.userName = name; who.text = realName || name; face.source = icon; } } }

    Image { id: bg; anchors.fill: parent; source: config.background || ""; fillMode: Image.PreserveAspectCrop; asynchronous: true; visible: false }
    MultiEffect { anchors.fill: parent; source: bg; blurEnabled: true; blur: 0.7; blurMax: 48; saturation: 0.1; brightness: -0.08 }
    Rectangle { anchors.fill: parent; color: Qt.rgba(0, 0, 0, 0.28) }

    // ---- clock
    Column {
        anchors.horizontalCenter: parent.horizontalCenter; y: parent.height * 0.12
        Text { id: clock; anchors.horizontalCenter: parent.horizontalCenter; color: "white"; font.family: root.font; font.pixelSize: 112; font.weight: Font.DemiBold
               text: Qt.formatTime(new Date(), "HH:mm") }
        Text { id: date; anchors.horizontalCenter: parent.horizontalCenter; color: Qt.rgba(1, 1, 1, 0.8); font.family: root.font; font.pixelSize: 22
               text: Qt.formatDate(new Date(), "dddd, d MMMM") }
        Timer { running: true; repeat: true; interval: 5000; onTriggered: { clock.text = Qt.formatTime(new Date(), "HH:mm"); date.text = Qt.formatDate(new Date(), "dddd, d MMMM"); } }
    }

    // ---- you + password
    Column {
        id: login
        anchors.horizontalCenter: parent.horizontalCenter; y: parent.height * 0.5
        spacing: 16
        Rectangle {   // picture, or the first letter
            anchors.horizontalCenter: parent.horizontalCenter
            width: 96; height: 96; radius: 48; color: Qt.rgba(1, 1, 1, 0.18); border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.3)
            Text { anchors.centerIn: parent; text: (who.text || "?").charAt(0).toUpperCase()
                   color: "white"; font.family: root.font; font.pixelSize: 42; font.weight: Font.DemiBold }
            // a picture of you, if you set one (~/.face.icon), cut round
            Image { id: face; anchors.fill: parent; fillMode: Image.PreserveAspectCrop; visible: false; asynchronous: true }
            Rectangle { id: faceMask; anchors.fill: parent; radius: 48; visible: false; layer.enabled: true }
            MultiEffect { anchors.fill: parent; source: face; maskEnabled: true; maskSource: faceMask
                          visible: face.status === Image.Ready && face.sourceSize.width > 0 && !/default|\.face\.icon$/.test(String(face.source)) }
        }
        Text { id: who; anchors.horizontalCenter: parent.horizontalCenter; color: "white"; font.family: root.font; font.pixelSize: 24; font.weight: Font.DemiBold }
        Rectangle {
            id: pill
            anchors.horizontalCenter: parent.horizontalCenter
            width: 320; height: 50; radius: 25
            color: Qt.rgba(1, 1, 1, pass.activeFocus ? 0.24 : 0.16); border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.3)
            transform: Translate { id: shakeX }
            TextInput {
                id: pass
                anchors.left: parent.left; anchors.leftMargin: 22; anchors.right: go.left; anchors.rightMargin: 8; anchors.verticalCenter: parent.verticalCenter
                echoMode: TextInput.Password; passwordCharacter: "●"; color: "white"; font.family: root.font; font.pixelSize: 17
                focus: true; clip: true; enabled: !root.busy
                Text { visible: !pass.text; anchors.verticalCenter: parent.verticalCenter; text: "Password"; color: Qt.rgba(1, 1, 1, 0.55); font: pass.font }
                Keys.onReturnPressed: root.go(); Keys.onEnterPressed: root.go()
            }
            Rectangle {
                id: go
                anchors.right: parent.right; anchors.rightMargin: 6; anchors.verticalCenter: parent.verticalCenter
                width: 38; height: 38; radius: 19; color: pass.text ? "white" : Qt.rgba(1, 1, 1, 0.2)
                Text { anchors.centerIn: parent; text: "→"; font.pixelSize: 20; color: pass.text ? "black" : "white" }
                MouseArea { anchors.fill: parent; onClicked: root.go() }
            }
            SequentialAnimation { id: shake
                NumberAnimation { target: shakeX; property: "x"; to: -14; duration: 60 }
                NumberAnimation { target: shakeX; property: "x"; to: 12; duration: 70 }
                NumberAnimation { target: shakeX; property: "x"; to: -8; duration: 70 }
                NumberAnimation { target: shakeX; property: "x"; to: 0; duration: 60 } }
        }
        Text { id: msg; anchors.horizontalCenter: parent.horizontalCenter; color: Qt.rgba(1, 1, 1, 0.75); font.family: root.font; font.pixelSize: 14
               text: root.busy ? "Signing in…" : (keyboard.capsLock ? "Caps Lock is on" : "") }
    }
    function go() { if (!pass.text || busy) return; busy = true; sddm.login(userName, pass.text, sessionIndex); }
    Connections {
        target: sddm
        function onLoginFailed() { root.busy = false; pass.text = ""; msg.text = "Wrong password, try again"; shake.restart(); pass.forceActiveFocus(); }
    }

    // ---- bottom: which desktop, and power
    Text {
        anchors.left: parent.left; anchors.bottom: parent.bottom; anchors.margins: 28
        color: Qt.rgba(1, 1, 1, 0.65); font.family: root.font; font.pixelSize: 14
        text: sessionName.text
        Repeater { model: sessionModel; Item { required property int index; required property string name
            Component.onCompleted: if (index === root.sessionIndex) sessionName.text = name } }
        Text { id: sessionName; visible: false }
    }
    Row {
        anchors.right: parent.right; anchors.bottom: parent.bottom; anchors.margins: 24
        spacing: 12
        Repeater {
            model: [["⏾", "Sleep", () => sddm.suspend(), sddm.canSuspend], ["↻", "Restart", () => sddm.reboot(), sddm.canReboot], ["⏻", "Shut down", () => sddm.powerOff(), sddm.canPowerOff]]
            Column {
                required property var modelData
                visible: modelData[3]
                spacing: 6
                Rectangle {
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: 48; height: 48; radius: 24; color: pm.containsMouse ? Qt.rgba(1, 1, 1, 0.3) : Qt.rgba(1, 1, 1, 0.16)
                    border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.25)
                    Text { anchors.centerIn: parent; text: parent.parent.modelData[0]; color: "white"; font.pixelSize: 20 }
                    MouseArea { id: pm; anchors.fill: parent; hoverEnabled: true; onClicked: parent.parent.modelData[2]() }
                }
                Text { anchors.horizontalCenter: parent.horizontalCenter; text: parent.modelData[1]; color: Qt.rgba(1, 1, 1, 0.7); font.family: root.font; font.pixelSize: 12 }
            }
        }
    }
    Component.onCompleted: pass.forceActiveFocus()
}
