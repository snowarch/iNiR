pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Io
import Quickshell.Widgets
import qs.services
import qs.modules.common
import qs.modules.shared.background.widgets.cards
import qs.modules.shared.background.widgets.instrument
import qs.modules.common.widgets

Item {
    id: card
    required property DeckFrame surface
    readonly property bool overImage: small && art.length > 0
    readonly property color ink: overImage ? FamilyStyle.onMedia : surface.ink
    readonly property color secondary: overImage ? FamilyStyle.onMediaSecondary : surface.secondary
    readonly property color fill: surface.original ? FamilyStyle.onMediaFill : Qt.alpha(ink, 0.16)
    property var player: null
    property real unit: 1
    property bool front: false
    property bool live: true
    property bool showProgress: true
    property bool showGlow: true
    property bool showRail: true
    property string size: "large"
    property string backdrop: "cover"
    property real rounding: 26
    readonly property bool small: size === "small"
    readonly property bool medium: size === "medium"
    readonly property bool large: size === "large"
    signal picked()

    readonly property string art: MprisController.artUrlOf(player)
    // The card wears its song: the cover's own strongest colour, dark enough for the words, under a cover with no edge.
    readonly property bool worn: surface.original && art.length > 0 && backdrop === "cover"
    readonly property bool bleeds: worn && large
    readonly property color hue: {
        let best = null, lead = -1
        for (const c of palette.colors ?? []) {
            const vivid = c.hslSaturation * (1 - Math.abs(2 * c.hslLightness - 1)) + 0.05 * c.hslLightness
            if (vivid > lead) { best = c; lead = vivid }
        }
        return best ?? FamilyStyle.inkOnLight
    }
    readonly property real chroma: Math.min(0.62, hue.hslSaturation)
    property color ground: worn ? Qt.hsla(Math.max(0, hue.hslHue), chroma, 0.14, 1) : FamilyStyle.inkOnLight
    property color crown: worn ? Qt.hsla(Math.max(0, hue.hslHue), chroma, 0.3, 1) : FamilyStyle.inkOnLight
    Behavior on ground { ColorAnimation { duration: 700; easing.type: Easing.InOutQuad } }
    Behavior on crown { ColorAnimation { duration: 700; easing.type: Easing.InOutQuad } }
    ColorQuantizer {
        id: palette
        source: card.worn ? card.art : ""
        depth: 3
        rescaleSize: 48
    }
    width: Math.round((large ? 248 : medium ? 332 : 152) * unit)
    height: Math.round((large ? 348 : 160) * unit)

    readonly property real length: player ? MprisController.lengthOf(player) : 0
    readonly property real position: player ? MprisController.positionOf(player) : 0
    readonly property bool seekable: showProgress && length > 0 && !MprisController.isLive(player)
    function time(s: real): string {
        const t = Math.max(0, Math.floor(s))
        const h = Math.floor(t / 3600), m = Math.floor(t / 60) % 60, sec = String(t % 60).padStart(2, "0")
        return h ? h + ":" + String(m).padStart(2, "0") + ":" + sec : m + ":" + sec
    }
    Timer {
        interval: 1000
        repeat: true
        running: card.live && card.front && (card.player?.isPlaying ?? false)
        onTriggered: card.player.positionChanged()
    }
    // ── Which app is this? The process that owns the bus name is the truth; what the player says is the fallback. ──
    property string process: ""
    readonly property var entry: {
        if (!player) return null
        const apps = DesktopEntries.applications.values
        const exact = id => id ? apps.find(a => a.id.toLowerCase() === id.toLowerCase()) : null
        const bare = process.replace(/(-bin|-wrapped)$/, "")
        return exact(String(player.desktopEntry ?? "")) ?? exact(process) ?? exact(bare)
            ?? apps.find(a => String(a.command?.[0] ?? "").split("/").pop() === process)
            ?? AppSearch.lookupDesktopEntry(String(player.identity ?? ""))
    }
    readonly property string appName: AppSearch.cleanAppName(entry?.name) || String(player?.identity ?? "")
    readonly property string appIcon: player ? AppSearch.iconSource([String(entry?.icon ?? ""), bare(player.desktopEntry), bare(process)], "") : ""
    function bare(v: var): string { return String(v ?? "") }

    Process {
        running: card.player !== null
        command: ["busctl", "--user", "status", String(card.player?.dbusName ?? "")]
        stdout: StdioCollector {
            onStreamFinished: {
                const line = text.match(/^CommandLine=(\S+)/m)
                const comm = text.match(/^Comm=(.+)$/m)
                card.process = line ? line[1].split("/").pop() : comm ? comm[1] : ""
            }
        }
    }

    component Art: Image {
        source: card.art
        asynchronous: true
        retainWhileLoading: true
        fillMode: Image.PreserveAspectCrop
        sourceSize: Qt.size(640, 640)
    }

    // The original cover casts a stronger glow than the shared Material plate.
    Art {
        anchors.fill: parent
        anchors.margins: 16 * card.unit
        anchors.bottomMargin: -6 * card.unit
        opacity: card.front && card.showGlow && card.surface.coverEffects ? (card.surface.original ? 0.75 : 0.32) : 0
        visible: opacity > 0
        layer.enabled: true
        layer.effect: MultiEffect { blurEnabled: true; blur: 1; blurMax: 64; autoPaddingEnabled: true; saturation: 0.3 }
        Behavior on opacity { NumberAnimation { duration: 400 } }
    }

    CardEdge { card: parent; artwork: card.art; glyph: "music_note" }

    ClippingRectangle {
        id: body
        anchors.fill: parent
        radius: card.rounding * card.unit
        color: card.surface.original ? card.ground : "transparent"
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

        Rectangle {
            anchors.fill: parent
            visible: card.worn
            gradient: Gradient {
                GradientStop { position: card.bleeds ? 0.713 : 0; color: card.crown }
                GradientStop { position: 1; color: card.ground }
            }
        }
        Art {
            anchors.fill: parent
            visible: !card.worn && card.surface.coverEffects && card.backdrop === "cover" && !card.small
            opacity: card.surface.original ? 0.55 : 0.18
            layer.enabled: true
            layer.effect: MultiEffect { blurEnabled: true; blur: 1; blurMax: 64; brightness: -0.35 }
        }

        // Small: the cover is the card, shaded where the words sit.
        ClippingRectangle {
            id: cover
            x: card.small || card.bleeds ? 0 : (card.large ? 12 : 10) * card.unit
            y: x
            width: card.small || card.bleeds ? card.width : (card.large ? 224 : 140) * card.unit
            height: card.small ? card.height : width
            radius: card.small || card.bleeds ? 0 : Math.max(0, card.rounding - 10) * card.unit
            color: card.surface.original ? FamilyStyle.inkOnLight : card.surface.readout && !card.small ? "transparent" : card.fill
            MaterialSymbol {
                anchors.centerIn: parent
                anchors.verticalCenterOffset: card.small ? -36 * card.unit : 0
                visible: !card.art
                text: "music_note"
                iconSize: 56 * card.unit
                color: card.secondary
            }
            Art { anchors.fill: parent }
            Rectangle {
                anchors.fill: parent
                visible: card.bleeds || (card.small && (card.surface.original || card.overImage))
                gradient: Gradient {
                    GradientStop { position: card.bleeds ? 0.52 : 0.35; color: Qt.alpha(card.bleeds ? card.crown : card.ground, 0) }
                    GradientStop { position: 1; color: card.bleeds ? card.crown : card.ground }
                }
            }
        }

        // Centre the whole credit block in the space left by the cover and controls.
        Column {
            id: credits
            x: card.medium ? 160 * card.unit : (card.large ? 14 : 10) * card.unit
            width: card.medium ? card.width - x - (rail.active ? 48 : 12) * card.unit : card.width - 2 * x
            readonly property real topEdge: card.bleeds ? 234 * card.unit : card.large ? cover.y + cover.height : 0
            readonly property real bottomEdge: progress.visible ? progress.y : controls.y
            y: Math.round(card.small ? bottomEdge - height - 3 * card.unit : (topEdge + bottomEdge - height) / 2)
            spacing: card.small ? 0 : card.unit

            component Line: StyledText {
                width: credits.width
                horizontalAlignment: Text.AlignHCenter
                elide: Text.ElideRight
                textFormat: Text.PlainText
                color: card.ink
            }
            Line {
                text: MprisController.titleOf(card.player) || card.appName || Translation.tr("Nothing playing")
                font.family: card.surface.typeface
                font.pixelSize: (card.small || (card.medium && (card.surface.readout || card.surface.instrument))
                    ? FamilyStyle.typeLabel : FamilyStyle.typeTitle * 0.95) * card.unit
                font.weight: Font.Bold
            }
            Line {
                text: MprisController.artistOf(card.player)
                visible: text.length > 0
                color: card.secondary
                font.family: card.surface.typeface
                font.pixelSize: FamilyStyle.typeMeta * card.unit
            }
        }
    }

    MouseArea {
        anchors.fill: parent
        enabled: !card.front
        cursorShape: Qt.PointingHandCursor
        onClicked: card.picked()
    }

    // Progress: click to jump. A live stream has no end to show.
    Item {
        id: progress
        visible: (card.front || card.surface.original) && card.seekable && !card.small
        x: credits.x
        y: (card.large ? 286 : 78) * card.unit
        width: credits.width
        height: 24 * card.unit
        Loader {
            active: card.surface.instrument
            width: parent.width
            height: 8 * card.unit
            sourceComponent: InstrumentScale {
                ink: card.secondary
                accent: card.surface.accent
                fraction: card.length > 0 ? card.position / card.length : 0
                animated: card.live
            }
        }
        Rectangle {
            visible: !card.surface.instrument
            y: 3 * card.unit
            width: parent.width
            height: (seek.containsMouse ? 6 : 3) * card.unit
            radius: height / 2
            color: card.fill
            Rectangle {
                width: parent.width * Math.min(1, card.length > 0 ? card.position / card.length : 0)
                height: parent.height
                radius: height / 2
                color: card.ink
            }
        }
        MouseArea {
            id: seek
            width: parent.width
            height: 12 * card.unit
            hoverEnabled: true
            enabled: card.front && (card.player?.canSeek ?? false)
            cursorShape: Qt.PointingHandCursor
            onClicked: mouse => MprisController.seek(card.player, mouse.x / width * card.length)
        }
        StyledText {
            y: 10 * card.unit
            text: card.time(card.position)
            color: card.secondary
            font.family: card.surface.typeface
            font.pixelSize: FamilyStyle.typeFootnote * card.unit * 0.9
        }
        StyledText {
            y: 10 * card.unit
            anchors.right: parent.right
            text: card.time(card.length)
            color: card.secondary
            font.family: card.surface.typeface
            font.pixelSize: FamilyStyle.typeFootnote * card.unit * 0.9
        }
    }

    // The app's mark brings its window forward, where the player allows it.
    IconImage {
        id: logo
        visible: (card.front || card.surface.original) && !card.small
        x: (card.large ? 14 : 160) * card.unit
        y: controls.y + (controls.height - height) / 2
        implicitSize: 20 * card.unit
        source: card.appIcon
        MouseArea {
            anchors { fill: parent; margins: -6 }
            enabled: card.front && (card.player?.canRaise ?? false)
            cursorShape: Qt.PointingHandCursor
            onClicked: card.player.raise()
        }
    }

    Row {
        id: controls
        visible: card.front && card.player !== null
        x: card.medium ? credits.x + (credits.width + 24 * card.unit - width) / 2 : (card.width - width) / 2
        y: card.height - height - (card.small ? 4 : card.large ? 4 : 8) * card.unit
        spacing: 2 * card.unit
        CardKey { ink: card.ink; unit: card.unit; size: 28; anchors.verticalCenter: parent.verticalCenter; symbol: "skip_previous"; enabled: card.player?.canGoPrevious ?? false; onUsed: card.player.previous() }
        CardKey {
            ink: card.ink
            unit: card.unit
            size: card.small ? 32 : 36
            active: true
            symbol: card.player?.isPlaying ? "pause" : "play_arrow"
            enabled: card.player?.canTogglePlaying ?? false
            onUsed: card.player.togglePlaying()
        }
        CardKey { ink: card.ink; unit: card.unit; size: 28; anchors.verticalCenter: parent.verticalCenter; symbol: "skip_next"; enabled: card.player?.canGoNext ?? false; onUsed: card.player.next() }
    }

    Loader {
        id: rail
        active: card.front && card.showRail && card.player !== null
        x: card.width - width - (card.large ? 18 : card.medium ? 8 : 6) * card.unit
        y: (card.large ? 18 : card.medium ? 8 : 6) * card.unit
        sourceComponent: AudioRail {
            player: card.player
            unit: card.unit
            compact: card.small
            names: [card.process.replace(/(-bin|-wrapped)$/, ""), card.entry?.name, card.player?.identity]
            height: (card.large ? 212 : card.medium ? 144 : 76) * card.unit
        }
    }
}
