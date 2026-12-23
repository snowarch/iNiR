pragma ComponentBehavior: Bound

import QtQuick
import qs.services
import qs.modules.common
import qs.modules.shared.background.widgets.cards
import qs.modules.common.widgets

Item {
    id: deck
    property var files: []
    property real unit: 1
    property string size: "large"
    property bool animate: true
    property bool live: true
    property bool sideCards: true
    property real rounding: 26
    property int current: 0
    property real now: Date.now()
    // A new file comes to the front.
    readonly property string newest: files[0]?.path ?? ""
    onNewestChanged: { current = 0; now = Date.now() }
    onFilesChanged: current = Math.min(current, Math.max(0, files.length - 1))
    function go(index: int): void { if (files.length) current = (index + files.length) % files.length }

    implicitWidth: Math.round((size === "small" ? 176 : 368) * unit)
    implicitHeight: Math.round((size === "large" ? 368 : 176) * unit)

    Timer { interval: 30000; repeat: true; running: deck.live && deck.files.length > 0; onTriggered: deck.now = Date.now() }

    CardWheel { onStepped: by => deck.go(deck.current + by) }

    Loader {
        anchors.horizontalCenter: parent.horizontalCenter
        active: deck.files.length === 0
        sourceComponent: EmptyCard {
            music: false
            size: deck.size
            unit: deck.unit
            rounding: deck.rounding
        }
    }

    Repeater {
        model: deck.files.length
        FileCard {
            id: card
            required property int index
            readonly property int offset: {
                let d = index - deck.current
                if (deck.files.length > 2) {
                    if (d > deck.files.length / 2) d -= deck.files.length
                    if (d < -deck.files.length / 2) d += deck.files.length
                }
                return d
            }
            readonly property real side: Math.max(-1, Math.min(1, offset))
            file: deck.files[index] ?? null
            unit: deck.unit
            size: deck.size
            rounding: deck.rounding
            now: deck.now
            front: offset === 0
            x: (deck.width - width) / 2 + side * (deck.size === "large" ? 106 : deck.size === "medium" ? 24 : 12) * deck.unit
            z: 10 - Math.abs(offset)
            scale: front ? 1 : 0.82
            opacity: front ? 1 : Math.abs(offset) > 1 || !deck.sideCards ? 0 : 0.72
            visible: opacity > 0
            transform: Rotation {
                origin { x: card.width / 2; y: card.height / 2 }
                axis { x: 0; y: 1; z: 0 }
                angle: deck.size === "large" ? -card.side * 46 : 0
                Behavior on angle { enabled: deck.animate; NumberAnimation { duration: 480; easing.type: Easing.OutQuint } }
            }
            Behavior on x { enabled: deck.animate; NumberAnimation { duration: 480; easing.type: Easing.OutQuint } }
            Behavior on scale { enabled: deck.animate; NumberAnimation { duration: 480; easing.type: Easing.OutQuint } }
            Behavior on opacity { enabled: deck.animate; NumberAnimation { duration: 240 } }
            onPicked: deck.go(index)
        }
    }

    // Where you are in the list, and the way back to the newest.
    Rectangle {
        visible: deck.files.length > 1 && deck.size === "large"
        anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom }
        width: count.implicitWidth + 14 * deck.unit
        height: 16 * deck.unit
        radius: height / 2
        color: Qt.alpha(FamilyStyle.inkOnLight, 0.62)
        StyledText {
            id: count
            anchors.centerIn: parent
            text: (deck.current + 1) + " / " + deck.files.length
            color: FamilyStyle.onMedia
            font.pixelSize: FamilyStyle.typeFootnote * deck.unit * 0.9
        }
        MouseArea { anchors { fill: parent; margins: -4 } onClicked: deck.current = 0 }
    }
}
