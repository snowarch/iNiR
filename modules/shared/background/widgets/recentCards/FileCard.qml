pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Widgets
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.shared.background.widgets.cards

Item {
    id: card
    required property DeckFrame surface
    readonly property bool overImage: small && picture.length > 0
    // With no picture of its own a file lies on the family's paper, its mark in the accent; a picture darkens the card to be seen.
    readonly property bool paper: surface.original && picture.length === 0
    readonly property color ink: overImage ? FamilyStyle.onMedia : paper ? FamilyStyle.text : surface.ink
    readonly property color secondary: overImage ? FamilyStyle.onMediaSecondary : paper ? FamilyStyle.textSecondary : surface.secondary
    readonly property color fill: paper ? Qt.alpha(FamilyStyle.accent, 0.16) : surface.original ? FamilyStyle.onMediaFill : Qt.alpha(ink, 0.16)
    readonly property color toolInk: paper ? FamilyStyle.text : FamilyStyle.onMedia
    property var file: null
    property real unit: 1
    property string size: "large"
    property real rounding: 26
    property real now: 0
    property bool front: false
    signal picked()
    readonly property bool small: size === "small"
    readonly property bool medium: size === "medium"
    readonly property bool large: size === "large"
    readonly property string source: file ? "file://" + file.path.split("/").map(encodeURIComponent).join("/") : ""
    readonly property string picture: file?.image ? source : ""
    readonly property string symbol: !file ? "inbox" : ["zip", "tar", "gz", "xz", "7z", "rar", "zst"].includes(file.suffix) ? "folder_zip"
        : ["mp4", "mkv", "webm", "mov"].includes(file.suffix) ? "movie" : ["mp3", "flac", "ogg", "wav", "m4a"].includes(file.suffix) ? "music_note"
        : file.suffix === "pdf" ? "picture_as_pdf" : file.image ? "image" : "description"

    width: Math.round((large ? 248 : medium ? 332 : 160) * unit)
    height: Math.round((large ? 348 : 164) * unit)

    function age(): string {
        const s = Math.max(0, (now - (file?.time ?? now)) / 1000)
        return s < 60 ? Translation.tr("Just now") : s < 3600 ? Translation.tr("%1 min ago").arg(Math.floor(s / 60))
            : s < 86400 ? Translation.tr("%1 h ago").arg(Math.floor(s / 3600)) : Translation.tr("%1 d ago").arg(Math.floor(s / 86400))
    }
    function weight(): string {
        const b = file?.size ?? 0
        return b < 1024 ? b + " B" : b < 1048576 ? Math.round(b / 1024) + " KB" : b < 1073741824 ? (b / 1048576).toFixed(1) + " MB" : (b / 1073741824).toFixed(1) + " GB"
    }

    // Images go to the clipboard as pictures, anything else as a file to paste.
    property string done: ""
    Timer { id: forget; interval: 1200; onTriggered: card.done = "" }
    function flash(what: string): void { done = what; forget.restart() }
    function copy(): void {
        if (file.image) {
            const mime = file.suffix === "svg" ? "image/svg+xml" : "image/" + (file.suffix === "jpg" ? "jpeg" : file.suffix)
            Quickshell.execDetached(["sh", "-c", "wl-copy --type \"$1\" < \"$2\"", "sh", mime, file.path])
        } else Quickshell.execDetached(["wl-copy", "--type", "text/uri-list", source])
        flash("copy")
    }

    component Picture: Image {
        source: card.picture
        asynchronous: true
        fillMode: Image.PreserveAspectCrop
        sourceSize.width: 640
    }
    component Action: Rectangle {
        id: action
        property string symbol
        property bool done: false
        signal used()
        width: (card.small ? 26 : 30) * card.unit
        height: width
        radius: width / 2
        color: area.containsMouse ? (card.paper ? Qt.alpha(FamilyStyle.text, 0.1) : FamilyStyle.onMediaFill) : "transparent"
        scale: area.pressed ? 0.9 : 1
        MaterialSymbol {
            anchors.centerIn: parent
            text: action.done ? "check" : action.symbol
            iconSize: action.width * 0.58
            color: card.toolInk
        }
        MouseArea { id: area; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: action.used() }
    }

    CardEdge { card: parent; artwork: card.picture; glyph: card.symbol }

    ClippingRectangle {
        anchors.fill: parent
        radius: card.rounding * card.unit
        color: card.paper ? FamilyStyle.surface : card.surface.original ? FamilyStyle.inkOnLight : "transparent"
        visible: card.front || card.surface.original
        layer.enabled: card.surface.original
        layer.smooth: true
        layer.effect: MultiEffect {
            shadowEnabled: true
            shadowColor: FamilyStyle.shadow
            shadowBlur: 1
            shadowVerticalOffset: 8 * card.unit
            autoPaddingEnabled: true
        }

        Picture {
            anchors.fill: parent
            visible: card.surface.coverEffects && !card.small
            opacity: card.surface.original ? 0.55 : 0.18
            layer.enabled: true
            layer.effect: MultiEffect { blurEnabled: true; blur: 1; blurMax: 64; brightness: -0.35 }
        }
        ClippingRectangle {
            id: preview
            x: card.small ? 0 : (card.large ? 12 : 10) * card.unit
            y: x
            width: card.small ? card.width : (card.large ? 224 : 144) * card.unit
            height: card.small ? card.height : (card.large ? 244 : 144) * card.unit
            radius: card.small ? 0 : Math.max(0, card.rounding - 10) * card.unit
            color: card.surface.readout && !card.small ? "transparent" : card.fill
            MaterialSymbol {
                anchors.centerIn: parent
                anchors.verticalCenterOffset: card.small ? -24 * card.unit : 0
                visible: !card.picture
                text: card.symbol
                fill: 1
                iconSize: 64 * card.unit
                color: card.paper ? FamilyStyle.accent : card.secondary
            }
            Picture { anchors.fill: parent }
            Rectangle {
                anchors.fill: parent
                visible: card.small && !card.paper && (card.surface.original || card.overImage)
                gradient: Gradient {
                    GradientStop { position: 0.4; color: "transparent" }
                    GradientStop { position: 1; color: FamilyStyle.inkOnLight }
                }
            }
        }
        StyledText {
            x: card.medium ? 164 * card.unit : (card.large ? 16 : 12) * card.unit
            y: (card.large ? 266 : card.medium ? 22 : 108) * card.unit
            width: card.width - x - 12 * card.unit
            text: card.file?.name ?? Translation.tr("Nothing here yet")
            textFormat: Text.PlainText
            elide: Text.ElideMiddle
            color: card.ink
            font.family: card.surface.typeface
            font.pixelSize: FamilyStyle.typeLabel * card.unit
            font.weight: Font.Bold
        }
        StyledText {
            visible: card.file !== null && !card.small
            x: (card.large ? 16 : 164) * card.unit
            y: (card.large ? 286 : 46) * card.unit
            width: card.width - x - 12 * card.unit
            elide: Text.ElideRight
            text: card.age() + " · " + card.weight()
            color: card.secondary
            font.family: card.surface.typeface
            font.pixelSize: FamilyStyle.typeFootnote * card.unit
        }
    }

    // The preview opens the file.
    MouseArea {
        anchors.fill: parent
        enabled: card.file !== null
        cursorShape: Qt.PointingHandCursor
        onClicked: card.front ? Quickshell.execDetached(["xdg-open", card.file.path]) : card.picked()
    }

    // Upright on the picture for the big card, in a line where there is no height for it.
    Rectangle {
        visible: card.front && card.file !== null
        x: card.large ? card.width - width - 18 * card.unit : card.medium ? 160 * card.unit : (card.width - width) / 2
        y: card.large ? 18 * card.unit : card.height - height - (card.medium ? 14 : 6) * card.unit
        width: strip.implicitWidth + 4 * card.unit
        height: strip.implicitHeight + 4 * card.unit
        radius: Math.min(width, height) / 2
        color: card.paper ? Qt.alpha(FamilyStyle.text, 0.06) : Qt.alpha(FamilyStyle.inkOnLight, 0.62)
        Grid {
            id: strip
            anchors.centerIn: parent
            columns: card.large ? 1 : 4
            spacing: 2 * card.unit
            Action { symbol: "content_copy"; done: card.done === "copy"; onUsed: card.copy() }
            Action { symbol: "open_in_new"; onUsed: Quickshell.execDetached(["xdg-open", card.file.path]) }
            Action { symbol: "folder_open"; onUsed: Quickshell.execDetached(["xdg-open", card.file.path.slice(0, card.file.path.lastIndexOf("/"))]) }
            Action { symbol: "link"; done: card.done === "path"; onUsed: { Quickshell.execDetached(["wl-copy", "--", card.file.path]); card.flash("path") } }
        }
    }
}
