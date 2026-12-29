pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs

// Wi-Fi with a login page (hotels, cafés, trains): connected, but nothing loads. NetworkManager
// notices (it asks a small page of your distribution's after connecting); the island then offers to
// open the login page, and says when you're online. Settings › Island.
Singleton {
    id: root
    readonly property bool on: Ui.loaded && Ui.opt("portalAsk") !== false
    property bool waiting: false       // this network wants a sign-in
    property string page: ""           // the plain page that gets sent to the login page
    property bool opened: false
    signal online()

    function look() { if (root.on && !p.running) p.running = true; }
    onOnChanged: if (on) look(); else set(0)
    Connections { target: Sys; function onNetEvent() { soon.restart(); } }
    Timer { id: soon; interval: 1500; onTriggered: root.look() }
    // NetworkManager itself only asks again every few minutes: after you signed in, that's too long
    Timer { interval: 8000; repeat: true; running: root.waiting && !Ui.locked; onTriggered: root.look() }
    Process {
        id: p
        command: ["sh", "-c", 'n=org.freedesktop.NetworkManager; g() { busctl get-property $n /org/freedesktop/NetworkManager $n "$1" 2>/dev/null; }; '
                              + '[ "$1" = 1 ] && nmcli networking connectivity check >/dev/null 2>&1; g Connectivity; g ConnectivityCheckUri', "_", root.waiting ? "1" : "0"]
        stdout: StdioCollector { onStreamFinished: {
            const l = text.split("\n"), uri = (l[1] ?? "").match(/"(http:\/\/[^"]+)"/);
            root.page = uri ? uri[1] : "http://neverssl.com/";
            root.set(parseInt((l[0] ?? "").split(" ")[1]) || 0);
        } }
    }
    function set(c) {                  // 1 none, 2 login page, 3 limited, 4 full
        const was = root.waiting;
        root.waiting = c === 2;
        if (root.waiting && !was) {
            root.opened = false;
            Suggest.rearm("portal");
            Suggest.offer({ id: "portal", icon: "captive_portal", title: "This Wi-Fi wants you to sign in", sub: (Sys.ssid || "The network") + " has a login page", action: "Sign in", run: () => root.open() });
        } else if (!root.waiting && was) {
            Suggest.withdraw("portal");
            if (c === 4 && root.opened) root.online();
        }
    }
    function open() { root.opened = true; Quickshell.execDetached(["xdg-open", root.page]); }
    IpcHandler { target: "portal"; enabled: Theme.test; function fake(c: int): void { root.set(c); } function state(): string { return root.waiting + " " + root.page; } }
}
