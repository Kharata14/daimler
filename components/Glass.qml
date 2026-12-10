import QtQuick
import QtQuick.Shapes
import qs
import qs.services

// Liquid glass: a thin tint (the blur behind does the work), a rim of light that's brightest at
// the top-left edge and catches again at the bottom-right (like a thick pane catching light),
// a soft gloss across the top, a little depth at the bottom, and a highlight that follows the
// pointer across it.
Rectangle {
    id: g
    property bool strong: false
    property bool sheen: true
    property real rim: 1.3
    property bool dark: false              // stay dark in light mode (lock screen)
    readonly property bool lightGlass: Theme.light && !dark
    // On full-screen panels: the snapshot of the screen behind (Backdrop.texture). Then the pane
    // really bends and tints what's behind it (shaders/glass.frag) instead of a flat tint.
    // Found automatically from an ancestor with a `glassBackdrop` property.
    property Item backdrop: null
    readonly property Item lens: backdrop ?? autoBackdrop
    property Item autoBackdrop: null
    Component.onCompleted: { for (let p = parent; p; p = p.parent) if (p.glassBackdrop !== undefined) { autoBackdrop = Qt.binding(() => p.glassBackdrop); break; } }
    readonly property bool lensOn: lens !== null && lens.width > 0
    color: lensOn ? "transparent"
         : lightGlass ? (strong ? Qt.rgba(0.97, 0.97, 0.99, 0.78) : Qt.rgba(0.98, 0.98, 1, 0.42))
         : strong ? Qt.rgba(0.09, 0.09, 0.12, 0.62) : Qt.rgba(0.11, 0.11, 0.14, 0.3)
    border.width: 0

    // where this pane sits on the snapshot, kept in step every frame while it moves (springs)
    property rect lensRect: Qt.rect(0, 0, 1, 1)
    function updateLens() {
        if (!lensOn) return;
        const a = g.mapToItem(lens, 0, 0), b = g.mapToItem(lens, g.width, g.height);
        const r = Qt.rect(a.x / lens.width, a.y / lens.height, (b.x - a.x) / lens.width, (b.y - a.y) / lens.height);
        if (r.x !== lensRect.x || r.y !== lensRect.y || r.width !== lensRect.width || r.height !== lensRect.height) lensRect = r;
    }
    // only while something is moving (a Spring, or a touchpad swipe drawing a panel), and once when
    // it settles: a running frame callback makes the whole panel redraw every frame, even still
    FrameAnimation {
        running: g.lensOn && g.visible && (Ui.moving > 0 || Gesture.target !== "")
        onTriggered: g.updateLens()
        onRunningChanged: if (!running) g.updateLens()
    }
    onWidthChanged: updateLens()
    onHeightChanged: updateLens()
    onLensOnChanged: updateLens()
    onVisibleChanged: if (visible) updateLens()
    ShaderEffect {
        anchors.fill: parent
        visible: g.lensOn
        property var src: g.lens
        property size size: Qt.size(g.width, g.height)
        property rect rect: g.lensRect
        property real radius: g.radius
        property real bezel: Math.min(26, Math.min(g.width, g.height) * 0.3)
        property real refraction: 16
        property real tintAlpha: g.lightGlass ? (g.strong ? 0.62 : 0.4) : (g.strong ? 0.42 : 0.16)
        property real adapt: g.lightGlass ? 0.3 : (g.strong ? 0.38 : 0.45)
        property real invert: g.lightGlass ? 1 : 0      // light glass: lift dark backgrounds instead
        property color tint: g.lightGlass ? Qt.rgba(0.97, 0.97, 0.99, 1) : Qt.rgba(0.07, 0.07, 0.1, 1)
        fragmentShader: Qt.resolvedUrl("../shaders/glass.frag.qsb")
    }

    Rectangle {   // gloss: light on the upper half, as if lit from above
        anchors.fill: parent
        opacity: g.lensOn ? 0.35 : 1
        radius: g.radius
        gradient: Gradient {
            GradientStop { position: 0.0; color: Qt.rgba(1, 1, 1, 0.13) }
            GradientStop { position: 0.42; color: Qt.rgba(1, 1, 1, 0.02) }
            GradientStop { position: 0.75; color: Qt.rgba(1, 1, 1, 0.0) }
            GradientStop { position: 1.0; color: Qt.rgba(0, 0, 0, 0.12) }
        }
    }

    Shape {   // the rim: a ring of light, filled with a diagonal gradient
        anchors.fill: parent
        opacity: g.lensOn ? 0.45 : 1
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            strokeWidth: -1
            fillRule: ShapePath.OddEvenFill
            fillGradient: LinearGradient {
                x1: 0; y1: 0; x2: g.width; y2: g.height
                GradientStop { position: 0.0; color: Qt.rgba(1, 1, 1, 0.62) }
                GradientStop { position: 0.28; color: Qt.rgba(1, 1, 1, 0.16) }
                GradientStop { position: 0.6; color: Qt.rgba(1, 1, 1, 0.06) }
                GradientStop { position: 1.0; color: Qt.rgba(1, 1, 1, 0.3) }
            }
            PathRectangle { x: 0; y: 0; width: g.width; height: g.height; radius: g.radius }
            PathRectangle { x: g.rim; y: g.rim; width: g.width - 2 * g.rim; height: g.height - 2 * g.rim; radius: Math.max(0, g.radius - g.rim) }
        }
    }

    // pointer highlight: radial light at the cursor, clipped to the rounded shape by the path itself
    property real mx: width / 2
    property real my: -height * 0.6
    HoverHandler {
        id: hov
        enabled: g.sheen
        onPointChanged: if (hovered) { g.mx = point.position.x; g.my = point.position.y; }
    }
    Shape {
        anchors.fill: parent
        visible: g.sheen && opacity > 0.01
        opacity: hov.hovered ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: 260 } }
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            strokeWidth: -1
            fillGradient: RadialGradient {
                centerX: g.mx; centerY: g.my; centerRadius: 220
                focalX: g.mx; focalY: g.my; focalRadius: 0
                GradientStop { position: 0.0; color: Qt.rgba(1, 1, 1, 0.16) }
                GradientStop { position: 0.65; color: Qt.rgba(1, 1, 1, 0.0) }
            }
            PathRectangle { x: 0; y: 0; width: g.width; height: g.height; radius: g.radius }
        }
    }
}
