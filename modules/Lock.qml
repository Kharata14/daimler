import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Wayland
import Quickshell.Io
import Quickshell.Services.Pam
import qs
import qs.services
import qs.components

// The lock screen (Super+L, idle, lid). Uses the Wayland session-lock protocol: if this shell ever
// crashed while locked, Hyprland keeps the session locked (it does not fall open).
Scope {

    component DTxt: Txt { color: "#ffffff" }   // the island / lock screen stay dark in light mode too
    component DSym: Sym { color: "#ffffff" }
    id: root
    property string pw: ""
    property bool checking: false
    property bool failed: false
    property bool leaving: false
    signal shake()

    function tryUnlock() {
        if (!pw || checking) return;
        checking = true; failed = false;
        pam.start();
    }
    PamContext {
        id: pam
        onPamMessage: { if (responseRequired) respond(root.pw); }
        onCompleted: (result) => {
            root.checking = false;
            if (result === PamResult.Success) { if (fp.active) fp.abort(); root.leaving = true; leaveTimer.start(); }
            else { root.pw = ""; root.failed = true; root.shake(); }
        }
    }
    // Fingerprint, at the same time as the password box (Settings › Privacy & security): its own
    // PAM file in Daimler (pam/fingerprint), so the system's login settings stay as they are.
    readonly property bool fpOn: Ui.locked && !root.leaving && Ui.opt("fingerLock") && Finger.ready
    property int fpErrors: 0
    property bool fpBad: false            // the last touch didn't match
    PamContext {
        id: fp
        configDirectory: Quickshell.shellDir + "/pam"
        config: "fingerprint"
        property string last: ""
        onPamMessage: { last = message; if (responseRequired) respond(""); }
        onCompleted: (result) => {
            if (result === PamResult.Success) { root.fpErrors = 0; root.leaving = true; leaveTimer.start(); return; }
            if (/time/i.test(last)) { fpAgain.restart(); return; }   // nobody touched it for 30 s: just listen again
            root.fpBad = true; root.fpErrors += 1; root.shake();
            if (root.fpOn && root.fpErrors < 6) fpAgain.restart();   // try again (it times out after 30 s without a touch, too)
        }
        onError: (e) => { root.fpErrors += 2; if (root.fpOn && root.fpErrors < 6) fpAgain.restart(); }
    }
    Timer { id: fpAgain; interval: 1200; onTriggered: if (root.fpOn && !fp.active) fp.start() }
    onFpOnChanged: { if (fpOn) { fpErrors = 0; fpBad = false; fpAgain.restart(); } else if (fp.active) fp.abort(); }
    Timer { id: leaveTimer; interval: 450; onTriggered: { Ui.locked = false; root.leaving = false; root.pw = ""; root.failed = false; } }
    Connections { target: Ui; function onLockedChanged() {
        if (Ui.locked) { Ui.closeAll(); root.pw = ""; root.failed = false; root.leaving = false; }
        Quickshell.execDetached(Ui.locked ? ["touch", root.flag] : ["rm", "-f", root.flag]);
        // microphones off while locked (Settings › Privacy & security); unlocking puts back the ones it muted
        if (!Theme.test && (Ui.opt("lockMute") || !Ui.locked))
            Quickshell.execDetached(["sh", Quickshell.shellDir + "/scripts/lockmute.sh", Ui.locked ? "mute" : "restore"]);
    } }
    // Remember "locked" across a crash: if the shell dies while locked, Hyprland keeps the session
    // locked, the watchdog restarts the shell, and this file makes it lock again straight away, so
    // you just type your password instead of needing a text console. It lives in /run (gone on
    // reboot/logout), so it can never lock you out of a fresh login.
    readonly property string flag: Quickshell.env("XDG_RUNTIME_DIR") + (Theme.test ? "/daimler-locked-test" : "/daimler-locked")
    FileView { path: root.flag; onLoaded: Ui.locked = true }

    WlSessionLock {
        locked: Ui.locked
        WlSessionLockSurface {
            id: surf
            color: "black"

            Image {
                id: wall
                anchors.fill: parent
                // its own picture (Settings › Style › Lock screen), else the wallpaper
                readonly property string pic: Ui.opt("lockPic") || Theme.wallpaper
                source: pic && width > 0 ? "file://" + pic : ""
                onStatusChanged: if (status === Image.Error && Ui.opt("lockPic")) source = "file://" + Theme.wallpaper
                fillMode: Image.PreserveAspectCrop
                sourceSize: Qt.size(width, height)   // it's blurred: the screen's size is plenty
                asynchronous: true
                cache: false
                visible: false
            }
            MultiEffect {
                anchors.fill: parent
                source: wall
                blurEnabled: Ui.opt("lockBlur"); blur: 1.0; blurMax: 64
                brightness: Ui.opt("lockBlur") ? -0.18 : -0.1; saturation: Ui.opt("lockBlur") ? 0.15 : 0
                opacity: root.leaving ? 0 : 1
                Behavior on opacity { NumberAnimation { duration: 400; easing.type: Easing.OutCubic } }
            }

            Item {
                id: content
                anchors.fill: parent
                opacity: root.leaving ? 0 : 1
                scale: root.leaving ? 1.06 : 1
                Behavior on opacity { NumberAnimation { duration: 320 } }
                Behavior on scale { SoftSpr {} }
                transform: Translate { y: root.leaving ? -30 : 0; Behavior on y { SoftSpr {} } }

                // the clock (Settings › Style › Lock screen): Classic, Bold, Thin, or Stacked (hours over minutes)
                Column {
                    id: clockCol
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: parent.height * 0.16
                    spacing: Theme.lockClock === "stacked" ? 0 : 4
                    readonly property string st: Theme.lockClock
                    DTxt { id: date; anchors.horizontalCenter: parent.horizontalCenter; font.pixelSize: 22; font.weight: Font.Medium; color: Qt.rgba(1, 1, 1, 0.85) }
                    DTxt { id: time; anchors.horizontalCenter: parent.horizontalCenter; horizontalAlignment: Text.AlignHCenter
                           font.pixelSize: clockCol.st === "bold" ? 150 : clockCol.st === "thin" ? 140 : clockCol.st === "stacked" ? 128 : 132
                           font.weight: clockCol.st === "bold" ? Font.Black : clockCol.st === "thin" ? Font.Light : clockCol.st === "stacked" ? Font.Bold : Font.DemiBold
                           font.letterSpacing: clockCol.st === "bold" ? -6 : clockCol.st === "thin" ? -2 : -4
                           lineHeight: clockCol.st === "stacked" ? 0.8 : 1 }
                    Timer { running: Ui.locked; repeat: true; interval: 1000; triggeredOnStart: true
                        onTriggered: { const d = new Date();
                                       time.text = clockCol.st === "stacked" ? Qt.formatTime(d, Ui.clock24 ? "HH" : "h") + "\n" + Qt.formatTime(d, "mm") : Qt.formatTime(d, Ui.timeFmt);
                                       date.text = Qt.formatDate(d, "dddd, d MMMM"); } }
                }

                // your day at a glance: weather, the next reminder, what came in, your phone
                Row {
                    id: glance
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: clockCol.y + clockCol.height + 2
                    spacing: 10
                    readonly property var w: Weather.now
                    Connections { target: Ui; function onLockedChanged() { if (Ui.locked) Weather.refresh(); } }
                    Component.onCompleted: if (Ui.locked) Weather.refresh()
                    component Chip: Glass {
                        dark: true
                        property string icon; property string text; property color tint: "#ffffff"
                        width: chipRow.implicitWidth + 28; height: 36; radius: Theme.r(18)
                        visible: text !== ""
                        Row { id: chipRow; anchors.centerIn: parent; spacing: 7
                            DSym { icon: parent.parent.icon; size: 17; fill: true; color: parent.parent.tint; anchors.verticalCenter: parent.verticalCenter }
                            DTxt { text: parent.parent.text; font.pixelSize: 14; anchors.verticalCenter: parent.verticalCenter } }
                    }
                    // what it shows is chosen in Settings › Style › Lock screen
                    Chip { icon: glance.w.icon ?? "partly_cloudy_day"; tint: "#ffd60a"; text: Ui.opt("lockWeather") && glance.w.temp !== undefined ? glance.w.temp + "° · " + (glance.w.desc ?? "") : "" }
                    Chip { icon: "event"; tint: "#64d2ff"
                           readonly property var e: Agenda.upcoming
                           text: Ui.opt("lockEvent") && e && e.start - Agenda.now < 12 * 3600000
                                 ? (e.title.length > 28 ? e.title.slice(0, 27) + "…" : e.title) + " · " + Qt.formatTime(new Date(e.start), Ui.timeFmt) : "" }
                    Chip { id: musicChip; icon: Media.playing ? "pause" : "music_note"; tint: "#ff375f"
                           text: Ui.opt("lockMusic") && Media.has ? (Media.title.length > 30 ? Media.title.slice(0, 29) + "…" : Media.title) + (Media.artist ? " · " + Media.artist.split(",")[0] : "") : ""
                           MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: Media.toggle() } }
                    Chip { icon: "alarm"; tint: "#ff9f0a"; text: Atlas.nextMinutes > 0 ? "Reminder in " + (Atlas.nextMinutes >= 60 ? Math.round(Atlas.nextMinutes / 60) + " h" : Atlas.nextMinutes + " min") : "" }
                    Chip { icon: "videocam"; tint: "#ff453a"; text: Privacy.cam ? "Camera in use: " + Privacy.camApps.join(", ") : "" }
                    Chip { icon: "mic_off"; tint: "#ff9f0a"; text: Ui.opt("lockMute") && !Theme.test ? "Microphone off while locked" : "" }
                    Chip { icon: "notifications"; text: Ui.opt("lockNotifs") && Notifs.list.length ? Notifs.list.length + (Notifs.list.length === 1 ? " notification" : " notifications") : "" }
                    Chip { icon: "smartphone"; text: Phone.near ? (Phone.unread ? Phone.unread + " from phone · " : "") + (Phone.info.battery >= 0 ? Phone.info.battery + "%" : "nearby") : "" }
                }

                Glass {
                    dark: true
                    id: capsule
                    width: 320; height: 54; radius: Theme.r(27)
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: parent.height * 0.68
                    border.width: root.failed ? 1.5 : 0               // red ring after a wrong password
                    border.color: "#ff6b6b"
                    transform: Translate { id: sx }
                    Connections { target: root; function onShake() { shakeAnim.restart(); } }
                    SequentialAnimation {
                        id: shakeAnim
                        NumberAnimation { target: sx; property: "x"; to: -16; duration: 55 }
                        NumberAnimation { target: sx; property: "x"; to: 14; duration: 65 }
                        NumberAnimation { target: sx; property: "x"; to: -9; duration: 65 }
                        SpringAnimation { target: sx; property: "x"; to: 0; spring: 4; damping: 0.22 }
                    }
                    TextInput {
                        id: input
                        anchors.fill: parent
                        opacity: 0          // the dots below show what's typed
                        focus: true
                        text: root.pw
                        onTextChanged: if (text !== root.pw) root.pw = text
                        echoMode: TextInput.Password
                        enabled: !root.checking && !root.leaving
                        Keys.onReturnPressed: root.tryUnlock()
                        Keys.onEnterPressed: root.tryUnlock()
                        Keys.onEscapePressed: root.pw = ""
                        Component.onCompleted: forceActiveFocus()
                        Connections { target: Ui; function onRefocusLock() { input.forceActiveFocus(); } }
                    }
                    Row {
                        anchors.centerIn: parent
                        spacing: 9
                        visible: root.pw.length > 0
                        Repeater {
                            model: Math.min(root.pw.length, 20)
                            Rectangle {
                                width: 10; height: 10; radius: 5; color: "#ffffff"
                                scale: 0
                                Component.onCompleted: scale = 1
                                Behavior on scale { Spr {} }
                            }
                        }
                    }
                    DTxt {
                        visible: root.pw.length === 0
                        anchors.centerIn: parent
                        text: root.checking ? "Checking…" : root.failed ? "Wrong password, try again"
                            : root.fpBad && fp.active ? "Not recognised: touch the reader again or enter your password"
                            : fp.active ? "Enter password or touch the fingerprint reader" : "Enter password"
                        color: root.failed ? "#ff9a9a" : Qt.rgba(1, 1, 1, 0.66)
                        font.pixelSize: 15
                    }
                    MouseArea { anchors.fill: parent; onClicked: input.forceActiveFocus() }
                }

                Row {
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.bottom: parent.bottom; anchors.bottomMargin: 36
                    spacing: 8
                    visible: Sys.hasBattery
                    DSym { icon: Sys.charging ? "battery_charging_full" : "battery_full"; size: 18; color: Qt.rgba(1, 1, 1, 0.66) }
                    DTxt { text: Math.round(Sys.battery * 100) + "%"; color: Qt.rgba(1, 1, 1, 0.66) }
                }
            }
        }
    }
}
