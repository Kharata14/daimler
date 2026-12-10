import QtQuick
import qs.services

// The one spring every animation uses: keeps its velocity when interrupted, slight overshoot.
SpringAnimation {
    spring: Ui.reduceMotion ? 9.2 : 4.6
    damping: Ui.reduceMotion ? 1 : 0.32       // Reduce motion: no overshoot
    epsilon: 0.25
}
