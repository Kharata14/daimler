import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import qs
import qs.services
import qs.components

// Super+/ : every keyboard shortcut that has a description, read live from Hyprland (so it's
// always what's actually bound), grouped by the description's "Group: ..." prefix.
Overlay {
    id: ov
    open: Ui.picker === "keys"
    onCloseRequested: Ui.picker = ""
    property var groups: []          // [{ name, binds: [{ keys: [..], what }] }]
    onOpenChanged: if (open) proc.running = true

    function keysOf(b) {
        const m = b.modmask, out = [];
        if (m & 64) out.push("Super");
        if (m & 4) out.push("Ctrl");
        if (m & 8) out.push("Alt");
        if (m & 1) out.push("Shift");
        let k = b.key;
        const names = { "Return": "Enter", "Slash": "/", "Period": ".", "Semicolon": ";", "Comma": ",", "mouse:272": "Left drag",
                        "mouse:273": "Right drag", "mouse_down": "Scroll ↓", "mouse_up": "Scroll ↑", "Print": "PrtSc",
                        "Space": "Space", "space": "Space", "Escape": "Esc", "BackSpace": "⌫", "Left": "←", "Right": "→", "Up": "↑", "Down": "↓",
                        "SUPER_L": "", "SUPER_R": "" };
        if (k in names) k = names[k];
        else if (k.startsWith("XF86")) k = k.slice(4).replace(/([a-z])([A-Z])/g, "$1 $2");
        else if (k.length === 1) k = k.toUpperCase();
        else k = k.replace(/_/g, " ");   // Page_Up → Page Up
        if (k) out.push(k);
        return out;
    }
    // "Go to 1" … "Go to 10" on Super+1 … Super+0: one row, "Super 1…0  Go to 1–10", so the sheet stays short
    function fold(binds) {
        const out = [], series = {};
        for (const b of binds) {
            const m = b.what.match(/^(.*\S) (\d+)$/), last = b.keys[b.keys.length - 1];
            if (m && /^\d$/.test(last)) {
                const id = b.keys.slice(0, -1).join("+") + "|" + m[1];
                if (!series[id]) { series[id] = { keys: b.keys.slice(0, -1), what: m[1], nums: [], items: [], at: out.length }; out.push(null); }
                series[id].nums.push(parseInt(m[2]));
                series[id].items.push(b);
                continue;
            }
            out.push(b);
        }
        for (const id in series) {
            const r = series[id];
            out[r.at] = r.items.length < 3 ? r.items
                : [{ keys: r.keys.concat([Math.max(...r.nums) >= 10 ? "1…0" : "1…" + Math.max(...r.nums)]),
                    what: r.what + " " + Math.min(...r.nums) + "–" + Math.max(...r.nums) }];
        }
        return [].concat(...out);
    }
    Process {
        id: proc
        command: ["hyprctl", "binds", "-j"]
        stdout: StdioCollector {
            onStreamFinished: {
                let list = [];
                try { list = JSON.parse(text); } catch (e) { return; }
                const byGroup = {}, seen = new Set();
                for (const b of list) {
                    if (!b.description || b.submap) continue;
                    let g = "General", what = b.description;
                    const i = what.indexOf(": ");
                    if (i > 0 && i < 18) { g = what.slice(0, i); what = what.slice(i + 2); }
                    if (what === "Toggle bar") what = "Hide / show the top bar";   // your own custom bind's wording
                    const keys = ov.keysOf(b);
                    const id = keys.join("+") + what;
                    if (seen.has(id)) continue;
                    seen.add(id);
                    (byGroup[g] = byGroup[g] || []).push({ keys: keys, what: what });
                }
                for (const g in byGroup) byGroup[g] = ov.fold(byGroup[g]);
                ov.groups = Object.keys(byGroup).sort((a, b) => byGroup[b].length - byGroup[a].length)
                                  .map(n => ({ name: n, binds: byGroup[n] }));
            }
        }
    }

    Glass {
        id: card
        strong: true
        anchors.centerIn: parent
        width: Math.min(parent.width - 120, 1240)
        height: Math.min(parent.height - 120, flow.implicitHeight + 92)
        radius: Theme.r(30)
        MouseArea { anchors.fill: parent; z: -1 }
        Txt { x: 28; y: 22; text: "Keyboard shortcuts"; font.pixelSize: 22; font.weight: Font.DemiBold }
        Txt { anchors.right: parent.right; anchors.rightMargin: 28; y: 28; text: "Esc to close"; color: Theme.sub; font.pixelSize: 13 }
        Flickable {
            anchors { fill: parent; topMargin: 66; leftMargin: 20; rightMargin: 20; bottomMargin: 20 }
            contentHeight: flow.implicitHeight
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            Flow {
                id: flow
                width: parent.width
                spacing: 14
                Repeater {
                    model: ov.groups
                    Rectangle {
                        id: grp
                        required property var modelData
                        width: (flow.width - 2 * flow.spacing) / 3
                        height: gcol.implicitHeight + 24
                        radius: Theme.r(20)
                        color: Theme.tile
                        Column {
                            id: gcol
                            x: 14; y: 12; width: parent.width - 28
                            spacing: 6
                            Txt { text: grp.modelData.name; font.weight: Font.DemiBold; color: Theme.accent; bottomPadding: 2 }
                            Repeater {
                                model: grp.modelData.binds
                                Item {
                                    required property var modelData
                                    width: gcol.width; height: Math.max(24, whatT.implicitHeight)
                                    Row {
                                        id: keyRow
                                        spacing: 4
                                        anchors.verticalCenter: parent.verticalCenter
                                        Repeater {
                                            model: modelData.keys
                                            Rectangle {
                                                required property string modelData
                                                width: Math.max(24, kt.implicitWidth + 12); height: 22; radius: Theme.r(6)
                                                color: Theme.ink(0.12)
                                                border.width: 1; border.color: Theme.ink(0.14)
                                                Txt { id: kt; anchors.centerIn: parent; text: parent.modelData; font.pixelSize: 11; font.weight: Font.DemiBold }
                                            }
                                        }
                                    }
                                    Txt {
                                        id: whatT
                                        anchors.left: keyRow.right; anchors.leftMargin: 10; anchors.right: parent.right
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: modelData.what; font.pixelSize: 13; wrapMode: Text.WordWrap; elide: Text.ElideNone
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
