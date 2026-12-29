pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Bluetooth
import Quickshell.Services.UPower
import qs

// Headphones, a mouse or a controller about to run out: said once at 20% and once more at 10%, while
// there's still time to charge. A calendar call mentions a headset that won't last. Settings › Island.
Singleton {
    id: root
    readonly property bool on: Ui.opt("btLow") !== false
    property var devs: ({})                // name -> { name, icon, level }
    property var _said: ({})               // name -> the level it was last said at (20 or 10)
    signal low(string name, string icon, int percent)

    // the headset you'd take a call with, when it's low: " · Harbor Buds 25%"
    readonly property string headset: {
        const h = Object.values(root.devs).find(d => d.icon === "headphones" && d.level <= 30);
        return root.on && h ? h.name.slice(0, 18) + " " + h.level + "%" : "";
    }
    function iconFor(t) { return /head|ear|bud|audio|pod/i.test(t) ? "headphones" : /mouse/i.test(t) ? "mouse" : /keyboard/i.test(t) ? "keyboard" : /gam|joystick|controller/i.test(t) ? "sports_esports" : "bluetooth"; }
    function seen(name, kind, level) {     // level: 0..1, or -1 when it's gone
        const o = Object.assign({}, root.devs), pct = Math.round(level * 100);
        if (level < 0 || !(pct > 0)) { delete o[name]; root.devs = o; return; }
        o[name] = { name: name, icon: root.iconFor(kind + " " + name), level: pct }; root.devs = o;
        const step = pct <= 10 ? 10 : pct <= 20 ? 20 : 0, was = root._said[name] ?? 100;
        const s = Object.assign({}, root._said);
        if (pct >= 30) { delete s[name]; root._said = s; return; }       // charged again
        if (!step || step >= was) return;
        s[name] = step; root._said = s;
        if (root.on) { wait.todo = [...wait.todo, name]; wait.restart(); }
    }
    Timer {   // a moment later: "Connected" goes first
        id: wait; property var todo: []; interval: 4000
        onTriggered: { const n = todo[0]; todo = todo.slice(1); const d = root.devs[n]; if (d) root.low(d.name, d.icon, d.level); if (todo.length) { interval = 8000; restart(); } else interval = 4000; }
    }
    Instantiator {
        model: Bluetooth.devices
        delegate: QtObject {
            required property var modelData
            readonly property string name: modelData.name || modelData.deviceName || "Bluetooth device"
            readonly property real level: modelData.connected && modelData.batteryAvailable ? modelData.battery : -1
            onLevelChanged: root.seen(name, modelData.icon || "", level)
            Component.onCompleted: if (level >= 0) root.seen(name, modelData.icon || "", level)
            Component.onDestruction: root.seen(name, "", -1)
        }
    }
    Instantiator {   // the ones with their own little receiver (they don't show up under Bluetooth)
        model: UPower.devices
        delegate: QtObject {
            required property var modelData
            readonly property bool ours: [UPowerDeviceType.Mouse, UPowerDeviceType.Keyboard, UPowerDeviceType.Headset, UPowerDeviceType.Headphones, UPowerDeviceType.GamingInput].includes(modelData.type)
                                         && !String(modelData.nativePath).includes("bluez") && !Bluetooth.devices.values.some(b => b.connected && (b.name === modelData.model || b.deviceName === modelData.model))
            readonly property string name: modelData.model || "Wireless device"
            readonly property real level: ours && modelData.ready && modelData.state !== UPowerDeviceState.Charging ? modelData.percentage : -1
            onLevelChanged: root.seen(name, UPowerDeviceType.toString(modelData.type), level)
            Component.onCompleted: if (level >= 0) root.seen(name, UPowerDeviceType.toString(modelData.type), level)
        }
    }
    IpcHandler { target: "btbattery"
        function fake(name: string, kind: string, percent: int): void { root.seen(name, kind, percent / 100); }
        function state(): string { return JSON.stringify({ devs: root.devs, said: root._said, headset: root.headset }); } }
}
