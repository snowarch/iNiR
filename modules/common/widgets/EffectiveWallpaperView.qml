pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets

Item {
    id: root

    property var screen: null
    readonly property string monitorName: WallpaperListener.getMonitorName(root.screen)
    readonly property string configuredPath: Wallpapers.desktopWallpaperPath(root.monitorName)
    property string path: Wallpapers.internalPreviewFor(root.monitorName, root.configuredPath)
    property bool active: true
    property bool live: true
    property bool provideTexture: false
    property Item sharedTexture: null
    property Component gradeComponent: null
    property bool mipmapped: false
    // The filtering of the still on screen. It turns with the picture decoded for it: the one shown meanwhile
    // (retainWhileLoading) is already uploaded and cannot change.
    readonly property bool filterWanted: !root.provideTexture || root.mipmapped
    property bool filtered: false
    function settleFilter(): void { if (still.status !== Image.Loading) root.filtered = root.filterWanted }
    onFilterWantedChanged: Qt.callLater(root.settleFilter)
    property int revealDuration: Appearance.animationsEnabled ? 160 : 0
    property string stillOverride: ""
    readonly property Item pictureItem: content
    readonly property bool ownPicture: root.active && root.sharedTexture === null
    // A desktop view wears the desktop effects. Explicit alternate images and decode-only warmups do not.
    property bool glyphBackdrop: root.path === Wallpapers.internalPreviewFor(root.monitorName, root.configuredPath)
    property bool gradeBackdrop: root.glyphBackdrop
    readonly property bool wearsGlyphs: root.glyphBackdrop && Wallpapers.glyphs
    readonly property bool proceduralGlyphs: root.wearsGlyphs && glyphs.ownSubject
    readonly property bool wearsGrade: !root.proceduralGlyphs && root.gradeBackdrop && !Wallpapers.desktopShowsBackdrop && root.gradeComponent !== null
    property bool asynchronous: true
    property int fillMode: Wallpapers.imageFillFor(Wallpapers.fillMode)
    property size decodeSize: Qt.size(0, 0)
    property int decodeFps: 0
    readonly property real glyphRenderScale: root.provideTexture && root.decodeSize.width > 0 && root.decodeSize.height > 0
        ? Math.max(0.25, Math.min(1, Math.max(root.decodeSize.width / Math.max(1, root.width),
            root.decodeSize.height / Math.max(1, root.height)))) : 1
    clip: true
    // In span, pan and parallax the desktop's glyph grid is larger than the output. Reproduce the grid first,
    // then cut the output's slice, rather than fitting an independent grid to each surface.
    readonly property var phase: root.wearsGlyphs ? Wallpapers.glyphPhases[root.monitorName] : null
    readonly property rect scene: {
        const w = root.screen?.width ?? root.width
        const h = root.screen?.height ?? root.height
        if (root.phase?.path === root.path && root.phase.scene.width > 0 && root.phase.scene.height > 0)
            return root.phase.scene
        if (root.screen && root.glyphBackdrop && Wallpapers.fillMode === "span")
            return Qt.rect(Wallpapers.spanArea.x - root.screen.x, Wallpapers.spanArea.y - root.screen.y,
                Wallpapers.spanArea.width, Wallpapers.spanArea.height)
        return Qt.rect(0, 0, w, h)
    }
    readonly property bool mappedScene: Math.abs(canvas.x) > 0.5 || Math.abs(canvas.y) > 0.5
        || Math.abs(canvas.width - root.width) > 0.5 || Math.abs(canvas.height - root.height) > 0.5
    readonly property bool mappedPicture: root.fillMode !== Image.Stretch
        && (root.fillMode !== Image.PreserveAspectCrop || Math.abs(still.paintedWidth - canvas.width) > 0.5
            || Math.abs(still.paintedHeight - canvas.height) > 0.5)
    readonly property bool needsMap: root.provideTexture && root.ownPicture
        && (root.mappedScene || (!root.wearsGlyphs && !root.wearsGrade
            && (root.animated || root.dim > 0 || root.mappedPicture || root.blending)))

    readonly property bool isVideo: !root.stillOverride && Wallpapers.isVideoFile(root.path)
    readonly property bool isGif: !root.stillOverride && root.path.toLowerCase().endsWith(".gif")
    readonly property string stillUrl: root.ownPicture && !root.proceduralGlyphs ? (root.stillOverride || Wallpapers.stillUrlFor(root.path)) : ""
    readonly property bool motion: root.shown
        && (Config.options?.background?.enableAnimation ?? true)
        && !GlobalStates.screenLocked && !Appearance._gameModeActive && !Wallpapers.batteryPauseActive
        && Wallpapers.videoMotionAllowedOn(root.monitorName)
    readonly property bool shown: root.live && (root.QsWindow.window?.visible ?? false)
        && (root.provideTexture || (root.visible && root.opacity > 0.001))
    readonly property bool playsVideo: root.ownPicture && !root.proceduralGlyphs && root.isVideo && root.motion
    readonly property bool animated: root.playsVideo || (root.ownPicture && !root.proceduralGlyphs && root.isGif && root.motion)
    readonly property bool videoFrame: root.playsVideo && (videoLoader.item?.hasFrame ?? false)
    readonly property bool pictureReady: root.proceduralGlyphs || (root.isGif ? gif.status === AnimatedImage.Ready
        : still.status === Image.Ready || (still.status === Image.Loading && root.stillShown) || root.videoFrame)
    readonly property bool ready: root.sharedTexture !== null || (root.pictureReady
        && (!root.wearsGlyphs || root.glyphTextureReady) && (!root.wearsGrade || grade.item !== null)
        && (!root.needsMap || mappedTexture.item !== null))
    // Qt reports Loading while retainWhileLoading still shows the previous still: that still is a picture.
    property bool stillShown: false
    // Only a texture copy blends: the desktop draws its own transition.
    readonly property int blendMs: root.provideTexture && !root.isGif && !root.isVideo && Wallpapers.transitionEnabled
        ? Appearance.calcEffectiveDuration(Wallpapers.previewDuration(root.path, Wallpapers.transitionBaseMs)) : 0
    readonly property var blendBezier: {
        const bezier = Config.options?.background?.transition?.bezier
        return bezier?.length === 4 && bezier.every(value => Number.isFinite(Number(value)))
            ? [Number(bezier[0]), Number(bezier[1]), Number(bezier[2]), Number(bezier[3]), 1, 1] : [0.54, 0, 0.34, 0.99, 1, 1]
    }
    property bool blending: false
    // A blend cut short waits here for the picture it restarts from.
    property bool resuming: false
    property url shownSource

    function endBlend(): void {
        blend.stop()
        still.opacity = 1
        previous.source = ""
        root.resuming = false
        root.blending = false
    }
    function followStill(): void {
        const status = still.status
        if (status === Image.Loading) {
            if (!root.stillShown || root.blendMs <= 0) return
            root.endBlend()
            previous.source = root.shownSource
            root.blending = true
        } else if (status === Image.Ready) {
            if (root.blending && root.shownSource !== still.source) {
                // A cached picture turns Ready without a Loading step. A blend it cuts short restarts from the picture
                // shown, not from the one the cut blend began on, or the glass snaps back to that one.
                const cut = previous.source !== root.shownSource
                if (cut) {
                    blend.stop()
                    previous.source = root.shownSource
                }
                if (previous.status === Image.Ready) {
                    still.opacity = 0
                    blend.restart()
                } else if (cut) {
                    root.resuming = true
                } else {
                    root.endBlend()
                }
            } else {
                root.endBlend()
            }
            root.shownSource = still.source
        } else {
            root.endBlend()
        }
        root.stillShown = status === Image.Ready || (status === Image.Loading && root.stillShown)
    }
    readonly property bool glyphTextureReady: !!glyphs.item?.texture

    // A still that is cold when its surface opens fades in instead of popping onto a body already drawn; a warm one
    // (cached, or kept warm by its owner) is there on the first frame. Once shown, a new wallpaper replaces it in place.
    property bool revealed: false
    onPictureReadyChanged: {
        if (root.pictureReady) root.revealed = true
        root.refreshMap()
    }
    onVideoFrameChanged: refreshMap()

    readonly property real dim: Wallpapers.desktopDim
    // A moving wallpaper is a subtree: sampling it costs a pass per frame, so only samplers ask.
    readonly property Item textureItem: root.sharedTexture ?? mappedTexture.item ?? glyphs.item?.texture ?? grade.item?.texture ?? still
    readonly property Item stillItem: still
    // A bounded video consumer samples the actual forwarded frames, not
    // every animation tick of the window containing its material.
    readonly property bool pacedMap: root.playsVideo && root.decodeFps > 0 && !root.wearsGlyphs && !root.wearsGrade
    function refreshMap(): void { mappedTexture.item?.scheduleUpdate() }
    onPacedMapChanged: refreshMap()
    onDimChanged: refreshMap()

    Item {
        id: canvas
        x: root.scene.x * root.width / Math.max(1, root.screen?.width ?? root.width)
        y: root.scene.y * root.height / Math.max(1, root.screen?.height ?? root.height)
        width: root.scene.width * root.width / Math.max(1, root.screen?.width ?? root.width)
        height: root.scene.height * root.height / Math.max(1, root.screen?.height ?? root.height)

        Item {
            id: content
            anchors.fill: parent
            opacity: root.revealed ? 1 : 0
            Behavior on opacity { NumberAnimation { id: revealAnimation; duration: root.revealDuration; easing.type: Easing.OutCubic } }

            Image {
                id: previous
                anchors.fill: parent
                visible: root.blending
                retainWhileLoading: true
                onStatusChanged: {
                    if (!root.resuming) return
                    if (status === Image.Ready) {
                        root.resuming = false
                        still.opacity = 0
                        blend.restart()
                    } else if (status !== Image.Loading) {
                        root.endBlend()
                    }
                }
                fillMode: still.fillMode
                asynchronous: still.asynchronous
                cache: still.cache
                sourceSize: still.sourceSize
                mipmap: still.mipmap
            }

            // Keeps the picture on screen in the image cache. A hidden dock was its only other holder, and a cancelled
            // preview then restarted the blend from a picture decoded cold.
            Image {
                visible: false
                source: root.blendMs > 0 ? root.shownSource : ""
                asynchronous: still.asynchronous
                cache: still.cache
                sourceSize: still.sourceSize
                fillMode: still.fillMode
                mipmap: still.mipmap
            }

            Image {
                id: still
                Component.onCompleted: root.filtered = root.filterWanted
                onStatusChanged: {
                    root.settleFilter()
                    root.followStill()
                    glyphs.pictureInvalidated()
                    root.refreshMap()
                }
                anchors.fill: parent
                visible: !root.isGif && !root.videoFrame && root.stillUrl.length > 0
                source: root.wearsGlyphs && root.videoFrame ? "" : root.stillUrl
                fillMode: root.fillMode
                asynchronous: root.asynchronous
                // A wallpaper change keeps the old still on screen until the new one is decoded, never a blank frame.
                retainWhileLoading: true
                // A copy an effect samples keeps its own texture: shared with a mipmapped view it flipped its filtering.
                cache: !root.wearsGlyphs && (!root.provideTexture || root.mipmapped)
                // Mipmapped, 2 px over the asked size: a plain copy elsewhere at that size would share its texture (IrisImage).
                sourceSize: root.fillMode === Image.Tile || root.fillMode === Image.Pad ? Qt.size(0, 0)
                    : glyphs.item?.readSize ?? (root.provideTexture && !root.mipmapped ? root.decodeSize
                    : Qt.size(root.decodeSize.width > 0 ? root.decodeSize.width + 2 : 0, root.decodeSize.height > 0 ? root.decodeSize.height + 2 : 0))
                // Lenses request mipmaps explicitly; ordinary samplers keep their own unfiltered texture.
                mipmap: root.filtered
            }

            NumberAnimation {
                id: blend
                target: still
                property: "opacity"
                to: 1
                duration: root.blendMs
                easing.type: Easing.BezierSpline
                easing.bezierCurve: root.blendBezier
                onFinished: root.endBlend()
            }

            AnimatedImage {
                id: gif
                anchors.fill: parent
                visible: root.isGif && status === AnimatedImage.Ready
                source: root.ownPicture && !root.proceduralGlyphs && root.isGif ? Wallpapers.stillUrlFor(root.path) : ""
                fillMode: root.fillMode
                asynchronous: true
                cache: false
                playing: visible && root.motion
                sourceSize: root.fillMode === Image.Tile || root.fillMode === Image.Pad ? Qt.size(0, 0)
                    : glyphs.item?.readSize ?? root.decodeSize
                onCurrentFrameChanged: glyphs.item?.pictureFrame()
                onStatusChanged: {
                    glyphs.pictureInvalidated()
                    root.refreshMap()
                }
            }

            Loader {
                id: videoLoader
                anchors.fill: parent
                active: root.playsVideo
                visible: root.videoFrame
                sourceComponent: VideoCrossfader {
                    source: root.path
                    mirrorOutput: root.glyphBackdrop ? root.monitorName : ""
                    fillMode: Wallpapers.videoFillFor(Wallpapers.fillMode)
                    shouldPlay: root.motion
                    enableTransitions: false
                    decodeHeight: glyphs.item?.videoReadHeight ?? (root.decodeSize.height > 0 ? root.decodeSize.height : -1)
                    decodeFps: glyphs.item?.readFps ?? root.decodeFps
                    glyphPlayback: root.wearsGlyphs
                    seamlessLoop: !root.wearsGlyphs || !!glyphs.options.smoothLoop
                    reportFrames: root.wearsGlyphs || root.pacedMap
                    onFrameShown: {
                        glyphs.item?.pictureFrame()
                        if (root.pacedMap) root.refreshMap()
                    }
                    onPresentationChanged: {
                        glyphs.pictureInvalidated()
                        root.refreshMap()
                    }
                }
            }

            Rectangle {
                anchors.fill: parent
                visible: root.dim > 0
                color: "black" // Backdrop.qml applies black at the configured opacity
                opacity: root.dim
            }
        }

        // Match Background's order: image/video, grade, then Glyph. Consumers receive the existing cached texture,
        // rather than capturing a second full-size copy of the Glyph renderer.
        Loader {
            id: grade
            anchors.fill: parent
            active: root.ownPicture && root.pictureReady && root.wearsGrade && root.width > 0 && root.height > 0
            sourceComponent: root.gradeComponent
        }
        WallpaperGlyphs {
            id: glyphs
            anchors.fill: parent
            picture: root.wearsGlyphs && root.ownPicture && root.width > 0 && root.height > 0
                ? (grade.item ?? content) : null
            pictureReady: root.pictureReady
            path: root.path
            output: root.monitorName
            replica: true
            pictureTransitioning: videoLoader.item?.visualTransition ?? false
            framed: root.playsVideo || (root.isGif && gif.playing)
            frameLimit: root.decodeFps
            renderScale: root.glyphRenderScale
            live: root.shown
            cacheMipmaps: root.provideTexture && root.mipmapped
            cellScale: Math.min(1, Math.max(root.width / Math.max(1, root.screen?.width ?? root.width),
                root.height / Math.max(1, root.screen?.height ?? root.height)))
        }
    }

    ShaderEffect {
        anchors.fill: parent
        visible: root.sharedTexture !== null
        property variant source: root.sharedTexture
    }

    Loader {
        id: mappedTexture
        anchors.fill: parent
        active: root.needsMap
        visible: false
        sourceComponent: ShaderEffectSource {
            sourceItem: canvas
            sourceRect: Qt.rect(-canvas.x, -canvas.y, root.width, root.height)
            live: !root.pacedMap || revealAnimation.running
            hideSource: false
            mipmap: root.mipmapped
            smooth: true
            textureSize: root.decodeSize.width > 0 && root.decodeSize.height > 0 ? root.decodeSize
                : Qt.size(Math.max(1, Math.round(root.width)), Math.max(1, Math.round(root.height)))
            onSourceRectChanged: scheduleUpdate()
            onTextureSizeChanged: scheduleUpdate()
            Component.onCompleted: scheduleUpdate()
        }
    }
}
