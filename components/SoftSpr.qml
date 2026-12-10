import QtQuick
import qs.services

// A calmer spring for big things (panels, fades of large surfaces).
SpringAnimation {
    spring: Ui.reduceMotion ? 5.2 : 2.6
    damping: Ui.reduceMotion ? 1 : 0.36       // Reduce motion: no overshoot
    epsilon: 0.004
}
