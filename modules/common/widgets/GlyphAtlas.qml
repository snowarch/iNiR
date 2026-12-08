pragma ComponentBehavior: Bound

// The sheet of glyphs GlyphArt draws from, painted once (and again when the person's own characters change). One
// can serve any number of GlyphArt in the same window. Never seen by itself.
// After winchxyz/afterglyph (MIT).

import QtQuick
import "GlyphArt.js" as Glyphs

Item {
    id: root

    // The person's own characters, and the font the text sets are written in.
    property string custom: ""
    property string family: "monospace"
    // Standalone art needs only its selected character set; shared previews
    // keep a full sheet. Always include symbols for outlines, rain and intros.
    property string charset: "all"
    readonly property int atlasRows: Glyphs.atlasRows(root.charset)
    readonly property bool usesFont: root.charset === "all" || root.charset === "ascii"
        || root.charset === "dense" || root.charset === "custom"
    // How many glyphs each text set got: { ascii, dense, custom }.
    property var counts: ({ ascii: 0, dense: 0, custom: 0 })
    readonly property alias texture: sheetTexture

    width: Glyphs.ATLAS_COLS * Glyphs.TILE_W
    height: root.atlasRows * Glyphs.TILE_H
    onCustomChanged: if (root.charset === "custom" || root.charset === "all") sheet.requestPaint()
    onFamilyChanged: if (root.usesFont) sheet.requestPaint()
    onCharsetChanged: {
        root.counts = ({ ascii: 0, dense: 0, custom: 0 })
        sheet.requestPaint()
    }

    Canvas {
        id: sheet
        anchors.fill: parent
        onPaint: root.counts = Glyphs.paintAtlas(getContext("2d"), root.custom, "\"" + root.family + "\"", root.charset)
        onPainted: sheetTexture.scheduleUpdate()
    }
    ShaderEffectSource {
        id: sheetTexture
        sourceItem: sheet
        hideSource: true
        live: false
        smooth: true
        mipmap: true
        textureSize: Qt.size(root.width, root.height)
    }
}
