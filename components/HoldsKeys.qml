import QtQuick
import qs.services

// Says that a panel of Daimler's has the keyboard while `on` (services/Browsers.qml waits then: the
// window behind it is still the active one for the desktop, but the browser doesn't think so).
QtObject {
    id: h
    property bool on: false
    property bool counted: false
    function count(now) { if (now !== counted) { counted = now; Ui.keysHeld += now ? 1 : -1; } }
    onOnChanged: count(on)
    Component.onCompleted: count(on)
    Component.onDestruction: count(false)
}
