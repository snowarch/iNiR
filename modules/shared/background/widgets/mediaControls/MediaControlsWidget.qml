pragma ComponentBehavior: Bound
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.models
import qs.services
import qs
import qs.modules.common.functions
import qs.modules.shared.background.widgets
import qs.modules.shared.background.widgets.instrument
import qs.modules.shared.mediaControls.presets
import qs.modules.shared.mediaControls.components
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Services.Mpris

AbstractBackgroundWidget {
    id: root

    configEntryName: "mediaControls"
    designFaceKey: "widgetNowPlaying"

    readonly property bool instrument: !root.familyFaced && root._readConfigKey("style") === "instrument"
    readonly property real widgetWidth: root.footprintWidth

    readonly property string chosenPreset: Config.getNestedValue("background.widgets.mediaControls.playerPreset", "full")
    readonly property string selectedPreset: {
        const chosen = root.chosenPreset
        if (chosen === "disc")
            return "disc"
        const lyric = ["lyrics", "lyricsSplit", "expandingLyrics"].includes(chosen)
        if (root.sizeClass === "small")
            return lyric ? "lyrics" : chosen === "shape" ? "shape" : "albumart"
        if (root.sizeClass === "large")
            return chosen === "expandingLyrics" ? "lyricsSplit"
                : lyric || chosen === "albumart" || chosen === "shape" ? chosen : "albumart"
        return chosen === "albumart" ? "full" : chosen
    }
    property string renderedPreset: ""
    property bool presetLoaderActive: true
    property bool _presetLifecycleReady: false
    readonly property string effectiveRenderedPreset: root.renderedPreset !== "" ? root.renderedPreset : root.selectedPreset

    Component.onCompleted: {
        root.renderedPreset = root.selectedPreset;
        root._presetLifecycleReady = true;
    }

    onSelectedPresetChanged: {
        if (root._presetLifecycleReady)
            presetUnloadTimer.restart();
    }

    Timer {
        id: presetUnloadTimer
        interval: 1
        repeat: false
        onTriggered: {
            root.presetLoaderActive = false;
            presetLoadTimer.restart();
        }
    }

    Timer {
        id: presetLoadTimer
        interval: 64
        repeat: false
        onTriggered: {
            root.renderedPreset = root.selectedPreset;
            root.presetLoaderActive = true;
        }
    }

    readonly property bool nativeIrisPlayer: root.familyDesign && ["full", "compact", "minimal", "classic"].includes(root.effectiveRenderedPreset)

    readonly property real widgetHeight: root.footprintHeight

    // The plate a player draws: glass is a tint over the blurred wallpaper, so the words read against that mix.
    readonly property color mediaPlate: root.look.glassOver(root._regionBg)
    // A player draws its own plate; the resting mark sits bare on the wallpaper and reads against it.
    accentBackdrop: root.hasPlayer ? root.mediaPlate
        : root._hasBrightness ? root._regionBg
        : root.look.restBackdrop
    readonly property color mediaSurfaceInk: root.forceLightInk ? root._inkLight
        : root.forceDarkInk ? root._inkDark
        // a title is the scheme's own text (M3 onSurface): the role helper takes the first tone past 4.5, a pale grey
        : ColorUtils.ensureReadable(root.widgetSurfaceRole === "surface" ? Appearance.colors.colOnLayer0
            : root.widgetSemanticForeground(root.widgetSurfaceRole, root.mediaPlate, 4.5), root.mediaPlate, 4.5)
    // the artist and times are body text: a step toward the plate like M3 onSurfaceVariant (two thirds alpha gave 2.7)
    readonly property color mediaSurfaceInkMuted: root.forceLightInk || root.forceDarkInk
        ? ColorUtils.applyAlpha(root.mediaSurfaceInk, 0.72)
        // glass keeps a margin: the cover art under it, a fifth of the mix, is not in the estimate
        : ColorUtils.ensureReadable(ColorUtils.mix(root.mediaSurfaceInk, root.mediaPlate, 0.8), root.mediaPlate,
            root.look.glassPlates ? 6 : 4.5)
    readonly property QtObject _desktopInkOverride: QtObject {
        property color colOnLayer0: root.mediaSurfaceInk
        property color colSubtext: root.mediaSurfaceInkMuted
    }
    property real popupRounding: Appearance.rounding.screenRounding - Appearance.sizes.hyprlandGapsOut + 1
    resizeMinWidth: 160
    resizeMinHeight: 80
    needsColText: true

    readonly property string vizType: Config.getNestedValue("background.widgets.mediaControls.visualizerType", "wave")
    readonly property string vizPosition: Config.getNestedValue("background.widgets.mediaControls.visualizerPosition", "bottom")

    MediaArtworkResolver {
        id: organicArtworkResolver
        sourceUrl: root.vizType === "organic" && root.meaningfulPlayer
            ? MprisController.effectiveArtUrl(root.meaningfulPlayer) : ""
        title: MprisController.titleOf(root.meaningfulPlayer) ?? ""
        artist: MprisController.artistOf(root.meaningfulPlayer) ?? ""
        album: root.meaningfulPlayer?.trackAlbum ?? ""
    }

    ColorQuantizer {
        id: organicArtworkQuantizer
        source: root.vizType === "organic" ? organicArtworkResolver.displaySource : ""
        depth: 2
        rescaleSize: 24
    }

    readonly property var organicArtworkPalette: {
        const colors = organicArtworkQuantizer?.colors ?? []
        if (colors.length === 0)
            return [root.widgetAccentVisible, root.widgetAccent2Visible, root.widgetAccent3Visible]
        const primary = colors[0]
        const secondary = colors[Math.min(1, colors.length - 1)]
        const tertiary = colors[Math.min(2, colors.length - 1)]
        return [primary, secondary, tertiary]
    }

    // What plays is kept so the widget at rest shows the song that played last, in every face of it.
    PlayerBase {
        id: rememberBase
        player: root.meaningfulPlayer
        positionUpdatesActive: false
        readonly property string key: !rememberBase.effectiveIsPlaying ? ""
            : [rememberBase.effectiveTitle, rememberBase.effectiveArtist, rememberBase.displayedArtFilePath].join("\u0001")
        onKeyChanged: {
            if (rememberBase.key.length === 0 || rememberBase.effectiveTitle.length === 0) return
            const last = Persistent.states.lastPlayed
            const identity = String(root.meaningfulPlayer?.identity || String(root.meaningfulPlayer?.desktopEntry ?? "").split(".").pop() || "")
            last.title = rememberBase.effectiveTitle
            last.artist = rememberBase.effectiveArtist
            last.source = identity.length > 0 ? identity.charAt(0).toUpperCase() + identity.slice(1) : ""
            last.art = rememberBase.displayedArtFilePath
            last.entry = String(root.meaningfulPlayer?.desktopEntry ?? "")
            last.at = Date.now()
        }
        onEffectiveIsPlayingChanged: if (!rememberBase.effectiveIsPlaying
                && Persistent.states.lastPlayed.title === rememberBase.effectiveTitle) Persistent.states.lastPlayed.at = Date.now()
    }
    readonly property MprisPlayer meaningfulPlayer: MprisController.activePlayer
    readonly property var meaningfulPlayers: root.meaningfulPlayer
        ? [root.meaningfulPlayer] : []
    readonly property bool hasPlayer: root.meaningfulPlayers.length > 0
    familyOptions: [
        { key: "lyrics", label: Translation.tr("Synced lyrics"), icon: "lyrics", fallback: true },
        { key: "rest", label: Translation.tr("Rest when paused"), icon: "bedtime", fallback: false }
    ]

    // This instance only exists when its effective output-local enable state is
    // true. Rechecking the global base would incorrectly disable Cava for a
    // widget enabled only on this monitor.
    // Frozen (covered, paused for power) the field shows its last frame: nothing reads the audio then.
    readonly property bool visualizerActive: !root.familyFaced && !root.instrument && root.vizPosition !== "none"
        && root.visible && root.motionActive && MprisController.isPlaying

    CavaProcess {
        id: cavaProcess
        active: root.visualizerActive
    }

    property list<real> visualizerPoints: cavaProcess.points

    readonly property point widgetScreenPos: root.mapToItem(null, 0, 0)

    property real _playerWheel: 0
    Timer { id: playerWheelHold; interval: 360 }
    Timer { id: playerWheelReset; interval: 260; onTriggered: root._playerWheel = 0 }
    WheelHandler {
        enabled: !GlobalStates.widgetEditMode && MprisController.selectablePlayers.length > 1
        orientation: Qt.Horizontal
        blocking: false
        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
        onWheel: event => {
            if (Math.abs(event.angleDelta.x) <= Math.abs(event.angleDelta.y))
                return
            if (playerWheelHold.running) {
                playerWheelHold.restart()
                return
            }
            root._playerWheel += event.angleDelta.x
            playerWheelReset.restart()
            if (Math.abs(root._playerWheel) < 120)
                return
            const forward = root._playerWheel < 0
            root._playerWheel = 0
            playerWheelHold.restart()
            MprisController.stepPlayer(forward ? 1 : -1)
        }
    }

    readonly property Component presetComponent: {
        switch (root.effectiveRenderedPreset) {
            case "compact": return compactPlayerComponent
            case "minimal": return minimalPlayerComponent
            case "albumart": return albumArtPlayerComponent
            case "visualizer": return visualizerPlayerComponent
            case "classic": return classicPlayerComponent
            case "disc": return discPlayerComponent
            case "shape": return shapePlayerComponent
            case "lyrics": return lyricsPlayerComponent
            case "lyricsSplit": return lyricsSplitPlayerComponent
            case "expandingLyrics": return expandingLyricsPlayerComponent
            case "full":
            default: return fullPlayerComponent
        }
    }
    
    Component {
        id: familyPlayerComponent
        FamilyPart {
            property var player: null
            part: "mediaCard"
            props: ({ compact: ["compact", "minimal"].includes(root.effectiveRenderedPreset), active: root.visible && root.powerActive,
                showBackground: false, player: player })
        }
    }

    Component {
        id: instrumentPlayerComponent
        InstrumentPlayer { widget: root }
    }

    Component {
        id: fullPlayerComponent
        FullPlayer {}
    }
    
    Component {
        id: compactPlayerComponent
        CompactPlayer {}
    }
    
    Component {
        id: minimalPlayerComponent
        MinimalPlayer {}
    }
    
    Component {
        id: albumArtPlayerComponent
        AlbumArtPlayer {}
    }
    
    Component {
        id: visualizerPlayerComponent
        VisualizerPlayer {}
    }
    
    Component {
        id: classicPlayerComponent
        ClassicPlayer {}
    }

    Component {
        id: lyricsPlayerComponent
        LyricsPlayer {}
    }

    Component {
        id: lyricsSplitPlayerComponent
        LyricsSplitPlayer {}
    }

    Component {
        id: expandingLyricsPlayerComponent
        ExpandingLyricsPlayer {}
    }

    Component {
        id: discPlayerComponent
        DiscPlayer { sizeClass: root.sizeClass }
    }

    Component {
        id: shapePlayerComponent
        ShapePlayer { sizeClass: root.sizeClass }
    }

    Loader {
        anchors.fill: parent
        active: !root.familyFaced
        sourceComponent: Item {
            ColumnLayout {
                id: playerColumnLayout
                anchors.fill: parent
                visible: !root.familyFaced
                spacing: -Appearance.sizes.elevationMargin

                Repeater {
                    model: ScriptModel {
                        values: root.familyFaced ? [] : root.meaningfulPlayers
                    }
                    delegate: Item {
                        id: delegateRoot
                        required property MprisPlayer modelData
                        Layout.preferredWidth: root.widgetWidth
                        Layout.preferredHeight: root.widgetHeight

                        // The pointer brings the player home: its hover and press feedback draw where the input lands.
                        HoverHandler { id: playerHover }

                        StyledRectangularShadow {
                            z: -2
                            target: playerLive
                            radius: root.popupRounding
                            visible: !root.familyDesign && !root.instrument && (root.vizType !== "organic" || root.vizPosition === "none")
                        }

                        // A playing preset moves every frame (the wave, the bars, the disc, the organic edge): once the
                        // desktop is still around it, it draws in a surface of its own (LiveLayer), so the frames
                        // damage its box and not the whole output. The copy that is not drawing holds still.
                        LiveLayer {
                            id: playerLive
                            anchors.fill: parent
                            live: !root.instrument && !root.nativeIrisPlayer && root.presetLoaderActive
                                && root.motionActive && MprisController.isPlaying
                            stay: playerHover.hovered
                            pad: Math.ceil(playerLive.homeItem?.overflow ?? 0)
                            content: Component {
                                Item {
                                    id: drawn
                                    property bool drawing: false
                                    // What the player draws past its box: the organic edge, or the cards' shadow.
                                    readonly property real overflow: aura.visible ? aura.renderMargin : Appearance.sizes.elevationMargin

                                    MediaOrganicEdgeAura {
                                        id: aura
                                        anchors.fill: parent
                                        // Organic lives outside the card as a sibling field. The
                                        // player occludes its interior while the field remains visible
                                        // beyond the rounded perimeter.
                                        z: -1
                                        visible: !root.instrument && root.vizType === "organic" && root.vizPosition !== "none"
                                        visualizerPoints: drawn.drawing ? root.visualizerPoints : []
                                        audioActive: root.visualizerActive
                                        // Organic has its own idle motion. Keep the edge field alive
                                        // whenever a player exists; audio activity modulates it through
                                        // visualizerPoints instead of deciding whether it exists at all.
                                        active: root.hasPlayer && root.visible && root.powerActive
                                        animate: root.motionActive && drawn.drawing
                                        playerColor: root.widgetAccentVisible
                                        albumPalette: root.organicArtworkPalette
                                        accentPalette: [root.widgetAccentVisible,
                                            root.widgetAccent2Visible, root.widgetAccent3Visible]
                                        cardRadius: root.popupRounding
                                    }

                                    Loader {
                                        id: playerLoader
                                        z: 0
                                        anchors.fill: parent
                                        active: root.presetLoaderActive
                                        sourceComponent: root.instrument ? instrumentPlayerComponent
                                            : root.nativeIrisPlayer ? familyPlayerComponent : root.presetComponent

                                        onLoaded: {
                                            item.player = delegateRoot.modelData
                                            if (root.instrument)
                                                return
                                            if (!root.nativeIrisPlayer) {
                                                item.blendedColors = root._desktopInkOverride
                                                item.themeSourceColor = Qt.binding(() => root.widgetAccentVisible)
                                                item.visualizerPoints = Qt.binding(() => drawn.drawing ? root.visualizerPoints : [])
                                                item.radius = root.popupRounding
                                                item.screenX = Qt.binding(() => root.widgetScreenPos.x)
                                                item.screenY = Qt.binding(() => root.widgetScreenPos.y)
                                                item.motion = Qt.binding(() => root.motionActive && drawn.drawing)
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }

                Item {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    visible: !root.hasPlayer

                    RowLayout {
                        visible: root.instrument
                        anchors.fill: parent
                        anchors.margins: Math.round(8 * root.scaleFactor)
                        spacing: Math.round(10 * root.scaleFactor)
                        InstrumentBrackets {
                            Layout.preferredWidth: Math.round(34 * root.scaleFactor)
                            Layout.preferredHeight: Layout.preferredWidth
                            color: root.widgetAccentVisible
                            length: Math.round(9 * root.scaleFactor)
                            MaterialSymbol {
                                anchors.centerIn: parent
                                text: "music_note"
                                iconSize: Math.round(18 * root.scaleFactor)
                                color: root.widgetInkMuted
                            }
                        }
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 0
                            InstrumentLabel { Layout.fillWidth: true; text: Translation.tr("Transport / Idle"); color: root.widgetAccentVisible; scaleFactor: root.scaleFactor; strong: true }
                            StyledText { Layout.fillWidth: true; text: Translation.tr("Nothing playing"); color: root.widgetInk; elide: Text.ElideRight; font.family: root.widgetTitleFamily; font.pixelSize: Math.round(15 * root.scaleFactor); font.weight: Font.DemiBold }
                        }
                    }
                    FamilyPart {
                        anchors.centerIn: parent
                        when: root.familyDesign
                        part: "artwork"
                        width: Math.min(parent.width, parent.height) * 0.6
                        height: width
                    }
                    // At rest there is no player to draw the card: the rest wears the widget's own plate, so its words
                    // aren't left on the wallpaper and Background and Outline have something to change.
                    WidgetSurface {
                        widget: root
                        anchors.fill: parent
                        shown: !root.familyFaced
                        surfaceColor: root.widgetInk
                    }
                    MediaRest {
                        id: materialRest
                        anchors.fill: parent
                        visible: !root.instrument && materialRest.known
                        widget: root
                    }
                    WidgetBlank {
                        anchors.fill: parent
                        visible: !root.instrument && !materialRest.known
                        widget: root
                        icon: "music_note"
                        title: Translation.tr("Nothing playing")
                    }
                }
            }
        }
    }
}
