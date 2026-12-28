import QtQuick
import qs
import qs.services

// The one spring every animation uses: keeps its velocity when interrupted, slight overshoot.
// Settings › Style › How things move: Snappy is quicker, Bouncy overshoots more, Minimal (like
// Reduce motion) doesn't overshoot at all.
SpringAnimation {
    readonly property bool calm: Ui.reduceMotion || Theme.anim === "minimal"
    spring: calm ? 9.2 : Theme.anim === "snappy" ? 7.4 : Theme.anim === "bouncy" ? 4.2 : 4.6
    damping: calm ? 1 : Theme.anim === "snappy" ? 0.4 : Theme.anim === "bouncy" ? 0.2 : 0.32
    epsilon: 0.25
}
