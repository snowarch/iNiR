pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.shared.background.widgets.cards

// One installed face, set in itself. A role chip puts it to work; undo takes the last change back.
CardBody {
    id: card
    property var deckState: null

    readonly property var entry: slot?.entry ?? null
    readonly property string family: entry?.family ?? ""
    readonly property real u: slot?.unit ?? 1
    readonly property bool large: slot?.large ?? false
    readonly property bool medium: slot?.medium ?? false
    readonly property bool small: slot?.small ?? false
    readonly property color ink: original ? FamilyStyle.onMedia : slot?.surface.ink ?? FamilyStyle.onMedia
    readonly property color fill: original ? FamilyStyle.onMediaFill : Qt.alpha(ink, 0.12)
    readonly property var roles: deckState?.roles ?? []
    property bool copied: false
    Timer { id: forget; interval: 1400; onTriggered: card.copied = false }
    function copy(): void {
        Quickshell.execDetached(["wl-copy", "--", family])
        copied = true
        forget.restart()
    }

    Rectangle {
        id: well
        x: (card.large ? 12 : card.medium ? 10 : 8) * card.u
        y: x
        width: card.large ? 224 * card.u : card.medium ? 144 * card.u : card.width - 2 * x
        height: (card.large ? 178 : card.medium ? 144 : 92) * card.u
        radius: Math.max(0, card.radius - 10 * card.u)
        color: card.fill
        StyledText {
            anchors.centerIn: parent
            anchors.verticalCenterOffset: card.large ? -14 * card.u : 0
            text: "Ag"
            textFormat: Text.PlainText
            color: card.ink
            font.family: card.family
            font.pixelSize: Math.round((card.large ? 104 : card.medium ? 72 : 52) * card.u)
            font.weight: Font.DemiBold
        }
        StyledText {
            visible: card.large
            x: 14 * card.u
            width: parent.width - 2 * x
            anchors { bottom: parent.bottom; bottomMargin: 12 * card.u }
            horizontalAlignment: Text.AlignHCenter
            elide: Text.ElideRight
            text: "abcdefghijklm 0123456789"
            color: card.ink
            font.family: card.family
            font.pixelSize: FamilyStyle.typeLabel * card.u
        }
        CardKey {
            visible: !card.small
            anchors { top: parent.top; right: parent.right; margins: 6 * card.u }
            unit: card.u
            ink: card.ink
            size: 28
            symbol: card.copied ? "check" : "content_copy"
            onUsed: card.copy()
        }
    }

    StyledText {
        id: name
        x: (card.large ? 16 : card.medium ? 164 : 10) * card.u
        y: (card.large ? 200 : card.medium ? 12 : 104) * card.u
        width: card.width - x - (card.medium && undo.visible ? 40 : 12) * card.u
        horizontalAlignment: card.small ? Text.AlignHCenter : Text.AlignLeft
        text: card.family
        textFormat: Text.PlainText
        elide: Text.ElideRight
        color: card.ink
        font.family: card.family
        font.pixelSize: (card.large ? FamilyStyle.typeTitle : FamilyStyle.typeLabel) * card.u
        font.weight: Font.DemiBold
    }
    CardKey {
        id: undo
        visible: !card.small && (card.deckState?.canUndo ?? false)
        x: card.width - width - 10 * card.u
        y: name.y + (name.height - height) / 2
        unit: card.u
        ink: card.ink
        size: 28
        symbol: "undo"
        onUsed: card.deckState.undo()
    }

    Column {
        x: (card.large ? 12 : card.medium ? 164 : 10) * card.u
        y: card.height - height - (card.large ? 14 : 10) * card.u
        width: card.width - x - (card.large ? 12 : 10) * card.u
        spacing: 4 * card.u
        Repeater {
            // The small card has room for one job: the text face.
            model: card.small ? card.roles.slice(0, 1) : card.roles
            Rectangle {
                id: chip
                required property var modelData
                readonly property bool set: chip.modelData.current === card.family
                width: parent.width
                height: (card.large ? 30 : card.medium ? 30 : 28) * card.u
                radius: height / 2
                color: set ? Qt.alpha(card.slot?.surface.accent ?? card.ink, 0.34) : hit.containsMouse ? Qt.alpha(card.ink, 0.22) : card.fill
                Accessible.role: Accessible.Button
                Accessible.name: chip.modelData.action
                StyledText {
                    x: 12 * card.u
                    anchors.verticalCenter: parent.verticalCenter
                    text: card.small && !chip.set ? Translation.tr("Use") : chip.modelData.label
                    color: card.ink
                    font.pixelSize: FamilyStyle.typeMeta * card.u
                    font.weight: chip.set ? Font.DemiBold : Font.Normal
                }
                MaterialSymbol {
                    anchors { right: parent.right; rightMargin: 10 * card.u; verticalCenter: parent.verticalCenter }
                    text: chip.set ? "check" : "add"
                    iconSize: 15 * card.u
                    color: card.ink
                    opacity: chip.set ? 1 : 0.55
                }
                MouseArea {
                    id: hit
                    anchors.fill: parent
                    enabled: !chip.set
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: card.deckState.assign(chip.modelData, card.family)
                }
            }
        }
    }
}
