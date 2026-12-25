pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Widgets
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.shared.background.widgets.cards

// One wallpaper: see it, wear it, keep it, take its colours.
CardBody {
    id: card
    property string monitor: ""
    signal shuffle()

    readonly property var entry: slot?.entry ?? null
    readonly property real u: slot?.unit ?? 1
    readonly property bool large: slot?.large ?? false
    readonly property bool medium: slot?.medium ?? false
    readonly property bool small: slot?.small ?? false
    readonly property color ink: small || original ? FamilyStyle.onMedia : slot?.surface.ink ?? FamilyStyle.onMedia
    readonly property color fill: original ? FamilyStyle.onMediaFill : Qt.alpha(ink, 0.14)
    readonly property bool worn: entry !== null && Wallpapers.isCurrentWallpaperPath(entry.path, "main", monitor)
    readonly property bool kept: entry !== null && Wallpapers.isFavorite(entry.path)
    property string copied: ""
    Timer { id: forget; interval: 1400; onTriggered: card.copied = "" }

    // Six that differ: the colourful and the light speak for a picture before its many near-blacks do.
    readonly property var swatches: {
        const weight = c => c.hsvSaturation * c.hsvValue * 2 + c.hslLightness * 0.5
        const sorted = Array.from(quantizer.colors).sort((a, b) => weight(b) - weight(a))
        const picked = []
        for (const gap of [0.28, 0.14, 0.05])
            for (const c of sorted)
                if (picked.length < 6 && picked.every(p => Math.hypot(p.r - c.r, p.g - c.g, p.b - c.b) > gap)) picked.push(c)
        return picked.sort((a, b) => a.hslLightness - b.hslLightness)
    }

    function wear(): void { if (entry) Wallpapers.apply(entry.path, Appearance.m3colors.darkmode, monitor) }
    function keep(): void {
        if (entry) Wallpapers.toggleFavorite({ key: entry.path, web: false, provider: "library", path: entry.path, title: entry.name })
    }
    function copy(hex: string): void {
        Quickshell.execDetached(["wl-copy", "--", hex])
        copied = hex
        forget.restart()
    }

    // The picture's own colours, read only for the card in front.
    ColorQuantizer {
        id: quantizer
        source: card.slot?.front && !card.small ? card.entry?.picture ?? "" : ""
        depth: 5
        rescaleSize: 128
    }

    ClippingRectangle {
        x: card.small ? 0 : (card.large ? 12 : 10) * card.u
        y: x
        width: card.small ? card.width : (card.large ? 224 : 144) * card.u
        height: card.small ? card.height : (card.large ? 188 : 144) * card.u
        radius: card.small ? 0 : Math.max(0, card.radius - 10 * card.u)
        color: card.fill
        Image {
            anchors.fill: parent
            source: card.entry?.picture ?? ""
            sourceSize.width: 520
            asynchronous: true
            fillMode: Image.PreserveAspectCrop
        }
        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onDoubleClicked: card.wear() }
        Rectangle {
            visible: card.worn && !card.small
            x: 8 * card.u
            y: x
            width: worn.implicitWidth + 18 * card.u
            height: 22 * card.u
            radius: height / 2
            color: Qt.alpha(FamilyStyle.inkOnLight, 0.66)
            StyledText {
                id: worn
                anchors.centerIn: parent
                text: Translation.tr("On screen")
                color: FamilyStyle.onMedia
                font.pixelSize: FamilyStyle.typeFootnote * card.u
                font.weight: Font.DemiBold
            }
        }
        Rectangle {
            visible: card.small
            anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
            height: 68 * card.u
            gradient: Gradient {
                GradientStop { position: 0; color: "transparent" }
                GradientStop { position: 1; color: Qt.alpha(FamilyStyle.inkOnLight, 0.82) }
            }
        }
    }

    StyledText {
        visible: !card.small
        x: (card.large ? 16 : 164) * card.u
        y: (card.large ? 210 : 14) * card.u
        width: card.width - x - 14 * card.u
        text: card.copied.length ? Translation.tr("Copied %1").arg(card.copied) : card.entry?.name ?? ""
        textFormat: Text.PlainText
        elide: Text.ElideRight
        color: card.ink
        font.family: card.slot?.surface.typeface ?? FamilyStyle.fontMain
        font.pixelSize: (card.large ? FamilyStyle.typeLabel : FamilyStyle.typeMeta) * card.u
        font.weight: Font.DemiBold
    }

    Row {
        visible: !card.small
        x: (card.large ? 16 : 164) * card.u
        y: (card.large ? 244 : 50) * card.u
        spacing: (card.large ? 8 : 6) * card.u
        Repeater {
            model: card.swatches
            Rectangle {
                id: swatch
                required property color modelData
                width: (card.large ? 30 : 21) * card.u
                height: width
                radius: width * 0.36
                color: modelData
                border.width: 1
                border.color: Qt.alpha(card.ink, pick.containsMouse ? 0.7 : 0.18)
                Accessible.role: Accessible.Button
                Accessible.name: Translation.tr("Copy colour %1").arg(String(modelData))
                MouseArea {
                    id: pick
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: card.copy(String(swatch.modelData))
                }
            }
        }
    }

    Row {
        x: card.small ? (card.width - width) / 2 : (card.large ? 16 : 164) * card.u
        y: card.height - height - (card.large ? 16 : 10) * card.u
        spacing: 8 * card.u
        Rectangle {
            id: use
            width: (card.large ? 132 : card.medium ? 90 : 78) * card.u
            height: (card.large ? 34 : 30) * card.u
            radius: height / 2
            color: press.containsMouse ? Qt.alpha(card.ink, 0.26) : card.fill
            scale: press.pressed ? 0.96 : 1
            opacity: card.worn ? 0.55 : 1
            Accessible.role: Accessible.Button
            Accessible.name: label.text
            StyledText {
                id: label
                anchors.centerIn: parent
                text: card.worn ? Translation.tr("On screen") : Translation.tr("Use")
                color: card.ink
                font.pixelSize: FamilyStyle.typeMeta * card.u
                font.weight: Font.DemiBold
            }
            MouseArea { id: press; anchors.fill: parent; enabled: !card.worn; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: card.wear() }
        }
        CardKey {
            unit: card.u
            ink: card.ink
            size: card.large ? 34 : 30
            symbol: card.kept ? "bookmark" : "bookmark_add"
            active: card.kept
            onUsed: card.keep()
        }
        CardKey {
            visible: !card.small
            unit: card.u
            ink: card.ink
            size: card.large ? 34 : 30
            symbol: "shuffle"
            onUsed: card.shuffle()
        }
    }
}
