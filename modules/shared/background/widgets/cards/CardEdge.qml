pragma ComponentBehavior: Bound

import QtQuick
import Quickshell.Widgets
import qs.modules.common.widgets

// Only the exposed edge belongs to the adjacent card. Its text must never bleed through glass.
ClippingRectangle {
    id: edge
    required property var card
    required property string artwork
    required property string glyph
    anchors.centerIn: parent
    visible: !card.surface.original && !card.front
    width: (card.large ? 52 : card.medium ? 12 : 7) * card.unit
    height: card.height
    radius: Math.min(width / 2, card.rounding * card.unit)
    color: Qt.alpha(card.surface.accent, 0.38)

    Image {
        anchors.fill: parent
        source: edge.visible ? edge.artwork : ""
        sourceSize.width: 128
        asynchronous: true
        fillMode: Image.PreserveAspectCrop
    }
    MaterialSymbol {
        visible: edge.card.large && !edge.artwork
        anchors.centerIn: parent
        text: edge.glyph
        color: edge.card.surface.ink
        iconSize: 26 * edge.card.unit
    }
}
