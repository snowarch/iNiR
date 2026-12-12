pragma ComponentBehavior: Bound
import QtQuick
import qs.modules.common
import qs.modules.common.functions

/**
 * A glyph drawn as light over the night: fibres, a bright rim and the edge's own colours, in the family's accent.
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
    property bool awake: false
    property real radius: 0
    /// Where the drawing stands in the box, and its size against the box's shorter side.
    property point centre: Qt.point(0.72, 0.66)
    property real reach: 0.9
    property real turn: 0
    property real seed: 0.3
    property point origin: Qt.point(-0.45, 1.12)
    /// The share of the box the light takes to come in from the left and from the top, so words there stay clear.
    property real calmLeft: 0
    property real calmTop: 0
    /// The item whose hover takes it apart, its hand, and the glyphs at its edges with nobody there.
    property Item tracker: root
    property string hand: ""
    property real rest: 0
    property bool motion: Appearance.animationsEnabled

    readonly property int side: root.width * root.reach > 260 ? 512 : 256
    property real wake: root.awake ? 1 : 0
    Behavior on wake { enabled: root.motion; NumberAnimation { duration: root.awake ? 320 : 460; easing.type: Easing.OutCubic } }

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
        readonly property var mask: drawn
        readonly property vector4d box: Qt.vector4d(width, height, root.radius, root.paper ? 1 : 0)
        readonly property color glow: ColorUtils.glow(root.tint)
        readonly property color fire: ColorUtils.glow(root.warmth)
        readonly property vector4d cool: Qt.vector4d(glow.r, glow.g, glow.b, root.wake)
        readonly property vector4d warm: Qt.vector4d(fire.r, fire.g, fire.b, root.seed)
        readonly property vector4d pale: Qt.vector4d(root.pale.r, root.pale.g, root.pale.b, 1)
        readonly property vector4d ground: Qt.vector4d(root.ground.r, root.ground.g, root.ground.b, root.ground.a)
        readonly property real body: Math.min(width, height) * root.reach
        readonly property vector4d pose: Qt.vector4d(root.centre.x, root.centre.y, body, root.turn)
        readonly property vector4d lens: Qt.vector4d(root.side, 0, 0, 0)
        readonly property vector4d origin: Qt.vector4d(root.origin.x, root.origin.y, root.calmLeft, root.calmTop)
        fragmentShader: Qt.resolvedUrl("LitGlyph.frag.qsb")
    }
    GlyphField {
        anchors.fill: parent
        source: lit
        radius: root.radius
        active: !root.paper
        tracker: root.tracker
        hand: root.hand
        rest: root.rest
        tint: root.tint
        warmth: root.warmth
        pale: root.pale
    }
}
