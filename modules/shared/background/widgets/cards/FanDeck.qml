pragma ComponentBehavior: Bound

import QtQuick
import qs.modules.common
import qs.modules.common.widgets

// A fan of cards: the one in front, its neighbours turned away at the edges. The wheel or a click on a
// neighbour brings another forward. `card` is drawn inside a slot and reads it through its `slot` property.
Item {
    id: deck
    required property DeckFrame surface
    property var entries: []
    property Component card
    property string glyph: "style"
    property real unit: 1
    property string size: "large"
    property bool animate: true
    property bool sideCards: true
    property real rounding: 26
    property int current: 0
    readonly property bool large: size === "large"
    readonly property bool medium: size === "medium"
    readonly property real cardWidth: Math.round((large ? 248 : medium ? 332 : 160) * unit)
    readonly property real cardHeight: Math.round((large ? 348 : 164) * unit)
    function go(index: int): void { if (entries.length) current = (index + entries.length) % entries.length }
    onEntriesChanged: current = Math.min(current, Math.max(0, entries.length - 1))

    implicitWidth: Math.round((size === "small" ? 176 : 368) * unit)
    implicitHeight: Math.round((large ? 368 : 176) * unit)

    CardWheel { onStepped: by => deck.go(deck.current + by) }

    Repeater {
        model: deck.entries.length
        Item {
            id: slot
            required property int index
            readonly property DeckFrame surface: deck.surface
            readonly property var entry: deck.entries[index] ?? null
            readonly property real unit: deck.unit
            readonly property real rounding: deck.rounding
            readonly property bool large: deck.large
            readonly property bool medium: deck.medium
            readonly property bool small: deck.size === "small"
            readonly property int offset: {
                let d = slot.index - deck.current
                if (deck.entries.length > 2) {
                    if (d > deck.entries.length / 2) d -= deck.entries.length
                    if (d < -deck.entries.length / 2) d += deck.entries.length
                }
                return d
            }
            readonly property bool front: offset === 0
            readonly property real side: Math.max(-1, Math.min(1, offset))

            width: deck.cardWidth
            height: deck.cardHeight
            x: (deck.width - width) / 2 + side * (surface.original
                ? (large ? 106 : medium ? 24 : 12) * unit : (deck.width + width) / 4)
            z: 10 - Math.abs(offset)
            scale: front ? 1 : 0.82
            opacity: front ? 1 : Math.abs(offset) > 1 || !deck.sideCards ? 0 : 0.72
            visible: opacity > 0
            transform: Rotation {
                origin { x: slot.width / 2; y: slot.height / 2 }
                axis { x: 0; y: 1; z: 0 }
                angle: slot.large ? -slot.side * 46 : 0
                Behavior on angle { enabled: deck.animate; NumberAnimation { duration: 480; easing.type: Easing.OutQuint } }
            }
            Behavior on x { enabled: deck.animate; NumberAnimation { duration: 480; easing.type: Easing.OutQuint } }
            Behavior on scale { enabled: deck.animate; NumberAnimation { duration: 480; easing.type: Easing.OutQuint } }
            Behavior on opacity { enabled: deck.animate; NumberAnimation { duration: 240 } }

            CardEdge { card: slot; artwork: slot.entry?.picture ?? ""; glyph: deck.glyph }
            Loader {
                anchors.fill: parent
                // Only the front card and what can slide into view exist.
                active: Math.abs(slot.offset) <= 2
                visible: slot.front || slot.surface.original
                sourceComponent: deck.card
                onLoaded: item.slot = slot
            }
            MouseArea { anchors.fill: parent; enabled: !slot.front; onClicked: deck.go(slot.index) }
        }
    }

    Rectangle {
        visible: deck.entries.length > 1 && deck.large
        anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: deck.surface.original ? 0 : 14 * deck.unit }
        width: count.implicitWidth + 14 * deck.unit
        height: 16 * deck.unit
        radius: height / 2
        color: deck.surface.fill
        StyledText {
            id: count
            anchors.centerIn: parent
            text: (deck.current + 1) + " / " + deck.entries.length
            color: deck.surface.ink
            font.pixelSize: FamilyStyle.typeFootnote * deck.unit * 0.9
        }
        MouseArea { anchors { fill: parent; margins: -4 } onClicked: deck.current = 0 }
    }
}
