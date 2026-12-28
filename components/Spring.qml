import QtQuick
import qs
import qs.services

// The design's spring, ported 1:1 from the web prototype: every frame,
//   acceleration = -k * (value - target) - c * velocity
// integrated in 4 sub-steps. Same k/c numbers as the prototype, so the motion is the same: fast
// start, slight overshoot, soft landing, and a change of target mid-flight keeps the momentum.
// Runs only while moving (FrameAnimation is synced to the screen's refresh, 144 Hz here).
FrameAnimation {
    id: s
    property real target: 0
    property real value: 0
    property real velocity: 0
    property real k: 210            // stiffness
    property real c: 22             // damping
    property real precision: 0.01   // "close enough" in the value's own units
    property bool ready: false

    running: false
    onRunningChanged: Ui.moving += running ? 1 : -1
    Component.onDestruction: if (running) Ui.moving -= 1
    onTargetChanged: if (ready) running = true
    Component.onCompleted: { value = target; ready = true; }

    function kick(v) { velocity += v; running = true; }        // an impulse, e.g. a launch bounce
    function jump(v) { value = v; velocity = 0; running = value !== target; }
    function snap() { value = target; velocity = 0; running = false; }

    onTriggered: {
        const dt = Math.min(frameTime, 1 / 30), h = dt / 4;
        // Reduce motion (Settings › Accessibility) or Minimal: quicker and critically damped, no bounce.
        // How things move (Settings › Style): Snappy = same bounce, faster; Bouncy = more overshoot
        const calm = Ui.reduceMotion || Theme.anim === "minimal";
        const kk = calm ? k * 2.5 : Theme.anim === "snappy" ? k * 1.8 : Theme.anim === "bouncy" ? k * 0.9 : k;
        const cc = calm ? 2 * Math.sqrt(kk) : Theme.anim === "snappy" ? c * 1.34 : Theme.anim === "bouncy" ? c * 0.62 : c;
        let x = value, v = velocity;
        for (let i = 0; i < 4; i++) { v += (-kk * (x - target) - cc * v) * h; x += v * h; }
        if (Math.abs(v) < precision * 10 && Math.abs(x - target) < precision) { x = target; v = 0; running = false; }
        velocity = v;
        value = x;
    }
}
