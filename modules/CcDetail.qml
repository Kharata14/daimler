import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Widgets
import Quickshell.Bluetooth
import Quickshell.Services.Pipewire
import Quickshell.Io
import qs
import qs.services
import qs.components

// The Control Center's detail pages: hold (or right-click) Wi-Fi, Bluetooth, the volume slider
// or the mic button and the panel turns into a list you can act on, like iOS / One UI.
//   wifi:  networks (strongest first), join with a password, disconnect / forget
//   bt:    your devices (connect / disconnect, battery) and nearby ones to pair (scans while open)
//   sound: output and input device, per-app volume
Item {
    id: root
    property string page: ""            // wifi | bt | sound
    // wallpapers for the Look page: yours and Daimler's (theme.py list), refreshed when they could change
    property var walls: []
    Process { id: wallList; command: ["python3", "-I", Quickshell.shellDir + "/scripts/theme.py", "list"]
        stdout: StdioCollector { onStreamFinished: { try { root.walls = JSON.parse(text); } catch (e) {} } } }
    function listWalls() { if (root.page === "look") { wallList.running = false; wallList.running = true; srcList.running = false; srcList.running = true; } }
    // the wallpaper's own colours, to pick the accent from (theme.py remembers them per wallpaper)
    property var wallColors: []
    Process { id: srcList; command: ["python3", "-I", Quickshell.shellDir + "/scripts/theme.py", "sources"]
        stdout: StdioCollector { onStreamFinished: { try { root.wallColors = JSON.parse(text); } catch (e) {} } } }
    function theme(...args) { Quickshell.execDetached(["python3", "-I", Quickshell.shellDir + "/scripts/theme.py", ...args]); }
    readonly property var presets: ["#e5484d", "#f76b15", "#ffc53d", "#30a46c", "#12a594", "#0090ff", "#3e63dd", "#8e4ec6", "#d6409f"]
    Connections { target: Theme; function onWallpaperChanged() { root.listWalls(); } function onLightChanged() { root.listWalls(); } }
    property bool active: false          // the page is on screen (scan only then)
    property bool embedded: false        // inside Daimler Settings: no back button, taller list
    property real headerInset: 0         // room kept free at the header's right end (Settings' close button)
    property real listMax: 420
    signal back()
    implicitHeight: col.implicitHeight

    // ------------------------------------------------------------------ building blocks
    component Switch: Rectangle {
        id: sw
        property bool on: false
        signal toggled()
        width: 48; height: 28; radius: Theme.r(14)
        color: on ? Theme.accent : Theme.ink(0.18)
        Behavior on color { ColorAnimation { duration: 180 } }
        Spring { id: knob; target: sw.on ? 1 : 0; k: 320; c: 24; precision: 0.002 }
        Rectangle { width: 22; height: 22; radius: 11; y: 3; x: 3 + 20 * knob.value; color: "white" }
        MouseArea { anchors.fill: parent; anchors.margins: -6; onClicked: sw.toggled() }
    }
    component Swatch: Item {        // a round colour to pick the accent from
        id: swt
        property color fill: "transparent"
        property bool cur: false
        property string img: ""
        property string icon: ""
        property string tip: ""
        signal picked()
        width: 34; height: 34
        Rectangle { anchors.fill: parent; radius: width / 2; color: "transparent"; border.width: swt.cur ? 2.5 : swm.containsMouse ? 1.5 : 0
                    border.color: swt.cur ? Theme.accent : Theme.ink(0.5) }
        ClippingRectangle {
            anchors.fill: parent; anchors.margins: 4; radius: width / 2
            color: swt.icon ? Theme.tile : swt.fill
            Image { anchors.fill: parent; visible: swt.img !== ""; source: swt.img ? "file://" + swt.img : ""; fillMode: Image.PreserveAspectCrop; sourceSize.width: 64; asynchronous: true }
        }
        Sym { anchors.centerIn: parent; visible: swt.icon !== "" || swt.cur; icon: swt.icon || "check"; size: 16
              color: swt.icon ? Theme.text : swt.img ? "#ffffff" : (swt.fill.hslLightness > 0.6 ? "#111111" : "#ffffff") }
        MouseArea { id: swm; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: swt.picked() }
    }
    component Choice: Rectangle {   // one of a few options, in a row
        id: chc
        property string text
        property bool cur: false
        signal picked()
        Layout.fillWidth: true; Layout.preferredHeight: 36; radius: Theme.r(12)
        color: cur ? Theme.accent : chm.containsMouse ? Theme.tileHover : Theme.tile
        Txt { anchors.centerIn: parent; text: chc.text; font.pixelSize: 13; font.weight: Font.DemiBold; color: chc.cur ? Theme.onAccent : Theme.text }
        MouseArea { id: chm; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: chc.picked() }
    }
    component SectionLabel: Txt {
        Layout.fillWidth: true; Layout.topMargin: 6; leftPadding: 6
        font.pixelSize: 12; font.weight: Font.DemiBold; color: Theme.sub
    }
    component Entry: Rectangle {
        id: en
        property string icon
        property bool iconOn: false
        property string title
        property string sub
        property bool hot: false            // the selected / connected one
        default property alias trailing: tail.data
        readonly property bool hovered: eh.hovered
        signal clicked()
        signal rightClicked()
        HoverHandler { id: eh }
        Layout.fillWidth: true
        implicitHeight: 50
        radius: Theme.r(16)
        color: em.pressed ? Theme.ink(0.2) : em.containsMouse ? Theme.tileHover : hot ? Theme.ink(0.1) : "transparent"
        Behavior on color { ColorAnimation { duration: 140 } }
        MouseArea {
            id: em; anchors.fill: parent; hoverEnabled: true
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            onClicked: (m) => m.button === Qt.RightButton ? en.rightClicked() : en.clicked()
        }
        Rectangle {
            id: ic
            x: 8; y: 9; width: 32; height: 32; radius: 16
            color: en.iconOn ? Theme.accent : Theme.ink(0.12)
            Sym { anchors.centerIn: parent; icon: en.icon; size: 18; fill: true; color: en.iconOn ? Theme.onAccent : Theme.text }
        }
        Column {
            anchors.left: ic.right; anchors.leftMargin: 12; anchors.right: tail.left; anchors.rightMargin: 8
            y: 25 - height / 2
            Txt { width: parent.width; text: en.title; font.weight: en.hot ? Font.DemiBold : Font.Normal }
            Txt { width: parent.width; visible: text !== ""; text: en.sub; font.pixelSize: 12; color: Theme.sub }
        }
        Row { id: tail; anchors.right: parent.right; anchors.rightMargin: 12; y: 25 - height / 2; spacing: 8 }
    }
    component Pill: Rectangle {   // small text button (Disconnect, Join, Forget)
        id: pl
        property string text
        property string icon: ""            // instead of the text, where there's little room
        property bool primary: false
        signal clicked()
        width: icon ? 32 : pt.implicitWidth + 24; height: 28; radius: Theme.r(14)
        color: primary ? Theme.fill : pm.containsMouse ? Theme.ink(0.24) : Theme.ink(0.14)
        Sym { visible: pl.icon !== ""; anchors.centerIn: parent; icon: pl.icon; size: 16; color: pl.primary ? Theme.inverse : Theme.text }
        Txt { id: pt; visible: pl.icon === ""; anchors.centerIn: parent; text: pl.text; font.pixelSize: 12; font.weight: Font.DemiBold; color: pl.primary ? Theme.inverse : Theme.text }
        MouseArea { id: pm; anchors.fill: parent; hoverEnabled: true; onClicked: pl.clicked() }
    }
    component Spinner: Sym {
        id: spin
        icon: "progress_activity"; size: 18; color: Theme.sub
        RotationAnimator on rotation { running: spin.visible; loops: Animation.Infinite; from: 0; to: 360; duration: 900 }
    }

    ColumnLayout {
        id: col
        width: parent.width
        spacing: 4

        // header: back, title, the main switch
        RowLayout {
            Layout.fillWidth: true; Layout.preferredHeight: 44; Layout.rightMargin: root.headerInset
            spacing: 8
            Rectangle {
                visible: !root.embedded
                Layout.preferredWidth: 36; Layout.preferredHeight: 36; radius: Theme.r(18)
                color: bm.pressed ? Theme.ink(0.26) : bm.containsMouse ? Theme.ink(0.2) : Theme.ink(0.12)
                Sym { anchors.centerIn: parent; icon: "chevron_left"; size: 24 }
                MouseArea { id: bm; anchors.fill: parent; hoverEnabled: true; onClicked: root.back() }
            }
            Txt {
                Layout.fillWidth: true
                text: root.page === "wifi" ? "Wi-Fi" : root.page === "bt" ? "Bluetooth" : root.page === "look" ? "Appearance" : root.page === "focus" ? "Focus" : root.page === "dev" ? "Dev servers" : "Sound"
                font.pixelSize: root.embedded ? 26 : 18; font.weight: root.embedded ? Font.Bold : Font.DemiBold
            }
            Spinner { visible: (root.page === "wifi" && Net.scanning) || (root.page === "bt" && (Bluetooth.defaultAdapter?.discovering ?? false)) }
            Switch {
                visible: root.page !== "look" && root.page !== "focus" && root.page !== "dev"
                on: root.page === "wifi" ? Sys.wifi : root.page === "bt" ? Sys.bt : !Audio.muted
                onToggled: root.page === "wifi" ? Sys.toggleWifi() : root.page === "bt" ? Sys.toggleBt() : Audio.toggleMute()
            }
        }

        Flickable {
            id: flick
            Layout.fillWidth: true
            Layout.preferredHeight: Math.min(list.implicitHeight, root.listMax)
            contentHeight: list.implicitHeight
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            ColumnLayout {
                id: list
                width: flick.width
                spacing: 2

                // ---------------------------------------------------------- Dev servers (services/Dev.qml)
                Txt { visible: root.page === "dev" && Dev.ports.length === 0; Layout.fillWidth: true; Layout.margins: 10; wrapMode: Text.WordWrap; color: Theme.sub
                      text: "Nothing of yours is serving on this computer. Start a dev server (npm run dev, dotnet run…) and it shows up here." }
                Repeater {
                    model: root.page === "dev" ? Dev.ports : []
                    Entry {
                        required property var modelData
                        icon: modelData.dev ? "dns" : "lan"; iconOn: modelData.dev
                        title: "localhost:" + modelData.port
                        readonly property bool shared: Dev.sharePort === modelData.port && Dev.shareUrl !== ""
                        sub: modelData.label + (shared ? " · on phone" : modelData.local ? "" : " · network")
                        onClicked: Quickshell.execDetached(["xdg-open", "http://localhost:" + modelData.port])
                        Pill { text: "Open"; onClicked: Quickshell.execDetached(["xdg-open", "http://localhost:" + modelData.port]) }
                        Pill { text: "Copy"; icon: modelData.dev ? "content_copy" : ""; onClicked: Quickshell.execDetached(["wl-copy", "http://localhost:" + modelData.port]) }
                        Pill { visible: modelData.dev; text: "Phone"; icon: "qr_code"; primary: parent.parent.shared; onClicked: Dev.share(modelData.port) }
                        Pill { visible: modelData.dev; text: "Stop"; onClicked: Dev.stop(modelData.pid) }
                    }
                }
                Entry {
                    visible: root.page === "dev" && Dev.shareUrl !== ""
                    icon: "qr_code"; iconOn: true
                    title: "Open to your phone"; sub: "localhost:" + Dev.sharePort + " · show the code"
                    onClicked: Dev.showShare()
                    Pill { text: "Close it"; onClicked: Dev.unshare() }
                }
                SectionLabel { visible: root.page === "dev" && Dev.reviewsOn && Dev.reviews.length > 0; text: "Waiting for your review" }
                Repeater {
                    model: root.page === "dev" && Dev.reviewsOn ? Dev.reviews.slice(0, 6) : []
                    Entry {
                        required property var modelData
                        readonly property string dir: Dev.triedDir(modelData.id)
                        icon: "rate_review"; iconOn: true
                        title: modelData.title
                        sub: modelData.repo.replace(/^.*\//, "") + " #" + modelData.num + " · " + modelData.by
                        onClicked: Quickshell.execDetached(["xdg-open", modelData.url])
                        Spinner { visible: Dev.trying === modelData.id; anchors.verticalCenter: parent.verticalCenter }
                        Pill { visible: Dev.trying !== modelData.id; text: parent.parent.dir ? "Open" : "Try it"; onClicked: Dev.tryPr(modelData) }
                        Pill { visible: parent.parent.dir !== "" && Dev.trying !== modelData.id; text: "Done"; onClicked: Dev.donePr(modelData.id) }
                    }
                }
                SectionLabel { visible: root.page === "dev" && Dev.triedOnly.length > 0; text: "Pull requests you're trying" }
                Repeater {
                    model: root.page === "dev" ? Dev.triedOnly : []
                    Entry {
                        required property var modelData
                        icon: "folder"
                        title: modelData.title || modelData.id
                        sub: modelData.id.replace(/^.*\//, "").replace("#", " #")
                        onClicked: Dev.open(modelData.dir, "editor")
                        Spinner { visible: Dev.trying === modelData.id; anchors.verticalCenter: parent.verticalCenter }
                        Pill { visible: Dev.trying !== modelData.id; text: "Open"; onClicked: Dev.open(modelData.dir, "editor") }
                        Pill { visible: Dev.trying !== modelData.id; text: "Done"; onClicked: Dev.donePr(modelData.id) }
                    }
                }
                Txt { visible: root.page === "dev" && Dev.tryMsg !== ""; Layout.fillWidth: true; Layout.leftMargin: 10; Layout.rightMargin: 10; wrapMode: Text.WordWrap; color: Theme.sub; font.pixelSize: 12; text: Dev.tryMsg }
                SectionLabel { visible: root.page === "dev" && Dev.prsOk && Dev.prs.length > 0; text: "Your pull requests" }
                Repeater {
                    model: root.page === "dev" && Dev.prsOk ? Dev.prs.slice(0, 6) : []
                    Entry {
                        required property var modelData
                        readonly property string st: modelData.state
                        icon: st === "SUCCESS" ? "check_circle" : st === "FAILURE" || st === "ERROR" ? "cancel" : st === "NONE" ? "commit" : "pending"
                        iconOn: st === "SUCCESS"
                        title: modelData.title
                        sub: modelData.repo.replace(/^.*\//, "") + " #" + modelData.num + " · " + (st === "SUCCESS" ? "Checks passed" : st === "FAILURE" || st === "ERROR" ? "Checks failed" : st === "NONE" ? "No checks" : "Checks running")
                        onClicked: Quickshell.execDetached(["xdg-open", modelData.url])
                    }
                }
                // ---------------------------------------------------------- Appearance
                RowLayout {
                    visible: root.page === "look"
                    Layout.fillWidth: true; Layout.topMargin: 4
                    spacing: 10
                    Repeater {
                        model: [[false, "Dark"], [true, "Light"]]
                        Item {
                            id: modeCard
                            required property var modelData
                            readonly property bool cur: Theme.light === modelData[0]
                            Layout.fillWidth: true; Layout.preferredHeight: 118
                            Rectangle {   // a tiny desktop in that mode
                                id: mini
                                width: parent.width; height: 88; radius: Theme.r(16)
                                clip: true
                                color: modeCard.modelData[0] ? "#dcdde4" : "#15151b"
                                border.width: modeCard.cur ? 2.5 : 1
                                border.color: modeCard.cur ? Theme.accent : Theme.ink(0.18)
                                Image { anchors.fill: parent; anchors.margins: 2.5; source: Theme.wallpaper ? "file://" + Theme.wallpaper : ""
                                        fillMode: Image.PreserveAspectCrop; sourceSize.width: 240; opacity: 0.75; asynchronous: true }
                                Rectangle { x: 12; y: 12; width: parent.width * 0.42; height: 44; radius: Theme.r(10)
                                            color: modeCard.modelData[0] ? Qt.rgba(1, 1, 1, 0.78) : Qt.rgba(0.1, 0.1, 0.13, 0.78)
                                    Column { anchors.centerIn: parent; spacing: 5
                                        Rectangle { width: 34; height: 5; radius: 2.5; color: modeCard.modelData[0] ? "#222" : "#eee" }
                                        Rectangle { width: 24; height: 5; radius: 2.5; color: modeCard.modelData[0] ? "#888" : "#888" } } }
                                Rectangle { anchors.horizontalCenter: parent.horizontalCenter; anchors.bottom: parent.bottom; anchors.bottomMargin: 8
                                            width: parent.width * 0.55; height: 14; radius: 7
                                            color: modeCard.modelData[0] ? Qt.rgba(1, 1, 1, 0.78) : Qt.rgba(0.1, 0.1, 0.13, 0.78) }
                            }
                            Txt { anchors.top: mini.bottom; anchors.topMargin: 6; width: parent.width; horizontalAlignment: Text.AlignHCenter
                                  text: modeCard.modelData[1]; font.weight: modeCard.cur ? Font.DemiBold : Font.Normal; color: modeCard.cur ? Theme.text : Theme.sub }
                            MouseArea { anchors.fill: parent; onClicked: Theme.setLight(modeCard.modelData[0]) }
                        }
                    }
                }
                // ---- colours: where the accent comes from, how strong, the island and the panels
                SectionLabel { visible: root.page === "look"; text: "Accent colour" }
                Flow {
                    visible: root.page === "look"
                    Layout.fillWidth: true; spacing: 4
                    Swatch { img: Theme.wallpaper; cur: Theme.accentFrom === "wallpaper"; onPicked: root.theme("accent", "wallpaper") }
                    Repeater {      // the wallpaper's other colours
                        model: root.page === "look" ? root.wallColors.slice(1, 4) : []
                        Swatch { required property var modelData; required property int index
                                 fill: modelData; cur: Theme.accentFrom === "wallpaper:" + (index + 1); onPicked: root.theme("accent", "wallpaper:" + (index + 1)) }
                    }
                    Rectangle { width: 1; height: 34; color: "transparent" }
                    Repeater {
                        model: root.page === "look" ? root.presets : []
                        Swatch { required property var modelData; fill: modelData; cur: Theme.accentFrom === modelData; onPicked: root.theme("accent", modelData) }
                    }
                    Swatch {        // your own colour (picked from anything on screen); shown filled once chosen
                        readonly property bool own: /^#/.test(Theme.accentFrom) && !root.presets.includes(Theme.accentFrom)
                        icon: own ? "" : "colorize"; fill: own ? Theme.accentFrom : "transparent"; cur: own
                        onPicked: { Ui.closeAll(); Ui.settings = false; pickT.restart(); }
                        Timer { id: pickT; interval: 350; onTriggered: root.theme("pickcolor") }
                    }
                }
                Txt { visible: root.page === "look"; Layout.fillWidth: true; leftPadding: 6; font.pixelSize: 12; color: Theme.sub; wrapMode: Text.WordWrap
                      text: Theme.accentFrom === "wallpaper" ? "From the wallpaper: it changes with it"
                          : /^wallpaper:/.test(Theme.accentFrom) ? "Another colour from this wallpaper"
                          : "Your colour: it stays when the wallpaper changes" }
                SectionLabel { visible: root.page === "look"; text: "Colour style" }
                GridLayout {
                    visible: root.page === "look"
                    Layout.fillWidth: true; columns: 3; rowSpacing: 6; columnSpacing: 6
                    Repeater {
                        model: [["auto", "Automatic"], ["soft", "Soft"], ["vivid", "Vivid"], ["playful", "Playful"], ["muted", "Muted"], ["grey", "Grey"]]
                        Choice { required property var modelData; text: modelData[1]; cur: Theme.colorStyle === modelData[0]; onPicked: root.theme("style", modelData[0]) }
                    }
                }
                SectionLabel { visible: root.page === "look"; text: "Island" }
                RowLayout {
                    visible: root.page === "look"
                    Layout.fillWidth: true; spacing: 6
                    Choice { text: "Black"; cur: Theme.islandStyle === "black"; onPicked: { Theme.islandStyle = "black"; root.theme("look", "island", "black"); } }
                    Choice { text: "Tinted"; cur: Theme.islandStyle === "tinted"; onPicked: { Theme.islandStyle = "tinted"; root.theme("look", "island", "tinted"); } }
                }
                SectionLabel { visible: root.page === "look"; text: "Panels" }
                RowLayout {
                    visible: root.page === "look"
                    Layout.fillWidth: true; spacing: 6
                    Repeater {
                        model: [["clear", "Clear"], ["normal", "Normal"], ["solid", "Solid"]]
                        Choice { required property var modelData; text: modelData[1]; cur: Theme.glassLevel === modelData[0]
                                 onPicked: { Theme.glassLevel = modelData[0]; root.theme("look", "glass", modelData[0]); } }
                    }
                }
                Entry {
                    visible: root.page === "look"
                    Layout.topMargin: 4
                    icon: "style"; title: "Looks, corners, windows and font"; sub: "Save a look, make it square, change the font"
                    onClicked: Ui.openSettings("style")
                    Sym { icon: "chevron_right"; size: 20; color: Theme.sub }
                }
                SectionLabel { visible: root.page === "look"; text: "Wallpaper" }
                GridLayout {
                    visible: root.page === "look"
                    Layout.fillWidth: true
                    columns: 3; rowSpacing: 8; columnSpacing: 8
                    Repeater {
                        model: root.walls
                        Rectangle {
                            id: wp
                            required property string modelData
                            readonly property string filePath: modelData
                            readonly property bool cur: Theme.wallpaper === filePath
                            Layout.fillWidth: true; Layout.preferredHeight: 64
                            radius: Theme.r(12); clip: true
                            color: Theme.ink(0.1)
                            Image { anchors.fill: parent; source: "file://" + wp.filePath; fillMode: Image.PreserveAspectCrop
                                    sourceSize.width: 200; asynchronous: true }
                            // a live (video) wallpaper: its still frame, with a play badge
                            Rectangle { visible: wp.filePath.indexOf("/daimler/live/") >= 0
                                        anchors.right: parent.right; anchors.bottom: parent.bottom; anchors.margins: 5
                                        width: 20; height: 20; radius: 10; color: Qt.rgba(0, 0, 0, 0.55)
                                        Sym { anchors.centerIn: parent; icon: "play_arrow"; size: 15; color: "#ffffff" } }
                            Rectangle { anchors.fill: parent; radius: Theme.r(12); color: "transparent"
                                        border.width: wp.cur ? 3 : wpm.containsMouse ? 2 : 0; border.color: wp.cur ? Theme.accent : Theme.ink(0.6) }
                            MouseArea { id: wpm; anchors.fill: parent; hoverEnabled: true
                                onClicked: Quickshell.execDetached(["python3", "-I", Quickshell.shellDir + "/scripts/theme.py", "wallpaper", wp.filePath]) }
                        }
                    }
                }
                Entry {
                    visible: root.page === "look"
                    Layout.topMargin: 6
                    icon: "add_photo_alternate"
                    title: "Choose a picture or video…"
                    sub: "A video becomes a live wallpaper. Or put them in Pictures › Wallpapers to see them here"
                    onClicked: { pickP.running = false; pickP.running = true; }
                    Process { id: pickP; command: ["python3", "-I", Quickshell.shellDir + "/scripts/theme.py", "pick"]; onExited: root.listWalls() }
                }
                // a picture for each workspace (modules/Wallpaper.qml fades it in when you go there)
                SectionLabel { visible: root.page === "look"; text: "A picture for each workspace" }
                Row {
                    visible: root.page === "look"
                    Layout.fillWidth: true
                    spacing: 8
                    Repeater {
                        model: root.page === "look" ? 5 : 0
                        Rectangle {
                            id: wsT
                            required property int index
                            readonly property string n: String(index + 1)
                            readonly property string pic: (Ui.opt("wsWalls") || {})[n] || ""
                            width: 72; height: 46; radius: Theme.r(10); clip: true
                            color: Theme.tile
                            border.width: wsM.containsMouse ? 2 : 0; border.color: Theme.accent
                            Image { anchors.fill: parent; anchors.margins: 2; fillMode: Image.PreserveAspectCrop; asynchronous: true
                                    sourceSize: Qt.size(144, 92); source: "file://" + (wsT.pic || Theme.wallpaper); opacity: wsT.pic ? 1 : 0.35 }
                            Text { anchors.left: parent.left; anchors.bottom: parent.bottom; anchors.margins: 5; text: wsT.n
                                   color: "#ffffff"; font.family: Theme.font; font.pixelSize: 13; font.weight: Font.Bold; style: Text.Outline; styleColor: Qt.rgba(0, 0, 0, 0.5) }
                            MouseArea { id: wsM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                onClicked: { wsPick.n = wsT.n; wsPick.running = false; wsPick.running = true; } }
                            Rectangle {   // × : back to the wallpaper
                                visible: !!wsT.pic && wsM.containsMouse || xM.containsMouse
                                anchors.right: parent.right; anchors.top: parent.top; anchors.margins: 4
                                width: 18; height: 18; radius: 9; color: Qt.rgba(0, 0, 0, 0.6)
                                Sym { anchors.centerIn: parent; icon: "close"; size: 12; color: "#ffffff" }
                                MouseArea { id: xM; anchors.fill: parent; hoverEnabled: true
                                    onClicked: { const m = Object.assign({}, Ui.opt("wsWalls") || {}); delete m[wsT.n]; Ui.setOpt("wsWalls", m); } }
                            }
                        }
                    }
                    Process {
                        id: wsPick
                        property string n: ""
                        command: ["python3", "-I", Quickshell.shellDir + "/scripts/theme.py", "pick-picture", "Picture for workspace " + n]
                        stdout: StdioCollector { onStreamFinished: { try { const r = JSON.parse(text);
                            if (r.ok) { const m = Object.assign({}, Ui.opt("wsWalls") || {}); m[wsPick.n] = r.path; Ui.setOpt("wsWalls", m); } } catch (e) {} } }
                    }
                }
                Text { visible: root.page === "look"; Layout.fillWidth: true; wrapMode: Text.WordWrap; font.family: Theme.font; font.pixelSize: 11; color: Theme.sub
                       text: "Click one to choose its picture; faded ones use your wallpaper. Colours always come from the wallpaper" }
                Entry {
                    visible: root.page === "look" && !!Theme.live
                    Layout.topMargin: 6
                    icon: "battery_charging_full"
                    title: "Play the live wallpaper on battery"
                    sub: "It pauses behind windows anyway; on battery it also stops, unless this is on"
                    onClicked: Ui.setOpt("liveOnBattery", !Ui.opt("liveOnBattery"))
                    Switch { on: Ui.opt("liveOnBattery"); onToggled: Ui.setOpt("liveOnBattery", !Ui.opt("liveOnBattery")) }
                }
                Entry {
                    visible: root.page === "look"
                    Layout.topMargin: 6
                    icon: "dock_to_bottom"
                    title: "Hide the dock"
                    sub: "Shows when you touch the bottom edge"
                    onClicked: Ui.setDockAutoHide(!Ui.dockAutoHide)
                    Switch { on: Ui.dockAutoHide; onToggled: Ui.setDockAutoHide(!Ui.dockAutoHide) }
                }
                // one pointer in every app (it used to change over KDE apps)
                SectionLabel { visible: root.page === "look"; text: "Pointer" }
                RowLayout {
                    visible: root.page === "look"
                    Layout.fillWidth: true; spacing: 8
                    Repeater {
                        model: [["Adwaita", "Classic"], ["Bibata-Modern-Classic", "Rounded"], ["breeze_cursors", "Breeze"]]
                        Rectangle {
                            required property var modelData
                            readonly property bool cur: Ui.cursor === modelData[0]
                            Layout.fillWidth: true; Layout.preferredHeight: 40; radius: Theme.r(12)
                            color: cur ? Theme.accent : pm.containsMouse ? Theme.tileHover : Theme.tile
                            Txt { anchors.centerIn: parent; text: parent.modelData[1]; font.pixelSize: 13; font.weight: Font.DemiBold; color: parent.cur ? Theme.onAccent : Theme.text }
                            MouseArea { id: pm; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: Ui.setCursor(parent.modelData[0]) }
                        }
                    }
                    Repeater {
                        model: [[24, "Normal"], [32, "Large"]]
                        Rectangle {
                            required property var modelData
                            readonly property bool cur: Ui.cursorSize === modelData[0]
                            Layout.preferredWidth: 78; Layout.preferredHeight: 40; radius: Theme.r(12)
                            color: cur ? Theme.accent : pz.containsMouse ? Theme.tileHover : Theme.tile
                            Txt { anchors.centerIn: parent; text: parent.modelData[1]; font.pixelSize: 13; font.weight: Font.DemiBold; color: parent.cur ? Theme.onAccent : Theme.text }
                            MouseArea { id: pz; anchors.fill: parent; hoverEnabled: true; onClicked: Ui.setCursor(Ui.cursor, parent.modelData[0]) }
                        }
                    }
                }

                // ---------------------------------------------------------- Focus
                Repeater {
                    model: root.page === "focus" ? [
                        ["", "do_not_disturb_off", "Off", "Every notification pops up"],
                        ["dnd", "do_not_disturb_on", "Do not disturb", "Nothing pops up (urgent ones still do)"],
                        ["work", "work", "Work", (Ui.focusAllow.work ?? []).length ? "Only " + Ui.focusAllow.work.join(", ") : "Pick the apps that may interrupt you in Settings"],
                        ["sleep", "bedtime", "Sleep", "Night light on, nothing pops up" + (Ui.sleepAuto.on ? " · on by itself " + Ui.sleepAuto.from + ":00–" + Ui.sleepAuto.to + ":00" : "")]
                    ] : []
                    Entry {
                        id: fe
                        required property var modelData
                        icon: modelData[1]; iconOn: modelData[0] === "" ? !Ui.dnd : Ui.dnd && (Ui.focus === modelData[0] || (modelData[0] === "dnd" && Ui.focus === ""))
                        hot: iconOn
                        title: modelData[2]; sub: modelData[3]
                        onClicked: Ui.setFocus(modelData[0])
                        Sym { visible: fe.hot; icon: "check"; size: 20; color: Theme.accent }
                    }
                }
                Entry {
                    visible: root.page === "focus"
                    icon: "tune"; title: "Focus settings"; sub: "Allowed apps, Sleep at night"
                    onClicked: Ui.openSettings("notifications")
                    Sym { icon: "chevron_right"; size: 18; color: Theme.sub }
                }

                // ---------------------------------------------------------- Wi-Fi
                Txt {
                    visible: root.page === "wifi" && !Sys.wifi
                    Layout.fillWidth: true; Layout.topMargin: 12; Layout.bottomMargin: 12
                    horizontalAlignment: Text.AlignHCenter; color: Theme.sub
                    text: "Wi-Fi is off"
                }
                Txt {
                    visible: root.page === "wifi" && Sys.wifi && Net.networks.length === 0
                    Layout.fillWidth: true; Layout.topMargin: 12; Layout.bottomMargin: 12
                    horizontalAlignment: Text.AlignHCenter; color: Theme.sub
                    text: Net.scanning ? "Looking for networks…" : "No networks found"
                }
                Repeater {
                    model: root.page === "wifi" && Sys.wifi ? Net.networks : []
                    ColumnLayout {
                        id: netItem
                        required property var modelData
                        readonly property bool asking: pass.asking === modelData.ssid
                        Layout.fillWidth: true
                        spacing: 0
                        Entry {
                            icon: modelData.signal > 66 ? "network_wifi" : modelData.signal > 33 ? "network_wifi_2_bar" : "network_wifi_1_bar"
                            iconOn: modelData.active
                            hot: modelData.active
                            title: modelData.ssid
                            sub: Net.busy === modelData.ssid ? "Connecting…"
                               : Net.failed === modelData.ssid ? Net.error
                               : [modelData.active ? "Connected" : modelData.known ? "Saved" : "", modelData.band ? modelData.band + " GHz" : ""].filter(x => x).join(" · ")
                            onClicked: {
                                if (modelData.active || Net.busy) return;
                                if (Net.needsPassword(modelData)) { pass.asking = modelData.ssid; pass.text = ""; pass.forceActiveFocus(); }
                                else Net.join(modelData.ssid, "");
                            }
                            onRightClicked: if (modelData.known) Net.forget(modelData.ssid)
                            Sym { visible: modelData.secure && !modelData.active; icon: "lock"; size: 15; color: Theme.sub; anchors.verticalCenter: parent.verticalCenter }
                            Spinner { visible: Net.busy === modelData.ssid }
                            Pill { visible: modelData.active; text: "Disconnect"; onClicked: Net.disconnect(modelData.ssid) }
                            Pill { visible: parent.parent.hovered && modelData.known && !modelData.active && Net.busy !== modelData.ssid; text: "Forget"; onClicked: Net.forget(modelData.ssid) }
                        }
                        // password for a new secured network, right under it
                        Rectangle {
                            visible: netItem.asking
                            Layout.fillWidth: true; Layout.preferredHeight: 44; Layout.leftMargin: 8; Layout.rightMargin: 8; Layout.bottomMargin: 6
                            radius: Theme.r(14); color: Theme.ink(0.1)
                            border.width: 1; border.color: Theme.ink(0.18)
                            TextInput {
                                anchors.left: parent.left; anchors.leftMargin: 14; anchors.right: join.left; anchors.rightMargin: 8
                                anchors.verticalCenter: parent.verticalCenter
                                text: pass.text; onTextChanged: pass.text = text
                                focus: netItem.asking
                                echoMode: show.on ? TextInput.Normal : TextInput.Password
                                color: Theme.text; font.family: Theme.font; font.pixelSize: 14
                                selectionColor: Theme.accent
                                Txt { visible: !parent.text; text: "Password"; color: Theme.sub; anchors.verticalCenter: parent.verticalCenter }
                                Keys.onReturnPressed: join.clicked()
                                Keys.onEscapePressed: pass.asking = ""
                            }
                            Sym { id: show; property bool on: false; anchors.right: join.left; anchors.rightMargin: 6; anchors.verticalCenter: parent.verticalCenter
                                  icon: on ? "visibility_off" : "visibility"; size: 17; color: Theme.sub
                                  MouseArea { anchors.fill: parent; anchors.margins: -6; onClicked: show.on = !show.on } }
                            Pill { id: join; anchors.right: parent.right; anchors.rightMargin: 8; anchors.verticalCenter: parent.verticalCenter
                                   text: "Join"; primary: true
                                   onClicked: if (pass.text.length >= 8) { Net.join(netItem.modelData.ssid, pass.text); pass.asking = ""; pass.text = ""; } }
                        }
                    }
                }

                // 5 GHz networks: why they're missing, and the fix (scripts/wifi5.py)
                Entry {
                    visible: root.page === "wifi" && Sys.wifi && Wifi5.info.state === "no-country"
                    Layout.topMargin: 6
                    icon: "wifi_channel"; hot: true
                    title: Wifi5.fixing ? "Setting the Wi-Fi country…" : "5 GHz networks may be hidden"
                    sub: Wifi5.msg || ("No Wi-Fi country is set, so this Wi-Fi card leaves 5 GHz out."
                         + (Wifi5.info.suggest ? " Set it to " + Wifi5.info.suggestName + "? (asks for your password)" : " Set one in Settings › Wi-Fi"))
                    onClicked: if (Wifi5.info.suggest) Wifi5.fix(Wifi5.info.suggest)
                    Pill { visible: !!Wifi5.info.suggest && !Wifi5.fixing; text: "Fix"; onClicked: Wifi5.fix(Wifi5.info.suggest) }
                }
                Entry {
                    visible: root.page === "wifi" && Sys.wifi && Wifi5.info.state === "card-24"
                    Layout.topMargin: 6
                    icon: "wifi"
                    title: "This Wi-Fi card only does 2.4 GHz"
                    sub: (Wifi5.info.card ? Wifi5.info.card + ": " : "") + "5 GHz networks need a different card or a small USB Wi-Fi adapter"
                }
                // the country itself, to check or change (Settings only)
                Entry {
                    visible: root.embedded && root.page === "wifi" && Sys.wifi && Wifi5.info.state === "ok" && !!Wifi5.info.country && !Wifi5.info.selfManaged
                    Layout.topMargin: 6
                    icon: "public"
                    title: "Wi-Fi country: " + (Wifi5.info.countryName || Wifi5.info.country)
                    sub: Wifi5.msg || (Wifi5.info.suggest && Wifi5.info.suggest !== Wifi5.info.country
                         ? "Your time zone says " + Wifi5.info.suggestName + ": the channels you may use depend on it"
                         : "Which 2.4 and 5 GHz channels this computer may use")
                    Pill { visible: !!Wifi5.info.suggest && Wifi5.info.suggest !== Wifi5.info.country && !Wifi5.fixing
                           text: "Use " + Wifi5.info.suggestName; onClicked: Wifi5.fix(Wifi5.info.suggest) }
                }

                // ---------------------------------------------------------- Bluetooth
                readonly property var btAll: (Bluetooth.devices?.values ?? []).filter(d => d.name || d.deviceName)
                SectionLabel { visible: root.page === "bt" && Sys.bt && list.btAll.some(d => d.paired || d.bonded); text: "My devices" }
                Repeater {
                    model: root.page === "bt" && Sys.bt ? list.btAll.filter(d => d.paired || d.bonded).sort((a, b) => b.connected - a.connected) : []
                    Entry {
                        required property var modelData
                        readonly property int st: modelData.state
                        icon: (modelData.icon || "").includes("headset") || (modelData.icon || "").includes("audio") ? "headphones"
                            : (modelData.icon || "").includes("phone") ? "smartphone" : (modelData.icon || "").includes("mouse") ? "mouse"
                            : (modelData.icon || "").includes("keyboard") ? "keyboard" : "bluetooth"
                        iconOn: modelData.connected
                        hot: modelData.connected
                        title: modelData.name || modelData.deviceName
                        sub: st === BluetoothDeviceState.Connecting ? "Connecting…" : st === BluetoothDeviceState.Disconnecting ? "Disconnecting…"
                           : modelData.connected ? ("Connected" + (modelData.batteryAvailable ? " · " + Math.round(modelData.battery * 100) + "%" : "")) : "Not connected"
                        onClicked: modelData.connected ? modelData.disconnect() : modelData.connect()
                        onRightClicked: modelData.forget()
                        Spinner { visible: st === BluetoothDeviceState.Connecting || st === BluetoothDeviceState.Disconnecting }
                    }
                }
                SectionLabel { visible: root.page === "bt" && Sys.bt; text: "Nearby" }
                Txt {
                    visible: root.page === "bt" && Sys.bt && !list.btAll.some(d => !d.paired && !d.bonded)
                    Layout.fillWidth: true; leftPadding: 6; color: Theme.sub; font.pixelSize: 13
                    text: "Looking for devices… put yours in pairing mode"
                }
                Repeater {
                    model: root.page === "bt" && Sys.bt ? list.btAll.filter(d => !d.paired && !d.bonded) : []
                    Entry {
                        required property var modelData
                        icon: "bluetooth_searching"
                        title: modelData.name || modelData.deviceName
                        sub: modelData.pairing ? "Pairing…" : "Tap to pair"
                        onClicked: if (!modelData.pairing) { modelData.trusted = true; modelData.pair(); }
                        Connections { target: modelData; function onPairedChanged() { if (modelData.paired) modelData.connect(); } }
                        Spinner { visible: modelData.pairing }
                    }
                }
                Txt {
                    visible: root.page === "bt" && !Sys.bt
                    Layout.fillWidth: true; Layout.topMargin: 12; Layout.bottomMargin: 12
                    horizontalAlignment: Text.AlignHCenter; color: Theme.sub
                    text: "Bluetooth is off"
                }

                // ---------------------------------------------------------- Sound
                readonly property var pwNodes: Pipewire.nodes?.values ?? []
                readonly property var outputs: pwNodes.filter(n => n.audio && n.isSink && !n.isStream)
                readonly property var inputs: pwNodes.filter(n => n.audio && !n.isSink && !n.isStream)
                readonly property var apps: pwNodes.filter(n => n.audio && n.isSink && n.isStream)
                readonly property string appIds: root.page === "sound" ? apps.map(n => n.id).join(" ") : ""
                onAppIdsChanged: if (appIds) AppOut.look()
                function appKey(n) { const p = n.properties ?? {}; return p["application.process.binary"] || p["application.name"] || n.name; }
                PwObjectTracker { objects: root.page === "sound" ? list.pwNodes : [] }

                SectionLabel { visible: root.page === "sound"; text: "Output" }
                Repeater {
                    model: root.page === "sound" ? list.outputs : []
                    Entry {
                        required property var modelData
                        readonly property bool cur: modelData === Pipewire.defaultAudioSink
                        icon: (modelData.name || "").includes("bluez") ? "headphones" : (modelData.name || "").includes("hdmi") ? "tv" : "speaker"
                        iconOn: cur; hot: cur
                        title: modelData.description || modelData.nickname || modelData.name
                        onClicked: Pipewire.preferredDefaultAudioSink = modelData
                        Sym { visible: cur; icon: "check"; size: 18; color: Theme.accent }
                    }
                }
                SectionLabel { visible: root.page === "sound"; text: "Input" }
                Repeater {
                    model: root.page === "sound" ? list.inputs.filter(n => n.name !== CleanMic.node) : []
                    Entry {
                        required property var modelData
                        readonly property bool cur: modelData === Pipewire.defaultAudioSource || (CleanMic.on && CleanMic.st.mic === (modelData.description || modelData.name))
                        icon: "mic"; iconOn: cur; hot: cur
                        title: modelData.description || modelData.nickname || modelData.name
                        onClicked: CleanMic.on ? CleanMic.use(modelData.name) : Pipewire.preferredDefaultAudioSource = modelData
                        Sym { visible: cur; icon: "check"; size: 18; color: Theme.accent }
                    }
                }
                Entry {
                    visible: root.page === "sound"
                    icon: "graphic_eq"; iconOn: CleanMic.on; hot: CleanMic.on
                    title: "Clean microphone"
                    sub: CleanMic.busy ? (CleanMic.st.installed ? "Starting…" : "Installing the noise filter (about 21 MB)…")
                       : CleanMic.msg || (CleanMic.on ? "Keyboard clicks, fans and background sound are filtered out"
                       : CleanMic.st.installed ? "Filters out keyboard clicks, fan noise and background sound"
                       : "Filters out keyboard clicks, fan noise and background sound. Turning it on installs a small filter (asks for your password)")
                    onClicked: if (!CleanMic.busy) CleanMic.set(!CleanMic.on)
                    Switch { on: CleanMic.on; onToggled: if (!CleanMic.busy) CleanMic.set(!CleanMic.on) }
                }
                SectionLabel { visible: root.page === "sound" && list.apps.length > 0; text: "Apps" }
                Repeater {
                    model: root.page === "sound" ? list.apps : []
                    Item {
                        id: appRow
                        required property var modelData
                        readonly property string appName: {
                            const pr = modelData.properties ?? {};
                            const n = pr["application.name"] || modelData.description || modelData.name || "";
                            if (!n.startsWith("PipeWire ALSA")) return n;
                            const bin = pr["application.process.binary"] || "";
                            return bin.startsWith("python") ? "Atlas" : bin || n;   // Atlas plays through ALSA from python
                        }
                        readonly property real vol: modelData.audio?.volume ?? 0
                        // which output this app plays on, when there's more than one (services/AppOut.qml)
                        readonly property var chosen: list.outputs.find(o => AppOut.pinned(modelData, o)) ?? null
                        Layout.fillWidth: true; Layout.preferredHeight: outs.visible ? 58 + outs.height : 52
                        Flow {
                            id: outs
                            visible: list.outputs.length > 1
                            x: 50; y: 46; width: parent.width - 62; spacing: 6
                            Repeater {
                                model: outs.visible ? [null, ...list.outputs] : []
                                Rectangle {
                                    id: oc
                                    required property var modelData
                                    readonly property bool cur: appRow.chosen === modelData
                                    width: Math.min(outs.width, ocT.implicitWidth + 22); height: 26; radius: Theme.r(13)
                                    color: cur ? Theme.fill : ocM.containsMouse ? Theme.tileHover : Theme.tile
                                    Txt { id: ocT; x: 11; width: parent.width - 22; elide: Text.ElideRight; anchors.verticalCenter: parent.verticalCenter; font.pixelSize: 11
                                          color: oc.cur ? Theme.inverse : Theme.text; text: oc.modelData ? oc.modelData.description || oc.modelData.nickname || oc.modelData.name : "Automatic" }
                                    MouseArea { id: ocM; anchors.fill: parent; hoverEnabled: true
                                                onClicked: AppOut.set(list.apps.filter(a => list.appKey(a) === list.appKey(appRow.modelData)), oc.modelData) }
                                }
                            }
                        }
                        IconImage {
                            x: 10; y: 12; implicitSize: 28
                            source: Quickshell.iconPath(appRow.modelData.properties?.["application.icon-name"] || (appRow.appName || "").toLowerCase(), "audio-x-generic")
                        }
                        Txt { x: 50; y: 6; width: parent.width - 60; text: appRow.appName; font.pixelSize: 13 }
                        Rectangle {   // thin slider
                            id: track
                            x: 50; y: 30; width: parent.width - 62; height: 8; radius: 4
                            color: Theme.ink(0.16)
                            Rectangle { width: Math.max(8, track.width * Math.min(1, appRow.vol)); height: 8; radius: 4; color: appRow.modelData.audio?.muted ? Theme.sub : Theme.text }
                            MouseArea {
                                anchors.fill: parent; anchors.margins: -8; preventStealing: true
                                function put(x) { if (appRow.modelData.audio) appRow.modelData.audio.volume = Math.max(0, Math.min(1, (x - 8) / track.width)); }
                                onPressed: (m) => put(m.x)
                                onPositionChanged: (m) => { if (pressed) put(m.x); }
                                onWheel: (w) => { if (appRow.modelData.audio) appRow.modelData.audio.volume = Math.max(0, Math.min(1, appRow.vol + (w.angleDelta.y > 0 ? 0.05 : -0.05))); }
                            }
                        }
                    }
                }
            }
        }

        // footer: the full settings app for anything not here
        Entry {   // the same page in Daimler Settings, with more room
            visible: !root.embedded && (root.page === "wifi" || root.page === "bt" || root.page === "sound")
            icon: "settings"
            title: "Open in Settings"
            onClicked: Ui.openSettings(root.page)
            Sym { icon: "open_in_new"; size: 16; color: Theme.sub }
        }
    }

    // scanning only while a page is open
    property alias passState: pass
    QtObject { id: pass; property string asking: ""; property string text: ""; function forceActiveFocus() {} }
    onPageChanged: { pass.asking = ""; pass.text = ""; flick.contentY = 0; listWalls(); if (page === "wifi") Wifi5.check(); }
    // the list nmcli already has right away, then a fresh scan, then every 12 s
    Timer {
        id: rescan
        running: root.active && root.page === "wifi" && Sys.wifi && pass.asking === ""
        repeat: true; interval: 12000
        onRunningChanged: if (running) { Net.scan(false); first.restart(); }
        onTriggered: Net.scan(true)
    }
    Timer { id: first; interval: 700; onTriggered: Net.scan(true) }
    Binding {
        when: root.active && root.page === "bt" && Sys.bt && !!Bluetooth.defaultAdapter
        target: Bluetooth.defaultAdapter; property: "discovering"; value: true
        restoreMode: Binding.RestoreNone
    }
    onActiveChanged: if (!active && Bluetooth.defaultAdapter?.discovering) Bluetooth.defaultAdapter.discovering = false
}
