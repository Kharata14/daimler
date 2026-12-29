import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Widgets
import qs
import qs.services
import qs.components

// Daimler Store: find, install, update and remove apps without a terminal. One place for the
// official repos, the AUR (community), Flathub and AppImages; double-click a downloaded
// installer and it opens here. Backend: scripts/store.py. Same look as Daimler Settings.
//   qs -c daimler ipc call store start | page <discover|installed|updates|downloads> | file <path>
Scope {
    id: scope
    property string page: "discover"
    property string file: ""          // a downloaded installer to look at
    // the update check goes online (several seconds): remembered between openings for 10 minutes
    property var ups: []
    property real upsAt: 0

    // One job at a time. It lives out here, not in the window: closing the window must not kill an
    // install halfway (the island would then say "Installing…" for ever)
    readonly property string py: Quickshell.shellDir + "/scripts/store.py"
    property var job: null            // { label, src, name, kind }
    property var jobLog: []
    property string jobResult: ""     // "", "ok", "fail"
    property var queue: []
    signal jobEnded()
    function act(kind, src, name, label) {
        const j = { kind: kind, src: src, name: name, label: label };
        if (scope.job) { scope.queue = [...scope.queue, j]; return; }
        start(j);
    }
    function start(j) {
        scope.job = j; scope.jobLog = []; scope.jobResult = "";
        jobP.command = ["python3", "-I", scope.py, "run", ...(j.kind === "update" ? ["update"] : [j.kind, j.src, j.name])];
        jobP.running = true;
        Activities.set({ id: "store", kind: "store", title: j.label || "Store", sub: "Starting…", progress: -1, icon: "storefront" });
    }
    // asked from elsewhere (services/OpenWith.qml): install, then open the file that needed it
    property string thenOpen: ""
    Connections { target: Ui; function onInstallApp(src, name, label, thenOpen) {
        scope.thenOpen = thenOpen; scope.act("install", src, name, "Installing " + label); } }
    onJobEnded: {
        if (scope.thenOpen && scope.jobResult === "ok")
            Quickshell.execDetached(["sh", "-c", "python3 -I \"$0\" refresh >/dev/null; xdg-open \"$1\"", OpenWith.py, scope.thenOpen]);
        scope.thenOpen = "";
        OpenWith.refresh();
        Looks.refreshPacks();          // a new icon pack shows up in Settings › Style
    }
    function busy(name) { return (scope.job && scope.job.name === name) || scope.queue.some(q => q.name === name); }
    Process {
        id: jobP
        stdout: SplitParser { onRead: (line) => {
            let m; try { m = JSON.parse(line); } catch (e) { return; }
            if (m.op === "log") {
                scope.jobLog = [...scope.jobLog.slice(-60), m.text];
                // pacman / flatpak count their steps: "(3/12) upgrading ..."
                const n = String(m.text).match(/\((\d+)\/(\d+)\)/);
                Activities.set({ id: "store", kind: "store", title: scope.job?.label || "Store", sub: String(m.text).trim().slice(0, 60),
                                 progress: n && +n[2] > 0 ? Math.min(1, +n[1] / +n[2]) : -1, icon: "storefront" });
            }
            else if (m.op === "done") scope.jobResult = m.ok ? "ok" : "fail";
        } }
        onExited: {
            if (!scope.jobResult) scope.jobResult = "fail";
            if (scope.job.kind === "update") scope.upsAt = 0;   // the list of updates is out of date now
            const ok = scope.jobResult === "ok";
            Activities.drop("store");
            if (Activities.allowed("store")) Activities.finished({ title: scope.job.label || "Store", sub: ok ? "Done" : "That didn't work · see the Store",
                                                                    icon: ok ? "task_alt" : "error", path: "", ok: ok, kind: "store" });
            doneT.restart();
            scope.jobEnded();
        }
    }
    Timer { id: doneT; interval: scope.jobResult === "ok" ? 1800 : 15000
            onTriggered: { scope.job = null; if (scope.queue.length) { const n = scope.queue[0]; scope.queue = scope.queue.slice(1); scope.start(n); } } }

    IpcHandler {
        target: "store"
        function start(): void { Ui.closeAll(); Ui.store = true; }
        function page(p: string): void { scope.page = p; Ui.closeAll(); Ui.store = true; }
        function file(path: string): void { scope.file = path; scope.page = "file"; Ui.closeAll(); Ui.store = true; }
        function install(src: string, name: string): void { scope.act("install", src, name, "Installing " + name); }
    }

    LazyLoader {
        active: Ui.store
        FloatingWindow {
            id: win
            title: "Daimler Store"
            implicitWidth: 1080; implicitHeight: 740
            color: Theme.light ? Qt.rgba(0.95, 0.95, 0.97, 0.66) : Qt.rgba(0.07, 0.07, 0.09, 0.58)
            onVisibleChanged: if (!visible) Ui.store = false

            readonly property string py: Quickshell.shellDir + "/scripts/store.py"
            readonly property var pages: [
                { id: "discover", label: "Discover", icon: "explore" },
                { id: "installed", label: "My apps", icon: "apps" },
                { id: "updates", label: "Updates", icon: "update" },
                { id: "downloads", label: "Downloaded installers", icon: "download" }
            ]
            // easy picks for common jobs (official repo names)
            readonly property var picks: [
                { name: "gwenview", title: "Gwenview", icon: "org.kde.gwenview", desc: "Look at your photos" },
                { name: "okular", title: "Okular", icon: "okular", desc: "Read PDFs and documents" },
                { name: "obs-studio", title: "OBS Studio", icon: "com.obsproject.Studio", desc: "Record and stream your screen" },
                { name: "libreoffice-fresh", title: "LibreOffice", icon: "libreoffice-main", desc: "Documents, spreadsheets, slides" },
                { name: "gimp", title: "GIMP", icon: "gimp", desc: "Edit pictures" },
                { name: "kdenlive", title: "Kdenlive", icon: "kdenlive", desc: "Edit videos" },
                { name: "qbittorrent", title: "qBittorrent", icon: "qbittorrent", desc: "Download torrents" },
                { name: "ark", title: "Ark", icon: "ark", desc: "Open zip and rar archives" },
                { name: "obsidian", title: "Obsidian", icon: "obsidian", desc: "Notes" },
                { name: "krita", title: "Krita", icon: "krita", desc: "Draw and paint" }
            ]

            // ---------------------------------------------------------- data
            property var apps: []
            readonly property var ups: scope.ups
            property bool upsLoading: false
            property var found: []
            property bool searching: false
            property string query: ""
            property var dls: []
            property var pickIcons: ({})
            Process { running: true; command: ["python3", "-I", win.py, "icons", ...win.picks.map(p => p.name)]
                      stdout: StdioCollector { onStreamFinished: { try { win.pickIcons = JSON.parse(text); } catch (e) {} } } }
            property var info: null
            readonly property var installedNames: apps.map(a => a.package)
            function load(what) {
                if (what === "installed") instP.running = true;
                else if (what === "updates") { win.upsLoading = true; upP.running = true; }
                else if (what === "downloads") dlP.running = true;
            }
            Process { id: instP; running: true; command: ["python3", "-I", win.py, "installed"]
                      stdout: StdioCollector { onStreamFinished: { try { win.apps = JSON.parse(text); } catch (e) {} } } }
            Process { id: upP; running: Date.now() - scope.upsAt > 600000; command: ["python3", "-I", win.py, "updates"]
                      onRunningChanged: if (running) win.upsLoading = true
                      stdout: StdioCollector { onStreamFinished: { try { scope.ups = JSON.parse(text); scope.upsAt = Date.now(); } catch (e) {} win.upsLoading = false; } } }
            Process { id: dlP; running: true; command: ["python3", "-I", win.py, "downloads"]
                      stdout: StdioCollector { onStreamFinished: { try { win.dls = JSON.parse(text); } catch (e) {} } } }
            Process { id: findP; property string asked: ""; command: ["python3", "-I", win.py, "search", asked]
                      stdout: StdioCollector { onStreamFinished: { if (findP.asked !== win.query) return; try { win.found = JSON.parse(text); } catch (e) { win.found = []; } win.searching = false; } }
                      onExited: if (asked !== win.query && win.query.length >= 2) findSoon.restart() }
            Timer { id: findSoon; interval: 350; onTriggered: { if (findP.running) return; findP.asked = win.query; win.searching = true; findP.running = true; } }
            Process { id: inspP; command: ["python3", "-I", win.py, "inspect", scope.file]
                      stdout: StdioCollector { onStreamFinished: { try { win.info = JSON.parse(text); } catch (e) {} } } }
            Connections { target: scope
                function onFileChanged() { win.info = null; if (scope.file) inspP.running = true; }
                function onPageChanged() { pageIn.jump(0); if (scope.page === "downloads") dlP.running = true; } }
            Component.onCompleted: if (scope.file) inspP.running = true

            // ---------------------------------------------------------- the job (it runs in the scope)
            readonly property var job: scope.job
            readonly property var jobLog: scope.jobLog
            readonly property string jobResult: scope.jobResult
            readonly property var queue: scope.queue
            function act(kind, src, name, label) { scope.act(kind, src, name, label); }
            function busy(name) { return scope.busy(name); }
            Connections { target: scope
                function onJobEnded() {
                    win.load("installed"); win.load("updates"); win.load("downloads");
                    if (win.query.length >= 2) findSoon.restart();
                } }

            // ---------------------------------------------------------- building blocks
            component Card: Rectangle { radius: Theme.r(22); color: Theme.tile }
            component Btn: Rectangle {
                id: b
                property string text: ""
                property bool primary: false
                property bool danger: false
                property bool armed: false      // danger buttons ask "Sure?" first
                signal clicked()
                width: bt.implicitWidth + 30; height: 34; radius: Theme.r(17)
                opacity: enabled ? 1 : 0.45
                color: primary ? (bm.containsMouse ? Qt.lighter(Theme.fill, 0.92) : Theme.fill)
                     : armed ? "#ff453a" : bm.containsMouse ? Theme.tileHover : Theme.ink(0.1)
                Behavior on color { ColorAnimation { duration: 140 } }
                Behavior on width { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
                Txt { id: bt; anchors.centerIn: parent; text: b.armed ? "Sure?" : b.text; font.pixelSize: 13; font.weight: Font.DemiBold
                      color: b.primary ? Theme.inverse : b.armed ? "white" : b.danger ? "#ff6b61" : Theme.text }
                MouseArea { id: bm; anchors.fill: parent; hoverEnabled: true
                    onClicked: { if (b.danger && !b.armed) { b.armed = true; disarm.restart(); return; } b.armed = false; b.clicked(); } }
                Timer { id: disarm; interval: 3000; onTriggered: b.armed = false }
            }
            component Badge: Rectangle {
                property string src: ""
                width: bl.implicitWidth + 14; height: 20; radius: Theme.r(10)
                color: Theme.ink(0.1)
                Txt { id: bl; anchors.centerIn: parent; font.pixelSize: 11; color: Theme.sub
                      text: ({ repo: "Official", aur: "Community", flatpak: "Flathub", appimage: "AppImage", file: "Downloaded", other: "Other" })[parent.src] ?? parent.src }
            }
            component AppRow: Item {   // icon, name + description, source, then buttons
                id: ar
                property string icon: ""
                property string title: ""
                property string desc: ""
                property string src: ""
                property string extra: ""
                default property alias buttons: btns.data
                width: parent ? parent.width : 400
                height: 68
                Rectangle { anchors.fill: parent; radius: Theme.r(16); color: arh.hovered ? Theme.ink(0.06) : "transparent" }
                HoverHandler { id: arh }
                IconImage { id: ai; x: 12; anchors.verticalCenter: parent.verticalCenter; implicitSize: 40
                            source: ar.icon.startsWith("/") ? "file://" + ar.icon : Quickshell.iconPath(ar.icon, "package-x-generic") }
                Column {
                    anchors.left: ai.right; anchors.leftMargin: 14; anchors.right: btns.left; anchors.rightMargin: 12
                    anchors.verticalCenter: parent.verticalCenter; spacing: 3
                    Row { spacing: 8
                        Txt { text: ar.title; font.pixelSize: 15; font.weight: Font.DemiBold; anchors.verticalCenter: parent.verticalCenter }
                        Badge { src: ar.src; visible: ar.src !== ""; anchors.verticalCenter: parent.verticalCenter }
                        Txt { text: ar.extra; visible: ar.extra !== ""; font.pixelSize: 12; color: Theme.sub; anchors.verticalCenter: parent.verticalCenter } }
                    Txt { width: parent.width; text: ar.desc; font.pixelSize: 12; color: Theme.sub; visible: text !== "" }
                }
                Row { id: btns; anchors.right: parent.right; anchors.rightMargin: 12; anchors.verticalCenter: parent.verticalCenter; spacing: 8 }
            }
            component Spinner: Sym {
                id: spn
                icon: "progress_activity"; size: 20; color: Theme.sub
                // only while it's actually shown: a running animation redraws the window every frame
                RotationAnimator on rotation { running: spn.visible; from: 0; to: 360; duration: 900; loops: Animation.Infinite }
            }

            // ---------------------------------------------------------- sidebar
            Item {
                id: side
                width: 260; height: parent.height
                Column {
                    anchors.fill: parent; anchors.margins: 14; anchors.topMargin: 20
                    spacing: 4
                    Row {
                        spacing: 10; leftPadding: 6; bottomPadding: 16
                        Rectangle { width: 36; height: 36; radius: 18; color: Theme.accent; anchors.verticalCenter: parent.verticalCenter
                            Sym { anchors.centerIn: parent; icon: "storefront"; size: 20; fill: true; color: Theme.onAccent } }
                        Txt { text: "Store"; font.pixelSize: 22; font.weight: Font.Bold; anchors.verticalCenter: parent.verticalCenter }
                    }
                    Repeater {
                        model: win.pages
                        Rectangle {
                            id: nav
                            required property var modelData
                            readonly property bool here: scope.page === modelData.id
                            width: parent.width; height: 40; radius: Theme.r(20)
                            color: here ? Theme.fill : nm.containsMouse ? Theme.tile : "transparent"
                            Behavior on color { ColorAnimation { duration: 140 } }
                            Row {
                                anchors.verticalCenter: parent.verticalCenter; x: 12; spacing: 12
                                Sym { icon: nav.modelData.icon; size: 19; fill: nav.here; color: nav.here ? Theme.inverse : Theme.text; anchors.verticalCenter: parent.verticalCenter }
                                Txt { text: nav.modelData.label; font.pixelSize: 14; font.weight: nav.here ? Font.DemiBold : Font.Normal
                                      color: nav.here ? Theme.inverse : Theme.text; anchors.verticalCenter: parent.verticalCenter }
                            }
                            Rectangle {   // how many waiting
                                readonly property int n: nav.modelData.id === "updates" ? win.ups.length : nav.modelData.id === "downloads" ? win.dls.length : 0
                                visible: n > 0
                                anchors.right: parent.right; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter
                                width: Math.max(22, cnt.implicitWidth + 12); height: 22; radius: Theme.r(11)
                                color: nav.here && Theme.light ? Qt.rgba(1, 1, 1, 0.26) : nav.modelData.id === "updates" ? Theme.accent : Theme.ink(0.16)
                                Txt { id: cnt; anchors.centerIn: parent; text: parent.n; font.pixelSize: 11; font.weight: Font.Bold
                                      color: nav.here && Theme.light ? "white" : nav.modelData.id === "updates" ? Theme.onAccent : Theme.text }
                            }
                            MouseArea { id: nm; anchors.fill: parent; hoverEnabled: true; onClicked: scope.page = nav.modelData.id }
                        }
                    }
                }
                // what's happening right now
                Rectangle {
                    visible: !!win.job
                    anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: 14 }
                    height: jobCol.implicitHeight + 24; radius: Theme.r(20)
                    color: win.jobResult === "fail" ? Qt.rgba(1, 0.27, 0.23, 0.18) : Theme.tile
                    Column {
                        id: jobCol
                        x: 14; y: 12; width: parent.width - 28; spacing: 6
                        Row { spacing: 8
                            Spinner { visible: win.jobResult === ""; anchors.verticalCenter: parent.verticalCenter }
                            Sym { visible: win.jobResult !== ""; icon: win.jobResult === "ok" ? "check_circle" : "error"; size: 20
                                  color: win.jobResult === "ok" ? "#30d158" : "#ff453a"; anchors.verticalCenter: parent.verticalCenter }
                            Txt { text: win.job?.label ?? ""; font.pixelSize: 13; font.weight: Font.DemiBold; width: jobCol.width - 30; anchors.verticalCenter: parent.verticalCenter } }
                        Txt { width: parent.width; text: win.jobResult === "ok" ? "Done" : win.jobResult === "fail" ? "Didn't work: " + (win.jobLog.slice(-1)[0] ?? "")
                              : (win.jobLog.slice(-1)[0] ?? "Starting…"); font.pixelSize: 11; color: Theme.sub; maximumLineCount: 3; wrapMode: Text.Wrap; elide: Text.ElideRight }
                        Txt { visible: win.queue.length > 0; text: "Then " + win.queue.length + " more"; font.pixelSize: 11; color: Theme.sub }
                    }
                }
            }
            Rectangle { x: side.width; y: 20; width: 1; height: parent.height - 40; color: Theme.line; opacity: 0.6 }

            // ---------------------------------------------------------- pages
            Spring { id: pageIn; target: 1; k: 300; c: 28; precision: 0.002 }
            Item {
                id: content
                anchors { left: side.right; right: parent.right; top: parent.top; bottom: parent.bottom }
                opacity: 0.2 + 0.8 * pageIn.value
                transform: Translate { x: 22 * (1 - pageIn.value) }

                Flickable {
                    anchors.fill: parent; anchors.margins: 28
                    contentHeight: col.implicitHeight + 30
                    clip: true; boundsBehavior: Flickable.StopAtBounds
                    ColumnLayout {
                        id: col
                        width: parent.width
                        spacing: 14

                        // ------------------------------------------ discover: search + picks
                        RowLayout {
                            visible: scope.page === "discover"
                            Layout.fillWidth: true
                            Txt { text: "Discover"; font.pixelSize: 26; font.weight: Font.Bold; Layout.fillWidth: true }
                        }
                        Rectangle {
                            visible: scope.page === "discover"
                            Layout.fillWidth: true; Layout.preferredHeight: 48; radius: Theme.r(24)
                            color: sIn.activeFocus ? Theme.tileHover : Theme.tile
                            border.width: sIn.activeFocus ? 1 : 0; border.color: Theme.ink(0.3)
                            Sym { id: sIcon; x: 16; anchors.verticalCenter: parent.verticalCenter; icon: "search"; size: 20; color: Theme.sub }
                            TextInput {
                                id: sIn
                                anchors.left: sIcon.right; anchors.leftMargin: 10; anchors.right: parent.right; anchors.rightMargin: 44
                                anchors.verticalCenter: parent.verticalCenter
                                color: Theme.text; selectionColor: Theme.accent; clip: true
                                font.family: Theme.font; font.pixelSize: 15
                                Component.onCompleted: forceActiveFocus()
                                onTextChanged: { win.query = text.trim(); if (win.query.length >= 2) findSoon.restart(); else { win.found = []; win.searching = false; } }
                                Keys.onEscapePressed: text = ""
                                Txt { visible: !sIn.text; text: "Search apps — e.g. “photo editor”, “obs”, “telegram”"; color: Theme.sub; font.pixelSize: 15; anchors.verticalCenter: parent.verticalCenter }
                            }
                            Spinner { visible: win.searching; anchors.right: parent.right; anchors.rightMargin: 14; anchors.verticalCenter: parent.verticalCenter }
                            MouseArea { anchors.fill: parent; z: -1; onPressed: sIn.forceActiveFocus() }
                        }
                        Card {
                            visible: scope.page === "discover" && win.query.length >= 2 && win.found.length > 0
                            Layout.fillWidth: true; implicitHeight: resCol.implicitHeight + 12
                            Column {
                                id: resCol; x: 6; y: 6; width: parent.width - 12
                                Repeater {
                                    model: scope.page === "discover" ? win.found : []
                                    AppRow {
                                        id: rr
                                        required property var modelData
                                        icon: modelData.icon; title: modelData.title; desc: modelData.desc; src: modelData.source
                                        extra: modelData.source === "aur" && modelData.votes ? modelData.votes + " votes" : ""
                                        Btn { visible: rr.modelData.installed; text: "Installed"; enabled: false }
                                        Btn { visible: !rr.modelData.installed; primary: true; enabled: !win.busy(rr.modelData.name)
                                              text: win.busy(rr.modelData.name) ? "Installing…" : "Install"
                                              onClicked: win.act("install", rr.modelData.source, rr.modelData.name, "Installing " + rr.modelData.title) }
                                    }
                                }
                            }
                        }
                        Txt { visible: scope.page === "discover" && win.query.length >= 2 && !win.searching && win.found.length === 0
                              text: "Nothing found for “" + win.query + "”. Try a shorter or different word."; color: Theme.sub; font.pixelSize: 13 }
                        Txt { visible: scope.page === "discover" && win.query.length < 2; text: "Good apps to start with"; font.pixelSize: 13; font.weight: Font.DemiBold; color: Theme.sub; Layout.topMargin: 6 }
                        GridLayout {
                            visible: scope.page === "discover" && win.query.length < 2
                            Layout.fillWidth: true
                            columns: 2; rowSpacing: 10; columnSpacing: 10
                            Repeater {
                                model: win.picks
                                Card {
                                    id: pk
                                    required property var modelData
                                    readonly property bool have: win.installedNames.includes(modelData.name)
                                    Layout.fillWidth: true; Layout.preferredWidth: 100; implicitHeight: 76
                                    IconImage { id: pi; x: 16; anchors.verticalCenter: parent.verticalCenter; implicitSize: 42
                                                source: win.pickIcons[pk.modelData.name] ? "file://" + win.pickIcons[pk.modelData.name]
                                                : Quickshell.iconPath(pk.modelData.icon, true) || Quickshell.iconPath(pk.modelData.name, "package-x-generic") }
                                    Column {
                                        anchors.left: pi.right; anchors.leftMargin: 12; anchors.right: pb.left; anchors.rightMargin: 8; anchors.verticalCenter: parent.verticalCenter
                                        Txt { text: pk.modelData.title; font.pixelSize: 15; font.weight: Font.DemiBold }
                                        Txt { width: parent.width; text: pk.modelData.desc; font.pixelSize: 12; color: Theme.sub }
                                    }
                                    Btn { id: pb; anchors.right: parent.right; anchors.rightMargin: 14; anchors.verticalCenter: parent.verticalCenter
                                          primary: !pk.have; enabled: !pk.have && !win.busy(pk.modelData.name)
                                          text: pk.have ? "Installed" : win.busy(pk.modelData.name) ? "Installing…" : "Get"
                                          onClicked: win.act("install", "repo", pk.modelData.name, "Installing " + pk.modelData.title) }
                                }
                            }
                        }

                        // ------------------------------------------ my apps
                        Txt { visible: scope.page === "installed"; text: "My apps"; font.pixelSize: 26; font.weight: Font.Bold }
                        Txt { visible: scope.page === "installed"; text: win.apps.length + " apps · removing one also removes the parts only it needed"; color: Theme.sub; font.pixelSize: 13 }
                        Card {
                            visible: scope.page === "installed"
                            Layout.fillWidth: true; implicitHeight: instCol.implicitHeight + 12
                            Column {
                                id: instCol; x: 6; y: 6; width: parent.width - 12
                                Repeater {
                                    model: scope.page === "installed" ? win.apps : []
                                    AppRow {
                                        id: ir
                                        required property var modelData
                                        icon: modelData.icon; title: modelData.name; desc: modelData.desc; src: modelData.source
                                        extra: modelData.size
                                        Btn { text: "Open"; onClicked: { Quickshell.execDetached(["gtk-launch", ir.modelData.id.replace(/\.desktop$/, "")]); } }
                                        Btn { visible: ir.modelData.removable; danger: true; enabled: !win.busy(ir.modelData.package)
                                              text: win.busy(ir.modelData.package) ? "Removing…" : "Remove"
                                              onClicked: win.act("remove", ir.modelData.source === "flatpak" ? "flatpak" : ir.modelData.source === "appimage" ? "appimage" : "pacman",
                                                                 ir.modelData.package, "Removing " + ir.modelData.name) }
                                    }
                                }
                            }
                        }

                        // ------------------------------------------ updates
                        RowLayout {
                            visible: scope.page === "updates"
                            Layout.fillWidth: true
                            Txt { text: "Updates"; font.pixelSize: 26; font.weight: Font.Bold; Layout.fillWidth: true }
                            Btn { text: "Check again"; onClicked: win.load("updates") }
                            Btn { primary: true; visible: win.ups.length > 0; enabled: !win.job; text: "Update everything"
                                  onClicked: win.act("update", "", "", "Updating everything") }
                        }
                        Repeater {      // Arch news that asks for something before you update (services/SysUpdate.qml)
                            model: scope.page === "updates" ? SysUpdate.news : []
                            Card {
                                id: nw
                                required property var modelData
                                Layout.fillWidth: true; implicitHeight: Math.max(64, nwC.implicitHeight + 24)
                                Sym { id: nwI; x: 18; anchors.verticalCenter: parent.verticalCenter; icon: "campaign"; size: 26; fill: true; color: "#ff9f0a" }
                                Column { id: nwC; anchors.left: nwI.right; anchors.leftMargin: 14; anchors.right: nwB.left; anchors.rightMargin: 12; anchors.verticalCenter: parent.verticalCenter; spacing: 2
                                    Txt { width: parent.width; text: "Read this before you update"; font.pixelSize: 14; font.weight: Font.DemiBold }
                                    Txt { width: parent.width; wrapMode: Text.WordWrap; text: nw.modelData.title; color: Theme.sub; font.pixelSize: 12 } }
                                Row { id: nwB; anchors.right: parent.right; anchors.rightMargin: 14; anchors.verticalCenter: parent.verticalCenter; spacing: 8
                                    Btn { text: "Done"; onClicked: SysUpdate.readDone(nw.modelData) }
                                    Btn { primary: true; text: "Read"; onClicked: SysUpdate.read(nw.modelData) } }
                            }
                        }
                        Row { visible: scope.page === "updates" && win.upsLoading; spacing: 8
                              Spinner {} Txt { text: "Checking for updates…"; color: Theme.sub; font.pixelSize: 13 } }
                        Card {
                            visible: scope.page === "updates" && !win.upsLoading && win.ups.length === 0
                            Layout.fillWidth: true; implicitHeight: 90
                            Row { anchors.centerIn: parent; spacing: 12
                                Sym { icon: "verified"; size: 28; fill: true; color: "#30d158"; anchors.verticalCenter: parent.verticalCenter }
                                Txt { text: "Everything is up to date"; font.pixelSize: 16; font.weight: Font.DemiBold; anchors.verticalCenter: parent.verticalCenter } }
                        }
                        Card {
                            visible: scope.page === "updates" && win.ups.length > 0
                            Layout.fillWidth: true; implicitHeight: upCol.implicitHeight + 12
                            Column {
                                id: upCol; x: 6; y: 6; width: parent.width - 12
                                Repeater {
                                    model: scope.page === "updates" ? win.ups : []
                                    AppRow {
                                        required property var modelData
                                        height: 52
                                        icon: modelData.name; title: modelData.name; src: modelData.source
                                        extra: (modelData.from ? modelData.from + " → " : "") + modelData.to
                                    }
                                }
                            }
                        }

                        // ------------------------------------------ downloaded installers
                        Txt { visible: scope.page === "downloads"; text: "Downloaded installers"; font.pixelSize: 26; font.weight: Font.Bold }
                        Txt { visible: scope.page === "downloads"; text: "App installer files in your Downloads folder. Open one to see how to install it."; color: Theme.sub; font.pixelSize: 13 }
                        Card {
                            visible: scope.page === "downloads"
                            Layout.fillWidth: true; implicitHeight: Math.max(70, dlCol.implicitHeight + 12)
                            Txt { visible: win.dls.length === 0; anchors.centerIn: parent; text: "No installer files in Downloads"; color: Theme.sub }
                            Column {
                                id: dlCol; x: 6; y: 6; width: parent.width - 12
                                Repeater {
                                    model: scope.page === "downloads" ? win.dls : []
                                    AppRow {
                                        id: dr
                                        required property var modelData
                                        icon: /\.appimage$/i.test(modelData.file) ? "application-x-executable" : "package-x-generic"
                                        title: modelData.file; extra: modelData.size
                                        Btn { primary: true; text: "Open"; onClicked: { scope.file = dr.modelData.path; scope.page = "file"; } }
                                    }
                                }
                            }
                        }

                        // ------------------------------------------ one downloaded file
                        Txt { visible: scope.page === "file"; text: "Install from a file"; font.pixelSize: 26; font.weight: Font.Bold }
                        Row { visible: scope.page === "file" && !win.info; spacing: 8
                              Spinner {} Txt { text: "Looking at the file…"; color: Theme.sub; font.pixelSize: 13 } }
                        Card {
                            visible: scope.page === "file" && !!win.info
                            Layout.fillWidth: true; implicitHeight: fCol.implicitHeight + 32
                            ColumnLayout {
                                id: fCol; x: 18; y: 16; width: parent.width - 36; spacing: 10
                                RowLayout {
                                    Layout.fillWidth: true; spacing: 14
                                    IconImage { implicitSize: 48; source: Quickshell.iconPath(win.info?.title ?? "", "package-x-generic") }
                                    ColumnLayout {
                                        Layout.fillWidth: true; spacing: 2
                                        Txt { text: (win.info?.title ?? "") + (win.info?.version ? "  " + win.info.version : ""); font.pixelSize: 18; font.weight: Font.Bold }
                                        Txt { Layout.fillWidth: true; text: win.info?.desc ?? ""; visible: text !== ""; color: Theme.sub; font.pixelSize: 13 }
                                    }
                                    Btn {
                                        visible: ["pkg", "appimage", "flatpak"].includes(win.info?.kind ?? "")
                                        primary: true; enabled: !win.busy(win.info?.path ?? "")
                                        text: win.busy(win.info?.path ?? "") ? "Installing…" : "Install"
                                        onClicked: win.act("install", win.info.how, win.info.path, "Installing " + win.info.title)
                                    }
                                }
                                Txt { Layout.fillWidth: true; text: win.info?.msg ?? ""; font.pixelSize: 13; wrapMode: Text.WordWrap; elide: Text.ElideNone }
                                Repeater {   // a .deb / .rpm: the same app made for this system
                                    model: win.info?.alternatives ?? []
                                    AppRow {
                                        id: alt
                                        required property var modelData
                                        Layout.fillWidth: true
                                        icon: modelData.icon; title: modelData.title; desc: modelData.desc; src: modelData.source
                                        Btn { visible: alt.modelData.installed; text: "Installed"; enabled: false }
                                        Btn { visible: !alt.modelData.installed; primary: true; enabled: !win.busy(alt.modelData.name)
                                              text: win.busy(alt.modelData.name) ? "Installing…" : "Install"
                                              onClicked: win.act("install", alt.modelData.source, alt.modelData.name, "Installing " + alt.modelData.title) }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
