pragma ComponentBehavior: Bound

import qs.modules.common
import qs.modules.common.functions
import qs.services
import QtQuick
import QtMultimedia
import "../functions/WallpaperTransitions.js" as TransitionPolicy

/**
 * Two-slot video player that crossfades between sources.
 *
 * A single player bound straight to a path tears down its pipeline on every
 * change, so the surface goes black while the new file loads and then pops in.
 * This keeps the outgoing video playing until the incoming one has actually
 * decoded a frame, then fades between them.
 *
 * Uses explicit MediaPlayer + VideoOutput pairs rather than the Video
 * convenience type, which does not expose the status change signals this needs.
 */
Item {
    id: root

    property string source: ""
    // Left for a picture, its last frame stays on top this long, for the picture to arrive underneath, then fades.
    property int linger: 0
    property bool previewBlend: false
    property bool fastPreview: false
    property bool releaseOnCover: false
    property bool coverReady: false
    property string _previewMedia: ""
    onCoverReadyChanged: if (root.releaseOnCover && root.coverReady && !root.source && lingering.running) {
        lingering.stop()
        released.restart()
    }
    property string _last: ""
    property string _left: ""
    readonly property string media: root.source || root._left
    // Whether it has something to show: a holder fades it in and out on this.
    readonly property bool presents: root.source ? root.covers : lingering.running
    // Decoded no taller than this in device pixels; -1 follows the item's own height, 0 plays the file as it is.
    property int decodeHeight: -1
    readonly property int _decodeHeight: root.decodeHeight >= 0 ? root.decodeHeight
        : Math.ceil(root.height * (root.Window.window?.devicePixelRatio ?? 1))
    // Decoded no faster than this; 0 keeps the copy's own rate.
    property int decodeFps: 0
    property bool glyphPlayback: false
    // Only the desktop publishes; secondary surfaces opt into the same
    // output's timeline. Previews and independent videos keep their players.
    property string publishOutput: ""
    property string mirrorOutput: ""
    readonly property bool relayAvailable: SystemInfo.runtimeHas(["video-frame-relay"])
    // The first VideoOutput or MediaPlayer starts the FFmpeg backend, which opens every hardware decoder on the
    // GUI thread: a holder that never gets a video must not create them.
    property bool _decodersWanted: false
    onMediaChanged: if (root.media) root._decodersWanted = true
    readonly property var playerA: decoders.item?.playerA ?? null
    readonly property var playerB: decoders.item?.playerB ?? null
    readonly property var outputA: decoders.item?.outputA ?? null
    readonly property var outputB: decoders.item?.outputB ?? null
    readonly property var frameSinkA: root.outputA?.videoSink ?? null
    readonly property var frameSinkB: root.outputB?.videoSink ?? null
    readonly property real frameOpacityA: root.outputA?.opacity ?? 0
    readonly property real frameOpacityB: root.outputB?.opacity ?? 0
    property string transitionType: Config.options?.background?.transition?.type ?? "crossfade"
    property string frameShader: ""
    readonly property real frameShaderProgress: root._blend
    readonly property bool shaderCompositing: !root.mirrored && root.frameShader !== "" && root._slotAHasFrame && root._slotBHasFrame
    function slotOpacity(slot: int): real {
        if (!(slot === 0 ? root._slotAHasFrame : root._slotBHasFrame)) return 0
        if (root.shaderCompositing) return 1
        if (slot === root.activeSlot) return root._blend
        return cleanupTimer.running && root._blend < 1 ? 1 : 0
    }
    readonly property bool canPublish: root.relayAvailable && root.publishOutput.length > 0
        && !root.mirrorOutput && root.visible && root.hasFrame && root.source.length > 0
    property string _publishedOutput: ""
    function syncPublisher(): void {
        if (_publishedOutput && (!canPublish || _publishedOutput !== publishOutput)) {
            Wallpapers.clearVideoSource(_publishedOutput, root)
            _publishedOutput = ""
        }
        if (canPublish && _publishedOutput !== publishOutput) {
            _publishedOutput = publishOutput
            Wallpapers.publishVideoSource(_publishedOutput, root)
        }
    }
    onCanPublishChanged: publishTimer.restart()
    onPublishOutputChanged: publishTimer.restart()
    Component.onDestruction: {
        if (_publishedOutput) Wallpapers.clearVideoSource(_publishedOutput, root)
        Wallpapers.setVideoPlaybackDemand(root, null)
    }
    Timer { id: publishTimer; interval: 0; onTriggered: root.syncPublisher() }

    readonly property Item mirrorProvider: {
        if (!root.relayAvailable || !root.mirrorOutput || !root.source) return null
        const candidate = Wallpapers.videoSources[root.mirrorOutput]
        if (!candidate || candidate === root || !candidate.canPublish || candidate.source !== root.source
            || candidate.glyphPlayback !== root.glyphPlayback) return null
        if (root.shouldPlay && !candidate.shouldPlay) return null
        if (!root.shouldPlay && !candidate.currentFrame) return null
        // A reduced derivative must not replace a larger or faster source.
        if (candidate._decodeHeight > 0 && (root._decodeHeight <= 0 || candidate._decodeHeight < root._decodeHeight)) return null
        if (candidate.decodeFps > 0 && (root.decodeFps <= 0 || candidate.decodeFps < root.decodeFps)) return null
        return candidate
    }
    readonly property bool mirrored: mirrorLoader.item?.ready ?? false
    property bool _mirrorTimedOut: false
    readonly property bool mirrorPending: root.mirrorProvider !== null && mirrorLoader.status !== Loader.Error && !root._mirrorTimedOut
    onMirrorProviderChanged: root._mirrorTimedOut = false
    Timer {
        interval: 650
        running: root.mirrorPending && !root.mirrored
        onTriggered: root._mirrorTimedOut = true
    }
    onMirroredChanged: {
        if (root.mirrored) root._mirrorTimedOut = false
        applySource.restart()
        root.presentationChanged()
    }
    // On, `frameShown()` comes with every frame the shown slot gets, for a reader that keeps pace with the video.
    property bool reportFrames: false
    signal frameShown()
    // A poster, first frame or final opacity change is a presentation event
    // even when playback is paused or the next derivative is not ready.
    signal presentationChanged()
    readonly property bool visualTransition: (root.opacity > 0 && root.opacity < 1) || cleanupTimer.running
        || (root.mirrored && root.shouldPlay && root.mirrorProvider?.visualTransition === true)
    onVisualTransitionChanged: root.presentationChanged()
    onHasFrameChanged: root.presentationChanged()
    onPresentsChanged: root.presentationChanged()
    onActiveSlotChanged: root.presentationChanged()
    readonly property bool currentFrame: root.mirrored ? (root.mirrorProvider?.currentFrame ?? false)
        : root.hasFrame && root._activePlayer().mediaPath === root.media
    readonly property bool waitingForGlyphCopy: root.glyphPlayback && root.source.length > 0 && !root._wanted
    readonly property bool replaceWithPoster: root.waitingForGlyphCopy && !root.currentFrame && poster.status === Image.Ready
    onReplaceWithPosterChanged: if (root.replaceWithPoster) applySource.restart()
    // An auto-sized player waits for its size instead of opening the full file first.
    readonly property bool _requestCopy: !root.mirrored && !root.mirrorPending && !!root.media
        && !(root.fastPreview && root._previewMedia === root.media) && !(root.decodeHeight < 0 && root.height <= 0)
        && !(root.glyphPlayback && (root._decodeHeight <= 0 || root.decodeFps <= 0))
    readonly property var _copyJob: root._requestCopy
        ? Wallpapers.videoPlaybackRequest(root.media, root._decodeHeight, root.decodeFps, root.glyphPlayback) : null
    readonly property string optimizedSource: root._requestCopy
        ? Wallpapers.videoPlaybackPath(root.media, root._decodeHeight, root.decodeFps, root.glyphPlayback) : ""
    // Settle dimensions, source and relay availability before claiming work.
    // The lookup is pure; a destroyed or superseded player cannot leave a
    // deferred request for another conversion behind.
    on_CopyJobChanged: copyRequest.restart()
    Timer {
        id: copyRequest
        interval: 0
        onTriggered: Wallpapers.setVideoPlaybackDemand(root, root._copyJob)
    }
    readonly property string playbackSource: root._previewMedia === root.media && root.media.length > 0
        ? (root.optimizedSource || root.media) : root.optimizedSource
    property int fillMode: VideoOutput.PreserveAspectCrop
    property bool shouldPlay: true
    property bool enableTransitions: true
    property int transitionBaseDuration: Wallpapers.configuredTransitionDuration

    readonly property int effectiveDuration: (root.enableTransitions && (!root.glyphPlayback || root.previewBlend) && Appearance.animationsEnabled && root.transitionType !== "none")
        ? Appearance.calcEffectiveDuration(TransitionPolicy.duration(root.frameShader || root.transitionType, root.transitionBaseDuration)) : 0

    // A loop never cuts: a little before the end the same file starts again in the other slot and the two blend.
    // Off, or for a clip too short to blend, the player loops by itself.
    property bool seamlessLoop: true
    readonly property int loopBlend: Appearance.animationsEnabled ? 1100 : 0
    property bool _relapping: false
    property int _swapDuration: 0
    readonly property int _fade: cleanupTimer.running ? root._swapDuration : root._relapping ? root.loopBlend : root.effectiveDuration
    // While frames are reported and it plays, the blend steps with the shown slot's frames: an opacity animation ran
    // at the display's rate (75 frames a second for every loop's blend) under glyphs that read it fifteen times a second.
    readonly property bool _paced: root.glyphPlayback && root.reportFrames && root.shouldPlay && Appearance.animationsEnabled
    property real _blend: 1
    property double _swapAt: 0

    // The file to play and which take of it: a video replaced under the same name opens again.
    readonly property string _wanted: {
        const revision = Wallpapers.fileRevisions[FileUtils.trimFileProtocol(root.media)] ?? 0
        return !root.playbackSource || revision === 0 ? root.playbackSource : root.playbackSource + "\n" + revision
    }
    property int activeSlot: 0
    property string _loadingSource: ""
    // The file itself would not play: its still shows instead.
    property string _unplayable: ""
    property bool _loopCut: false
    property bool _slotAHasFrame: false
    property bool _slotBHasFrame: false
    readonly property bool hasFrame: root.mirrored || (root.activeSlot === 0
        ? root._slotAHasFrame : root._slotBHasFrame)
    readonly property bool covers: root.hasFrame || poster.status === Image.Ready
    readonly property bool posterReady: poster.status === Image.Ready
    readonly property bool mediaFailed: root.media.length > 0 && root._unplayable === root.media

    function _activePlayer(): var { return root.activeSlot === 0 ? root.playerA : root.playerB }
    function _inactivePlayer(): var { return root.activeSlot === 0 ? root.playerB : root.playerA }

    // Deferred: on creation the decode height settles a moment after the source (0, "play the file", then the
    // real height), and applying each step opened the full video only to cancel it ("Immediate exit requested",
    // "moov atom not found" on every start). One turn later it runs once with the settled value. A timer dies with
    // the player; a Qt.callLater outlived it when a short-lived view (the session screen) closed and threw a TypeError.
    on_WantedChanged: {
        root._unplayable = ""
        applySource.restart()
    }
    onSourceChanged: {
        root._loopCut = false
        if (root.source) {
            root._previewMedia = root.fastPreview ? root.source : ""
            lingering.stop()
            released.stop()
            root._left = ""
            root._last = root.source
        } else if (root.linger > 0 && root.hasFrame && !(root.releaseOnCover && root.coverReady)) {
            root._left = root._last
            lingering.restart()
        }
        applySource.restart()
    }
    Component.onCompleted: {
        if (root.media) root._decodersWanted = true
        applySource.restart(); publishTimer.restart(); copyRequest.restart()
    }
    onShouldPlayChanged: root._syncPlayback()

    Timer {
        id: lingering
        interval: root.releaseOnCover ? Math.max(root.linger, 1800) : root.linger
        onTriggered: released.restart()
    }
    Timer {
        id: released
        interval: Appearance.animation.elementMoveFast.duration + 60
        onTriggered: root._left = ""
    }

    Timer {
        id: applySource
        interval: 0
        onTriggered: root._applySource()
    }

    // An in-flight load must be abandoned whenever the requested source changes,
    // or it will finish later and swap the surface to a wallpaper nobody asked
    // for. Applying a previewed video hit exactly that: clearing the preview
    // briefly restored the old path, which started loading, and the apply then
    // matched the active slot and returned without cancelling it.
    function _cancelPendingLoad(): void {
        if (!root._loadingSource) return
        const pending = root._inactivePlayer()
        if (pending.entry === root._loadingSource)
            pending.entry = ""
        root._loadingSource = ""
    }

    function _applySource(): void {
        if (!root.playerA) return
        const next = root._wanted
        root._relapping = false
        if (root.mirrored) {
            root.frameShader = ""
            root._cancelPendingLoad()
            blendAnimation.stop()
            cleanupTimer.stop()
            stall.stop()
            root._blend = 1
            root.playerA.entry = ""
            root.playerB.entry = ""
            return
        }
        if (!root.media || root._unplayable === root.media) {
            blendAnimation.stop()
            cleanupTimer.stop()
            root._blend = 1
            root.frameShader = ""
            root._cancelPendingLoad()
            root.playerA.entry = ""
            root.playerB.entry = ""
            return
        }

        // The file to play is still being looked up: what shows keeps showing.
        if (!next) {
            root._cancelPendingLoad()
            // A cold Glyph derivative can take seconds. Once the requested
            // poster is ready, do not keep an unrelated decoder covering it.
            if (root.replaceWithPoster) {
                blendAnimation.stop()
                cleanupTimer.stop()
                root._blend = 1
                root.playerA.entry = ""
                root.playerB.entry = ""
            }
            return
        }

        const active = root._activePlayer()

        // Already showing it: drop any pending load rather than letting it land.
        if (next === active.entry) {
            root._cancelPendingLoad()
            root._syncPlayback()
            return
        }

        // No transition wanted, or nothing to fade from: use the visible slot
        // directly and never hold a second decoder.
        if (!active.entry || !root.hasFrame) {
            root._cancelPendingLoad()
            active.show(next)
            root._syncPlayback()
            return
        }

        // Load into the hidden slot; the swap waits for a decoded frame so the
        // fade never reveals a black or half-buffered surface.
        root._cancelPendingLoad()
        root._loadingSource = next
        const incoming = root._inactivePlayer()
        const incomingSlot = 1 - root.activeSlot
        // A quick reversal can request the outgoing slot while it still
        // owns a decoded frame. No new first-frame signal will arrive.
        if (incoming.entry === next && (incomingSlot === 0 ? root._slotAHasFrame : root._slotBHasFrame)) {
            root._slotReady(incomingSlot, next)
        } else {
            root.frameShader = ""
            incoming.show(next)
        }
        root._syncPlayback()
    }

    // A slot's file would not open or gave no frame. A smaller copy falls back to the file itself; a loop's second
    // take leaves the first one playing; the file itself leaves its still.
    function _slotFailed(player: var): void {
        const failed = player.entry
        if (!failed) return
        if (root._relapping && player !== root._activePlayer()) {
            root._loopCut = true
            root._relapping = false
            root._cancelPendingLoad()
            return
        }
        player.entry = ""
        if (root._loadingSource === failed) root._loadingSource = ""
        if (failed !== root._wanted) return
        const path = FileUtils.trimFileProtocol(root.media)
        if (failed.split("\n")[0] !== path)
            Wallpapers.videoPlaybackFailed(path, root._decodeHeight, root.decodeFps, root.glyphPlayback)
        else
            root._unplayable = root.media
        applySource.restart()
    }

    Timer {
        id: stall
        interval: 8000
        onTriggered: {
            const waiting = root._loadingSource ? root._inactivePlayer() : root._activePlayer()
            if (!(waiting === root.playerA ? root._slotAHasFrame : root._slotBHasFrame)) root._slotFailed(waiting)
        }
    }

    // Deferred: a player is not given another file from inside its own error.
    property var _failing: null
    Timer {
        id: failed
        property string entry: ""
        interval: 0
        onTriggered: if (root._failing?.entry === entry) root._slotFailed(root._failing)
    }
    function _playerError(player: var): void {
        root._failing = player
        failed.entry = player.entry
        failed.restart()
    }

    // The end is near: the same file opens in the hidden slot, and the usual swap blends into it.
    function _relap(): void {
        const active = root._activePlayer()
        if (root._loadingSource || !active.entry) return
        root._relapping = true
        root._loadingSource = active.entry
        root._inactivePlayer().show(root._loadingSource)
        root._syncPlayback()
    }

    // Two looks a second at where the film is, only while it plays; the lead covers opening the file.
    Timer {
        interval: 500
        repeat: true
        running: !root.mirrored && root.seamlessLoop && !root._loopCut && root.shouldPlay && root.loopBlend > 0 && root.hasFrame && root.visible
        onTriggered: {
            const active = root._activePlayer()
            if (active.duration < 6000 || root._loadingSource || cleanupTimer.running) return
            if (active.duration - active.position <= root.loopBlend + 900) root._relap()
        }
    }

    // Called by a slot once it can actually show a frame.
    function _slotReady(slotIndex: int, entry: string): void {
        if (!root._loadingSource || entry !== root._loadingSource || entry !== root._wanted)
            return
        if (slotIndex === root.activeSlot)
            return
        root.frameShader = ""
        // A same-video derivative or seamless loop stays a normal blend.
        if (!root._relapping && root.effectiveDuration > 0 && root._activePlayer().mediaPath !== root._inactivePlayer().mediaPath) {
            root.frameShader = root.glyphPlayback ? "" : TransitionPolicy.resolve(root.transitionType)
        }
        blendAnimation.stop()
        cleanupTimer.stop()
        root._swapDuration = root._relapping ? root.loopBlend : root.effectiveDuration
        root._loadingSource = ""
        root._swapAt = Date.now()
        root._blend = root._swapDuration > 0 ? 0 : 1
        root.activeSlot = slotIndex
        if (root._swapDuration <= 0) {
            cleanupTimer.stop()
            root._inactivePlayer().entry = ""
            root.frameShader = ""
        } else {
            cleanupTimer.restart()
            if (!root._paced) blendAnimation.restart()
        }
        root._syncPlayback()
    }

    function _handleFrame(slotIndex: int, player: var): void {
        if (!root.hasFrame) posterHold.restart()
        if (slotIndex === 0)
            root._slotAHasFrame = true
        else
            root._slotBHasFrame = true

        root._slotReady(slotIndex, player.entry)

        // A paused wallpaper still needs one decoded frame. Prime the pipeline,
        // then stop on that first frame instead of leaving a black surface.
        if (!root.shouldPlay) {
            player.pause()
            if (player.seekable && player.position !== 0)
                player.position = 0
        }
    }

    function _syncPlayback(): void {
        // The outgoing slot keeps playing through the fade. When playback is
        // suspended, a slot without a frame is briefly played only to prime it.
        for (const player of [root.playerA, root.playerB]) {
            if (!player?.entry) continue
            const hasFrame = player === root.playerA
                ? root._slotAHasFrame : root._slotBHasFrame
            // Pause in place: a covered wallpaper resumes where it was, not from the start.
            if (root.shouldPlay || !hasFrame)
                player.play()
            else
                player.pause()
        }
    }

    // Animation progress is independent of the media's FPS (e.g. 24/30 FPS
    // footage on a 75/144 Hz display). A single clock also keeps the two
    // opacities and the replica on precisely the same phase.
    NumberAnimation {
        id: blendAnimation
        target: root
        property: "_blend"
        from: 0
        to: 1
        duration: root._swapDuration
        easing.type: TransitionPolicy.isStudio(root.frameShader) ? Easing.Linear : Easing.BezierSpline
        easing.bezierCurve: Appearance.animationCurves.standard
    }
    on_PacedChanged: {
        if (!cleanupTimer.running) return
        // Motion can be paused mid-transition. Finish cleanly instead of
        // waiting for a decoder frame which will never arrive.
        if (root._paced) blendAnimation.stop()
        else {
            blendAnimation.stop()
            root._blend = 1
        }
    }
    onGlyphPlaybackChanged: if (root.glyphPlayback && root.frameShader) {
        blendAnimation.stop()
        cleanupTimer.stop()
        root._blend = 1
        root.frameShader = ""
        if (!root._loadingSource) root._inactivePlayer().entry = ""
    }

    // Release the slot that finished fading out so it stops decoding.
    Timer {
        id: cleanupTimer
        interval: Math.max(root._swapDuration, 1) + 80
        onTriggered: {
            const stale = root._inactivePlayer()
            if (root._loadingSource && stale.entry === root._loadingSource)
                return
            blendAnimation.stop()
            root._blend = 1
            root.frameShader = ""
            stale.entry = ""
            root._relapping = false
        }
    }

    // Until a frame plays, the video's still: opening the file shows the picture, not a hole in the desktop.
    Timer {
        id: posterHold
        interval: 120
    }
    Image {
        id: poster
        anchors.fill: parent
        visible: source.toString().length > 0
        source: root.media !== "" && (!root.hasFrame || posterHold.running || (root.waitingForGlyphCopy && !root.currentFrame)) ? Wallpapers.stillUrlFor(root.media) : ""
        sourceSize: root.glyphPlayback && root._decodeHeight > 0
            ? Qt.size(Math.max(1, Math.ceil(root._decodeHeight * root.width / Math.max(1, root.height))), root._decodeHeight)
            : Qt.size(Math.ceil(root.width * (root.Window.window?.devicePixelRatio ?? 1)),
                Math.ceil(root.height * (root.Window.window?.devicePixelRatio ?? 1)))
        fillMode: root.fillMode
        asynchronous: true
        cache: false
        onStatusChanged: root.presentationChanged()
    }

    Loader {
        id: decoders
        anchors.fill: parent
        active: root._decodersWanted
        onLoaded: applySource.restart()
        sourceComponent: Item {
            readonly property alias playerA: mediaA
            readonly property alias playerB: mediaB
            readonly property alias outputA: frameA
            readonly property alias outputB: frameB

            VideoOutput {
                id: frameA
                anchors.fill: parent
                endOfStreamPolicy: (root.releaseOnCover || root.glyphPlayback) ? VideoOutput.KeepLastFrame : VideoOutput.ClearOutput
                fillMode: root.fillMode
                visible: !root.mirrored && opacity > 0
                z: root.activeSlot === 0 ? 1 : 0
                opacity: root.slotOpacity(0)
            }

            VideoOutput {
                id: frameB
                anchors.fill: parent
                endOfStreamPolicy: (root.releaseOnCover || root.glyphPlayback) ? VideoOutput.KeepLastFrame : VideoOutput.ClearOutput
                fillMode: root.fillMode
                visible: !root.mirrored && opacity > 0
                z: root.activeSlot === 1 ? 1 : 0
                opacity: root.slotOpacity(1)
            }

            Connections {
                target: frameA.videoSink
                enabled: !root._slotAHasFrame
                function onVideoFrameChanged(): void {
                    const size = frameA.videoSink.videoSize
                    if (size.width > 0 && size.height > 0)
                        root._handleFrame(0, mediaA)
                }
            }

            Connections {
                target: frameB.videoSink
                enabled: !root._slotBHasFrame
                function onVideoFrameChanged(): void {
                    const size = frameB.videoSink.videoSize
                    if (size.width > 0 && size.height > 0)
                        root._handleFrame(1, mediaB)
                }
            }

            Connections {
                target: root.activeSlot === 0 ? frameA.videoSink : frameB.videoSink
                enabled: root.reportFrames && !root.mirrored
                function onVideoFrameChanged(): void {
                    if (root._paced && root._blend < 1)
                        root._blend = Math.min(1, (Date.now() - root._swapAt) / Math.max(1, root._fade))
                    root.frameShown()
                }
            }

            // No audioOutput is assigned, so wallpapers stay silent.
            MediaPlayer {
                id: mediaA
                property string entry: ""
                property string mediaPath: ""
                source: FileUtils.fileUrl(entry.split("\n")[0])
                function show(next: string): void {
                    if (entry !== next && entry.split("\n")[0] === next.split("\n")[0]) entry = ""
                    mediaPath = root.media
                    entry = next
                    stall.restart()
                }
                videoOutput: frameA
                loops: MediaPlayer.Infinite
                onErrorOccurred: root._playerError(mediaA)
                onSourceChanged: {
                    root._slotAHasFrame = false
                    root._syncPlayback()
                }
            }

            MediaPlayer {
                id: mediaB
                property string entry: ""
                property string mediaPath: ""
                source: FileUtils.fileUrl(entry.split("\n")[0])
                function show(next: string): void {
                    if (entry !== next && entry.split("\n")[0] === next.split("\n")[0]) entry = ""
                    mediaPath = root.media
                    entry = next
                    stall.restart()
                }
                videoOutput: frameB
                loops: MediaPlayer.Infinite
                onErrorOccurred: root._playerError(mediaB)
                onSourceChanged: {
                    root._slotBHasFrame = false
                    root._syncPlayback()
                }
            }
        }
    }

    Loader {
        id: cinematicLoader
        anchors.fill: parent
        z: 2
        active: root.shaderCompositing
        sourceComponent: WallpaperVideoTransition {
            shaderName: root.frameShader || "softWarp"
            outgoing: root.activeSlot === 0 ? root.outputB : root.outputA
            incoming: root.activeSlot === 0 ? root.outputA : root.outputB
            progress: root.frameShaderProgress
            captureHeight: root.glyphPlayback ? root._decodeHeight : 0
            liveFrames: root.shouldPlay
            onShaderFailed: root.frameShader = ""
        }
    }

    // Old runtimes never instantiate the native component. A failed or absent
    // relay leaves the original two-slot decoder path untouched.
    Loader {
        id: mirrorLoader
        anchors.fill: parent
        active: root.mirrorProvider !== null
        visible: root.mirrored
        source: active ? Qt.resolvedUrl("WallpaperVideoReplica.qml") : ""
        onLoaded: {
            item.provider = Qt.binding(() => root.mirrorProvider)
            item.fillMode = Qt.binding(() => root.fillMode)
            item.maxFps = Qt.binding(() => root.decodeFps)
            item.playing = Qt.binding(() => root.shouldPlay)
        }
    }
    Connections {
        target: mirrorLoader.item
        function onFrameShown(): void { if (root.reportFrames) root.frameShown() }
    }
    Connections {
        target: root.mirrorProvider
        function onPresentationChanged(): void { if (root.mirrored) root.presentationChanged() }
    }
}
