pragma Singleton
pragma ComponentBehavior: Bound

import qs.modules.common
import qs.modules.common.models
import qs.modules.common.functions
import qs.services
import QtQuick
import Qt.labs.folderlistmodel
import Quickshell
import Quickshell.Io
import "root:"
import "../modules/common/functions/WallpaperTransitions.js" as TransitionPolicy

Singleton {
    id: root

    signal wallpaperBlurTransitionRequested(var targetMonitors, int durationMs)
    readonly property string transitionType: Config.options?.background?.transition?.type ?? "crossfade"
    readonly property int configuredTransitionDuration: Config.options?.background?.transition?.duration ?? 0
    readonly property bool transitionEnabled: (Config.options?.background?.transition?.enable ?? true)
        && Appearance.animationsEnabled && transitionType !== "none" && !root.glyphs
    readonly property bool studioTransition: TransitionPolicy.isStudio(transitionType) || transitionType === "shaderRandom"
    readonly property int transitionBaseMs: TransitionPolicy.duration(transitionType, configuredTransitionDuration)
    readonly property int transitionMs: transitionEnabled ? Appearance.calcEffectiveDuration(transitionBaseMs) : 0

    readonly property bool _debugWallpaperUrls: (Quickshell.env("INIR_DEBUG_WALLPAPER_URLS") ?? "") === "1"

    // Suppression flag: prevents ThemeService from firing a duplicate
    // switchwall.sh run while a direct apply() is already in progress.
    property bool _applyInProgress: false
    property string _queuedApplyPath: ""
    property bool _queuedApplyDarkMode: Appearance.m3colors.darkmode
    property bool _queuedApplyNoSwitch: false
    readonly property string backendProvider: "awww"

    // Single gate for all animated wallpaper surfaces (background, backdrops, lock):
    // freeze video/GIF playback while discharging to save power.
    readonly property bool batteryPauseActive: (Config.options?.background?.pauseAnimationOnBattery ?? true) && Battery.onBattery

    // ─── Transient wallpaper preview ───
    // Single entry point for pickers that show a wallpaper before it is applied.
    // Nothing here writes Config or starts the colour pipeline.
    //
    // Which engine is visible depends on the file and the configuration: awww
    // paints static images, while the internal Video/AnimatedImage/crossfader
    // paints videos, GIFs, and everything else whenever awww is disabled,
    // unavailable, or displaced by dynamic parallax. Rather than guess the
    // owner, the preview is published to both — the visible one shows it and
    // the other is a no-op. Crucially this only supplies a path; it never
    // suppresses externalMainWallpaperEligible, so the engine that renders
    // while browsing is the same one that renders after applying.
    // Desktop preview dwell, shared by the interactive picker surfaces.
    readonly property int pickerPreviewDelay: 900
    property string internalPreviewPath: ""
    property string internalPreviewMonitor: ""
    readonly property bool internalPreviewActive: internalPreviewPath.length > 0
    onInternalPreviewPathChanged: {
        if (root._debugWallpaperUrls)
            console.log("[Wallpapers] desktop preview:", root.internalPreviewPath || "(cleared)")
    }

    function previewWallpaper(path: string, monitorName = ""): void {
        const normalizedPath = FileUtils.trimFileProtocol(String(path ?? ""))
        if (!normalizedPath) {
            root.cancelWallpaperPreview()
            return
        }

        root.internalPreviewMonitor = String(monitorName ?? "")
        root.internalPreviewPath = normalizedPath
        // Internal shader previews are owned completely by the in-shell
        // crossfader. Do not ask awww to repaint underneath while browsing:
        // Qt.callLater only waits for another event-loop turn, not for the QML
        // overlay to reach the compositor. On a busy/large decode that allowed
        // the target awww frame to appear for a few refreshes before the
        // outgoing shader overlay was actually presented (target -> old ->
        // shader), which is the visible "flash" users report.
        //
        // Keep awww on the configured wallpaper until Apply. The QML shader
        // already owns both outgoing/incoming textures, so this also makes
        // preview timing independent of image resolution and GPU scheduling.
        if (AwwwBackend.internalShaderTransitionActive)
            return

        // Native awww transitions still preview through the backend that owns
        // the visible desktop so browsing and applying remain identical.
        AwwwBackend.previewImage(normalizedPath, monitorName)
    }

    // Restore whatever the config says without repainting through a different
    // engine. Called from every picker exit path that is not an apply; applying
    // ends the preview itself.
    function cancelWallpaperPreview(): void {
        root._clearInternalPreview()
        AwwwBackend.cancelPreview()
    }

    // The caller has committed the preview. Visible static targets may already
    // have been adopted by AwwwBackend, so releasing transient state here must
    // not imply another repaint.
    function clearWallpaperPreview(): void {
        root._clearInternalPreview()
        AwwwBackend.clearPreview()
    }

    function _clearInternalPreview(): void {
        root.internalPreviewPath = ""
        root.internalPreviewMonitor = ""
    }

    function _previewMatches(path: string, monitorName = ""): bool {
        const normalizedPath = FileUtils.trimFileProtocol(String(path ?? ""))
        return root.internalPreviewActive
            && root.internalPreviewPath === normalizedPath
            && root.internalPreviewMonitor === String(monitorName ?? "")
    }

    function _adoptVisiblePreview(path: string, monitorName = ""): bool {
        if (!root._previewMatches(path, monitorName))
            return false
        return AwwwBackend.adoptPreview(path, monitorName)
    }

    function internalPreviewFor(monitorName: string, fallbackPath: string): string {
        if (!root.internalPreviewActive)
            return fallbackPath
        if (root.internalPreviewMonitor
                && root.internalPreviewMonitor !== String(monitorName ?? ""))
            return fallbackPath
        return root.internalPreviewPath
    }

    // How the wallpaper meets the screen (`background.fillMode`), one answer for every family's desktop and for awww:
    // fill crops, fit shows bars, stretch ignores the aspect, tile repeats, center keeps the picture's own size, span
    // lays one picture across every screen. Span on a single screen is fill.
    readonly property var fillModes: ["fill", "fit", "stretch", "tile", "center", "span"]
    readonly property string fillMode: {
        const mode = String(Config.options?.background?.fillMode ?? "fill")
        if (!root.fillModes.includes(mode)) return "fill"
        return mode === "span" && Quickshell.screens.length < 2 ? "fill" : mode
    }
    function imageFillFor(mode: string): int {
        switch (mode) {
        case "fit": return Image.PreserveAspectFit
        case "stretch": return Image.Stretch
        case "tile": return Image.Tile
        case "center": return Image.Pad
        default: return Image.PreserveAspectCrop
        }
    }
    // A video has no tile or natural size: those keep the cover. Values are VideoOutput's (Qt.AspectRatioMode).
    function videoFillFor(mode: string): int {
        switch (mode) {
        case "fit": return Qt.KeepAspectRatio
        case "stretch": return Qt.IgnoreAspectRatio
        default: return Qt.KeepAspectRatioByExpanding
        }
    }
    // Span's canvas: the box around every screen, in the same logical coordinates as each screen's x and y.
    readonly property rect spanArea: {
        const screens = Quickshell.screens
        if (screens.length === 0) return Qt.rect(0, 0, 0, 0)
        let left = Infinity, top = Infinity, right = -Infinity, bottom = -Infinity
        for (const screen of screens) {
            left = Math.min(left, screen.x)
            top = Math.min(top, screen.y)
            right = Math.max(right, screen.x + screen.width)
            bottom = Math.max(bottom, screen.y + screen.height)
        }
        return Qt.rect(left, top, right - left, bottom - top)
    }

    // A family can keep a wallpaper and backdrop of its own apart from the main ones (plugin.json setting `wallpaper`,
    // shaped like `background`); its selection targets are its id and "<id>-backdrop".
    function _ownBackground(id: string): var {
        const key = Plugins.settingKey(id, "wallpaper")
        return key.length > 0 ? (Config.getNestedValue(key, null) ?? ({})) : null
    }
    readonly property var activeOwnBackground: root._ownBackground(Plugins.active)
    readonly property bool useBackdropWallpaper: {
        const backdrop = (root.activeOwnBackground ?? Config.options?.background)?.backdrop
        return (backdrop?.enable ?? false) && (backdrop?.hideWallpaper ?? false)
    }
    function isBackdropTarget(target: string): bool { return target === "backdrop" || String(target).endsWith("-backdrop") }
    // The target a plain pick lands on is the picture on screen: the active family's own wallpaper while it keeps one
    // apart from the main, its backdrop while that replaces the wallpaper with a picture of its own.
    function familyTarget(): string {
        const own = root.activeOwnBackground
        const backdrop = (own ?? Config.options?.background)?.backdrop
        if (root.useBackdropWallpaper && !(backdrop?.useMainWallpaper ?? true))
            return own ? Plugins.active + "-backdrop" : "backdrop"
        return own && !(own.useMainWallpaper ?? true) ? Plugins.active : "main"
    }
    readonly property bool backdropOnlyShadowOverrideWanted: Config.ready && CompositorService.isNiri && useBackdropWallpaper
    property bool _backdropShadowSyncQueued: false

    function _scheduleBackdropShadowSync(): void {
        if (!Config.ready || !CompositorService.isNiri)
            return
        backdropShadowSyncTimer.restart()
    }

    onBackdropOnlyShadowOverrideWantedChanged: root._scheduleBackdropShadowSync()

    Connections {
        target: Config
        function onReadyChanged(): void {
            if (Config.ready)
                root._scheduleBackdropShadowSync()
        }
    }

    Timer {
        id: backdropShadowSyncTimer
        interval: 80
        repeat: false
        onTriggered: {
            // A Niri config edit: Umbriel's overview draws its own backdrop.
            if (!CompositorService.niriNative)
                return
            if (backdropShadowSyncProcess.running) {
                root._backdropShadowSyncQueued = true
                return
            }
            backdropShadowSyncProcess.command = [
                Quickshell.shellPath("scripts/lib/accel-run"),
                "niri-config",
                "sync-backdrop-overview-shadow",
                root.backdropOnlyShadowOverrideWanted ? "on" : "off"
            ]
            backdropShadowSyncProcess.running = true
        }
    }

    Process {
        id: backdropShadowSyncProcess
        onExited: (exitCode) => {
            if (exitCode !== 0)
                console.warn("Wallpapers: failed to sync Niri backdrop overview shadow")
            if (root._backdropShadowSyncQueued) {
                root._backdropShadowSyncQueued = false
                backdropShadowSyncTimer.restart()
            }
        }
    }

    readonly property string _mainWallpaperPathSetting: Config.ready ? (Config.options?.background?.wallpaperPath ?? "") : ""
    on_MainWallpaperPathSettingChanged: {
        root.clearWallpaperPreview()
        root._remember(root._mainWallpaperPathSetting)
    }

    // The last wallpapers set, newest first, kept in the state dir: Settings' Home lays them out to go back in one click.
    property var recentWallpapers: []
    readonly property int recentWallpapersMost: 8
    function _remember(raw: string): void {
        const path = FileUtils.trimFileProtocol(String(raw ?? ""))
        if (path.length === 0 || root.recentWallpapers[0] === path) return
        root.recentWallpapers = [path].concat(root.recentWallpapers.filter(entry => entry !== path)).slice(0, root.recentWallpapersMost)
        if (_recentWallpapersFile.loadedOnce) _recentWallpapersFile.setText(JSON.stringify(root.recentWallpapers))
    }
    FileView {
        id: _recentWallpapersFile
        property bool loadedOnce: false
        path: Directories.stateUserPath + "/recent-wallpapers.json"
        printErrors: false // missing on first run; onLoadFailed writes it
        onLoaded: {
            let list = []
            try { const read = JSON.parse(text()); if (Array.isArray(read)) list = read.map(String) } catch (e) {}
            // what was set before the file came in leads
            root.recentWallpapers = root.recentWallpapers.concat(list.filter(entry => !root.recentWallpapers.includes(entry))).slice(0, root.recentWallpapersMost)
            loadedOnce = true
            // later: stock Quickshell forgets a write started inside its own load signal
            Qt.callLater(() => root._remember(root._mainWallpaperPathSetting))
        }
        onLoadFailed: { loadedOnce = true; Qt.callLater(() => _recentWallpapersFile.setText(JSON.stringify(root.recentWallpapers))) }
    }

    // The files on screen now, watched by the desktop's own process: one that changes is read again, and one moved or
    // deleted outside iNiR gives way (every surface read a missing file: no colours, hundreds of "Cannot open"
    // warnings) to the main wallpaper, or the main one to the first picture of the wallpapers folder, else a bundled
    // one, and the person is told once.
    readonly property var shownPictures: {
        if (!Config.ready || !AwwwBackend.started) return []
        const own = root.activeOwnBackground
        const backdrop = (own ?? Config.options?.background)?.backdrop
        const paths = [root._mainWallpaperPathSetting]
        for (const name of root._allMonitorNames()) {
            paths.push(root.desktopWallpaperPath(name))
            if (backdrop?.enable ?? false)
                paths.push(root.currentWallpaperPathForTarget(own ? Plugins.active + "-backdrop" : "backdrop", name))
        }
        return Array.from(new Set(paths.map(path => FileUtils.trimFileProtocol(String(path ?? ""))).filter(path => path.startsWith("/"))))
    }
    onShownPicturesChanged: _pictureCheckTimer.restart()
    property var _changedPictures: ({})
    property var _goneTold: ({})
    property double _watchingSince: 0

    Variants {
        model: root.shownPictures
        FileView {
            required property string modelData
            path: modelData
            preload: false
            watchChanges: true
            printErrors: false
            onFileChanged: {
                root._changedPictures[modelData] = true
                _pictureCheckTimer.restart()
            }
        }
    }

    Timer {
        id: _pictureCheckTimer
        interval: 800
        onTriggered: {
            if (root.shownPictures.length === 0) return
            if (root._watchingSince === 0) root._watchingSince = Date.now()
            if (_pictureCheckProc.running) {
                restart()
                return
            }
            _pictureCheckProc.exec(["sh", "-c", 'for p; do [ -s "$p" ] || printf "%s\\n" "$p"; done', "sh"].concat(root.shownPictures))
        }
    }

    Process {
        id: _pictureCheckProc
        stdout: StdioCollector { id: _pictureCheckOut }
        onExited: {
            const gone = String(_pictureCheckOut.text ?? "").split("\n").filter(path => path.length > 0)
            const changed = Object.keys(root._changedPictures).filter(path => !gone.includes(path))
            root._changedPictures = ({})
            changed.forEach(path => root.refreshFile(path))
            if (gone.length === 0) return
            // A drive can be mounted after the session starts.
            if (Date.now() - root._watchingSince < 30000) _lateDrive.restart()
            else gone.forEach(path => root._pictureGone(path))
        }
    }
    Timer {
        id: _lateDrive
        interval: 10000
        onTriggered: _pictureCheckTimer.restart()
    }

    function _pictureGone(path: string): void {
        const is = value => FileUtils.trimFileProtocol(String(value ?? "")) === path
        const updates = {}
        const follow = (key, part) => {
            if (part && !(part.useMainWallpaper ?? true) && is(part.wallpaperPath)) updates[key + ".useMainWallpaper"] = true
        }
        const ownKey = Plugins.settingKey(Plugins.active, "wallpaper")
        follow("background.backdrop", Config.options?.background?.backdrop)
        if (ownKey.length > 0) {
            follow(ownKey, root.activeOwnBackground)
            follow(ownKey + ".backdrop", root.activeOwnBackground?.backdrop)
        }
        const entries = Config.options?.background?.wallpapersByMonitor ?? []
        if (entries.some(entry => entry && (is(entry.path) || is(entry.backdropPath))))
            updates["background.wallpapersByMonitor"] = entries.filter(entry => entry).map(entry => Object.assign({}, entry,
                is(entry.path) ? { path: "" } : {}, is(entry.backdropPath) ? { backdropPath: "" } : {}))
        Config.setNestedValues(updates)
        console.warn("[Wallpapers] wallpaper not found: " + path)
        if (!root._goneTold[path]) {
            root._goneTold[path] = true
            root._tell(Translation.tr("Wallpaper not found"),
                Translation.tr("%1 was moved or deleted. Pick another one in the wallpaper selector.").arg(FileUtils.fileNameForPath(path)))
        }
        if (is(root._mainWallpaperPathSetting) && !_replacementProc.running) {
            _replacementProc.path = path
            _replacementProc.exec(["sh", "-c",
                'for d; do find "$d" -maxdepth 1 -type f \\( -iname "*.png" -o -iname "*.jpg" -o -iname "*.jpeg" -o -iname "*.webp" \\) '
                + '2>/dev/null | sort | head -n 1 | grep . && exit 0; done; exit 1',
                "sh", FileUtils.trimFileProtocol(Directories.wallpapersPath),
                FileUtils.trimFileProtocol(Directories.assetsPath) + "/wallpapers"])
        }
    }
    function _tell(title: string, text: string): void {
        Quickshell.execDetached(["notify-send", "-a", "iNiR", "-i", "image-missing", title, text])
    }

    Process {
        id: _replacementProc
        property string path: ""
        stdout: StdioCollector { id: _replacementOut }
        onExited: {
            const replacement = String(_replacementOut.text ?? "").trim()
            if (replacement.length > 0 && FileUtils.trimFileProtocol(root._mainWallpaperPathSetting) === _replacementProc.path)
                root.apply(replacement)
        }
    }

    // What a picker aims at lasts while it is open: one left by a crash or by another family sent every later pick where
    // nobody saw it.
    function _forgetPickTarget(): void {
        if (!AwwwBackend.started || !Config.ready) return
        root.cancelWallpaperPreview()
        GlobalStates.wallpaperSelectionTarget = "main"
        Config.setNestedValue("wallpaperSelector.selectionTarget", "main")
    }
    Connections {
        target: Plugins
        function onActiveChanged(): void { root._forgetPickTarget() }
    }
    Connections {
        target: AwwwBackend
        function onStartedChanged(): void { root._forgetPickTarget() }
    }

    // Resolve the "main" wallpaper path — multi-monitor aware
    // When multi-monitor is enabled, uses the focused monitor's wallpaper
    // so Aurora blur/glass on all panels matches what's actually on screen.
    readonly property string _resolvedMainWallpaperPath: {
        if (WallpaperListener.multiMonitorEnabled) {
            const focused = WallpaperListener.getFocusedMonitor()
            if (focused) {
                const data = WallpaperListener.effectivePerMonitor[focused]
                if (data && data.path) return data.path
            }
        }
        return Config.options?.background?.wallpaperPath ?? ""
    }

    readonly property bool useBackdropForColors: Config.options?.appearance?.wallpaperTheming?.useBackdropForColors ?? false

    function currentThemingWallpaperPath(monitorName = ""): string {
        const targetMonitor = monitorName || (WallpaperListener.multiMonitorEnabled ? WallpaperListener.getFocusedMonitor() : "")
        const mainPath = currentMainWallpaperPath(targetMonitor)
        const familyMainPath = currentFamilyWallpaperPath(Plugins.active, targetMonitor)

        if (root.useBackdropWallpaper || root.useBackdropForColors) {
            if (root.activeOwnBackground) {
                const ownBackdrop = root.activeOwnBackground.backdrop ?? {}
                return (ownBackdrop.useMainWallpaper ?? true) ? familyMainPath : (ownBackdrop.wallpaperPath || familyMainPath)
            }

            const iiBackdrop = Config.options?.background?.backdrop ?? {}
            if (iiBackdrop.useMainWallpaper ?? true)
                return mainPath
            if (WallpaperListener.multiMonitorEnabled && targetMonitor) {
                const monitorData = WallpaperListener.effectivePerMonitor[targetMonitor] ?? null
                if (monitorData && monitorData.backdropPath)
                    return monitorData.backdropPath
            }
            return iiBackdrop.wallpaperPath || mainPath
        }

        return familyMainPath
    }

    readonly property string effectiveWallpaperPath: {
        return root.currentThemingWallpaperPath()
    }

    readonly property string effectiveWallpaperUrl: root.stillUrlFor(root.effectiveWallpaperPath)
    // The picture on show: the one a picker is trying on, until it is kept or put back.
    readonly property string shownWallpaperUrl: root.internalPreviewActive && !root.useBackdropWallpaper && !root.useBackdropForColors
        ? root.stillUrlFor(root.internalPreviewPath) : root.effectiveWallpaperUrl
    // The wallpaper is drawn as glyphs: the shell draws the picture itself, since the effect reads it.
    readonly property bool glyphs: Config.options?.background?.effects?.glyphs?.enable ?? false
    // One visible wallpaper publishes its phase and scene geometry per output. Render targets stay in their own windows.
    // The desktop owns playback. Secondary surfaces on that output can read
    // its native decoded frames instead of opening another decoder.
    property var videoSources: ({})
    function publishVideoSource(output: string, owner: Item): void {
        if (!output || videoSources[output] === owner) return
        videoSources = Object.assign({}, videoSources, { [output]: owner })
    }
    function clearVideoSource(output: string, owner: Item): void {
        if (videoSources[output] !== owner) return
        const next = Object.assign({}, videoSources)
        delete next[output]
        videoSources = next
    }

    property var glyphPhases: ({})
    function publishGlyphPhase(output: string, owner: Item, path: string, subject: string, clock: real,
            grow: real, moving: bool, scene: rect, frameChanged: bool): void {
        if (!output || !owner) return
        const previous = root.glyphPhases[output]
        if (!frameChanged && previous && previous.owner === owner && previous.path === path && previous.subject === subject
            && previous.moving === moving && previous.clock === clock && previous.grow === grow
            && previous.scene.x === scene.x && previous.scene.y === scene.y
            && previous.scene.width === scene.width && previous.scene.height === scene.height) return
        const next = Object.assign({}, root.glyphPhases)
        // Replicas need a new source sample only on a media frame, not on
        // changes to the clock, intro, or scene geometry.
        const frame = (previous?.frame ?? 0) + (frameChanged || previous?.owner !== owner || previous?.path !== path ? 1 : 0)
        next[output] = { owner: owner, path: path, subject: subject, clock: clock, grow: grow, moving: moving, scene: scene, frame: frame }
        root.glyphPhases = next
    }
    function clearGlyphPhase(output: string, owner: Item): void {
        if (root.glyphPhases[output]?.owner !== owner) return
        const next = Object.assign({}, root.glyphPhases)
        delete next[output]
        root.glyphPhases = next
    }

    // An image-safe URL for a wallpaper: the file itself, or a video's cached still frame.
    // Empty until that frame exists, so Image consumers never request a missing file.
    function stillUrlFor(path: string): string {
        const still = root.stillPathFor(path)
        const revision = root.stillRevision(path)
        return still.length > 0 && revision > 0 ? FileUtils.fileUrl(still) + "?" + revision : FileUtils.fileUrl(still)
    }
    function stillPathFor(path: string): string {
        const clean = FileUtils.trimFileProtocol(String(path ?? ""))
        if (!clean || !root.needsStill(clean)) return clean
        const frame = root.videoFirstFrames[clean]
        if (frame) return frame
        // Caching writes videoFirstFrames, which the calling binding just read: deferred, or it loops.
        Qt.callLater(root.ensureVideoFirstFrame, clean)
        return ""
    }
    // Videos, the one picture format the runtime's Qt cannot read, and pictures it was asked to read and could not (an
    // AVIF or HEIC saved as .jpg).
    function needsStill(path: string): bool {
        return root.isVideoFile(path) || /\.avif$/i.test(path) || root.unreadablePictures[path] === true
    }
    property var unreadablePictures: ({})
    property var _stillsMadeAgain: ({})
    function pictureUnreadable(path: string): void {
        const clean = FileUtils.trimFileProtocol(String(path ?? ""))
        if (!clean.startsWith("/")) return
        const owner = Object.keys(root.videoFirstFrames).find(source => root.videoFirstFrames[source] === clean)
        if (owner !== undefined) {
            if (root._stillsMadeAgain[owner]) return
            root._stillsMadeAgain[owner] = true
            root.ensureVideoFirstFrame(owner, true)
        } else if (!root.needsStill(clean)) {
            const next = Object.assign({}, root.unreadablePictures)
            next[clean] = true
            root.unreadablePictures = next
        }
    }

    // path -> how many times that file changed on disk since the shell started (or was picked again): the surfaces
    // that show it load it again.
    property var fileRevisions: ({})
    property var stillRevisions: ({})
    function stillRevision(path: string): int {
        const clean = FileUtils.trimFileProtocol(String(path ?? ""))
        return (root.needsStill(clean) ? root.stillRevisions : root.fileRevisions)[clean] ?? 0
    }
    function _countUp(revisions: var, path: string): var {
        return Object.assign({}, revisions, { [path]: (revisions[path] ?? 0) + 1 })
    }
    function refreshFile(path: string): void {
        const clean = FileUtils.trimFileProtocol(String(path ?? ""))
        if (!clean) return
        delete root._ffFailed[clean]
        for (const size of ["normal", "large", "x-large", "xx-large"])
            delete root._failedThumbnailOutputs[root.getExpectedThumbnailPath(clean, size)]
        if (root.unreadablePictures[clean]) {
            const readable = Object.assign({}, root.unreadablePictures)
            delete readable[clean]
            root.unreadablePictures = readable
        }
        root.fileRevisions = root._countUp(root.fileRevisions, clean)
        if (root.needsStill(clean)) {
            root.ensureVideoFirstFrame(clean, true)
            const failures = Object.assign({}, root._videoPlaybackFailures)
            Object.keys(failures).filter(key => key.startsWith(clean + "@")).forEach(key => delete failures[key])
            root._videoPlaybackFailures = failures
            const copies = Object.assign({}, root.videoPlaybackCopies)
            Object.keys(copies).filter(key => key.startsWith(clean + "@")).forEach(key => delete copies[key])
            root.videoPlaybackCopies = copies
        }
    }

    onEffectiveWallpaperUrlChanged: {
        if (root._debugWallpaperUrls) {
            console.log("[Wallpapers] effectiveWallpaperPath=", root.effectiveWallpaperPath)
            console.log("[Wallpapers] effectiveWallpaperUrl=", root.effectiveWallpaperUrl)
        }
        // Schedule a deferred GC pass to reclaim orphaned pixmaps/textures
        // from the previous wallpaper.  The delay gives the scene graph one
        // frame to drop references before we collect.
        _gcTimer.restart()
    }

    Timer {
        id: _gcTimer
        interval: 2000
        onTriggered: gc()
    }

    // Whether a live wallpaper may animate on an output: "never" pauses nothing,
    // "fullscreen" pauses behind a fullscreen window, "covered" also once tiled windows span the output.
    readonly property string videoPauseMode: Config.options?.background?.videoPause ?? "covered"
    readonly property bool jayGeometryDemand: CompositorService.isJay && root.videoPauseMode === "covered"
        && (Config.options?.background?.enableAnimation ?? true) && Quickshell.screens.some(screen => {
            const path = root.currentMainWallpaperPath(screen.name)
            return root.isVideoFile(path) || path.toLowerCase().endsWith(".gif")
        })
    onJayGeometryDemandChanged: CompositorService.setJayGeometryConsumer("wallpaper", root.jayGeometryDemand)
    function videoMotionAllowedOn(outputName: string): bool {
        if (root.videoPauseMode === "never") return true
        const output = String(outputName ?? "")
        if (output.length > 0 ? GameMode.hasFullscreenOnOutput(output) : GameMode.hasVisibleFullscreenWindow) return false
        return root.videoPauseMode !== "covered" || !(output.length > 0 && CompositorService.activeWorkspaceCovers(output))
    }

    // ── Video first-frame system ──────────────────────────────────────────
    // Generates and caches first-frame JPGs for video wallpapers
    readonly property string _videoThumbDir: {
        return Directories.genericCachePath + "/quickshell/video_thumbnails"
    }

    property var videoFirstFrames: ({})

    function isVideoFile(path: string): bool {
        if (!path) return false
        const lp = path.toLowerCase()
        return lp.endsWith(".mp4") || lp.endsWith(".webm") || lp.endsWith(".mkv") || lp.endsWith(".avi") || lp.endsWith(".mov")
    }

    function getVideoFirstFramePath(videoPath: string): string {
        if (!videoPath) return ""
        return root.videoFirstFrames[videoPath] ?? ""
    }

    property var _ffPending: ({})

    // The one still a video has, wherever it shows: switchwall writes the same file for theming.
    function videoFramePath(videoPath: string): string {
        const clean = FileUtils.trimFileProtocol(String(videoPath ?? ""))
        return clean ? root._videoThumbDir + "/" + Qt.md5(clean) + ".jpg" : ""
    }

    function ensureVideoFirstFrame(videoPath: string, replace = false) {
        if (!videoPath || !root.needsStill(videoPath)) return
        if (root._ffPending[videoPath]) {
            if (replace) root._ffPending[videoPath] = "again"
            return
        }
        // A video that would not give a frame is not asked again this session, unless replaced.
        if (!replace && (root.videoFirstFrames[videoPath] || root._ffFailed[videoPath])) return

        root._ffPending[videoPath] = true
        root._ffQueue.push({ videoPath: videoPath, outputPath: root.videoFramePath(videoPath), replace: replace })
        if (!_ffGenProc.running) _processNextFF()
    }

    // A cache check may reject a JPEG already known to the session. Queue
    // one replacement, but never retry a failed or running decode each tick.
    function ensureVideoThumbnail(videoPath: string): void {
        if (!videoPath || root._ffPending[videoPath] || root._ffFailed[videoPath]) return
        if (root.videoFirstFrames[videoPath]) root.refreshFile(videoPath)
        else root.ensureVideoFirstFrame(videoPath)
    }

    function _cacheFirstFrame(videoPath: string, imagePath: string) {
        const copy = Object.assign({}, root.videoFirstFrames)
        copy[videoPath] = imagePath
        root.videoFirstFrames = copy

        if (root._debugWallpaperUrls) {
            console.log("[Wallpapers] Cached first-frame:", videoPath, "->", imagePath)
        }
    }

    property var _ffQueue: []
    property var _ffFailed: ({})

    function _processNextFF() {
        if (_ffGenProc.running || root._ffQueue.length === 0) return
        const item = root._ffQueue.shift()
        _ffGenProc._videoPath = item.videoPath
        _ffGenProc._outputPath = item.outputPath
        _ffGenProc.command = [Quickshell.shellPath("scripts/videos/video-still.sh")]
            .concat(item.replace ? ["--again"] : [])
            .concat([item.videoPath, item.outputPath])
        _ffGenProc.running = true
    }

    Process {
        id: _ffGenProc
        property string _videoPath
        property string _outputPath
        onExited: (exitCode) => {
            const videoPath = _ffGenProc._videoPath
            const again = root._ffPending[videoPath] === "again"
            delete root._ffPending[videoPath]
            if (again) {
                root.ensureVideoFirstFrame(videoPath, true)
            } else if (exitCode === 0) {
                delete root._ffFailed[videoPath]
                if (root.videoFirstFrames[videoPath])
                    root.stillRevisions = root._countUp(root.stillRevisions, videoPath)
                root._cacheFirstFrame(videoPath, _ffGenProc._outputPath)
                root.rememberThumbnail(_ffGenProc._outputPath)
                root.thumbnailGeneratedFile(videoPath)
            } else {
                root._ffFailed[videoPath] = true
                if (exitCode !== 2 && videoPath === FileUtils.trimFileProtocol(root.desktopWallpaperPath()))
                    root._tell(Translation.tr("This wallpaper cannot be read"),
                        Translation.tr("%1 is damaged or not a picture. Pick another one in the wallpaper selector.")
                            .arg(FileUtils.fileNameForPath(videoPath)))
            }
            root._processNextFF()
        }
    }
    // ── End video first-frame system ──────────────────────────────────────

    // A live wallpaper is decoded no larger than it is drawn: a 4K file behind a 1080p output, or
    // under blurred glass, plays from a cached copy at that height. Copies for glass-sized
    // consumers also drop to 30 fps: each of their frames redraws the whole chassis window.
    // A reader that samples it at its own pace (glyphs, 15 a second) asks for that rate: every frame
    // decoded beyond it was a frame uploaded and a window redrawn for nothing.
    readonly property string _videoPlaybackDir: {
        return Directories.genericCachePath + "/quickshell/video_playback"
    }
    readonly property var _videoPlaybackHeights: [360, 540, 720, 1080, 1440, 2160]
    // key -> "" while checking, "building" while the copy is made, the path to play, or "original"
    property var videoPlaybackCopies: ({})
    property var _videoPlaybackQueue: []
    property var _videoCheckQueue: []
    // One requested recipe per live player, shared by all equivalent players.
    // Only pending work has a consumer lifetime; complete on-disk copies keep
    // their normal cache lifetime.
    readonly property var _videoPlaybackDemand: new Map()

    function videoPlaybackRequest(path: string, height: int, fps = 0, glyph = false): var {
        const clean = FileUtils.trimFileProtocol(String(path ?? ""))
        if (!clean || !root.isVideoFile(clean) || height <= 0) return null
        const tier = root._videoPlaybackHeights.find(h => h >= height) ?? 0
        if (!tier) return null
        const rate = fps > 0 ? fps : tier <= 540 ? 30 : 0
        return root._videoPlaybackJob(clean, tier, rate, glyph)
    }

    function videoPlaybackPath(path: string, height: int, fps = 0, glyph = false): string {
        const clean = FileUtils.trimFileProtocol(String(path ?? ""))
        const job = root.videoPlaybackRequest(clean, height, fps, glyph)
        if (!job) return clean
        const state = root.videoPlaybackCopies[job.key]
        if (state === undefined || state === "") return ""
        if (state === "building") return glyph ? "" : clean
        if (state === "original") return clean
        return state
    }

    function _sameVideoJob(a: var, b: var): bool {
        return !!a && !!b && a.key === b.key && a.revision === b.revision
    }

    function _videoJobNeeded(job: var): bool {
        for (const wanted of root._videoPlaybackDemand.values())
            if (root._sameVideoJob(wanted, job)) return true
        return false
    }

    function _discardVideoJob(job: var): void {
        if (!root._videoJobCurrent(job) || root._videoJobNeeded(job)
            || root._sameVideoJob(_videoCheckProc.job, job) || root._sameVideoJob(_videoPlaybackProc.job, job)) return
        const state = root.videoPlaybackCopies[job.key]
        if (state !== "" && state !== "building") return
        const copies = Object.assign({}, root.videoPlaybackCopies)
        delete copies[job.key]
        root.videoPlaybackCopies = copies
    }

    function setVideoPlaybackDemand(owner: var, job: var): void {
        const previous = root._videoPlaybackDemand.get(owner)
        if (root._sameVideoJob(previous, job)) return
        if (job) root._videoPlaybackDemand.set(owner, job)
        else root._videoPlaybackDemand.delete(owner)
        if (previous && !root._videoJobNeeded(previous)) {
            root._videoCheckQueue = root._videoCheckQueue.filter(queued => !root._sameVideoJob(queued, previous))
            root._videoPlaybackQueue = root._videoPlaybackQueue.filter(queued => !root._sameVideoJob(queued, previous))
            root._discardVideoJob(previous)
        }
        root._cancelObsoleteVideoJob(_videoCheckProc)
        root._cancelObsoleteVideoJob(_videoPlaybackProc)
        if (job) root._requestVideoPlaybackCopy(job)
    }

    // The worker owns its decoder and staging directory. New native workers
    // observe stdin as a cancellation pipe, reap their decoder, and return 6.
    // Older workers ignore the byte and finish normally; never kill them
    // externally and leave their ffmpeg child behind.
    function _cancelObsoleteVideoJob(worker: var): void {
        if (!worker.job || !worker.running || worker.cancelSent) return
        if (root._videoJobCurrent(worker.job) && root._videoJobNeeded(worker.job)) return
        worker.cancelSent = true
        worker.write("cancel\n")
    }

    function _videoJobCancelled(job: var, checking: bool): void {
        if (!root._videoJobCurrent(job)) return
        if (root._videoJobNeeded(job)) {
            // A reader can return while cancellation is in flight. Keep the
            // same recipe (including a forced rebuild) and restart it.
            if (checking) root._videoCheckQueue.unshift(job)
            else root._videoPlaybackQueue.push(job)
        } else root._discardVideoJob(job)
    }

    function _setVideoPlaybackState(key: string, state: string): void {
        const copy = Object.assign({}, root.videoPlaybackCopies)
        copy[key] = state
        root.videoPlaybackCopies = copy
    }

    function _videoPlaybackJob(path: string, tier: int, fps: int, glyph: bool): var {
        return { key: path + "@" + tier + "@" + fps + (glyph ? "@glyph" : ""), path: path, tier: tier, fps: fps, glyph: glyph,
            revision: root.fileRevisions[path] ?? 0, output: root._videoPlaybackDir + "/" + Qt.md5(path) + "-" + tier + (fps > 0 ? "-" + fps : "") + (glyph ? "-glyph" : "") + ".mp4" }
    }

    function _requestVideoPlaybackCopy(job: var): void {
        if (!root._videoJobCurrent(job) || !root._videoJobNeeded(job)) return
        if (root.videoPlaybackCopies[job.key] !== undefined) return
        root._setVideoPlaybackState(job.key, "")
        root._videoCheckQueue.push(job)
        root._runVideoChecks()
    }

    // A player could not open the copy (removed, cut short): it is made again once, and the file itself plays meanwhile.
    property var _videoPlaybackFailures: ({})
    function videoPlaybackFailed(path: string, height: int, fps = 0, glyph = false): void {
        const clean = FileUtils.trimFileProtocol(String(path ?? ""))
        const tier = root._videoPlaybackHeights.find(h => h >= height) ?? 0
        if (!clean || !tier) return
        const job = root._videoPlaybackJob(clean, tier, fps > 0 ? fps : tier <= 540 ? 30 : 0, glyph)
        if (!root._videoJobNeeded(job)) return
        const state = root.videoPlaybackCopies[job.key]
        if (state === "building" || state === "original") return
        if (root._videoPlaybackFailures[job.key]) {
            root._setVideoPlaybackState(job.key, "original")
            return
        }
        root._videoPlaybackFailures[job.key] = true
        root._setVideoPlaybackState(job.key, "building")
        root._videoPlaybackQueue.push(Object.assign(job, { again: true }))
        root._runVideoPlaybackQueue()
    }

    function _videoJobCurrent(job: var): bool {
        return !!job && job.revision === (root.fileRevisions[job.path] ?? 0)
    }

    function _runVideoChecks(): void {
        // Claim synchronously. Process.running changes only after the deferred
        // spawn, so it cannot serve as a reservation for the next request.
        if (_videoCheckProc.job !== null) return
        while (root._videoCheckQueue.length > 0) {
            const job = root._videoCheckQueue.shift()
            if (!root._videoJobCurrent(job) || !root._videoJobNeeded(job)) {
                root._discardVideoJob(job)
                continue
            }
            _videoCheckProc.job = job
            _videoCheckProc.cancelSent = false
            _videoCheckProc.command = [root._videoPlaybackScript, "--check", job.path, job.output, String(job.tier), String(job.fps)].concat(job.glyph ? ["glyph"] : [])
            _videoCheckProc.running = true
            return
        }
    }

    function _runVideoPlaybackQueue(): void {
        if (_videoPlaybackProc.job !== null) return
        // The latest one asked for is the one on screen.
        while (root._videoPlaybackQueue.length > 0) {
            const job = root._videoPlaybackQueue.pop()
            if (!root._videoJobCurrent(job) || !root._videoJobNeeded(job)) {
                root._discardVideoJob(job)
                continue
            }
            _videoPlaybackProc.job = job
            _videoPlaybackProc.cancelSent = false
            _videoPlaybackProc.command = [root._videoPlaybackScript].concat(job.again ? ["--again"] : [])
                .concat([job.path, job.output, String(job.tier), String(job.fps)].concat(job.glyph ? ["glyph"] : []))
            _videoPlaybackProc.running = true
            return
        }
    }

    readonly property string _videoPlaybackScript: `${FileUtils.trimFileProtocol(Directories.scriptPath)}/videos/video-playback-copy.sh`

    // Looking for a copy never waits behind a copy being made: until it answers there is nothing to play.
    Process {
        id: _videoCheckProc
        property var job: null
        property bool cancelSent: false
        stdinEnabled: true
        environment: ({ INIR_VIDEO_CANCEL_STDIN: "1" })
        onStarted: root._cancelObsoleteVideoJob(_videoCheckProc)
        onExited: exitCode => {
            const job = _videoCheckProc.job
            _videoCheckProc.job = null
            if (!root._videoJobCurrent(job)) { root._runVideoChecks(); return }
            if (exitCode === 6) {
                root._videoJobCancelled(job, true)
            } else if (exitCode === 1) {
                if (root._videoJobNeeded(job)) {
                    root._setVideoPlaybackState(job.key, "building")
                    root._videoPlaybackQueue.push(job)
                    root._runVideoPlaybackQueue()
                } else root._discardVideoJob(job)
            } else {
                root._setVideoPlaybackState(job.key, exitCode === 0 ? job.output : "original")
            }
            root._runVideoChecks()
        }
    }

    Process {
        id: _videoPlaybackProc
        property var job: null
        property bool cancelSent: false
        stdinEnabled: true
        environment: ({ INIR_VIDEO_CANCEL_STDIN: "1" })
        onStarted: root._cancelObsoleteVideoJob(_videoPlaybackProc)
        onExited: exitCode => {
            const job = _videoPlaybackProc.job
            _videoPlaybackProc.job = null
            if (exitCode === 6)
                root._videoJobCancelled(job, false)
            else if (root._videoJobCurrent(job))
                root._setVideoPlaybackState(job.key, exitCode === 0 ? job.output : "original")
            root._runVideoPlaybackQueue()
        }
    }

    property string thumbgenScriptPath: `${FileUtils.trimFileProtocol(Directories.scriptPath)}/thumbnails/thumbgen-venv.sh`
    property string generateThumbnailsMagickScriptPath: `${FileUtils.trimFileProtocol(Directories.scriptPath)}/thumbnails/generate-thumbnails-magick.sh`
    
    // Calculate standard Freedesktop thumbnail path
    // size: "normal" (128), "large" (256), "x-large" (512), "xx-large" (1024)
    function getExpectedThumbnailPath(filePath: string, size = "large"): string {
        if (!filePath) return ""
        // Ensure path is absolute and clean
        let cleanPath = FileUtils.trimFileProtocol(filePath)
        if (!cleanPath.startsWith("/")) cleanPath = Quickshell.env("PWD") + "/" + cleanPath
        
        // Freedesktop hashes the URI with uppercase percent-encoded UTF-8 bytes.
        const encodedParts = cleanPath.split("/").map(part =>
            encodeURIComponent(part).replace(/[!'()*]/g, c => "%" + c.charCodeAt(0).toString(16).toUpperCase()))
        const md5Hash = Qt.md5("file://" + encodedParts.join("/"))
        return `${Directories.genericCachePath}/thumbnails/${size}/${md5Hash}.png`
    }

    property alias directory: folderModel.folder
    readonly property string effectiveDirectory: FileUtils.trimFileProtocol(folderModel.folder.toString())
    property url defaultFolder: Qt.resolvedUrl(Directories.wallpapersPath)
    // Qt lists the working directory for a folder that isn't there: the model starts on the shipped wallpapers and
    // moves to the person's folder once setDirectory finds it
    onDefaultFolderChanged: defaultFolderMove.restart()
    Component.onCompleted: defaultFolderMove.restart()

    // one validateDirProc runs at a time: the start and Config's first load must not race it
    Timer {
        id: defaultFolderMove
        interval: 50
        onTriggered: root.setDirectory(root.defaultFolder)
    }
    property alias folderModel: folderModel
    property bool _folderModelTransitioning: false
    readonly property bool folderModelReady: !root._folderModelTransitioning
        && folderModel.status === FolderListModel.Ready
    property string searchQuery: ""
    readonly property list<string> extensions: ["jpg", "jpeg", "png", "webp", "avif", "bmp", "svg", "gif", "mp4", "webm", "mkv", "avi", "mov"]
    property list<string> wallpapers: []
    property list<string> folders: []
    property int _wallpaperCacheIndex: 0
    readonly property bool thumbnailGenerationRunning: thumbgenProc.running || thumbgenFallbackProc.running
    property real thumbnailGenerationProgress: 0
    property var _knownThumbnailOutputs: ({})

    signal changed()
    signal folderChanged()
    signal thumbnailGenerated(directory: string)
    signal thumbnailGeneratedFile(filePath: string)

    function hasKnownThumbnail(outputPath: string): bool {
        const normalizedPath = FileUtils.trimFileProtocol(String(outputPath ?? ""))
        return normalizedPath.length > 0 && !!root._knownThumbnailOutputs[normalizedPath]
    }

    function rememberThumbnail(outputPath: string): void {
        const normalizedPath = FileUtils.trimFileProtocol(String(outputPath ?? ""))
        if (!normalizedPath || root._knownThumbnailOutputs[normalizedPath]) return
        const nextKnown = Object.assign({}, root._knownThumbnailOutputs)
        nextKnown[normalizedPath] = true
        root._knownThumbnailOutputs = nextKnown
    }

    function forgetThumbnail(outputPath: string): void {
        const normalizedPath = FileUtils.trimFileProtocol(String(outputPath ?? ""))
        if (!normalizedPath || !root._knownThumbnailOutputs[normalizedPath]) return
        const nextKnown = Object.assign({}, root._knownThumbnailOutputs)
        delete nextKnown[normalizedPath]
        root._knownThumbnailOutputs = nextKnown
    }

    // Sources the generator could not turn into a thumbnail this session. Asking again would only
    // spawn the same failing magick/ffmpeg every time a tile reloads.
    property var _failedThumbnailOutputs: ({})
    function thumbnailFailed(outputPath: string): bool {
        return !!root._failedThumbnailOutputs[FileUtils.trimFileProtocol(String(outputPath ?? ""))]
    }

    // Validate visible tiles in one process per batch, not one per image.
    // Old accelerators return help for unknown commands, so require the JSON
    // envelope before using the native result.
    signal thumbnailsChecked(var found)
    property var _thumbnailCheckQueue: ({})
    property int _thumbnailCheckRetryMs: 0
    property bool _thumbnailNativeAvailable: true
    property bool _thumbnailMediaCacheSupported: true
    readonly property bool _thumbnailGalleryOpen: GlobalStates.wallpaperSelectorOpen
        || GlobalStates.wallpaperLauncherOpen || GlobalStates.coverflowSelectorOpen
    property var _thumbnailSourceStamps: ({})
    signal thumbnailRefreshRequested()
    on_ThumbnailGalleryOpenChanged: if (!root._thumbnailGalleryOpen) root._thumbnailSourceStamps = ({})
    Timer {
        interval: 2500
        repeat: true
        running: root._thumbnailGalleryOpen && root._thumbnailNativeAvailable
        onTriggered: {
            if (!root.thumbnailGenerationRunning && !thumbnailCheckProc.running
                && Object.keys(root._thumbnailCheckQueue).length === 0)
                root.thumbnailRefreshRequested()
        }
    }

    function requestThumbnailCheck(outputPath: string, sourcePath = ""): void {
        const normalizedPath = FileUtils.trimFileProtocol(String(outputPath ?? ""))
        if (!normalizedPath) return
        let source = FileUtils.trimFileProtocol(String(sourcePath ?? ""))
        if (source && !source.startsWith("/")) source = Quickshell.env("PWD") + "/" + source
        root._thumbnailCheckQueue[normalizedPath] = source
        if (!thumbnailCheckProc.running && !thumbnailCheckRetry.running) thumbnailCheckFlush.restart()
    }
    function _runThumbnailCheck(): void {
        if (thumbnailCheckProc.running) return
        const paths = Object.keys(root._thumbnailCheckQueue).slice(0, 400)
        if (paths.length === 0) return
        const pairs = paths.map(path => [root._thumbnailCheckQueue[path], path])
        paths.forEach(path => delete root._thumbnailCheckQueue[path])
        thumbnailCheckProc.pairs = pairs
        thumbnailCheckProc.finished = false
        thumbnailCheckProc.legacy = !root._thumbnailNativeAvailable
        if (thumbnailCheckProc.legacy)
            thumbnailCheckProc.command = ["sh", "-c", 'i=0; for p; do [ -s "$p" ] && printf "%s\\n" "$i"; i=$((i+1)); done; echo __done__', "sh"].concat(paths)
        else {
            const command = [Quickshell.shellPath("scripts/lib/accel-run"), "thumbgen-check"]
            pairs.forEach(pair => command.push(!root._thumbnailMediaCacheSupported && pair[1].endsWith(".jpg") ? "" : pair[0], pair[1]))
            thumbnailCheckProc.command = command
        }
        thumbnailCheckProc.running = true
    }
    function _restoreThumbnailChecks(pairs: var): void {
        pairs.forEach(pair => {
            if (root._thumbnailCheckQueue[pair[1]] === undefined)
                root._thumbnailCheckQueue[pair[1]] = pair[0]
        })
    }
    function _requeueThumbnailCheck(pairs: var): void {
        root._restoreThumbnailChecks(pairs)
        root._thumbnailCheckRetryMs = Math.min(8000, Math.max(1000, root._thumbnailCheckRetryMs * 2))
        thumbnailCheckRetry.interval = root._thumbnailCheckRetryMs
        thumbnailCheckRetry.restart()
    }
    Timer { id: thumbnailCheckFlush; interval: 40; onTriggered: root._runThumbnailCheck() }
    Timer { id: thumbnailCheckRetry; onTriggered: root._runThumbnailCheck() }
    Process {
        id: thumbnailCheckProc
        property var pairs: []
        property bool legacy: false
        property bool finished: false
        stdout: StdioCollector { id: thumbnailCheckOutput }
        onExited: (exitCode, exitStatus) => {
            thumbnailCheckProc.finished = true
            const pairs = thumbnailCheckProc.pairs
            const paths = pairs.map(pair => pair[1])
            let found = null
            let sources = null
            let mediaCache = false
            if (thumbnailCheckProc.legacy) {
                const lines = thumbnailCheckOutput.text.split("\n")
                if (exitCode === 0 && lines.includes("__done__")) {
                    found = {}
                    paths.forEach((path, i) => found[path] = lines.includes(String(i)))
                }
            } else if (exitCode === 0 || exitCode === 127) {
                try {
                    const result = JSON.parse(thumbnailCheckOutput.text)
                    found = result?.found ?? null
                    sources = result?.sources ?? null
                    mediaCache = result?.mediaCache === 1
                } catch (e) {}
                if (!found || !paths.every(path => typeof found[path] === "string" || found[path] === false)) {
                    root._thumbnailNativeAvailable = false
                    root._thumbnailMediaCacheSupported = false
                    root._restoreThumbnailChecks(pairs)
                    thumbnailCheckFlush.restart()
                    return
                }
            }
            if (!found) {
                root._requeueThumbnailCheck(pairs)
                return
            }
            root._thumbnailCheckRetryMs = 0
            // The preceding accelerator validates PNGs but not JPEG records.
            // Retry those checks as existence-only, preserving its PNG support.
            if (!thumbnailCheckProc.legacy && root._thumbnailMediaCacheSupported && !mediaCache) {
                root._thumbnailMediaCacheSupported = false
                pairs.filter(pair => pair[1].endsWith(".jpg")).forEach(pair => {
                    root._restoreThumbnailChecks([pair])
                    delete found[pair[1]]
                })
            }
            const nextKnown = Object.assign({}, root._knownThumbnailOutputs)
            const refreshed = new Set()
            pairs.forEach(pair => {
                const source = pair[0], path = pair[1]
                // A newer request for this path arrived while the check ran.
                if (root._thumbnailCheckQueue[path] !== undefined) {
                    delete found[path]
                    return
                }
                if (root._thumbnailGalleryOpen && sources && source && sources[source] !== undefined) {
                    const stamp = sources[source]
                    const before = root._thumbnailSourceStamps[source]
                    const revision = root.fileRevisions[source] ?? 0
                    if (before && before.stamp !== stamp && before.revision === revision && !refreshed.has(source)) {
                        refreshed.add(source)
                        root.refreshFile(source)
                    }
                    root._thumbnailSourceStamps[source] = { stamp: stamp, revision: root.fileRevisions[source] ?? 0 }
                }
                if (found[path]) {
                    nextKnown[path] = true
                    if (mediaCache && path.endsWith(".jpg") && source && !root.videoFirstFrames[source])
                        root._cacheFirstFrame(source, path)
                } else delete nextKnown[path]
            })
            root._knownThumbnailOutputs = nextKnown
            root.thumbnailsChecked(found)
            if (Object.keys(root._thumbnailCheckQueue).length > 0) thumbnailCheckFlush.restart()
        }
        // Out of descriptors or processes, the check never starts and never exits: try it later.
        onRunningChanged: if (!running) thumbnailCheckStartGuard.restart()
    }
    Timer {
        id: thumbnailCheckStartGuard
        interval: 0
        onTriggered: if (!thumbnailCheckProc.finished) root._requeueThumbnailCheck(thumbnailCheckProc.pairs)
    }

    function load() {}
    function refresh() {} // Compatibility - FolderListModel auto-refreshes

    function _beginFolderModelTransition(): void {
        root._folderModelTransitioning = true
    }

    function _scheduleFolderModelTransitionEnd(): void {
        if (folderModel.status === FolderListModel.Ready)
            folderModelTransitionTimer.restart()
    }

    property bool _atStart: true

    function _setFolderModelDirectory(path: url): void {
        root._beginFolderModelTransition()
        root.directory = path
        if (root._atStart) {
            // Back never returns to the folder the model started on
            folderModel.folderHistory = [folderModel.folder]
            folderModel.currentFolderHistoryIndex = 0
            root._atStart = false
        }
        root._scheduleFolderModelTransitionEnd()
    }

    function rebuildWallpapersCache(): void {
        root.wallpapers = []
        root.folders = []
        root._wallpaperCacheIndex = 0
        wallpaperCacheTimer.restart()
    }

    function appendWallpapersCacheBatch(): void {
        const nextBatch = root.wallpapers.slice()
        const nextFolders = root.folders.slice()
        const batchEnd = Math.min(folderModel.count, root._wallpaperCacheIndex + 64)
        for (let i = root._wallpaperCacheIndex; i < batchEnd; i++) {
            const path = folderModel.get(i, "filePath") || FileUtils.trimFileProtocol(folderModel.get(i, "fileURL"))
            if (!path || !path.length)
                continue
            if (folderModel.get(i, "fileIsDir"))
                nextFolders.push(path)
            else
                nextBatch.push(path)
        }
        if (nextFolders.length !== root.folders.length) {
            nextFolders.sort((a, b) => FileUtils.fileNameForPath(a).toLowerCase().localeCompare(FileUtils.fileNameForPath(b).toLowerCase()))
            root.folders = nextFolders
        }
        root.wallpapers = nextBatch
        root._wallpaperCacheIndex = batchEnd
        if (root._wallpaperCacheIndex < folderModel.count)
            wallpaperCacheTimer.restart()
    }

    function currentMainWallpaperPath(monitorName = ""): string {
        const targetMonitor = monitorName || (WallpaperListener.multiMonitorEnabled ? WallpaperListener.getFocusedMonitor() : "")
        if (WallpaperListener.multiMonitorEnabled && targetMonitor) {
            const data = WallpaperListener.effectivePerMonitor[targetMonitor] ?? null
            if (data && data.path)
                return data.path
        }
        return Config.options?.background?.wallpaperPath ?? ""
    }

    function currentFamilyWallpaperPath(id: string, monitorName = ""): string {
        const mainPath = currentMainWallpaperPath(monitorName)
        const own = root._ownBackground(id)
        return !own || (own.useMainWallpaper ?? true) ? mainPath : (own.wallpaperPath || mainPath)
    }

    // The image the desktop actually shows on an output: the backdrop's when it replaces the wallpaper
    // ("show only the backdrop", ii and iRiS), the active family's own when it keeps one (an output's own picture
    // still wins, as on its desktop), the main wallpaper otherwise. Glass, Lume and the rest screens read this one,
    // or they show a wallpaper nobody sees.
    readonly property bool desktopShowsBackdrop: root.useBackdropWallpaper
    readonly property var desktopBackdropOptions: (root.activeOwnBackground ?? Config.options?.background)?.backdrop ?? ({})
    readonly property real desktopDim: root.desktopShowsBackdrop
        ? Math.max(0, Math.min(1, Number(root.desktopBackdropOptions.dim ?? 0) / 100)) : 0
    readonly property real desktopSaturation: root.desktopShowsBackdrop ? Number(root.desktopBackdropOptions.saturation ?? 0) : 0
    readonly property real desktopContrast: root.desktopShowsBackdrop ? Number(root.desktopBackdropOptions.contrast ?? 0) : 0
    function desktopWallpaperPath(monitorName = ""): string {
        if (root.desktopShowsBackdrop)
            return currentWallpaperPathForTarget(root.activeOwnBackground ? Plugins.active + "-backdrop" : "backdrop", monitorName)
        const own = root.activeOwnBackground
        const outputOwn = WallpaperListener.multiMonitorEnabled && monitorName
            ? (WallpaperListener.effectivePerMonitor[monitorName]?.path ?? "") : ""
        if (own && !(own.useMainWallpaper ?? true) && !outputOwn)
            return own.wallpaperPath || currentMainWallpaperPath(monitorName)
        return currentMainWallpaperPath(monitorName)
    }

    function currentWallpaperPathForTarget(target = "main", monitorName = ""): string {
        const normalizedTarget = target && target.length > 0 ? target : "main"
        const mainPath = currentMainWallpaperPath(monitorName)

        switch (normalizedTarget) {
        case "backdrop": {
            const iiBackdrop = Config.options?.background?.backdrop ?? {}
            const useMainWallpaper = iiBackdrop.useMainWallpaper ?? true
            if (useMainWallpaper)
                return mainPath
            if (WallpaperListener.multiMonitorEnabled && monitorName) {
                const monitorData = WallpaperListener.effectivePerMonitor[monitorName] ?? null
                if (monitorData && monitorData.backdropPath)
                    return monitorData.backdropPath
            }
            return iiBackdrop.wallpaperPath || mainPath
        }
        default: {
            const family = normalizedTarget.replace(/-backdrop$/, "")
            const own = root._ownBackground(family)
            if (!own)
                return mainPath
            const familyMain = currentFamilyWallpaperPath(family, monitorName)
            if (family === normalizedTarget)
                return familyMain
            const ownBackdrop = own.backdrop ?? {}
            if (ownBackdrop.useMainWallpaper ?? true)
                return familyMain
            if (WallpaperListener.multiMonitorEnabled && monitorName) {
                const monitorData = WallpaperListener.effectivePerMonitor[monitorName] ?? null
                if (monitorData && monitorData.backdropPath)
                    return monitorData.backdropPath
            }
            return ownBackdrop.wallpaperPath || familyMain
        }
        }
    }

    function isCurrentWallpaperPath(path: string, target = "main", monitorName = ""): bool {
        const currentPath = FileUtils.trimFileProtocol(String(currentWallpaperPathForTarget(target, monitorName) ?? ""))
        const normalizedPath = FileUtils.trimFileProtocol(String(path ?? ""))
        return currentPath.length > 0 && currentPath === normalizedPath
    }

    function _applyRequestKey(path: string, darkMode: bool, noSwitch: bool): string {
        return [noSwitch ? "noswitch" : "switch", FileUtils.trimFileProtocol(String(path ?? "")), darkMode ? "dark" : "light"].join("|")
    }

    function _allMonitorNames(): var {
        const names = []
        for (const screen of Quickshell.screens) {
            const name = WallpaperListener.getMonitorName(screen)
            if (name && name.length > 0)
                names.push(name)
        }
        return names
    }

    function _transitionTargetMonitors(monitorName = ""): var {
        if (monitorName && monitorName.length > 0)
            return [monitorName]
        return _allMonitorNames()
    }

    function _wallpaperTransitionSettleMs(): int {
        return Math.max(
            AwwwBackend.active ? (AwwwBackend.transitionDurationMs + 400) : 0,
            root.transitionMs
        )
    }

    function requestWallpaperBlurTransition(monitorName = ""): void {
        root.wallpaperBlurTransitionRequested(_transitionTargetMonitors(monitorName), _wallpaperTransitionSettleMs())
    }

    function _runWallpaperScript(path: string, darkMode: bool, noSwitch: bool): void {
        const normalizedPath = FileUtils.trimFileProtocol(String(path ?? ""))
        if (!normalizedPath || normalizedPath.length === 0)
            return

        root._applyInProgress = true
        _applySuppressTimer.restart()
        applyProc.activeRequestKey = root._applyRequestKey(normalizedPath, darkMode, noSwitch)
        const command = [
            ...Directories.wallpaperSwitchCommand,
            "--image", normalizedPath,
            "--mode", (darkMode ? "dark" : "light"),
            "--skip-config-write"
        ]
        if (noSwitch)
            command.splice(command.length - 1, 0, "--noswitch")
        applyProc.exec(command)
    }

    function _queueWallpaperScript(path: string, darkMode: bool, noSwitch: bool): void {
        const normalizedPath = FileUtils.trimFileProtocol(String(path ?? ""))
        if (!normalizedPath || normalizedPath.length === 0)
            return

        const requestKey = root._applyRequestKey(normalizedPath, darkMode, noSwitch)
        if (applyProc.running) {
            if (applyProc.activeRequestKey === requestKey || applyProc.pendingRequestKey === requestKey)
                return

            root._queuedApplyPath = normalizedPath
            root._queuedApplyDarkMode = darkMode
            root._queuedApplyNoSwitch = noSwitch
            applyProc.pendingRequestKey = requestKey
            root._applyInProgress = true
            _applySuppressTimer.restart()
            return
        }

        root._queuedApplyPath = ""
        applyProc.pendingRequestKey = ""
        root._runWallpaperScript(normalizedPath, darkMode, noSwitch)
    }

    Process {
        id: applyProc
        property string activeRequestKey: ""
        property string pendingRequestKey: ""

        onExited: {
            const nextKey = pendingRequestKey
            const nextPath = root._queuedApplyPath
            const nextDarkMode = root._queuedApplyDarkMode
            const nextNoSwitch = root._queuedApplyNoSwitch

            activeRequestKey = ""
            pendingRequestKey = ""
            root._queuedApplyPath = ""

            if (nextKey !== "" && nextPath !== "") {
                root._runWallpaperScript(nextPath, nextDarkMode, nextNoSwitch)
                return
            }

            root._applyInProgress = false
        }
    }

    // Clears _applyInProgress after switchwall.sh has had time to start.
    // 3 seconds is enough for the script to begin; ThemeService debounce is 260ms.
    Timer {
        id: _applySuppressTimer
        interval: 3000
        onTriggered: {
            if (!applyProc.running && applyProc.pendingRequestKey === "")
                root._applyInProgress = false
        }
    }

    function openFallbackPicker(darkMode = Appearance.m3colors.darkmode) {
        applyProc.exec([...Directories.wallpaperSwitchCommand, "--mode", (darkMode ? "dark" : "light")])
    }

    function applySelectionTarget(path, target = "main", darkMode = Appearance.m3colors.darkmode, monitorName = "") {
        const normalizedPath = FileUtils.trimFileProtocol(String(path ?? ""))
        if (!normalizedPath || normalizedPath.length === 0) return

        const normalizedTarget = target && target.length > 0 ? target : "main"
        const lowerPath = normalizedPath.toLowerCase()
        const isVideo = lowerPath.endsWith(".mp4") || lowerPath.endsWith(".webm") || lowerPath.endsWith(".mkv")
            || lowerPath.endsWith(".avi") || lowerPath.endsWith(".mov")
        const isGif = lowerPath.endsWith(".gif")
        const needsThumbnail = isVideo || isGif
        const thumbnailPath = needsThumbnail ? root.getExpectedThumbnailPath(normalizedPath, "large") : ""

        switch (normalizedTarget) {
        case "backdrop":
            if (root.isCurrentWallpaperPath(normalizedPath, "backdrop", monitorName))
                root.refreshFile(normalizedPath)
            Config.setNestedValue("background.backdrop.useMainWallpaper", false)
            Config.setNestedValue("background.backdrop.wallpaperPath", normalizedPath)
            Config.setNestedValue("background.backdrop.thumbnailPath", thumbnailPath)
            root._landOnOutputs("backdropPath", normalizedPath, monitorName)
            if (needsThumbnail)
                root.ensureThumbnailForPath(normalizedPath, "large")
            if (root.useBackdropWallpaper || root.useBackdropForColors)
                root._queueWallpaperScript(normalizedPath, darkMode, true)
            root.cancelWallpaperPreview()
            root.changed()
            return
        default: {
            const family = normalizedTarget.replace(/-backdrop$/, "")
            const key = Plugins.settingKey(family, "wallpaper")
            if (key.length === 0)
                break
            const backdrop = family !== normalizedTarget
            const shown = family === Plugins.active
            const prefix = backdrop ? key + ".backdrop" : key
            const adopted = !backdrop && shown ? root._adoptVisiblePreview(normalizedPath, monitorName) : false
            if (!backdrop && shown && !adopted)
                root.requestWallpaperBlurTransition("")
            if (root.isCurrentWallpaperPath(normalizedPath, normalizedTarget, monitorName))
                root.refreshFile(normalizedPath)
            if (!backdrop && shown)
                root._leaveWebWallpaper()
            Config.setNestedValue(prefix + ".useMainWallpaper", false)
            Config.setNestedValue(prefix + ".wallpaperPath", normalizedPath)
            Config.setNestedValue(prefix + ".thumbnailPath", thumbnailPath)
            if (shown)
                root._landOnOutputs(backdrop ? "backdropPath" : "path", normalizedPath, monitorName)
            if (!backdrop && shown)
                root.clearWallpaperPreview()
            else
                root.cancelWallpaperPreview()
            if (needsThumbnail)
                root.ensureThumbnailForPath(normalizedPath, "large")
            // Colours follow the family's own picture while it is the one on screen.
            if (shown && (!backdrop || root.useBackdropWallpaper || root.useBackdropForColors)) {
                root._applyInProgress = true
                _applySuppressTimer.restart()
                root._queueWallpaperScript(normalizedPath, darkMode, true)
            }
            root.changed()
            return
        }
        }
        root.apply(normalizedPath, darkMode, monitorName)
    }

    function apply(path, darkMode = Appearance.m3colors.darkmode, monitorName = "") {
        const normalizedPath = FileUtils.trimFileProtocol(String(path ?? ""))
        if (!normalizedPath || normalizedPath.length === 0) return

        const adoptedPreview = root._adoptVisiblePreview(normalizedPath, monitorName)
        if (!adoptedPreview)
            root.requestWallpaperBlurTransition(monitorName)
        // Picked again, a file is read again: it may have changed on disk.
        if (root.isCurrentWallpaperPath(normalizedPath, "main", monitorName))
            root.refreshFile(normalizedPath)
        root._leaveWebWallpaper()

        if (monitorName !== "") {
            // Per-monitor: update config directly in QML to avoid race condition
            // (switchwall.sh and QML both write config.json — the 50ms write timer causes data loss)
            updatePerMonitorConfig(normalizedPath, monitorName)
            root.clearWallpaperPreview()
            root.changed()
            return
        }

        // Suppress ThemeService duplicate regeneration while switchwall.sh runs
        root._applyInProgress = true
        _applySuppressTimer.restart()

        // Always set wallpaper path from QML to avoid race condition with Config write timer
        Config.setNestedValue("background.wallpaperPath", normalizedPath)
        Config.setNestedValue("background.thumbnailPath", "")
        root._landOnOutputs("path", normalizedPath, "")
        root.clearWallpaperPreview()
        root._queueWallpaperScript(normalizedPath, darkMode, false)
        root.changed()
    }

    // Outputs that keep a picture of their own show that one, so a pick for every output replaces it there too.
    function _landOnOutputs(field: string, path: string, monitorName: string): void {
        if (!WallpaperListener.multiMonitorEnabled)
            return
        const shown = monitorName ? [monitorName] : root._allMonitorNames()
        const entries = Config.options?.background?.wallpapersByMonitor ?? []
        if (entries.some(entry => entry && shown.includes(entry.monitor) && entry[field] && entry[field] !== path))
            Config.setNestedValue("background.wallpapersByMonitor", entries.filter(entry => entry).map(entry =>
                shown.includes(entry.monitor) && entry[field] ? Object.assign({}, entry, { [field]: path }) : entry))
    }

    // A picture picked while a web page is the wallpaper takes its place; the page stays written down.
    function _leaveWebWallpaper(): void {
        if (WebWallpaper.requested)
            Config.setNestedValue("background.backend.provider", "awww")
    }

    // Apply only the color scheme from an image without changing the active wallpaper
    function applyColorsOnly(imagePath, darkMode = Appearance.m3colors.darkmode) {
        const normalizedPath = FileUtils.trimFileProtocol(String(imagePath ?? ""))
        if (!normalizedPath || normalizedPath.length === 0) return

        Config.setNestedValue("appearance.wallpaperTheming.previewSourcePath", normalizedPath)

        root._applyInProgress = true
        _applySuppressTimer.restart()

        root._queueWallpaperScript(normalizedPath, darkMode, true)
    }

    function updatePerMonitorConfig(path: string, monitorName: string) {
        const currentArray = Config.options?.background?.wallpapersByMonitor ?? []
        const newArray = []
        let currentEntry = null
        for (const entry of currentArray) {
            if (entry && entry.monitor === monitorName) {
                currentEntry = entry
            } else if (entry) {
                newArray.push(entry)
            }
        }

        let wsFirst = 1, wsLast = 10
        if (CompositorService.isNiri) {
            const range = detectNiriWorkspaceRange(monitorName)
            if (range) { wsFirst = range.first; wsLast = range.last }
        }

        newArray.push(Object.assign({}, currentEntry ?? {}, {
            monitor: monitorName,
            path: path,
            workspaceFirst: wsFirst,
            workspaceLast: wsLast
        }))

        Config.setNestedValue("background.wallpapersByMonitor", newArray)
    }

    function updatePerMonitorBackdropConfig(backdropPath: string, monitorName: string) {
        const currentArray = Config.options?.background?.wallpapersByMonitor ?? []
        const newArray = []
        let found = false
        for (const entry of currentArray) {
            if (!entry) continue
            if (entry.monitor === monitorName) {
                found = true
                newArray.push(Object.assign({}, entry, { backdropPath: backdropPath }))
            } else {
                newArray.push(entry)
            }
        }
        if (!found) {
            // Monitor not in array yet — create entry with global wallpaper as main path
            let wsFirst = 1, wsLast = 10
            if (CompositorService.isNiri) {
                const range = detectNiriWorkspaceRange(monitorName)
                if (range) { wsFirst = range.first; wsLast = range.last }
            }
            newArray.push({
                monitor: monitorName,
                path: Config.options?.background?.wallpaperPath ?? "",
                workspaceFirst: wsFirst,
                workspaceLast: wsLast,
                backdropPath: backdropPath
            })
        }
        Config.setNestedValue("background.wallpapersByMonitor", newArray)
    }

    property int _pickGeneration: 0
    property var _pendingPick: null

    function _cancelPick(): void {
        root._pickGeneration++
        root._pendingPick = null
        if (folderProbe.running) folderProbe.running = false
    }

    function _runPickProbe(): void {
        if (folderProbe.running || !root._pendingPick) return
        folderProbe.pick = root._pendingPick
        root._pendingPick = null
        folderProbe.command = ["test", "-d", folderProbe.pick.path]
        folderProbe.running = true
    }

    Process {
        id: folderProbe
        property var pick: null
        onExited: (code, status) => {
            const pick = folderProbe.pick
            if (pick && pick.generation === root._pickGeneration && status === 0) {
                if (code === 0) root.setDirectory(pick.path)
                else root.applySelectionTarget(pick.path, pick.target, pick.darkMode, pick.monitorName)
            }
            if (root._pendingPick) Qt.callLater(root._runPickProbe)
        }
    }

    function resolveSelectionTarget(target = "", monitorName = ""): string {
        const normalizedTarget = String(target ?? "")
        if (normalizedTarget.length > 0)
            return normalizedTarget
        if (monitorName && monitorName.length > 0)
            return "main"
        return currentSelectionTarget()
    }

    function currentSelectionTarget(): string {
        const configTarget = Config.options?.wallpaperSelector?.selectionTarget ?? "main"
        if (configTarget && configTarget !== "main")
            return configTarget

        const globalTarget = GlobalStates.wallpaperSelectionTarget ?? "main"
        if (globalTarget && globalTarget !== "main")
            return globalTarget

        return root.familyTarget()
    }

    function select(filePath, darkMode = Appearance.m3colors.darkmode, monitorName = "", target = "") {
        const path = FileUtils.trimFileProtocol(String(filePath ?? ""))
        if (!path) return
        const perMonitor = (Config.options?.background?.multiMonitor?.enable ?? false) ? monitorName : ""
        // Where it lands is what the picker aims at now: closing it forgets that.
        const landing = root.resolveSelectionTarget(target, perMonitor)
        root._cancelPick()
        root._cancelDirectoryRequest()
        root._scheduleFolderModelTransitionEnd()
        if (root.folders.includes(path)) {
            root.setDirectory(path)
            return
        }
        if (root.extensions.includes(path.split(".").pop().toLowerCase())) {
            root.applySelectionTarget(path, landing, darkMode, perMonitor)
            return
        }
        root._pendingPick = { path: path, target: landing, darkMode: darkMode, monitorName: perMonitor, generation: root._pickGeneration }
        root._runPickProbe()
    }

    function randomFromCurrentFolder(darkMode = Appearance.m3colors.darkmode, monitorName = "", target = "") {
        const currentPath = Config.options?.background?.wallpaperPath ?? ""
        const files = []
        for (let i = 0; i < folderModel.count; ++i) {
            if (folderModel.get(i, "fileIsDir")) continue
            const path = folderModel.get(i, "filePath")
            if (path && path !== currentPath) files.push(path)
        }
        if (files.length === 0) return
        root.select(files[Math.floor(Math.random() * files.length)], darkMode, monitorName, target)
    }

    // Detect workspace range for a monitor (Niri-specific)
    function detectNiriWorkspaceRange(monitorName: string): var {
        if (!CompositorService.isNiri) return null

        const workspaces = NiriService.workspaces ?? {}
        const outputWorkspaces = []

        for (const wsId in workspaces) {
            const ws = workspaces[wsId]
            if (ws && ws.output === monitorName) {
                outputWorkspaces.push(ws.idx)
            }
        }

        if (outputWorkspaces.length === 0) return null

        outputWorkspaces.sort((a, b) => a - b)
        return {
            first: outputWorkspaces[0],
            last: outputWorkspaces[outputWorkspaces.length - 1]
        }
    }

    property int _directoryRequestGeneration: 0
    property var _pendingDirectoryRequest: null

    function _cancelDirectoryRequest(): void {
        root._directoryRequestGeneration++
        root._pendingDirectoryRequest = null
        defaultFolderMove.stop()
        if (validateDirProc.running) validateDirProc.running = false
    }

    function _runDirectoryRequest(): void {
        if (validateDirProc.running || !root._pendingDirectoryRequest) return
        const request = root._pendingDirectoryRequest
        root._pendingDirectoryRequest = null
        validateDirProc.request = request
        validateDirProc.command = ["sh", "-c", 'if [ -d "$1" ]; then exit 0; elif [ -f "$1" ]; then exit 1; else exit 2; fi', "_", request.path]
        validateDirProc.running = true
    }

    Process {
        id: validateDirProc
        property var request: null
        onExited: (code, status) => {
            const request = validateDirProc.request
            if (request && request.generation === root._directoryRequestGeneration) {
                if (status === 0 && (code === 0 || code === 1)) {
                    const path = code === 0 ? request.path : (FileUtils.parentDirectory(request.path) || "/")
                    root._setFolderModelDirectory(FileUtils.fileUrl(path))
                } else {
                    root._atStart = false
                    root._scheduleFolderModelTransitionEnd()
                }
            }
            if (root._pendingDirectoryRequest) Qt.callLater(root._runDirectoryRequest)
        }
    }

    function setDirectory(path) {
        const raw = FileUtils.trimFileProtocol(String(path ?? ""))
        if (!raw) return
        const nicePath = raw.replace(/\/+$/, "") || "/"
        root._cancelPick()
        root._cancelDirectoryRequest()
        root._beginFolderModelTransition()
        root._pendingDirectoryRequest = { path: nicePath, generation: root._directoryRequestGeneration }
        root._runDirectoryRequest()
    }
    function navigateUp() {
        root._cancelPick()
        root._cancelDirectoryRequest()
        root._beginFolderModelTransition()
        folderModel.navigateUp()
        root._scheduleFolderModelTransitionEnd()
    }
    function navigateBack() {
        root._cancelPick()
        root._cancelDirectoryRequest()
        root._beginFolderModelTransition()
        folderModel.navigateBack()
        root._scheduleFolderModelTransitionEnd()
    }
    function navigateForward() {
        root._cancelPick()
        root._cancelDirectoryRequest()
        root._beginFolderModelTransition()
        folderModel.navigateForward()
        root._scheduleFolderModelTransitionEnd()
    }
    readonly property bool canGoBack: folderModel.currentFolderHistoryIndex > 0
    readonly property bool canGoForward: folderModel.currentFolderHistoryIndex < folderModel.folderHistory.length - 1

    readonly property string wallpapersHome: FileUtils.trimFileProtocol(String(root.defaultFolder ?? "")).replace(/\/+$/, "")
    readonly property var pinnedFolders: Array.from(Config.options?.wallpaperSelector?.pinnedFolders ?? []).map(path => String(path))
    function folderPinned(path: string): bool {
        return root.pinnedFolders.includes(path)
    }
    function togglePinnedFolder(path: string): void {
        if (!path)
            return
        Config.setNestedValue("wallpaperSelector.pinnedFolders", root.folderPinned(path)
            ? root.pinnedFolders.filter(entry => entry !== path)
            : root.pinnedFolders.concat([path]))
    }
    readonly property var _placeCandidates: [
        { path: root.wallpapersHome, label: Translation.tr("Wallpapers"), glyph: "wallpaper", pinned: false },
        { path: Directories.picturesPath.replace(/\/+$/, ""), label: Translation.tr("Pictures"), glyph: "image", pinned: false },
        { path: Directories.videosPath.replace(/\/+$/, ""), label: Translation.tr("Videos"), glyph: "movie", pinned: false },
        { path: Directories.downloadsPath.replace(/\/+$/, ""), label: Translation.tr("Downloads"), glyph: "download", pinned: false },
        { path: Directories.homePath.replace(/\/+$/, ""), label: Translation.tr("Home"), glyph: "home", pinned: false }
    ].concat(root.pinnedFolders.map(path => ({ path: path, label: FileUtils.fileNameForPath(path) || path, glyph: "push_pin", pinned: true })))
    property var _existingPlaces: []
    property bool _placesAsked: false
    readonly property var places: root._placeCandidates.filter((place, i) => place.path.length > 0
        && root._existingPlaces.includes(place.path)
        && root._placeCandidates.findIndex(other => other.path === place.path) === i)
    property int _placeGeneration: 0
    property bool _placePending: false

    function checkPlaces(): void {
        root._placesAsked = true
        root._placeGeneration++
        root._placePending = true
        root._runPlaceCheck()
    }
    function _runPlaceCheck(): void {
        if (!root._placePending || placeCheck.running) return
        root._placePending = false
        placeCheck.generation = root._placeGeneration
        placeCheck.paths = root._placeCandidates.map(place => place.path)
        placeCheck.command = ["sh", "-c", 'i=0; for p; do [ -d "$p" ] && printf "%s\\n" "$i"; i=$((i+1)); done', "_"].concat(placeCheck.paths)
        placeCheck.running = true
    }
    on_PlaceCandidatesChanged: if (root._placesAsked) root.checkPlaces()
    Process {
        id: placeCheck
        property int generation: -1
        property var paths: []
        stdout: StdioCollector { id: placeOutput }
        onExited: code => {
            if (code === 0 && generation === root._placeGeneration) {
                root._existingPlaces = placeOutput.text.split("\n").filter(line => /^\d+$/.test(line))
                    .map(line => placeCheck.paths[Number(line)]).filter(path => path !== undefined)
            }
            if (root._placePending) Qt.callLater(root._runPlaceCheck)
        }
    }

    property var folderInfo: ({})
    property int _folderScanGeneration: 0
    property bool _folderScanPending: false

    function scanFolders(): void {
        root._folderScanGeneration++
        folderScanDelay.restart()
    }

    onEffectiveDirectoryChanged: {
        root._folderScanGeneration++
        root.folderInfo = ({})
        if (folderScan?.running) folderScan.running = false
    }

    function _runFolderScan(): void {
        if (!root._folderScanPending || folderScan.running) return
        root._folderScanPending = false
        root._startFolderScan(false, root._folderScanGeneration)
    }

    function _startFolderScan(legacy: bool, generation: int): void {
        if (generation !== root._folderScanGeneration || folderScan.running) return
        folderScan.generation = generation
        folderScan.legacy = legacy
        const path = root.effectiveDirectory.replace(/\/+$/, "") || "/"
        // Older published accelerators do not implement this command. Keep the
        // same JSON contract with a single existing Python interpreter, not a
        // shell pipeline and several child processes per directory.
        folderScan.command = (legacy ? ["python3", "-c", `
import json, os, sys
root, *extensions = sys.argv[1:]
extensions = {ext.lower() for ext in extensions}
def entries(path):
    try:
        with os.scandir(path) as listing:
            for item in listing:
                if not item.name.startswith(".") and not any(0xD800 <= ord(c) <= 0xDFFF for c in item.name):
                    yield item
    except OSError:
        return
folders = {}
for folder in entries(root):
    try:
        if not folder.is_dir(follow_symlinks=False):
            continue
    except OSError:
        continue
    count, cover = 0, ""
    for file in entries(folder.path):
        try:
            if not file.is_file(follow_symlinks=False) or os.path.splitext(file.name)[1][1:].lower() not in extensions:
                continue
        except OSError:
            continue
        count += 1
        if not cover or file.path < cover:
            cover = file.path
    folders[folder.path] = {"count": count, "cover": cover}
print(json.dumps({"folders": folders}, ensure_ascii=True))
`, path] : [Quickshell.shellPath("scripts/lib/accel-run"), "scan-wallpaper-folders", path]).concat(Array.from(root.extensions))
        folderScan.running = true
    }

    Timer {
        id: folderScanDelay
        interval: 120
        onTriggered: {
            root._folderScanPending = true
            if (folderScan.running) folderScan.running = false
            else root._runFolderScan()
        }
    }

    Process {
        id: folderScan
        property int generation: -1
        property bool legacy: false
        stdout: StdioCollector { id: folderScanOutput }
        onExited: code => {
            const generation = folderScan.generation
            if (generation === root._folderScanGeneration) {
                let result = null
                if (code === 0) {
                    try { result = JSON.parse(folderScanOutput.text) } catch (e) {}
                }
                if (result?.folders && typeof result.folders === "object" && !Array.isArray(result.folders))
                    root.folderInfo = result.folders
                else if (!folderScan.legacy)
                    Qt.callLater(() => root._startFolderScan(true, generation))
            }
            if (root._folderScanPending) Qt.callLater(root._runFolderScan)
        }
    }

    FolderListModelWithHistory {
        id: folderModel
        folder: Qt.resolvedUrl(Quickshell.shellPath("assets/wallpapers"))
        caseSensitive: false
        nameFilters: {
            const query = root.searchQuery.trim().toLowerCase()
            // Check if query is an extension filter (e.g., ".gif", ".mp4")
            if (query.startsWith(".")) {
                const ext = query.slice(1)
                if (root.extensions.includes(ext)) return [`*.${ext}`]
            }
            // Normal search: apply query to all extensions
            const searchParts = query.split(" ").filter(s => s.length > 0).map(s => `*${s}*`).join("")
            return root.extensions.map(ext => `*${searchParts}*.${ext}`)
        }
        showDirs: true
        showDotAndDotDot: false
        showOnlyReadable: true
        sortField: FolderListModel.Time
        sortReversed: false
        onCountChanged: root.rebuildWallpapersCache()
        onFolderChanged: {
            root.folderChanged()
            root._scheduleFolderModelTransitionEnd()
        }
        onStatusChanged: {
            if (folderModel.status === FolderListModel.Loading)
                root._beginFolderModelTransition()
            else if (folderModel.status === FolderListModel.Ready)
                root._scheduleFolderModelTransitionEnd()
        }
    }

    Timer {
        id: folderModelTransitionTimer
        interval: 0
        repeat: false
        onTriggered: {
            if (folderModel.status === FolderListModel.Ready)
                root._folderModelTransitioning = false
        }
    }

    Timer {
        id: wallpaperCacheTimer
        interval: 0
        repeat: false
        onTriggered: root.appendWallpapersCacheBatch()
    }

    property string _pendingThumbnailSize: ""
    property string _pendingThumbnailDir: ""
    property bool _thumbnailBatchPending: false
    property var _singleThumbPending: ({})
    property var _singleThumbQueue: []
    
    function generateThumbnail(size: string) {
        if (!["normal", "large", "x-large", "xx-large"].includes(size)) throw new Error("Invalid thumbnail size")
        root._pendingThumbnailSize = size
        root._pendingThumbnailDir = FileUtils.trimFileProtocol(root.directory)
        root._thumbnailBatchPending = true
        thumbgenDebounce.restart()
    }

    function thumbnailBatchCovers(filePath: string, size: string): bool {
        return thumbgenProc.running && thumbgenProc._size === size
            && FileUtils.parentDirectory(String(filePath ?? "")) === FileUtils.trimFileProtocol(thumbgenProc.directory).replace(/\/+$/, "")
    }

    function ensureThumbnailForPath(filePath: string, size = "large", replace = false) {
        let normalizedPath = FileUtils.trimFileProtocol(String(filePath ?? ""))
        if (!normalizedPath || normalizedPath.length === 0) return
        if (!normalizedPath.startsWith("/")) normalizedPath = Quickshell.env("PWD") + "/" + normalizedPath
        if (!["normal", "large", "x-large", "xx-large"].includes(size)) return

        const outputPath = root.getExpectedThumbnailPath(normalizedPath, size)
        if (!outputPath || outputPath.length === 0) return
        if (!replace && root.thumbnailFailed(outputPath)) return

        const key = `${size}:${normalizedPath}`
        if (root._singleThumbPending[key]) return

        const pending = Object.assign({}, root._singleThumbPending)
        pending[key] = true
        root._singleThumbPending = pending
        root._singleThumbQueue.push({ key: key, filePath: normalizedPath, size: size, outputPath: outputPath, replace: replace })

        if (!_singleThumbProc.running)
            _processNextSingleThumb()
    }

    function _processNextSingleThumb() {
        if (root._singleThumbQueue.length === 0) return

        const item = root._singleThumbQueue.shift()
        root._startSingleThumb(item, !root._thumbnailNativeAvailable)
    }

    function _startSingleThumb(item: var, legacy: bool): void {
        const maxSize = Images.thumbnailSizes[item.size] ?? 256
        // 0: it was already there · 10: made now · anything else: the source could not be read.
        // Paths go in as arguments, never pasted into the script.
        const script = 'mkdir -p "$(dirname "$2")" || exit 20; '
            + 'if [ "$4" != 1 ] && [ -s "$2" ]; then exit 0; fi; '
            + 'tmp=$(mktemp "${2}.tmp.XXXXXXXX.png") || exit 20; trap \'rm -f "$tmp"\' EXIT; '
            + (root.isVideoFile(item.filePath)
                ? 'ffmpeg -hide_banner -loglevel error -y -i "$1" -vf "thumbnail=n=100,scale=\'min($3,iw)\':\'min($3,ih)\':force_original_aspect_ratio=decrease" -frames:v 1 -update 1 "$tmp" >/dev/null 2>&1'
                : 'magick "$1[0]" -resize "${3}x${3}" "$tmp" >/dev/null 2>&1')
            + ' && [ -s "$tmp" ] && mv -f -- "$tmp" "$2" && exit 10; exit 20'

        _singleThumbProc.item = item
        _singleThumbProc.legacy = legacy
        _singleThumbProc._key = item.key
        _singleThumbProc._filePath = item.filePath
        _singleThumbProc._outputPath = item.outputPath
        _singleThumbProc.command = legacy
            ? ["sh", "-c", script, "sh", item.filePath, item.outputPath, String(maxSize), item.replace ? "1" : "0"]
            : [Quickshell.shellPath("scripts/lib/accel-run"), "thumbgen-one", item.filePath, item.size].concat(item.replace ? ["--replace"] : [])
        _singleThumbProc.running = true
    }

    function _finishSingleThumb(key: string) {
        const pending = Object.assign({}, root._singleThumbPending)
        delete pending[key]
        root._singleThumbPending = pending
    }
    
    Timer {
        id: thumbgenDebounce
        interval: 300
        onTriggered: {
            if (root.thumbnailGenerationRunning || !root._thumbnailBatchPending) return
            root._thumbnailBatchPending = false
            thumbgenProc.nativeProgress = false
            thumbgenProc.directory = root._pendingThumbnailDir
            thumbgenProc._size = root._pendingThumbnailSize
            thumbgenProc.command = [thumbgenScriptPath, "--size", root._pendingThumbnailSize, "--workers", "4", "--machine_progress", "-d", root._pendingThumbnailDir]
            root.thumbnailGenerationProgress = 0
            thumbgenProc.running = true
        }
    }

    Process {
        id: thumbgenProc
        property string directory
        property string _size: ""
        property bool nativeProgress: false
        stdout: SplitParser {
            onRead: data => {
                if (data === "THUMB_PROTOCOL 1") { thumbgenProc.nativeProgress = true; return }
                if (data.startsWith("THUMB_UPDATED ")) {
                    try { root.thumbnailGeneratedFile(JSON.parse(data.slice(14))) } catch (e) {}
                    return
                }
                let match = data.match(/PROGRESS (\d+)\/(\d+)/)
                if (match) root.thumbnailGenerationProgress = parseInt(match[1]) / parseInt(match[2])
                match = data.match(/FILE (.+)/)
                if (match && !thumbgenProc.nativeProgress) root.thumbnailGeneratedFile(match[1])
            }
        }
        onExited: (exitCode, exitStatus) => {
            if (exitCode !== 0 && !thumbgenProc.nativeProgress) {
                thumbgenFallbackProc.command = [generateThumbnailsMagickScriptPath, "--size", thumbgenProc._size, "-d", FileUtils.trimFileProtocol(thumbgenProc.directory)]
                thumbgenFallbackProc.running = true
                return
            }
            if (exitCode !== 0)
                console.warn("[Wallpapers] Native thumbnail batch failed (exit " + exitCode + "): " + thumbgenProc.directory)
            root.thumbnailGenerated(thumbgenProc.directory)
            if (root._thumbnailBatchPending) thumbgenDebounce.restart()
        }
    }

    Process {
        id: thumbgenFallbackProc
        onExited: {
            root.thumbnailGenerated(thumbgenProc.directory)
            if (root._thumbnailBatchPending) thumbgenDebounce.restart()
        }
    }

    Process {
        id: _singleThumbProc
        property var item: null
        property bool legacy: false
        stdout: StdioCollector { id: singleThumbOutput }
        property string _key: ""
        property string _filePath: ""
        property string _outputPath: ""
        onExited: (exitCode, exitStatus) => {
            if (!_singleThumbProc.legacy && singleThumbOutput.text.trim() !== "THUMB_ONE") {
                // Old accelerators print help and return zero for unknown commands.
                const item = _singleThumbProc.item
                root._thumbnailNativeAvailable = false
                root._startSingleThumb(item, true)
                return
            }
            if (exitCode === 0 || exitCode === 10) {
                delete root._failedThumbnailOutputs[_singleThumbProc._outputPath]
                root.rememberThumbnail(_singleThumbProc._outputPath)
                root.thumbnailGeneratedFile(_singleThumbProc._filePath)
            }
            if (exitCode === 20) {
                const failed = Object.assign({}, root._failedThumbnailOutputs)
                failed[_singleThumbProc._outputPath] = true
                root._failedThumbnailOutputs = failed
            }
            root._finishSingleThumb(_singleThumbProc._key)
            root._processNextSingleThumb()
        }
    }

    // ── Auto wallpaper cycling ──────────────────────────────────────────
    readonly property bool autoWallpaperEnabled: Config.options?.background?.autoWallpaper?.enable ?? false
    readonly property int autoWallpaperInterval: Config.options?.background?.autoWallpaper?.intervalMinutes ?? 30
    readonly property bool autoWallpaperGenerateColors: Config.options?.background?.autoWallpaper?.generateColors ?? true
    readonly property string autoWallpaperFolder: Config.options?.background?.autoWallpaper?.folder ?? ""
    readonly property int shuffleCount: shuffleModel.count
    // The first files of the wallpapers folder, for a strip that has fewer recent ones than it can show.
    function folderSample(count: int): var {
        const out = []
        for (let i = 0; i < shuffleModel.count && out.length < count; i++) out.push(String(shuffleModel.get(i, "filePath")))
        return out
    }
    readonly property string shuffleFolder: {
        const own = FileUtils.trimFileProtocol(root.autoWallpaperFolder).replace(/^~(?=\/|$)/, Directories.homePath)
        if (own.length > 0) return own
        const current = FileUtils.trimFileProtocol(Config.options?.background?.wallpaperPath ?? "")
        return current.length > 0 ? FileUtils.parentDirectory(current) : root.effectiveDirectory
    }

    Timer {
        id: autoWallpaperTimer
        interval: root.autoWallpaperInterval * 60 * 1000
        // Not under a game: a new wallpaper regenerates every colour, mid-match, for nobody to see.
        running: root.autoWallpaperEnabled && !GlobalStates.screenLocked && !GameMode.active
        repeat: true
        onTriggered: root._cycleAutoWallpaper()
    }

    // The shuffle and Next wallpaper read their own listing: files only (a folder is never a wallpaper), no search
    // filter, and the picker keeps the folder it is showing. Next wallpaper once drew from the picker's folder, which
    // is ~/Pictures/Wallpapers after every start, and did nothing when that folder was missing or elsewhere.
    FolderListModel {
        id: shuffleModel
        folder: FileUtils.fileUrl(root.shuffleFolder)
        nameFilters: root.extensions.map(ext => `*.${ext}`)
        caseSensitive: false
        showDirs: false
        showDotAndDotDot: false
        showOnlyReadable: true
    }

    function _cycleAutoWallpaper() {
        _pickRandomAndApply()
    }

    function nextWallpaper(darkMode = Appearance.m3colors.darkmode, monitorName = ""): string {
        const outputs = root._shuffleOutputs(monitorName)
        const files = outputs.map(name => root._pickShuffleFile(name)).filter(file => file)
        if (files.length < outputs.length) return ""
        const target = root.familyTarget()
        outputs.forEach((name, index) => root.applySelectionTarget(files[index], target, darkMode, name))
        return files.join("\n")
    }

    // Outputs with pictures of their own each draw one; otherwise one for all.
    function _shuffleOutputs(monitorName: string): var {
        if (!WallpaperListener.multiMonitorEnabled) return [""]
        const names = monitorName ? [monitorName] : root._allMonitorNames()
        return names.length > 0 ? names : [""]
    }

    function _pickShuffleFile(monitorName = ""): string {
        if (shuffleModel.count === 0) return ""
        const currentPath = FileUtils.trimFileProtocol(root.desktopWallpaperPath(monitorName))
        let attempts = 0
        let filePath
        do {
            filePath = shuffleModel.get(Math.floor(Math.random() * shuffleModel.count), "filePath")
            attempts++
        } while (filePath === currentPath && attempts < 5 && shuffleModel.count > 1)
        return filePath ?? ""
    }

    function _pickRandomAndApply() {
        if (root.autoWallpaperGenerateColors) {
            root.nextWallpaper()
            return
        }
        const target = root.familyTarget()
        const family = target.replace(/-backdrop$/, "")
        const key = target === "main" ? "background" : target === "backdrop" ? "background.backdrop"
            : Plugins.settingKey(family, "wallpaper") + (family === target ? "" : ".backdrop")
        const field = root.isBackdropTarget(target) ? "backdropPath" : "path"
        for (const name of root._shuffleOutputs("")) {
            const filePath = root._pickShuffleFile(name)
            if (!filePath) return
            Config.setNestedValue(key + ".wallpaperPath", filePath)
            root._landOnOutputs(field, filePath, name)
        }
    }
    // ── End auto wallpaper cycling ──────────────────────────────────────

    // Favourites: wallpapers someone hearted, from their folders or from the web. A web one keeps what it takes to
    // show and fetch it again (preview, file, page) and its local copy once downloaded. State dir, newest first.
    property var favorites: []
    readonly property var favoriteKeys: root.favorites.reduce((set, entry) => { set[entry.key] = true; return set }, ({}))
    function isFavorite(key: string): bool { return root.favoriteKeys[key] === true }
    function toggleFavorite(entry: var): bool {
        const key = String(entry?.key ?? "")
        if (key.length === 0) return false
        if (root.isFavorite(key)) { root.removeFavorite(key); return false }
        root._saveFavorites([{
            key: key,
            web: entry.web === true,
            path: String(entry.path ?? ""),
            provider: String(entry.provider ?? ""),
            id: String(entry.id ?? ""),
            title: String(entry.title ?? ""),
            preview: String(entry.preview ?? ""),
            file: String(entry.file ?? ""),
            file4k: String(entry.file4k ?? ""),
            motion: String(entry.motion ?? ""),
            page: String(entry.page ?? ""),
            width: Number(entry.width ?? 0),
            height: Number(entry.height ?? 0),
            video: entry.video === true,
            added: Date.now()
        }].concat(root.favorites))
        return true
    }
    function removeFavorite(key: string): void {
        root._saveFavorites(root.favorites.filter(entry => entry.key !== key))
    }
    // A web favourite that was downloaded remembers where, so it applies at once next time.
    function favoriteLanded(key: string, path: string): void {
        if (root.isFavorite(key))
            root._saveFavorites(root.favorites.map(entry => entry.key === key ? Object.assign({}, entry, { path: path }) : entry))
    }
    function _saveFavorites(next: var): void {
        root.favorites = next
        favoritesFile.setText(JSON.stringify(next))
    }
    FileView {
        id: favoritesFile
        path: Directories.statePath + "/user/wallpaper-favorites.json"
        printErrors: false
        onLoaded: {
            try {
                const list = JSON.parse(favoritesFile.text())
                if (Array.isArray(list)) root.favorites = list.filter(entry => entry && typeof entry.key === "string")
            } catch (e) {}
        }
    }
}
