import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Wayland
import qs

// The blurred screen behind a full-screen panel. One snapshot of the screen is taken as the panel
// opens, blurred on the GPU, and faded with the panel's own spring, so the blur itself animates
// in and out smoothly (Hyprland's blur can only switch on or off, which looked like a flash).
Item {
    id: b
    property var screen
    property bool active: false          // panel open (take a fresh snapshot)
    property real progress: 0            // 0..1, drives the fade
    // what liquid glass panes on this layer bend (Glass.backdrop): the same snapshot, less blurred
    readonly property Item texture: glassTex
    anchors.fill: parent

    ScreencopyView {
        id: copy
        anchors.fill: parent
        visible: false
        live: false
        captureSource: b.wanted ? b.screen : null
    }
    // take the snapshot a frame after the panel's window is up (asking in the same instant it
    // appears, as a touchpad swipe does, got nothing)
    readonly property bool wanted: b.active || b.progress > 0.003
    onWantedChanged: if (wanted) grab.restart()
    Timer { id: grab; interval: 16; onTriggered: copy.captureFrame() }
    MultiEffect {
        anchors.fill: parent
        source: copy
        visible: copy.hasContent && b.progress > 0.003
        opacity: b.progress
        autoPaddingEnabled: false
        blurEnabled: true
        blur: 1.0
        blurMax: 64
        blurMultiplier: 1.4
        saturation: 0.35          // keep the colours alive, like iOS
        brightness: Theme.light ? 0.14 : -0.12
    }

    MultiEffect {
        id: glassBlur
        anchors.fill: parent
        source: copy
        visible: false
        autoPaddingEnabled: false
        blurEnabled: true
        blur: 1.0
        blurMax: 40
        blurMultiplier: 0.9
        saturation: 0.25
    }
    ShaderEffectSource {
        id: glassTex
        anchors.fill: parent
        sourceItem: glassBlur
        hideSource: true
        visible: false
    }
}
