import QtQuick
import QtQuick.Shapes
import qs
import qs.services

// Atlas's orb, as in the design: a soft glowing ball lit from the top-left (white -> accent ->
// fading out at the edge) with a halo of the accent colour. It breathes slowly; while Atlas is
// awake it pulses brighter.
Item {
    id: o
    property real size: 24
    property bool active: false
    property bool glow: true
    width: size; height: size

    property bool animate: true          // false while it's off screen (e.g. the dock slid away)
    property real breath: 0
    readonly property bool moving: o.visible && o.animate && !Ui.still
    // awake: a quick pulse, at the screen's full frame rate
    SequentialAnimation on breath {
        id: pulse
        loops: Animation.Infinite
        running: o.moving && o.active
        NumberAnimation { to: 1; duration: 700; easing.type: Easing.InOutSine }
        NumberAnimation { to: 0; duration: 700; easing.type: Easing.InOutSine }
    }
    // idle: a slow 4.4 s breath. It moves a fraction of a pixel per frame, so 30 steps a second
    // look exactly as smooth as 144 -- and the screen isn't redrawn 144 times a second just for
    // this (it was most of the desktop's idle CPU). A small orb without its halo doesn't visibly
    // breathe at all, so it rests.
    property real phase: 0
    onActiveChanged: if (!active) phase = Math.acos(1 - 2 * Math.max(0, Math.min(1, breath))) / (2 * Math.PI)
    Timer {
        running: o.moving && !o.active && o.glow
        interval: 33; repeat: true
        onTriggered: { o.phase = (o.phase + interval / 4400) % 1; o.breath = 0.5 - 0.5 * Math.cos(o.phase * 2 * Math.PI); }
    }

    Shape {   // halo
        visible: o.glow
        readonly property real d: o.size * 2.4
        width: d; height: d
        anchors.centerIn: parent
        opacity: (o.active ? 0.75 : 0.45) + 0.25 * o.breath
        scale: 0.92 + 0.1 * o.breath
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            strokeWidth: -1
            fillGradient: RadialGradient {
                centerX: o.size * 1.2; centerY: o.size * 1.2; centerRadius: o.size * 1.2
                focalX: o.size * 1.2; focalY: o.size * 1.2; focalRadius: 0
                GradientStop { position: 0.3; color: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.55) }
                GradientStop { position: 1.0; color: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0) }
            }
            PathRectangle { x: 0; y: 0; width: o.size * 2.4; height: o.size * 2.4; radius: o.size * 1.2 }
        }
    }
    Shape {   // the ball
        anchors.fill: parent
        scale: 1 + (o.active ? 0.06 : 0.02) * o.breath
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            strokeWidth: -1
            fillGradient: RadialGradient {
                centerX: o.size * 0.35; centerY: o.size * 0.3; centerRadius: o.size * 0.95
                focalX: o.size * 0.35; focalY: o.size * 0.3; focalRadius: 0
                GradientStop { position: 0.0; color: "#ffffff" }
                GradientStop { position: 0.45; color: Theme.accent }
                GradientStop { position: 0.75; color: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.0) }
            }
            PathRectangle { x: 0; y: 0; width: o.size; height: o.size; radius: o.size / 2 }
        }
    }
}
