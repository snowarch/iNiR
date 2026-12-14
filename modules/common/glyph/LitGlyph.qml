pragma ComponentBehavior: Bound
import QtQuick
import qs.modules.common
import qs.modules.common.functions

/**
 * A glyph drawn as an eclipse is lit: a burning rim, pale, the family's accent, then dark; its far side comes apart in points.
 * `glyph` names a Material Symbol; `art` replaces it with a drawing of one's own (its alpha is the shape). It is
 * still at rest: it draws again only while it wakes or while the pointer takes it apart (GlyphField).
 */
Item {
    id: root
    property string glyph: ""
    property Component art: null
    property color tint: Appearance.colors.colPrimary
    property color warmth: Appearance.colors.colTertiary
    property color pale: ColorUtils.atTone(root.tint, 90)
    property color ground: "#050507"
    /// Ink on paper instead of light over the night.
    property bool paper: false
    /// Compact identity marks retain coloured relief instead of the editorial black heart.
    property bool compact: false
    property string surface: "lights"
    property bool interactive: !root.paper
    /// Pulse only when a stroke crosses the drawing, never over a neighbouring title.
    property bool responsive: false
    property bool awake: false
    readonly property bool stirred: root.responsive && field.impulse > 0.14
        && Math.hypot(field.pointer.x - root.centre.x * width, field.pointer.y - root.centre.y * height) < lit.body * 0.64
    property real radius: 0
    /// Where the drawing stands in the box, and its size against the box's shorter side.
    property point centre: Qt.point(0.72, 0.66)
    property real reach: 0.9
    property real turn: 0
    property real seed: 0.3
    /// How much of the body comes apart (0 whole, 1 half of it), which way it leaves (degrees, 0 right, 90 down).
    property real apart: 0.8
    property real way: -28
    /// The share of the box the light takes to come in from the left, the top and the foot, so words there stay clear.
    property real calmLeft: 0
    property real calmTop: 0
    property real calmFoot: 0
    /// The item whose hover takes it apart and its hand.
    property Item tracker: root
    property string hand: ""
    property bool motion: Appearance.animationsEnabled

    readonly property int side: root.compact && root.width * root.reach <= 64 ? 128 : root.width * root.reach > 260 ? 512 : 256
    property real wake: root.awake ? 1 : root.stirred ? 0.85 : 0
    Behavior on wake { enabled: root.motion; NumberAnimation { duration: root.stirred ? 220 : root.awake ? 320 : 460; easing.type: Easing.OutCubic } }

    Item {
        id: plate
        width: root.side
        height: root.side
        visible: false
        Text {
            visible: root.art === null
            anchors.centerIn: parent
            text: root.art === null ? root.glyph : ""
            color: "white"
            renderType: Text.CurveRendering
            font.family: Appearance.font.family.iconMaterial
            font.pixelSize: Math.round(root.side * 0.63)
            font.variableAxes: ({ "FILL": 1, "opsz": 48 })
        }
        Loader {
            active: root.art !== null
            anchors.centerIn: parent
            width: Math.round(root.side * 0.6)
            height: width
            sourceComponent: root.art
        }
    }
    ShaderEffectSource {
        id: drawn
        width: root.side
        height: root.side
        visible: false
        sourceItem: plate
        mipmap: true
        smooth: true
        textureSize: Qt.size(root.side, root.side)
    }
    ShaderEffect {
        id: lit
        anchors.fill: parent
        supportsAtlasTextures: false
        // Drawn once and kept: a page that scrolls carries the picture, not the light's whole sum.
        layer.enabled: true
        readonly property var mask: drawn
        readonly property vector4d box: Qt.vector4d(width, height, root.radius, root.paper ? 1 : 0)
        readonly property color glow: ColorUtils.glow(root.tint)
        readonly property color fire: ColorUtils.glow(root.warmth)
        readonly property vector4d cool: Qt.vector4d(glow.r, glow.g, glow.b, root.wake)
        readonly property vector4d warm: Qt.vector4d(fire.r, fire.g, fire.b, root.seed)
        // Light belongs to the family's material; the broken edge is an optional Glyph effect.
        readonly property vector4d pale: Qt.vector4d(root.pale.r, root.pale.g, root.pale.b,
            Glyph.allows(root.surface) ? root.apart : 0)
        readonly property vector4d ground: Qt.vector4d(root.ground.r, root.ground.g, root.ground.b, root.ground.a)
        readonly property real body: Math.min(width, height) * root.reach
        readonly property vector4d pose: Qt.vector4d(root.centre.x, root.centre.y, body, root.turn)
        readonly property real away: root.way * Math.PI / 180 - root.turn
        readonly property vector4d lens: Qt.vector4d(root.side, root.compact ? Math.max(1.45, Math.min(2.2, body / 22)) : Math.max(2.6, Math.min(6.5, body / 46)), Math.cos(away), Math.sin(away))
        readonly property real compact: root.compact ? 1 : 0
        readonly property vector4d calm: Qt.vector4d(root.calmLeft, root.calmTop, root.calmFoot, body < 90 ? 0.6 : 1)
        fragmentShader: Qt.resolvedUrl("LitGlyph.frag.qsb")
    }
    GlyphField {
        id: field
        surface: root.surface
        anchors.fill: parent
        source: lit
        radius: root.radius
        active: root.interactive && root.motion
        moving: true
        paper: root.paper
        tracker: root.tracker
        hand: root.hand
        tint: root.tint
        warmth: root.warmth
        pale: root.pale
    }
}
