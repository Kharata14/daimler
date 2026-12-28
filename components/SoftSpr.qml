import QtQuick
import qs
import qs.services

// A calmer spring for big things (panels, fades of large surfaces). Follows How things move too.
SpringAnimation {
    readonly property bool calm: Ui.reduceMotion || Theme.anim === "minimal"
    spring: calm ? 5.2 : Theme.anim === "snappy" ? 4.2 : Theme.anim === "bouncy" ? 2.4 : 2.6
    damping: calm ? 1 : Theme.anim === "snappy" ? 0.44 : Theme.anim === "bouncy" ? 0.24 : 0.36
    epsilon: 0.004
}
