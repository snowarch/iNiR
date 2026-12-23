pragma ComponentBehavior: Bound

import QtQuick
import qs.services
import qs.modules.common
import qs.modules.shared.background.widgets.cards

Item {
    id: deck
    required property DeckFrame surface
    property real unit: 1
    property bool animate: true
    property bool live: true
    property bool showProgress: true
    property bool showGlow: true
    property bool showDots: true
    property bool showRail: true
    property bool sideCards: true
    property bool followPlaying: true
    property string size: "large"
    property string backdrop: "cover"
    property real rounding: 26
    property real tilt: 46
    readonly property var players: (MprisController.displayPlayers ?? []).filter(p => !!p)
    readonly property int count: players.length
    // Follows whoever is playing until the person picks a card.
    property var picked: null
    readonly property int current: {
        const chosen = players.indexOf(picked)
        return chosen >= 0 ? chosen : Math.max(0, players.indexOf(MprisController.activePlayer))
    }
    function go(index: int): void { if (players.length) picked = players[(index + players.length) % players.length] }

    // A pick lasts until something else starts playing, unless the person turned that off.
    readonly property var playing: MprisController.activePlayer
    onPlayingChanged: if (followPlaying) picked = null

    CardWheel { onStepped: by => deck.go(deck.current + by) }

    implicitWidth: Math.round((size === "small" ? 176 : 368) * unit)
    implicitHeight: Math.round((size === "large" ? 368 : 176) * unit)

    Loader {
        anchors.horizontalCenter: parent.horizontalCenter
        active: deck.count === 0
        sourceComponent: EmptyCard {
            surface: deck.surface
            rounding: deck.rounding
            music: true
            size: deck.size
            unit: deck.unit
        }
    }

    Repeater {
        model: deck.count
        PlayerCard {
            id: card
            surface: deck.surface
            required property int index
            // Shortest way round, so three or more players wrap to both sides.
            readonly property int offset: {
                let d = card.index - deck.current
                if (deck.count > 2) {
                    if (d > deck.count / 2) d -= deck.count
                    if (d < -deck.count / 2) d += deck.count
                }
                return d
            }
            readonly property real side: Math.max(-1, Math.min(1, offset))

            player: deck.players[index] ?? null
            unit: deck.unit
            front: offset === 0
            live: deck.live
            showProgress: deck.showProgress
            showGlow: deck.showGlow
            showRail: deck.showRail
            size: deck.size
            backdrop: deck.backdrop
            rounding: deck.rounding
            x: (deck.width - width) / 2 + side * (deck.surface.original
                ? (deck.size === "large" ? 106 : deck.size === "medium" ? 40 : 16) * deck.unit
                : (deck.width + width) / 4)
            y: 0
            z: 10 - Math.abs(offset)
            scale: front ? 1 : deck.size === "large" ? 0.82 : 0.86
            opacity: front ? 1 : Math.abs(offset) > 1 || !deck.sideCards ? 0 : 0.72
            visible: opacity > 0
            transform: Rotation {
                origin { x: card.width / 2; y: card.height / 2 }
                axis { x: 0; y: 1; z: 0 }
                angle: deck.size === "large" ? -card.side * deck.tilt : 0
                Behavior on angle { enabled: deck.animate; NumberAnimation { duration: 520; easing.type: Easing.OutQuint } }
            }
            Behavior on x { enabled: deck.animate; NumberAnimation { duration: 520; easing.type: Easing.OutQuint } }
            Behavior on scale { enabled: deck.animate; NumberAnimation { duration: 520; easing.type: Easing.OutQuint } }
            Behavior on opacity { enabled: deck.animate; NumberAnimation { duration: 260 } }
            onPicked: deck.go(card.index)
        }
    }

    Row {
        anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 2 * deck.unit }
        spacing: 7 * deck.unit
        visible: deck.showDots && deck.players.length > 1
        Repeater {
            model: deck.players.length
            Rectangle {
                id: dot
                required property int index
                width: (index === deck.current ? 18 : 6) * deck.unit
                height: 6 * deck.unit
                radius: height / 2
                color: deck.surface.ink
                opacity: index === deck.current ? 1 : 0.45
                Behavior on width { enabled: deck.animate; NumberAnimation { duration: 280; easing.type: Easing.OutCubic } }
                MouseArea { anchors { fill: parent; margins: -5 } onClicked: deck.go(dot.index) }
            }
        }
    }
}
