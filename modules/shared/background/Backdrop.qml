pragma ComponentBehavior: Bound

import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions as CF
import qs.modules.common.models
import QtQuick
import QtQuick.Effects
import QtMultimedia
import Quickshell
import Quickshell.Wayland

Variants {
    id: root
    property string family: ""
    model: Quickshell.screens

    PanelWindow {
        id: backdropWindow
        required property var modelData

        screen: modelData

        WlrLayershell.layer: WlrLayer.Background
        WlrLayershell.namespace: "quickshell:iiBackdrop"
        WlrLayershell.exclusionMode: ExclusionMode.Ignore

        anchors.top: true
        anchors.bottom: true
        anchors.left: true
        anchors.right: true

        color: "transparent"
        // Stays mapped: Niri shows its backdrop through the whole overview animation, between workspaces as they slide,
        // and as the desktop itself when the wallpaper is hidden ("only the backdrop"). Mapped only in the overview
        // (10-22) it left a grey desktop and vanished at both ends of the overview's motion (his 10-30). Its media only
        // play in the overview, so outside it the surface is one still buffer.
        // Umbriel has no place-within-backdrop: a Background surface stacks over the wallpaper in map order (after a
        // restart, over awww's) and its overview mirrors that stack into every workspace, blurred. Its overview blurs
        // the desktop by itself, so there the backdrop is mapped only as the desktop ("only the backdrop").
        visible: CompositorService.niriNative || (backdropOptions.hideWallpaper ?? false)

        // Material ii backdrop config (independent)
        readonly property bool ownBackdrop: root.family.length > 0 && Plugins.active === root.family && Wallpapers.activeOwnBackground !== null
        readonly property var backdropOptions: (backdropWindow.ownBackdrop ? Wallpapers.activeOwnBackground : Config.options?.background)?.backdrop ?? {}

        readonly property int backdropBlurRadius: backdropOptions.blurRadius ?? 32

        // Backdrop still needs a full-quality source before blur is applied. A
        // half-resolution decode was noticeably soft on low-resolution images and
        // HiDPI outputs because the result was enlarged again to cover the screen.
        // Include the blur-overflow margin so the source is never upscaled merely
        // to feed the edge-compensation area.
        readonly property int backdropDecodeOverflow: 64
        // Blurred past 16 px a quarter of the pixels looks the same; sharp backdrops keep the full decode.
        readonly property real backdropDecodeScale: backdropWindow.backdropBlurRadius >= 16 ? 0.25
            : Math.max(1, backdropWindow.devicePixelRatio ?? 1)
        readonly property size backdropSourceSize: Qt.size(
            Math.ceil(((screen?.width ?? 1920) + backdropDecodeOverflow * 2) * backdropDecodeScale),
            Math.ceil(((screen?.height ?? 1080) + backdropDecodeOverflow * 2) * backdropDecodeScale))
        // A live wallpaper plays from the cached copy at the output's height, not a 4K original.
        readonly property int videoDecodeHeight: Math.ceil((screen?.height ?? 1080) * backdropDecodeScale)
        readonly property int thumbnailBlurStrength: Config.options?.background?.effects?.thumbnailBlurStrength ?? 50
        readonly property bool enableAnimatedBlur: backdropOptions.enableAnimatedBlur ?? false
        // Niri's backdrop is a full-screen visual layer, not a photo viewer. It
        // must always cover the output; persisted legacy `fit` values are ignored.
        readonly property int imageFillMode: Image.PreserveAspectCrop
        readonly property int videoFillMode: VideoOutput.PreserveAspectCrop
        readonly property int backdropDim: backdropOptions.dim ?? 35
        readonly property real backdropSaturation: backdropOptions.saturation ?? 0
        readonly property real backdropContrast: backdropOptions.contrast ?? 0
        readonly property bool vignetteEnabled: backdropOptions.vignetteEnabled ?? false
        readonly property real vignetteIntensity: backdropOptions.vignetteIntensity ?? 0.5
        readonly property real vignetteRadius: backdropOptions.vignetteRadius ?? 0.7
        readonly property bool useAuroraStyle: backdropOptions.useAuroraStyle ?? false
        readonly property real auroraOverlayOpacity: backdropOptions.auroraOverlayOpacity ?? 0.38
        readonly property bool enableAnimation: backdropOptions.enableAnimation ?? false

        readonly property string wallpaperPathRaw: Wallpapers.currentWallpaperPathForTarget(
            backdropWindow.ownBackdrop ? root.family + "-backdrop" : "backdrop",
            WallpaperListener.multiMonitorEnabled ? WallpaperListener.getMonitorName(backdropWindow.modelData) : "")

        readonly property bool wallpaperIsVideo: Wallpapers.isVideoFile(wallpaperPathRaw)
        readonly property bool wallpaperIsGif: wallpaperPathRaw.toLowerCase().endsWith(".gif")
        // A still backdrop of a live wallpaper is its frame: no decoder stays open for it.
        readonly property bool liveVideo: wallpaperIsVideo && enableAnimation
        readonly property bool frozenVideo: wallpaperIsVideo && !enableAnimation
        readonly property bool mediaPlays: backdropWindow.enableAnimation && !GlobalStates.screenLocked
            && !Appearance._gameModeActive && !Wallpapers.batteryPauseActive
            && (!CompositorService.isNiri || NiriService.inOverview)

        // Color quantizer for aurora-style adaptive colors
        ColorQuantizer {
            id: backdropColorQuantizer
            source: (Appearance.auroraEverywhere || Appearance.angelEverywhere)
                ? Wallpapers.stillUrlFor(backdropWindow.wallpaperPathRaw) : ""
            depth: 0
            rescaleSize: 10
        }

        readonly property color wallpaperDominantColor: (backdropColorQuantizer?.colors?.[0] ?? Appearance.colors.colPrimary)
        readonly property QtObject blendedColors: AdaptedMaterialScheme {
            color: CF.ColorUtils.mix(backdropWindow.wallpaperDominantColor, Appearance.colors.colPrimaryContainer, 0.8) || Appearance.colors.colSecondaryContainer
        }

        Item {
            id: backdropMedia
            anchors.fill: parent
            clip: true

            // Blur edge compensation: MultiEffect fades at boundaries because the
            // Gaussian kernel has no pixels beyond the item edge. To fix this, all
            // wallpaper source items are oversized by blurMax (64px) on every side,
            // and this parent clips the result to exact screen bounds.
            readonly property int blurOverflow: backdropWindow.backdropDecodeOverflow
            readonly property int mediaMargin: -blurOverflow

            // Overview/backdrop is a settled resource, not a second transition
            // owner. It follows the configured path without replaying the desktop
            // animation, so the hidden Overview resource can settle independently.
            WallpaperCrossfader {
                id: wallpaper
                onShowingRequestedChanged: glyphs.pictureInvalidated()
                anchors.fill: parent
                anchors.margins: parent.mediaMargin
                fillMode: backdropWindow.imageFillMode
                source: !backdropWindow.wallpaperIsGif && !backdropWindow.wallpaperIsVideo ? backdropWindow.wallpaperPathRaw : ""
                visible: !backdropWindow.useAuroraStyle && !backdropWindow.wallpaperIsGif && !backdropWindow.wallpaperIsVideo
                sourceSize: backdropWindow.backdropSourceSize
                enableTransitions: false
            }

            MultiEffect {
                anchors.fill: wallpaper
                source: wallpaper
                visible: wallpaper.ready && !backdropWindow.useAuroraStyle && !backdropWindow.wallpaperIsGif && !backdropWindow.wallpaperIsVideo
                blurEnabled: backdropWindow.backdropBlurRadius > 0
                blur: backdropWindow.backdropBlurRadius / 100.0
                blurMax: 64
                saturation: backdropWindow.backdropSaturation
                contrast: backdropWindow.backdropContrast
            }
            
            // Animated GIF wallpaper
            // Always loaded for GIFs: plays when animation enabled, frozen (first frame) when disabled
            AnimatedImage {
                id: gifWallpaper
                onStatusChanged: glyphs.pictureInvalidated()
                anchors.fill: parent
                anchors.margins: parent.mediaMargin
                fillMode: backdropWindow.imageFillMode
                source: backdropWindow.wallpaperIsGif ? Wallpapers.stillUrlFor(backdropWindow.wallpaperPathRaw) : ""
                asynchronous: true
                cache: false
                smooth: true
                mipmap: false
                visible: !backdropWindow.useAuroraStyle && backdropWindow.wallpaperIsGif && !(glyphs.active && glyphs.ownSubject)
                playing: visible && backdropWindow.mediaPlays

                layer.enabled: visible && Appearance.effectsEnabled
                    && backdropWindow.enableAnimatedBlur
                    && backdropWindow.backdropBlurRadius > 0
                layer.effect: MultiEffect {
                    blurEnabled: true
                    blur: (backdropWindow.backdropBlurRadius * Math.max(0, Math.min(1, backdropWindow.thumbnailBlurStrength / 100))) / 100.0
                    blurMax: 64
                    saturation: backdropWindow.backdropSaturation
                    contrast: backdropWindow.backdropContrast
                }
            }

            // A disabled animated backdrop is a still image: it renders that image and releases the decoder.
            Image {
                id: frozenVideoWallpaper
                onStatusChanged: glyphs.pictureInvalidated()
                anchors.fill: parent
                anchors.margins: parent.mediaMargin
                visible: !backdropWindow.useAuroraStyle && backdropWindow.frozenVideo
                source: visible ? Wallpapers.stillUrlFor(backdropWindow.wallpaperPathRaw) : ""
                fillMode: backdropWindow.imageFillMode
                asynchronous: true
                cache: false
                smooth: true
                sourceSize: backdropWindow.backdropSourceSize

                layer.enabled: visible && Appearance.effectsEnabled
                    && backdropWindow.enableAnimatedBlur
                    && backdropWindow.backdropBlurRadius > 0
                layer.effect: MultiEffect {
                    blurEnabled: true
                    blur: (backdropWindow.backdropBlurRadius * Math.max(0, Math.min(1, backdropWindow.thumbnailBlurStrength / 100))) / 100.0
                    blurMax: 64
                    saturation: backdropWindow.backdropSaturation
                    contrast: backdropWindow.backdropContrast
                }
            }

            VideoCrossfader {
                id: backdropVideo
                anchors.fill: parent
                mirrorOutput: WallpaperListener.getMonitorName(backdropWindow.modelData)
                anchors.margins: parent.mediaMargin
                visible: !backdropWindow.useAuroraStyle && backdropWindow.liveVideo && !(glyphs.active && glyphs.ownSubject)
                source: visible ? backdropWindow.wallpaperPathRaw : ""
                decodeHeight: glyphs.item?.videoReadHeight ?? backdropWindow.videoDecodeHeight
                decodeFps: glyphs.item?.readFps ?? 0
                glyphPlayback: glyphs.active
                seamlessLoop: !glyphs.active || !!glyphs.options.smoothLoop
                reportFrames: glyphs.active
                onFrameShown: glyphs.item?.pictureFrame()
                onPresentationChanged: glyphs.pictureInvalidated()
                fillMode: backdropWindow.videoFillMode
                enableTransitions: false
                shouldPlay: backdropWindow.mediaPlays

                layer.enabled: visible && Appearance.effectsEnabled
                    && backdropWindow.enableAnimatedBlur
                    && backdropWindow.backdropBlurRadius > 0
                layer.effect: MultiEffect {
                    blurEnabled: true
                    blur: (backdropWindow.backdropBlurRadius * Math.max(0, Math.min(1, backdropWindow.thumbnailBlurStrength / 100))) / 100.0
                    blurMax: 64
                    saturation: backdropWindow.backdropSaturation
                    contrast: backdropWindow.backdropContrast
                }
            }

            // Aurora-style blur (same as sidebars)
            Image {
                id: auroraWallpaper
                anchors.fill: parent
                anchors.margins: parent.mediaMargin
                fillMode: backdropWindow.imageFillMode
                // Decoded only when it can show: off, it held a hidden half-size copy of the wallpaper per output.
                source: backdropWindow.useAuroraStyle && !backdropWindow.wallpaperIsGif && !backdropWindow.wallpaperIsVideo
                    ? Wallpapers.stillUrlFor(backdropWindow.wallpaperPathRaw) : ""
                asynchronous: true
                cache: false
                smooth: true
                mipmap: false
                visible: backdropWindow.useAuroraStyle && status === Image.Ready && !backdropWindow.wallpaperIsGif && !backdropWindow.wallpaperIsVideo
                // Aurora is always blurred at full strength, so both the decoded
                // source and the effect's own texture run at half resolution. The
                // blur radius is halved with them (blurMax counts source pixels),
                // which keeps the visible blur identical.
                sourceSize.width: Math.round((backdropWindow.screen?.width ?? 1920) * 0.5)
                sourceSize.height: Math.round((backdropWindow.screen?.height ?? 1080) * 0.5)

                layer.enabled: visible && Appearance.effectsEnabled
                layer.smooth: true
                layer.textureSize: Qt.size(Math.round(width * 0.5), Math.round(height * 0.5))
                layer.effect: MultiEffect {
                    source: auroraWallpaper
                    anchors.fill: source
                    saturation: Appearance.angelEverywhere
                        ? Appearance.angel.blurSaturation
                        : (Appearance.effectsEnabled ? Appearance.aurora.backdropSaturation : 0)
                    blurEnabled: Appearance.effectsEnabled
                    blurMax: 32
                    blur: Appearance.effectsEnabled ? 1 : 0
                }
            }
            
            // Aurora-style for GIFs
            AnimatedImage {
                id: auroraGifWallpaper
                anchors.fill: parent
                anchors.margins: parent.mediaMargin
                fillMode: backdropWindow.imageFillMode
                source: backdropWindow.useAuroraStyle && backdropWindow.wallpaperIsGif ? gifWallpaper.source : ""
                asynchronous: true
                cache: false
                smooth: true
                mipmap: false
                visible: backdropWindow.useAuroraStyle && backdropWindow.wallpaperIsGif
                playing: visible && backdropWindow.mediaPlays

                layer.enabled: visible && Appearance.effectsEnabled
                    && backdropWindow.enableAnimatedBlur
                layer.effect: MultiEffect {
                    source: auroraGifWallpaper
                    anchors.fill: source
                    saturation: Appearance.angelEverywhere
                        ? Appearance.angel.blurSaturation
                        : (Appearance.effectsEnabled ? Appearance.aurora.backdropSaturation : 0)
                    blurEnabled: Appearance.effectsEnabled
                    blurMax: 64
                    blur: Appearance.effectsEnabled ? 1 : 0
                }
            }

            Image {
                id: auroraFrozenVideoWallpaper
                anchors.fill: parent
                anchors.margins: parent.mediaMargin
                visible: backdropWindow.useAuroraStyle && backdropWindow.frozenVideo
                source: visible ? Wallpapers.stillUrlFor(backdropWindow.wallpaperPathRaw) : ""
                fillMode: backdropWindow.imageFillMode
                asynchronous: true
                cache: false
                smooth: true
                sourceSize.width: Math.round((backdropWindow.screen?.width ?? 1920) * 0.5)
                sourceSize.height: Math.round((backdropWindow.screen?.height ?? 1080) * 0.5)

                layer.enabled: visible && Appearance.effectsEnabled
                layer.smooth: true
                layer.textureSize: Qt.size(Math.round(width * 0.5), Math.round(height * 0.5))
                layer.effect: MultiEffect {
                    source: auroraFrozenVideoWallpaper
                    anchors.fill: source
                    saturation: Appearance.angelEverywhere
                        ? Appearance.angel.blurSaturation
                        : (Appearance.effectsEnabled ? Appearance.aurora.backdropSaturation : 0)
                    blurEnabled: Appearance.effectsEnabled
                    blurMax: 64
                    blur: Appearance.effectsEnabled ? 1 : 0
                }
            }

            // Aurora-style for Videos: a player of its own, so the other one is never loaded behind it.
            VideoCrossfader {
                id: auroraVideoWallpaper
                anchors.fill: parent
                mirrorOutput: WallpaperListener.getMonitorName(backdropWindow.modelData)
                anchors.margins: parent.mediaMargin
                visible: backdropWindow.useAuroraStyle && backdropWindow.liveVideo
                source: visible ? backdropWindow.wallpaperPathRaw : ""
                decodeHeight: backdropWindow.videoDecodeHeight
                fillMode: backdropWindow.videoFillMode
                enableTransitions: false
                shouldPlay: backdropWindow.mediaPlays

                layer.enabled: visible && Appearance.effectsEnabled
                    && backdropWindow.enableAnimatedBlur
                layer.effect: MultiEffect {
                    source: auroraVideoWallpaper
                    anchors.fill: source
                    saturation: Appearance.angelEverywhere
                        ? Appearance.angel.blurSaturation
                        : (Appearance.effectsEnabled ? Appearance.aurora.backdropSaturation : 0)
                    blurEnabled: Appearance.effectsEnabled
                    blurMax: 64
                    blur: Appearance.effectsEnabled ? 1 : 0
                }
            }

            // Aurora-style color overlay
            Rectangle {
                anchors.fill: parent
                visible: backdropWindow.useAuroraStyle
                color: CF.ColorUtils.transparentize(
                    (backdropWindow.blendedColors?.colLayer0 ?? Appearance.colors.colLayer0Base), 
                    backdropWindow.auroraOverlayOpacity
                )
            }

            // Legacy dim overlay (non-aurora)
            Rectangle {
                anchors.fill: parent
                visible: !backdropWindow.useAuroraStyle
                color: "black"
                opacity: backdropWindow.backdropDim / 100.0
            }

            // Vignette effect at bar level
            Rectangle {
                id: barVignette
                // the active family's bar edge, and its own vignette setting (a family without one shows none)
                readonly property string barEdge: ShellLayoutController.desktopInsets(String(backdropWindow.modelData?.name ?? "")).barEdge || "top"
                readonly property bool isVertical: barEdge === "left" || barEdge === "right"
                readonly property bool isBarAtTop: barEdge === "top"
                readonly property bool isBarAtLeft: barEdge === "left"
                readonly property bool barVignetteEnabled: Config.family?.bar?.vignette?.enabled ?? false
                readonly property real barVignetteIntensity: Config.family?.bar?.vignette?.intensity ?? 0.6
                readonly property real barVignetteRadius: Config.family?.bar?.vignette?.radius ?? 0.5

                anchors {
                    left: isVertical ? (isBarAtLeft ? parent.left : undefined) : parent.left
                    right: isVertical ? (isBarAtLeft ? undefined : parent.right) : parent.right
                    top: isVertical ? parent.top : (isBarAtTop ? parent.top : undefined)
                    bottom: isVertical ? parent.bottom : (isBarAtTop ? undefined : parent.bottom)
                }

                width: isVertical ? Math.max(200, backdropWindow.modelData.width * barVignetteRadius) : undefined
                height: isVertical ? undefined : Math.max(200, backdropWindow.modelData.height * barVignetteRadius)
                visible: barVignetteEnabled
                
                gradient: Gradient {
                    orientation: barVignette.isVertical ? Gradient.Horizontal : Gradient.Vertical
                    
                    GradientStop { 
                        position: 0.0
                        color: (barVignette.isBarAtTop || barVignette.isBarAtLeft)
                            ? Qt.rgba(0, 0, 0, barVignette.barVignetteIntensity)
                            : "transparent"
                    }
                    GradientStop { 
                        position: barVignette.barVignetteRadius
                        color: "transparent"
                    }
                    GradientStop { 
                        position: 1.0
                        color: (barVignette.isBarAtTop || barVignette.isBarAtLeft)
                            ? "transparent"
                            : Qt.rgba(0, 0, 0, barVignette.barVignetteIntensity)
                    }
                }
            }
            
            // Legacy vignette effect (bottom gradient)
            Rectangle {
                anchors.fill: parent
                visible: backdropWindow.vignetteEnabled
                gradient: Gradient {
                    GradientStop { position: 0.0; color: "transparent" }
                    GradientStop { position: backdropWindow.vignetteRadius; color: "transparent" }
                    GradientStop { position: 1.0; color: Qt.rgba(0, 0, 0, backdropWindow.vignetteIntensity) }
                }
            }
        }

        // The glyph wallpaper is the wallpaper here too: the overview's backdrop is the same picture, drawn the same way.
        // The family's own writing of the picture (its part `wallpaper.<name>`), as on the desktop.
        FamilyPart {
            id: written
            anchors.fill: backdropMedia
            when: FamilyStyle.backdropTexture.length > 0 && !backdropWindow.useAuroraStyle
            part: "wallpaper." + FamilyStyle.backdropTexture
            props: ({ source: backdropMedia, picture: backdropWindow.wallpaperPathRaw, live: backdropWindow.wallpaperIsGif || backdropWindow.wallpaperIsVideo })
        }
        WallpaperGlyphs {
            id: glyphs
            cacheWhileIdle: false
            publishPhase: Wallpapers.desktopShowsBackdrop && !Wallpapers.activeOwnBackground
            pictureTransitioning: backdropVideo.visualTransition
            framed: backdropVideo.visible && backdropVideo.shouldPlay
            anchors.fill: backdropMedia
            picture: backdropWindow.useAuroraStyle ? null : written.item ?? backdropMedia
            path: backdropWindow.wallpaperPathRaw
            output: WallpaperListener.getMonitorName(backdropWindow.modelData)
            // Seen only through the overview: elsewhere it is drawn once and waits.
            live: Wallpapers.desktopShowsBackdrop || NiriService.inOverview
        }
    }
}
