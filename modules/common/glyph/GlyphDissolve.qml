pragma ComponentBehavior: Bound

/**
 * A picture that comes apart toward one side instead of ending in an edge: it loses focus, thins and leaves as points of
 * its own colours over whatever is under it. For covers, heads and wallpapers inside a surface.
 *
 * `GlyphDissolve { anchors.fill: photo; source: photo; way: 180; start: 0.45; end: 0.95 }` takes the place of `photo`
 * (it hides it). The points are drawn once and kept: it draws again only when the picture, the size or the way changes.
 */

import QtQuick

Item {
    id: root
    property Item source: null
    /// Optional grain and particles follow the same per-surface policy as the pointer field.
    /// The smooth blend remains part of the composition, so turning Glyph off never erases the picture.
    property string surface: "pictures"
    readonly property bool decorated: Glyph.allows(root.surface)
    /// The source redraws by itself (a video): read it every frame.
    property bool moving: false
    /// Which way it leaves, in degrees: 0 right, 90 down, 180 left, -90 up.
    property real way: 90
    /// Leaves by both sides of the corner `way` points at (45, 135, -45, -135), so neither ends in an edge.
    property bool corner: false
    /// Where along that way it starts to go and where nothing is left, 0..1 of the box.
    property real start: 0.45
    property real end: 1
    property real radius: 0
    /// Between one point and the next, in px.
    property real pitch: 5
    property real grain: 0.5
    property real ragged: 0.16
    property real seed: 0.3
    /// The points' own strength; 0 leaves the airbrush alone.
    property real points: 1

    ShaderEffectSource {
        id: copy
        anchors.fill: parent
        visible: false
        sourceItem: root.source
        hideSource: true
        live: true
        mipmap: true
        smooth: true
    }
    ShaderEffect {
        anchors.fill: parent
        visible: root.source !== null && width > 1 && height > 1
        // A hidden source is already rendered by its consumer's texture. A nested layer would never be populated.
        layer.enabled: !root.moving && root.visible
        readonly property var source: copy
        readonly property real angle: root.way * Math.PI / 180
        readonly property vector4d box: Qt.vector4d(width, height, root.radius, root.pitch)
        readonly property vector4d run: root.corner
            ? Qt.vector4d(Math.cos(angle) < 0 ? -1 : 1, Math.sin(angle) < 0 ? -1 : 1, root.start, root.end)
            : Qt.vector4d(Math.cos(angle), Math.sin(angle), root.start, root.end)
        readonly property vector4d tune: Qt.vector4d(root.decorated ? root.grain : 0,
            root.decorated ? root.ragged : 0, root.decorated ? root.points : 0, root.seed)
        fragmentShader: Qt.resolvedUrl("GlyphDissolve.frag.qsb")
    }
}
