/**
 * What one hand makes of a picture, held still: the far side has come apart, the near side is whole. A choice of hands is
 * drawn with it (`GlyphHand { source: wallpaper; value: "dash" }`); "auto" is the hand the family brings.
 */

import QtQuick

GlyphField {
    property string value: "auto"
    active: false
    hand: Glyph.hands.includes(value) ? value : Glyph.familyHand
    // Grains large enough to tell one hand from another in a small sample.
    reach: 130
    origin: Qt.point(1.05, 0.5)
    // A picture still loading has nothing to come apart.
    veil: (source?.status ?? Image.Ready) === Image.Ready ? 0.36 : 0
}
