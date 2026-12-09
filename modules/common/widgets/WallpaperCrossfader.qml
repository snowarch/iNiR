pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Effects

import qs.modules.common
import qs.modules.common.functions
import qs.services
import "../functions/WallpaperTransitions.js" as TransitionPolicy

Item {
    id: root

    // ── Public API ──────────────────────────────────────────────────────
    property string source
    // Keeps what it shows while something else is about to cover it.
    property bool hold: false
    // A video or a format Qt cannot read shows its still; until there is one, what shows stays. A file that changed
    // under the same name (Wallpapers.fileRevisions) loads again with the usual transition.
    // Edit stages can supply stillUrlFor() (a file URL with a numeric cache
    // revision). Strip only that URL query before resolving the path, never
    // a literal '?' in a raw filename or an encoded '%3F'.
    readonly property string _sourcePath: root.source.startsWith("file:")
        ? root.source.replace(/\?\d+$/, "") : root.source
    readonly property string _file: Wallpapers.stillPathFor(root._sourcePath)
    readonly property string _wanted: {
        if (root.source === "")
            return ""
        if (root._file === "" || root.hold)
            return internal.displayedSource
        const revision = Wallpapers.stillRevision(root._sourcePath)
        const urlRevision = root._sourcePath !== root.source ? root.source.slice(root._sourcePath.length) : ""
        return revision === 0 && !urlRevision ? root._file : root._file + "\n" + revision + urlRevision
    }
    property int fillMode: Image.PreserveAspectCrop
    property size sourceSize

    // Transition config — read from Config with sensible defaults
    property int transitionBaseDuration: Wallpapers.configuredTransitionDuration
    property int transitionDuration: Appearance.calcEffectiveDuration(TransitionPolicy.duration(_activeShader || transitionType, transitionBaseDuration))
    property string transitionType: Config.options?.background?.transition?.type ?? "crossfade"
    property string transitionDirection: Config.options?.background?.transition?.direction ?? "right"
    property bool enableTransitions: Config.options?.background?.transition?.enable ?? true
    readonly property list<real> _defaultBezier: [0.54, 0.0, 0.34, 0.99]
    readonly property var _configuredBezier: Config.options?.background?.transition?.bezier ?? _defaultBezier
    readonly property list<real> _effectiveBezier: _normalizeBezier(_configuredBezier)
    readonly property list<real> transitionBezierCurve: [_effectiveBezier[0], _effectiveBezier[1], _effectiveBezier[2], _effectiveBezier[3], 1, 1]
    readonly property list<real> transitionMoveCurve: _positionCurveFor(_effectiveType)
    readonly property int transitionMoveEasingType: Easing.BezierSpline

    // Read-only state — `ready` stays true during transitions so that
    // external consumers (blur layers, visibility guards) don't flicker.
    readonly property bool ready: img0.status === Image.Ready || img1.status === Image.Ready
    // Nothing waits to load or to arrive: the picture asked for shows, or never will (it failed).
    readonly property bool settled: internal.pendingSource === "" && internal.loadingSource === "" && !root._transitioning
    readonly property alias activeIndex: internal.activeIndex
    readonly property bool showingRequested: root.ready && root._wanted.length > 0 && internal.displayedSource === root._wanted && root.settled

    // Transition signals for external consumers (e.g. defer magick identify)
    signal transitionStarted()
    signal transitionFinished()

    // Depth is prepared ahead of a still transition. Only Aperture uses
    // these optional textures; other styles and Glyph never request them.
    readonly property bool wantsDepth: root.visible && root._canTransition
        && TransitionPolicy.canonical(root.transitionType) === "editorialAperture"
        && (root.fillMode === Image.PreserveAspectCrop || root.fillMode === Image.Stretch)
    property bool depthFromReady: false
    property bool depthToReady: false
    function depthSource(entry: string): string {
        return root.wantsDepth ? Wallpapers.depthMapFor(entry.split("\n")[0]) : ""
    }
    function depthTransform(image: Item): vector2d {
        return root.fillMode === Image.Stretch ? Qt.vector2d(1,1)
            : Qt.vector2d(root.width / Math.max(1, image.paintedWidth), root.height / Math.max(1, image.paintedHeight))
    }
    function queueDepth(): void {
        if (root.wantsDepth && Wallpapers.depthAvailable) depthRequest.restart()
    }
    onWantsDepthChanged: queueDepth()
    Timer {
        id: depthRequest
        interval: 0
        onTriggered: {
            if (!root.wantsDepth) return
            Wallpapers.requestDepthMap(internal.displayedSource.split("\n")[0])
            Wallpapers.requestDepthMap(root._file)
        }
    }
    Connections {
        target: Wallpapers
        enabled: root.wantsDepth
        function onDepthAvailableChanged(): void { root.queueDepth() }
        function onDepthAllowedChanged(): void { root.queueDepth() }
    }

    // ── Internal state ─────────────────────────────────────────────────
    property bool _transitioning: false
    readonly property bool visualTransition: root._transitioning
    readonly property var shaderTransitionTypes: TransitionPolicy.shaders
    readonly property bool shaderTransitionRequested: isShaderTransitionType(transitionType)
        || String(transitionType ?? "") === "shaderRandom"
    readonly property bool transitionBusy: _transitioning
        || internal.pendingSource !== "" || internal.loadingSource !== ""
    readonly property bool shaderTransitionBusy: shaderTransitionRequested && transitionBusy
    property string _activeShader: ""
    readonly property size shaderCaptureSize: root.sourceSize.width > 0 && root.sourceSize.height > 0
        ? Qt.size(Math.max(1, Math.min(Math.ceil(root.width * (root.Window.window?.devicePixelRatio ?? 1)), root.sourceSize.width)),
            Math.max(1, Math.min(Math.ceil(root.height * (root.Window.window?.devicePixelRatio ?? 1)), root.sourceSize.height)))
        : Qt.size(0, 0)
    readonly property bool _shaderRequestedActive: _transitioning && _activeShader !== ""
    readonly property bool _shaderRenderActive: _shaderRequestedActive
        && shaderTransition.shaderReady && shaderTransition.shaderPresented
    property bool glyphPlayback: Wallpapers.glyphs
    readonly property bool _canTransition: enableTransitions && !glyphPlayback && Appearance.animationsEnabled && _normalizedTransitionType(transitionType) !== "none"
    readonly property string _effectiveType: _canTransition ? _normalizedTransitionType(transitionType) : "none"
    readonly property real _zoomEnterFrom: 1.12
    readonly property real _wipeIncomingParallax: 0.08
    readonly property real _wipeOutgoingParallax: 0.045
    readonly property real _slideExitDistance: 0.32
    readonly property real _pushDistance: 1.05
    readonly property real _crossfadeIncomingScale: 1.018
    readonly property real _blurFadeIncomingScale: 1.035
    readonly property real _blurFadeMax: 0.82
    readonly property list<real> transitionProgressCurve: _progressCurveFor(_effectiveType)
    property real _transitionWidthSnapshot: 0
    property real _transitionHeightSnapshot: 0
    property size _transitionSourceSizeSnapshot: Qt.size(0, 0)
    property bool _shaderTexturePrimePending: false
    property string _shaderTexturePrimeSource: ""
    property int _shaderTexturePrimeSwaps: 0

    function _normalizeBezier(raw): list<real> {
        if (!raw || raw.length !== 4)
            return _defaultBezier

        const result = []
        for (let i = 0; i < 4; i++) {
            const value = Number(raw[i])
            if (!Number.isFinite(value))
                return _defaultBezier
            result.push(value)
        }
        return result
    }

    function _positionCurveFor(type: string): list<real> {
        switch (type) {
        case "slide":
            return Appearance.animationCurves.expressiveSlowSpatial
        case "push":
            return Appearance.animationCurves.expressiveDefaultSpatial
        case "wipe":
            return Appearance.animationCurves.expressiveDefaultSpatial
        default:
            return transitionBezierCurve
        }
    }

    function _progressCurveFor(type: string): list<real> {
        switch (type) {
        case "slide":
            return _positionCurveFor(type)
        case "push":
            return _positionCurveFor(type)
        case "wipe":
            return _positionCurveFor(type)
        case "zoom":
            return Appearance.animationCurves.emphasizedDecel
        case "fadeThrough":
            return Appearance.animationCurves.emphasized
        case "blurFade":
            return Appearance.animationCurves.expressiveEffects
        default:
            return transitionBezierCurve
        }
    }

    function _clamp01(value: real): real {
        return Math.max(0, Math.min(1, value))
    }

    function isShaderTransitionType(rawType): bool {
        return TransitionPolicy.isShader(String(rawType ?? ""))
    }

    function _resolvedShaderName(): string {
        return TransitionPolicy.resolve(String(transitionType ?? ""))
    }

    function _startShaderTransitionIfReady(): void {
        if (!root._shaderRequestedActive || !shaderTransition.shaderReady
                || !shaderTransition.shaderPresented || transitionAnim.running)
            return
        transitionAnim.restart()
    }

    function _cancelShaderTexturePrime(): void {
        shaderPrimeFallback.stop()
        root._shaderTexturePrimePending = false
        root._shaderTexturePrimeSource = ""
        root._shaderTexturePrimeSwaps = 0
        if (!root._transitioning)
            root._activeShader = ""
    }

    function _primeShaderTexturesForPending(): void {
        if (!root.shaderTransitionRequested || !root._canTransition || !internal.displayedSource) {
            root._cancelShaderTexturePrime()
            internal.performSwitch()
            return
        }

        const pending = String(internal.pendingSource ?? "")
        const inactive = internal.inactiveImage()
        if (pending === "" || inactive.entry !== pending || inactive.status !== Image.Ready)
            return

        root._activeShader = root._resolvedShaderName()
        // Snapshot availability before priming; never introduce depth
        // halfway through an effect if a worker has just completed.
        root.depthFromReady = root._activeShader === "editorialAperture" && (internal.activeIndex === 0 ? depthMap0.status : depthMap1.status) === Image.Ready
        root.depthToReady = root._activeShader === "editorialAperture" && (internal.activeIndex === 0 ? depthMap1.status : depthMap0.status) === Image.Ready
        if (root._activeShader === "") {
            root._cancelShaderTexturePrime()
            internal.performSwitch()
            return
        }
        root._shaderTexturePrimeSource = pending
        root._shaderTexturePrimeSwaps = 0
        root._shaderTexturePrimePending = true
        // Static layer windows (such as Rin's Background wallpaper host) have no other animating
        // items, so explicitly pump frame updates and guard with a short fallback timer so shader
        // transitions never stall waiting on swap #2.
        const win = root.Window.window
        if (win) win.requestUpdate()
        shaderPrimeFallback.restart()
    }

    Timer {
        id: shaderPrimeFallback
        interval: 90
        repeat: false
        onTriggered: {
            if (!root._shaderTexturePrimePending)
                return
            const pending = String(internal.pendingSource ?? "")
            const inactive = internal.inactiveImage()
            if (pending === "" || pending !== root._shaderTexturePrimeSource
                    || inactive.entry !== pending || inactive.status !== Image.Ready
                    || root._transitioning) {
                root._cancelShaderTexturePrime()
                return
            }
            root._shaderTexturePrimePending = false
            root._shaderTexturePrimeSource = ""
            root._shaderTexturePrimeSwaps = 0
            internal.performSwitch()
        }
    }

    function _normalizedTransitionType(rawType: string): string {
        switch (String(rawType ?? "crossfade")) {
        case "none":
            return "none"
        case "simple":
        case "fade":
            return "crossfade"
        case "left":
        case "right":
        case "top":
        case "bottom":
            return "slide"
        case "wave":
        case "wipe":
            return "wipe"
        case "grow":
        case "center":
        case "outer":
        case "any":
        case "random":
            return "zoom"
        default:
            return String(rawType ?? "crossfade")
        }
    }

    function _resolvedTransitionDirection(): string {
        if (["left", "right", "top", "bottom"].includes(transitionType))
            return transitionType
        return transitionDirection
    }

    function _lerp(from: real, to: real, progress: real): real {
        return from + ((to - from) * progress)
    }

    function _isVerticalDirection(): bool {
        const direction = _resolvedTransitionDirection()
        return direction === "top" || direction === "bottom"
    }

    function _directionSign(): real {
        const direction = _resolvedTransitionDirection()
        return direction === "right" || direction === "bottom" ? 1 : -1
    }

    function _travelDistance(): real {
        return _isVerticalDirection() ? root.height : root.width
    }

    function _transitionWidth(): real {
        return Math.max(1, root._transitioning ? root._transitionWidthSnapshot : root.width)
    }

    function _transitionHeight(): real {
        return Math.max(1, root._transitioning ? root._transitionHeightSnapshot : root.height)
    }

    function _slotRenderWidth(slotIndex: int): real {
        if (_transitioning && internal.transitionFromIndex === slotIndex)
            return _transitionWidth()
        return root.width
    }

    function _slotRenderHeight(slotIndex: int): real {
        if (_transitioning && internal.transitionFromIndex === slotIndex)
            return _transitionHeight()
        return root.height
    }

    function _slotSourceSize(slotIndex: int): size {
        if (_transitioning && internal.transitionFromIndex === slotIndex)
            return _transitionSourceSizeSnapshot
        return root.sourceSize
    }

    QtObject {
        id: transitionState
        property real progress: 0
    }

    NumberAnimation {
        id: transitionAnim
        target: transitionState
        property: "progress"
        from: 0
        to: 1
        duration: root.transitionDuration
        easing.type: TransitionPolicy.isStudio(root._activeShader) ? Easing.Linear : Easing.BezierSpline
        easing.bezierCurve: root.transitionProgressCurve
        onFinished: root._onTransitionEnd()
    }

    QtObject {
        id: internal
        property int activeIndex: 0
        property int transitionFromIndex: -1
        property int transitionToIndex: -1
        property string displayedSource: ""
        property string pendingSource: ""
        property string loadingSource: ""

        function slotImage(slotIndex: int): Item {
            return slotIndex === 0 ? img0 : img1
        }

        function activeImage(): Item {
            return slotImage(activeIndex)
        }

        function inactiveImage(): Item {
            return slotImage(activeIndex === 0 ? 1 : 0)
        }

        function resetTransition(): void {
            transitionAnim.stop()
            root._cancelShaderTexturePrime()
            transitionState.progress = 0
            transitionFromIndex = -1
            transitionToIndex = -1
            root._transitionWidthSnapshot = 0
            root._transitionHeightSnapshot = 0
            root._transitionSourceSizeSnapshot = Qt.size(0, 0)
        }

        function switchTo(newSource: string): void {
            if (newSource === "") {
                resetTransition()
                root._transitioning = false
                img0.entry = ""
                img1.entry = ""
                displayedSource = ""
                pendingSource = ""
                loadingSource = ""
                activeIndex = 0
                return
            }

            pendingSource = newSource

            // Without a transition the new picture still loads in the hidden slot: set on the shown one, it emptied
            // the slot while it decoded and the blurred backdrop behind Edit Mode flashed black at every pick.
            if (newSource === displayedSource && !root._transitioning && loadingSource === "") {
                pendingSource = ""
                loadingSource = ""
                return
            }

            if (root._transitioning) {
                // Keep the current animation intact and coalesce rapid source
                // changes into the latest pending wallpaper.
                return
            }

            loadPending()
        }

        function loadPending(): void {
            if (root._transitioning)
                return

            const inactive = inactiveImage()
            if (pendingSource === "" || pendingSource === displayedSource) {
                pendingSource = ""
                loadingSource = ""
                inactive.entry = ""
                return
            }

            if (inactive.entry === pendingSource && inactive.status === Image.Ready) {
                loadingSource = ""
                root._primeShaderTexturesForPending()
                return
            }

            loadingSource = pendingSource
            inactive.show(pendingSource)
        }

        function handleReady(slotIndex: int, loadedSource: string): void {
            if (loadedSource === "" || loadedSource !== pendingSource)
                return

            const inactiveIndex = activeIndex === 0 ? 1 : 0
            if (slotIndex !== inactiveIndex || root._transitioning)
                return

            loadingSource = ""
            root._primeShaderTexturesForPending()
        }

        function handleError(slotIndex: int, failed: string): void {
            if (failed === "")
                return
            if (slotIndex === activeIndex) {
                if (failed !== displayedSource)
                    return
                displayedSource = ""
                Wallpapers.pictureUnreadable(failed.split("\n")[0])
                return
            }

            if (failed !== pendingSource && failed !== loadingSource)
                return

            loadingSource = ""
            pendingSource = ""
            root._cancelShaderTexturePrime()
            Wallpapers.pictureUnreadable(failed.split("\n")[0])
        }

        function performSwitch(): void {
            if (pendingSource === "" || pendingSource === displayedSource)
                return

            if (!root._canTransition || !displayedSource) {
                // Ready in the hidden slot: it takes the place at once and the old picture is let go.
                const shown = activeImage()
                resetTransition()
                activeIndex = activeIndex === 0 ? 1 : 0
                displayedSource = pendingSource
                pendingSource = ""
                loadingSource = ""
                shown.entry = ""
                return
            }

            if (!root.shaderTransitionRequested)
                root._activeShader = ""
            else if (root._activeShader === "")
                root._activeShader = root._resolvedShaderName()
            root._transitioning = true
            root._transitionWidthSnapshot = Math.max(1, root.width)
            root._transitionHeightSnapshot = Math.max(1, root.height)
            root._transitionSourceSizeSnapshot = Qt.size(
                Math.max(0, Number(root.sourceSize.width) || 0),
                Math.max(0, Number(root.sourceSize.height) || 0)
            )
            transitionStarted()
            transitionFromIndex = activeIndex
            transitionToIndex = activeIndex === 0 ? 1 : 0
            transitionState.progress = 0
            if (root._activeShader === "")
                transitionAnim.restart()
            else {
                if (shaderTransition.status !== ShaderEffect.Error) {
                    shaderTransition.shaderReady = true
                    shaderTransition.shaderPresented = true
                }
                Qt.callLater(root._startShaderTransitionIfReady)
            }
        }
    }

    function _onTransitionEnd(): void {
        transitionAnim.stop()
        const fromIndex = internal.transitionFromIndex
        if (internal.transitionToIndex >= 0)
            internal.activeIndex = internal.transitionToIndex
        _transitioning = false
        transitionState.progress = 0
        internal.displayedSource = internal.activeImage().entry
        internal.loadingSource = ""
        if (internal.pendingSource === internal.displayedSource)
            internal.pendingSource = ""
        internal.transitionFromIndex = -1
        internal.transitionToIndex = -1

        // Release the old wallpaper texture from the inactive slot.
        // Without this, every wallpaper ever displayed stays in Qt's
        // QPixmapCache because cache:true retains decoded pixmaps by URL.
        // Only clear when there's no pending source that needs the slot.
        if (internal.pendingSource === "" || internal.pendingSource === internal.displayedSource) {
            internal.inactiveImage().entry = ""
        }

        _activeShader = ""
        transitionFinished()
        if (internal.pendingSource !== "" && internal.pendingSource !== internal.displayedSource)
            internal.loadPending()
    }

    on_CanTransitionChanged: if (!root._canTransition && root._transitioning) root._onTransitionEnd()
    on_WantedChanged: { internal.switchTo(root._wanted); root.queueDepth() }

    // A transition that never reports its end (a shader that does not present, a clock that stopped) must not hold
    // every later wallpaper behind it.
    Timer {
        interval: root.transitionDuration + 1500
        running: root._transitioning
        onTriggered: root._onTransitionEnd()
    }

    Connections {
        target: root.Window.window
        enabled: root._shaderTexturePrimePending

        function onFrameSwapped(): void {
            if (!root._shaderTexturePrimePending)
                return

            const pending = String(internal.pendingSource ?? "")
            const inactive = internal.inactiveImage()
            if (pending === "" || pending !== root._shaderTexturePrimeSource
                    || inactive.entry !== pending || inactive.status !== Image.Ready
                    || root._transitioning) {
                root._cancelShaderTexturePrime()
                return
            }

            if (shaderTransition.status === ShaderEffect.Error) {
                const win = root.Window.window
                if (win) win.requestUpdate()
                return
            }

            root._shaderTexturePrimeSwaps++
            if (root._shaderTexturePrimeSwaps < 2) {
                const win = root.Window.window
                if (win) win.requestUpdate()
                return
            }

            shaderPrimeFallback.stop()
            root._shaderTexturePrimePending = false
            root._shaderTexturePrimeSource = ""
            root._shaderTexturePrimeSwaps = 0
            internal.performSwitch()
        }
    }

    clip: true

    function _transitionDirection(): int {
        return _directionSign()
    }

    function _slotVisible(slotIndex: int): bool {
        if (_transitioning)
            return internal.transitionFromIndex === slotIndex || internal.transitionToIndex === slotIndex
        return internal.activeIndex === slotIndex && internal.slotImage(slotIndex).entry !== ""
    }

    function _slotOpacity(slotIndex: int): real {
        if (!_transitioning)
            return internal.activeIndex === slotIndex ? 1 : 0

        if (_shaderRenderActive)
            return internal.transitionFromIndex === slotIndex
                || internal.transitionToIndex === slotIndex ? 1 : 0

        const progress = _clamp01(transitionState.progress)
        const isFrom = internal.transitionFromIndex === slotIndex
        const isTo = internal.transitionToIndex === slotIndex

        switch (_effectiveType) {
        case "slide":
        case "push":
            return (isFrom || isTo) ? 1 : 0
        case "wipe":
            return isFrom ? _lerp(1, 0.86, progress) : isTo ? _lerp(0.74, 1, progress) : 0
        // The incoming picture covers the whole slot (scale >= 1), so the outgoing one stays opaque under it: fading both
        // at once left the pair 25 % see-through halfway (1 - p + p^2) and every change dimmed to what lies beneath.
        case "zoom":
            return isFrom ? 1 : isTo ? progress : 0
        case "blurFade":
            return isFrom ? 1 : isTo ? _clamp01((progress - 0.08) / 0.92) : 0
        case "fadeThrough": {
            const outProgress = _clamp01(progress / 0.4)
            const inProgress = progress <= 0.5 ? 0 : _clamp01((progress - 0.5) / 0.5)
            return isFrom ? (1 - outProgress) : isTo ? inProgress : 0
        }
        default:
            return isFrom ? 1 : isTo ? progress : 0
        }
    }

    function _slotX(slotIndex: int): real {
        if (!_transitioning)
            return 0
        if (_shaderRenderActive)
            return 0

        const progress = _clamp01(transitionState.progress)
        const travelWidth = _transitionWidth()
        const vertical = _isVerticalDirection()
        const direction = _transitionDirection()
        const isFrom = internal.transitionFromIndex === slotIndex
        const isTo = internal.transitionToIndex === slotIndex

        if (vertical)
            return 0

        switch (_effectiveType) {
        case "slide":
            if (isFrom)
                return -direction * travelWidth * _slideExitDistance * progress
            if (isTo)
                return direction * travelWidth * (1 - progress)
            return 0
        case "push":
            if (isFrom)
                return -direction * travelWidth * _pushDistance * progress
            if (isTo)
                return direction * travelWidth * _pushDistance * (1 - progress)
            return 0
        case "wipe":
            if (isFrom)
                return -direction * travelWidth * _wipeOutgoingParallax * progress
            if (isTo)
                return direction * travelWidth * _wipeIncomingParallax * (1 - progress)
            return 0
        default:
            return 0
        }
    }

    function _slotY(slotIndex: int): real {
        if (!_transitioning)
            return 0
        if (_shaderRenderActive)
            return 0

        const progress = _clamp01(transitionState.progress)
        const travelHeight = _transitionHeight()
        const vertical = _isVerticalDirection()
        const direction = _transitionDirection()
        const isFrom = internal.transitionFromIndex === slotIndex
        const isTo = internal.transitionToIndex === slotIndex

        if (!vertical)
            return 0

        switch (_effectiveType) {
        case "slide":
            if (isFrom)
                return -direction * travelHeight * _slideExitDistance * progress
            if (isTo)
                return direction * travelHeight * (1 - progress)
            return 0
        case "push":
            if (isFrom)
                return -direction * travelHeight * _pushDistance * progress
            if (isTo)
                return direction * travelHeight * _pushDistance * (1 - progress)
            return 0
        case "wipe":
            if (isFrom)
                return -direction * travelHeight * _wipeOutgoingParallax * progress
            if (isTo)
                return direction * travelHeight * _wipeIncomingParallax * (1 - progress)
            return 0
        default:
            return 0
        }
    }

    function _slotZ(slotIndex: int): real {
        if (_transitioning)
            return internal.transitionToIndex === slotIndex ? 2 : internal.transitionFromIndex === slotIndex ? 1 : 0
        return internal.activeIndex === slotIndex ? 1 : 0
    }

    function _slotScale(slotIndex: int): real {
        if (!_transitioning) {
            if (_effectiveType === "zoom")
                return internal.activeIndex === slotIndex ? 1 : _zoomEnterFrom
            return 1
        }

        if (_shaderRenderActive)
            return 1

        const progress = _clamp01(transitionState.progress)
        const isFrom = internal.transitionFromIndex === slotIndex
        const isTo = internal.transitionToIndex === slotIndex

        switch (_effectiveType) {
        // The outgoing picture holds its size: shrunk under a half-faded incoming one, its edges showed what lies beneath.
        case "crossfade":
            if (isFrom)
                return 1
            if (isTo)
                return _lerp(_crossfadeIncomingScale, 1, progress)
            return 1
        case "wipe":
            if (isFrom)
                return _lerp(1, 0.975, progress)
            if (isTo)
                return _lerp(1.04, 1, progress)
            return 1
        case "zoom":
            if (isFrom)
                return 1
            if (isTo)
                return _lerp(_zoomEnterFrom, 1, progress)
            return 1
        case "blurFade":
            if (isFrom)
                return 1
            if (isTo)
                return _lerp(_blurFadeIncomingScale, 1, progress)
            return 1
        case "fadeThrough": {
            const outProgress = _clamp01(progress / 0.4)
            const inProgress = progress <= 0.5 ? 0 : _clamp01((progress - 0.5) / 0.5)
            if (isFrom)
                return _lerp(1, 0.96, outProgress)
            if (isTo)
                return _lerp(0.92, 1, inProgress)
            return 1
        }
        default:
            return 1
        }
    }

    function _slotBlur(slotIndex: int): real {
        if (!_transitioning || _effectiveType !== "blurFade")
            return 0
        if (internal.transitionFromIndex !== slotIndex)
            return 0
        return _blurFadeMax * _clamp01(transitionState.progress)
    }

    function _slotClipEnabled(slotIndex: int): bool {
        return _transitioning && _effectiveType === "wipe" && internal.transitionToIndex === slotIndex
    }

    function _slotWrapperX(slotIndex: int): real {
        if (!_slotClipEnabled(slotIndex) || _isVerticalDirection())
            return 0

        const progress = _clamp01(transitionState.progress)
        const width = _transitionWidth() * progress
        return _resolvedTransitionDirection() === "right" ? _transitionWidth() - width : 0
    }

    function _slotWrapperY(slotIndex: int): real {
        if (!_slotClipEnabled(slotIndex) || !_isVerticalDirection())
            return 0

        const progress = _clamp01(transitionState.progress)
        const height = _transitionHeight() * progress
        return _resolvedTransitionDirection() === "bottom" ? _transitionHeight() - height : 0
    }

    function _slotWrapperWidth(slotIndex: int): real {
        if (!_slotClipEnabled(slotIndex) || _isVerticalDirection())
            return _slotRenderWidth(slotIndex)
        return Math.max(1, _transitionWidth() * _clamp01(transitionState.progress))
    }

    function _slotWrapperHeight(slotIndex: int): real {
        if (!_slotClipEnabled(slotIndex) || !_isVerticalDirection())
            return _slotRenderHeight(slotIndex)
        return Math.max(1, _transitionHeight() * _clamp01(transitionState.progress))
    }

    Item {
        id: slot0
        x: root._slotWrapperX(0)
        y: root._slotWrapperY(0)
        width: root._slotWrapperWidth(0)
        height: root._slotWrapperHeight(0)
        clip: root._slotClipEnabled(0)
        visible: root._slotVisible(0)
        opacity: root._shaderRenderActive ? 0 : 1
        z: root._slotZ(0)

        Image {
            id: img0
            property string entry: ""
            source: FileUtils.fileUrl(entry.split("\n")[0])
            function show(next: string): void {
                if (entry !== next && entry.split("\n")[0] === next.split("\n")[0]) entry = ""
                entry = next
            }
            x: root._slotX(0)
            y: root._slotY(0)
            width: root._slotRenderWidth(0)
            height: root._slotRenderHeight(0)
            fillMode: root.fillMode
            sourceSize: root._slotSourceSize(0)
            asynchronous: true
            cache: false
            mipmap: false
            smooth: true
            opacity: root._slotOpacity(0)
            scale: root._slotScale(0)
            transformOrigin: Item.Center

            onStatusChanged: {
                if (status === Image.Ready)
                    internal.handleReady(0, entry)
                else if (status === Image.Error)
                    internal.handleError(0, entry)
            }

            layer.enabled: root._canTransition && Appearance.effectsEnabled
                           && root._effectiveType === "blurFade"
                           && root._transitioning
                           && internal.transitionFromIndex === 0
            layer.effect: MultiEffect {
                blurEnabled: true
                blur: root._slotBlur(0)
                blurMax: 64
            }
        }
    }

    Item {
        id: slot1
        x: root._slotWrapperX(1)
        y: root._slotWrapperY(1)
        width: root._slotWrapperWidth(1)
        height: root._slotWrapperHeight(1)
        clip: root._slotClipEnabled(1)
        visible: root._slotVisible(1)
        opacity: root._shaderRenderActive ? 0 : 1
        z: root._slotZ(1)

        Image {
            id: img1
            property string entry: ""
            source: FileUtils.fileUrl(entry.split("\n")[0])
            function show(next: string): void {
                if (entry !== next && entry.split("\n")[0] === next.split("\n")[0]) entry = ""
                entry = next
            }
            x: root._slotX(1)
            y: root._slotY(1)
            width: root._slotRenderWidth(1)
            height: root._slotRenderHeight(1)
            fillMode: root.fillMode
            sourceSize: root._slotSourceSize(1)
            asynchronous: true
            cache: false
            mipmap: false
            smooth: true
            opacity: root._slotOpacity(1)
            scale: root._slotScale(1)
            transformOrigin: Item.Center

            onStatusChanged: {
                if (status === Image.Ready)
                    internal.handleReady(1, entry)
                else if (status === Image.Error)
                    internal.handleError(1, entry)
            }

            layer.enabled: root._canTransition && Appearance.effectsEnabled
                           && root._effectiveType === "blurFade"
                           && root._transitioning
                           && internal.transitionFromIndex === 1
            layer.effect: MultiEffect {
                blurEnabled: true
                blur: root._slotBlur(1)
                blurMax: 64
            }
        }
    }

    Image {
        id: depthMap0
        visible: false
        source: root.depthSource(img0.entry)
        asynchronous: true
        cache: false
        smooth: true
    }
    Image {
        id: depthMap1
        visible: false
        source: root.depthSource(img1.entry)
        asynchronous: true
        cache: false
        smooth: true
    }

    // ShaderEffect samples Image texture providers without applying Image.fillMode.
    // Render each slot first so shader transitions receive the exact same
    // aspect-correct crop/fit pixels that the user sees before and after them.
    ShaderEffectSource {
        id: shaderSlot0Texture
        anchors.fill: parent
        visible: false
        live: root._shaderTexturePrimePending
        textureSize: root.shaderCaptureSize
        // A settled wallpaper kept two full-screen copies here for good; it only needs them for a transition.
        sourceItem: root._shaderTexturePrimePending || root._shaderRequestedActive ? img0 : null
    }

    ShaderEffectSource {
        id: shaderSlot1Texture
        anchors.fill: parent
        visible: false
        live: root._shaderTexturePrimePending
        textureSize: root.shaderCaptureSize
        // A settled wallpaper kept two full-screen copies here for good; it only needs them for a transition.
        sourceItem: root._shaderTexturePrimePending || root._shaderRequestedActive ? img1 : null
    }


    ShaderEffect {
        id: shaderTransition
        anchors.fill: parent
        z: (root._shaderTexturePrimePending || root._shaderRequestedActive) ? 20 : -1
        visible: root._shaderTexturePrimePending || root._shaderRequestedActive
        opacity: root._shaderTexturePrimePending ? 0.001 : (shaderPresented ? 1 : 0)
        property bool shaderReady: false
        property bool shaderPresented: false

        property int samplerFromIndex: internal.transitionFromIndex >= 0
            ? internal.transitionFromIndex : internal.activeIndex
        property int samplerToIndex: internal.transitionToIndex >= 0
            ? internal.transitionToIndex : (internal.activeIndex === 0 ? 1 : 0)
        property var fromImage: samplerFromIndex === 0 ? shaderSlot0Texture : shaderSlot1Texture
        property var toImage: samplerToIndex === 0 ? shaderSlot0Texture : shaderSlot1Texture
        // Qt's default fragment shader is active while no transition QSB is
        // selected and expects a sampler named `source`. Keep it bound to the
        // outgoing image so the idle ShaderEffect is valid too; transition QSBs
        // use their own fromImage/toImage or source1/source2 samplers.
        property var source: fromImage
        property var source1: fromImage
        property var source2: toImage
        property var depth1: root.depthFromReady ? (samplerFromIndex === 0 ? depthMap0 : depthMap1) : fromImage
        property var depth2: root.depthToReady ? (samplerToIndex === 0 ? depthMap0 : depthMap1) : toImage
        property vector2d depthStrength: Qt.vector2d(root.depthFromReady ? 1 : 0, root.depthToReady ? 1 : 0)
        property vector2d depthTransform1: root.depthTransform(internal.slotImage(samplerFromIndex))
        property vector2d depthTransform2: root.depthTransform(internal.slotImage(samplerToIndex))
        property real time: progress * root.transitionDuration / 1000
        property real progress: root._clamp01(transitionState.progress)
        property real aspectX: width / Math.max(1, height)
        property real aspectY: 1
        property vector2d aspectRatio: Qt.vector2d(aspectX, aspectY)
        property vector2d origin: Qt.vector2d(0.5, 0.5)
        property vector2d resolution: Qt.vector2d(width, height)
        property color studioSurface: Appearance.colors.colLayer0Base
        property color studioSurfaceVariant: Appearance.colors.colLayer2Base
        property color studioPrimary: Appearance.m3colors.m3primaryContainer
        property color studioSecondary: Appearance.m3colors.m3secondaryContainer

        fragmentShader: root._activeShader !== ""
            ? Qt.resolvedUrl("wallpaperTransitions/" + root._activeShader + ".frag.qsb")
            : ""

        onFragmentShaderChanged: {
            shaderReady = false
            shaderPresented = false
            if (fragmentShader === "")
                return
            Qt.callLater(() => {
                if (status === ShaderEffect.Compiled) {
                    shaderReady = true
                    if (root._shaderRequestedActive) {
                        shaderPresented = true
                        root._startShaderTransitionIfReady()
                    }
                }
            })
        }
        onStatusChanged: {
            if (!root._shaderRequestedActive && !root._shaderTexturePrimePending)
                return
            if (status === ShaderEffect.Compiled) {
                shaderReady = true
                if (root._shaderRequestedActive) {
                    shaderPresented = true
                    root._startShaderTransitionIfReady()
                }
            } else if (status === ShaderEffect.Error) {
                console.warn("[WallpaperCrossfader] Shader failed:", log)
                shaderReady = false
                shaderPresented = false
                root._activeShader = ""
                if (root._transitioning && !transitionAnim.running)
                    transitionAnim.restart()
            }
        }
        onVisibleChanged: {
            if (!visible) {
                shaderReady = false
                shaderPresented = false
                return
            }
            // The slot textures were captured before performSwitch(). Reusing an
            // already-compiled QSB can therefore present immediately without a
            // second render handoff.
            if (root._shaderRequestedActive && fragmentShader !== ""
                    && status === ShaderEffect.Compiled) {
                shaderReady = true
                shaderPresented = true
                root._startShaderTransitionIfReady()
            }
        }

    }

    Component.onCompleted: {
        root.queueDepth()
        if (root._wanted !== "") {
            img0.entry = root._wanted
            internal.displayedSource = root._wanted
            // The first value also reached switchTo while the item was made, which began loading it into the
            // other slot as a transition that then never ran: every desktop kept a second full decode for good.
            internal.pendingSource = ""
            internal.loadingSource = ""
            img1.entry = ""
        }
    }
}
