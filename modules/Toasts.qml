import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Widgets
import Quickshell.Hyprland
import qs
import qs.services
import qs.components

// Notification banners in a corner of the screen you're on, for when you'd rather not have them on
// the island (Settings › Notifications › How they look). Newest on top, at most 4. Resting the
// pointer on one keeps it there; a click does what the app wants (opens the chat, the mail …).
Scope {
    id: root
    readonly property string where: Ui.opt("notifWhere") ?? "island"          // island | right | bottomRight
    readonly property string size: Ui.opt("notifSize") ?? "normal"            // compact | normal | large
    readonly property bool showText: Ui.opt("notifText") !== false
    readonly property int ms: ({ short: 3000, normal: 5000, long: 9000, stay: 0 })[Ui.opt("notifTime") ?? "normal"] ?? 5000
    property var live: ({})            // key -> the notification itself (its actions)

    ListModel { id: toasts }

    function add(item) {
        const key = String(item.id) + "_" + Date.now();
        live[key] = item;
        const o = { key: key, app: item.app || "", summary: item.summary || "", body: item.body || "",
                    pic: item.image || "", icon: item.icon || "", urgent: !!item.urgent };
        // the newest goes nearest the corner: on top up there, at the bottom down there
        const low = where === "bottomRight";
        if (low) toasts.append(o); else toasts.insert(0, o);
        // more than 4: the oldest goes
        while (toasts.count > 4) { const i = low ? 0 : toasts.count - 1; delete live[toasts.get(i).key]; toasts.remove(i); }
    }
    function drop(key) {
        for (let i = 0; i < toasts.count; i++) if (toasts.get(i).key === key) { toasts.remove(i); break; }
        delete live[key];
    }
    function actions(key) {
        try { return (live[key]?.n?.actions ?? []).filter(a => a.identifier !== "default" && a.text).slice(0, 3); } catch (e) { return []; }
    }
    function invoke(key, a) {
        try { (a ?? (live[key]?.n?.actions ?? []).find(x => x.identifier === "default"))?.invoke(); } catch (e) {}
        drop(key);
    }

    Connections { target: Notifs; function onPopup(item) { if (root.where !== "island" && !Ui.locked) root.add(item); } }
    // switching back to the island: nothing left hanging in the corner
    onWhereChanged: if (where === "island") { toasts.clear(); live = {}; }

    // the test desktop (no notification server): qs -c daimler ipc call toasts fake App Title Body
    // (shows it wherever Settings says: the island or a corner)
    IpcHandler { target: "toasts"; enabled: Theme.test
        function fake(app: string, summary: string, body: string): void {
            Notifs.popup({ id: Math.round(Math.random() * 1e6), app: app, summary: summary, body: body, icon: "", image: "", time: Date.now(), n: null }); } }

    Variants {
        model: Quickshell.screens
        PanelWindow {
            id: win
            required property var modelData
            screen: modelData
            readonly property bool bottom: root.where === "bottomRight"
            visible: root.where !== "island" && toasts.count > 0 && !Ui.locked
                     && (Hyprland.focusedMonitor?.name ?? modelData.name) === modelData.name
            anchors { top: !bottom; bottom: bottom; right: true }
            margins { top: 10; bottom: 12; right: 12 }
            exclusiveZone: 0
            implicitWidth: (root.size === "compact" ? 360 : 400) + 24
            implicitHeight: 4 * 170
            color: "transparent"
            WlrLayershell.layer: WlrLayer.Top
            WlrLayershell.namespace: "daimler-menu"
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
            mask: Region { item: stack }

            Column {
                id: stack
                width: parent.width
                spacing: 10
                anchors.top: win.bottom ? undefined : parent.top
                anchors.bottom: win.bottom ? parent.bottom : undefined
                Repeater {
                    model: toasts
                    delegate: Item {
                        id: card
                        required property int index
                        required property string key
                        required property string app
                        required property string summary
                        required property string body
                        required property string pic
                        required property string icon
                        required property bool urgent
                        readonly property bool compact: root.size === "compact"
                        readonly property bool large: root.size === "large"
                        readonly property var acts: root.actions(key)
                        width: stack.width; height: box.height
                        // in from the side, out the same way
                        property real off: 440
                        Component.onCompleted: off = 0
                        Behavior on off { Spr {} }
                        opacity: Math.max(0, 1 - off / 440)

                        Timer { running: root.ms > 0 && !hov.hovered && !card.urgent; interval: root.ms; onTriggered: root.drop(card.key) }

                        Glass {
                            id: box
                            strong: true
                            x: 12 + card.off; width: parent.width - 24
                            height: card.compact ? 54 : body2.y + body2.height + (card.large && card.acts.length ? 52 : 14)
                            radius: Theme.r(card.compact ? 18 : 22)
                            HoverHandler { id: hov }
                            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                        acceptedButtons: Qt.LeftButton | Qt.RightButton
                                        onClicked: (m) => { if (m.button === Qt.RightButton) root.drop(card.key); else root.invoke(card.key, null); } }

                            ClippingRectangle {
                                id: pict
                                x: 12; y: card.compact ? 12 : 14
                                width: card.compact ? 30 : card.large ? 48 : 40; height: width
                                radius: Theme.r(card.compact ? 8 : 12)
                                color: Theme.ink(0.06)
                                IconImage {
                                    anchors.fill: parent
                                    source: card.pic || Quickshell.iconPath(card.icon || card.app.toLowerCase(), "dialog-information")
                                }
                            }
                            // compact: one line, the app after the title
                            Txt {
                                visible: card.compact
                                anchors.left: pict.right; anchors.leftMargin: 10; anchors.right: parent.right; anchors.rightMargin: 14
                                anchors.verticalCenter: parent.verticalCenter
                                text: card.summary + (showBody ? "  ·  " + card.body.replace(/\s+/g, " ") : "")
                                elide: Text.ElideRight; maximumLineCount: 1; font.pixelSize: 13; font.weight: Font.DemiBold
                                readonly property bool showBody: root.showText && card.body !== ""
                            }
                            Txt {
                                id: appT
                                visible: !card.compact
                                anchors.left: pict.right; anchors.leftMargin: 12; anchors.right: closeB.left; anchors.rightMargin: 6
                                y: 13
                                text: card.app || "Notification"; font.pixelSize: 12; color: Theme.sub; elide: Text.ElideRight
                            }
                            Txt {
                                id: sumT
                                visible: !card.compact
                                anchors.left: appT.left; anchors.right: parent.right; anchors.rightMargin: 14
                                anchors.top: appT.bottom; anchors.topMargin: 1
                                text: card.summary; font.pixelSize: card.large ? 15 : 14; font.weight: Font.DemiBold
                                wrapMode: Text.Wrap; maximumLineCount: 2; elide: Text.ElideRight
                            }
                            Txt {
                                id: body2
                                visible: !card.compact
                                anchors.left: appT.left; anchors.right: parent.right; anchors.rightMargin: 14
                                anchors.top: sumT.bottom; anchors.topMargin: 2
                                text: root.showText ? card.body : ""
                                height: text ? implicitHeight : Math.max(0, pict.y + pict.height - sumT.y - sumT.height - 2)
                                font.pixelSize: 13; color: Theme.sub
                                wrapMode: Text.Wrap; maximumLineCount: card.large ? 5 : 2; elide: Text.ElideRight
                            }
                            // large: the app's own buttons (Reply, Mark as read …)
                            Row {
                                visible: card.large && card.acts.length > 0
                                anchors.left: appT.left; anchors.bottom: parent.bottom; anchors.bottomMargin: 12
                                spacing: 8
                                Repeater {
                                    model: card.acts
                                    Rectangle {
                                        required property var modelData
                                        width: aT.implicitWidth + 24; height: 30; radius: Theme.r(15)
                                        color: am.pressed ? Theme.tileHover : am.containsMouse ? Theme.tileHover : Theme.tile
                                        Txt { id: aT; anchors.centerIn: parent; text: parent.modelData.text; font.pixelSize: 12; font.weight: Font.DemiBold }
                                        MouseArea { id: am; anchors.fill: parent; hoverEnabled: true; onClicked: root.invoke(card.key, parent.modelData) }
                                    }
                                }
                            }
                            // × on the pointer
                            Rectangle {
                                id: closeB
                                visible: !card.compact
                                opacity: hov.hovered ? 1 : 0
                                Behavior on opacity { NumberAnimation { duration: 140 } }
                                anchors.right: parent.right; anchors.rightMargin: 10; y: 10
                                width: 22; height: 22; radius: 11; color: cm.containsMouse ? Theme.tileHover : Theme.tile
                                Sym { anchors.centerIn: parent; icon: "close"; size: 14; color: Theme.sub }
                                MouseArea { id: cm; anchors.fill: parent; anchors.margins: -4; hoverEnabled: true; onClicked: root.drop(card.key) }
                            }
                        }
                    }
                }
            }
        }
    }
}
