import QtQuick
import "GlyphArt.js" as Glyphs

// One pass over a mipmapped still or video texture, also used for the pattern swatches.
ShaderEffect {
    id: root
    required property var picture
    required property color accent
    required property string hand
    property real clock: 0
    property real strength: 0.85
    property real spread: 0.45
    property real scaleFactor: 1
    property bool specimen: false
    readonly property vector4d canvas: Qt.vector4d(Math.max(1, width), Math.max(1, height),
        Math.max(2.5, Glyphs.pitch(hand) * scaleFactor), Math.max(0, Glyphs.HANDS.indexOf(hand)))
    readonly property vector4d current: Qt.vector4d(clock, strength, spread, specimen ? 1 : 0)
    fragmentShader: Qt.resolvedUrl("GlyphBreeze.frag.qsb")
}
