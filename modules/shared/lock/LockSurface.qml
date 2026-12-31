import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import QtMultimedia
import Qt5Compat.GraphicalEffects
import Quickshell.Services.UPower
import Quickshell.Services.Mpris
import qs
import qs.services
import qs.services.deferred
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import qs.modules.common.glyph
import qs.modules.shared.background.widgets.clock as BackgroundClock
import Quickshell
import Quickshell.Services.SystemTray

MouseArea {
    id: root
    required property LockContext context
    
    // States: "clock" (initial view) or "login" (password entry)
    property string currentView: "clock"
    // Show login view when explicitly switched OR when there's password text
    property bool showLoginView: currentView === "login"
    property bool hasAttemptedUnlock: false
    property bool oskVisible: false
    
    readonly property bool requirePasswordToPower: Config.options?.lock?.security?.requirePasswordToPower ?? true
    readonly property bool blurEnabled: Config.family?.lock?.blur?.enable ?? true
    readonly property bool useSafeBlurPipeline: CompositorService.isNiri
    readonly property real blurAmount: 0.8
    readonly property real blurRadius: Config.family?.lock?.blur?.radius ?? 64
    readonly property real blurZoom: Config.family?.lock?.blur?.extraZoom ?? 1.1
    readonly property bool enableAnimation: Config.options?.lock?.enableAnimation ?? false
    readonly property bool _zzz: Appearance.zzzEverywhere
    readonly property bool editorial: Appearance.editorialEverywhere

    // Widget visibility
    readonly property bool showWeather: Config.family?.lock?.widgets?.weather ?? true
    readonly property bool showMedia: Config.family?.lock?.widgets?.media ?? true
    readonly property bool showLyrics: Config.family?.lock?.widgets?.lyrics ?? false
    readonly property bool showPowerButtons: Config.family?.lock?.widgets?.powerButtons ?? true
    readonly property bool showHintText: Config.family?.lock?.widgets?.hintText ?? true

    // The words outside a plate stand on the wallpaper itself, which can be pale at the top and deep at the foot: each
    // ink is the scheme's, moved only as far as the ground under it asks (6:1, the blur moves the picture a little). The rect is in parts of the screen, `scrim`
    // the black this surface lays over it there.
    function inkOver(ink: color, x: real, y: real, w: real, h: real, scrim: real): color {
        const seen = Lume.readFrom(WallpaperLuma.imagePath(root._wallpaperSource), root.Screen.name,
            root.width * x, root.height * y, root.width * w, root.height * h)
        if (!seen) return ink
        const dim = Config.family?.lock?.dim
        const keep = (1 - scrim) * (1 - ((dim?.enable ?? false) ? (dim?.opacity ?? 0.3) : 0))
        const ground = Qt.rgba(seen.color.r * keep, seen.color.g * keep, seen.color.b * keep, 1)
        // The scheme's inverse ink first: pushing the hue of a near-white down to a dark one turns it violet.
        const turned = !root.editorial && ColorUtils.contrastRatio(ink, ground) < 6 ? Appearance.m3colors.m3inverseOnSurface : ink
        return ColorUtils.ensureReadable(turned, ground, 6)
    }
    // A black shadow lifts a pale ink; under a dark one it is only mud.
    function castsShadow(ink: color): bool {
        return Appearance.effectsEnabled && !root._zzz && !root.editorial && ink.hslLightness > 0.5
    }
    readonly property color wordInk: root.editorial ? Appearance.editorial.ink : Appearance.colors.colOnSurface
    readonly property color quietInk: root.editorial ? Appearance.editorial.muted : Appearance.colors.colOnSurfaceVariant
    readonly property color statusInk: root.inkOver(root.wordInk, 0.35, 0, 0.3, 0.1, 0.1)
    readonly property color statusQuiet: root.inkOver(root.quietInk, 0.35, 0, 0.3, 0.1, 0.1)
    readonly property rect clockZone: clockView.clockPosition === "topLeft" ? Qt.rect(0, 0.08, 0.35, 0.25)
        : clockView.clockPosition === "bottomLeft" ? Qt.rect(0, 0.6, 0.35, 0.25) : Qt.rect(0.35, 0.28, 0.3, 0.25)
    readonly property color clockInk: root.inkOver(root.wordInk, root.clockZone.x, root.clockZone.y, root.clockZone.width, root.clockZone.height, 0.08)
    readonly property color dateInk: root.editorial
        ? root.inkOver(root.quietInk, root.clockZone.x, root.clockZone.y, root.clockZone.width, root.clockZone.height, 0.08) : root.clockInk
    readonly property color noticeInk: root.inkOver(root.quietInk, 0.35, 0.6, 0.3, 0.25, 0.15)
    readonly property color footInk: root.inkOver(root.wordInk, 0, 0.85, 0.3, 0.12, 0.26)
    readonly property color footQuiet: root.inkOver(root.quietInk, 0, 0.85, 0.3, 0.12, 0.26)
    readonly property color hintInk: root.inkOver(root.quietInk, 0.35, 0.88, 0.3, 0.1, 0.28)
    readonly property color loginInk: root.inkOver(Appearance.colors.colOnSurface, 0.35, 0.3, 0.3, 0.4, 0.44)
    readonly property color loginFootInk: root.inkOver(root.quietInk, 0, 0.88, 0.3, 0.1, 0.57)

    function safeLockNotificationImage(source): string {
        const value = String(source ?? "")
        return value.startsWith("image://qsimage/") ? "" : value
    }
    
    // Wallpaper path resolution
    readonly property string _wallpaperSource: Config.options?.background?.wallpaperPath ?? ""
    readonly property bool wallpaperIsVideo: {
        const lp = _wallpaperSource.toLowerCase();
        return lp.endsWith(".mp4") || lp.endsWith(".webm") || lp.endsWith(".mkv") || lp.endsWith(".avi") || lp.endsWith(".mov");
    }
    readonly property bool wallpaperIsGif: _wallpaperSource.toLowerCase().endsWith(".gif")
    // Static image source: the file itself, a video's still frame, a gif's first frame
    readonly property string _staticWallpaperPath: Wallpapers.stillUrlFor(_wallpaperSource)
    
    // Safe fallback background color (prevents red screen on errors)
    Rectangle {
        anchors.fill: parent
        color: Appearance.colors.colLayer0
        z: -1
    }
    
    // Static background wallpaper with blur (fallback for video/gif when animation disabled, or primary for static wallpapers)
    Image {
        id: backgroundWallpaper
        anchors.fill: parent
        // Drop source on the safe blur path so the FastBlur layer never
        // allocates a shader on Niri (where the MultiEffect path is the
        // only renderer used).  Some GPU drivers leak a red buffer when the
        // FastBlur shader fails to load even on an invisible item.
        source: root.useSafeBlurPipeline ? "" : root._staticWallpaperPath
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        // Don't retain decoded pixmap in QPixmapCache after the lock surface
        // is destroyed — wallpaper is only ever rendered while locked, and
        // global QPixmapCache entries are one of the JSGC mapping leak vectors
        // tracked in #163/#164.
        cache: false
        visible: !root.wallpaperIsGif && !root.wallpaperIsVideo && !root.useSafeBlurPipeline
        onStatusChanged: {
            if (status === Image.Error) console.error("[LockSurface] Image load error:", source)
        }
        
        layer.enabled: root.blurEnabled && !root.useSafeBlurPipeline
        layer.effect: FastBlur {
            radius: root.blurRadius
        }
        
        transform: Scale {
            origin.x: backgroundWallpaper.width / 2
            origin.y: backgroundWallpaper.height / 2
            xScale: root.blurEnabled ? root.blurZoom : 1
            yScale: root.blurEnabled ? root.blurZoom : 1
        }
    }
    GlyphField {
        surface: "lockScreen"
        anchors.fill: parent
        source: backgroundWallpaper
        tracker: root
        active: !root.blurEnabled && backgroundWallpaper.visible
        reach: 150
    }

    Image {
        id: backgroundWallpaperSource
        anchors.fill: parent
        source: root.useSafeBlurPipeline && !root.wallpaperIsGif && !root.wallpaperIsVideo ? root._staticWallpaperPath : ""
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        // Same as backgroundWallpaper — don't retain in QPixmapCache (#163).
        cache: false
        visible: false
        z: -2
        onStatusChanged: {
            if (status === Image.Error) console.error("[LockSurface] Image source load error:", source)
        }
    }
    
    // Animated GIF wallpaper
    // Shows first frame when enableAnimation is false, plays when true
    AnimatedImage {
        id: gifWallpaper
        anchors.fill: parent
        visible: root.wallpaperIsGif && !root.useSafeBlurPipeline
        // Same red-buffer guard as backgroundWallpaper above.
        source: (root.wallpaperIsGif && !root.useSafeBlurPipeline) ? root._wallpaperSource : ""
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        cache: false
        playing: visible && root.enableAnimation && !Wallpapers.batteryPauseActive
        onStatusChanged: {
            if (status === Image.Error) console.error("[LockSurface] GIF load error:", source)
        }
        
        layer.enabled: root.blurEnabled && !root.useSafeBlurPipeline
        layer.effect: FastBlur {
            radius: root.blurRadius
        }
        
        transform: Scale {
            origin.x: gifWallpaper.width / 2
            origin.y: gifWallpaper.height / 2
            xScale: root.blurEnabled ? root.blurZoom : 1
            yScale: root.blurEnabled ? root.blurZoom : 1
        }
    }

    AnimatedImage {
        id: gifWallpaperSource
        anchors.fill: parent
        source: root.useSafeBlurPipeline && root.wallpaperIsGif ? root._wallpaperSource : ""
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        cache: false
        playing: root.enableAnimation && !Wallpapers.batteryPauseActive
        visible: false
        z: -2
        onStatusChanged: {
            if (status === Image.Error) console.error("[LockSurface] GIF source load error:", source)
        }
    }
    
    // Video wallpaper
    // Shows first frame (paused) when enableAnimation is false, plays when true
    Video {
        id: videoWallpaper
        anchors.fill: parent
        visible: root.wallpaperIsVideo && !root.useSafeBlurPipeline
        // source already gates on useSafeBlurPipeline below; layer.enabled
        // is gated to keep the FastBlur shader from being compiled on Niri.
        source: {
            if (!root.wallpaperIsVideo || root.useSafeBlurPipeline || !root._wallpaperSource) return "";
            const path = root._wallpaperSource;
            return FileUtils.fileUrl(path);
        }
        fillMode: VideoOutput.PreserveAspectCrop
        loops: MediaPlayer.Infinite
        muted: true
        autoPlay: true

        readonly property bool shouldPlay: root.enableAnimation && !Wallpapers.batteryPauseActive

        function pauseAndShowFirstFrame() {
            pause()
            seek(0)
        }

        onPlaybackStateChanged: {
            if (playbackState === MediaPlayer.PlayingState && !shouldPlay)
                pauseAndShowFirstFrame()
            if (playbackState === MediaPlayer.StoppedState && visible && shouldPlay)
                play()
        }

        onShouldPlayChanged: {
            if (visible && root.wallpaperIsVideo) {
                if (shouldPlay) play()
                else pauseAndShowFirstFrame()
            }
        }
        
        onVisibleChanged: {
            if (visible && root.wallpaperIsVideo) {
                if (shouldPlay) play()
                else pauseAndShowFirstFrame()
            } else {
                pause()
            }
        }
        
        onErrorOccurred: (error, errorString) => {
            console.error("[LockSurface] Video wallpaper error:", error, errorString, "source:", source)
        }
        
        layer.enabled: root.blurEnabled && !root.useSafeBlurPipeline
        layer.effect: FastBlur {
            radius: root.blurRadius
        }
        
        transform: Scale {
            origin.x: videoWallpaper.width / 2
            origin.y: videoWallpaper.height / 2
            xScale: root.blurEnabled ? root.blurZoom : 1
            yScale: root.blurEnabled ? root.blurZoom : 1
        }
    }

    Video {
        id: videoWallpaperSource
        anchors.fill: parent
        visible: false
        z: -2
        source: {
            if (!root.useSafeBlurPipeline || !root.wallpaperIsVideo || !root._wallpaperSource) return "";
            const path = root._wallpaperSource;
            return FileUtils.fileUrl(path);
        }
        fillMode: VideoOutput.PreserveAspectCrop
        loops: MediaPlayer.Infinite
        muted: true
        autoPlay: true

        readonly property bool shouldPlay: root.enableAnimation && !Wallpapers.batteryPauseActive

        function pauseAndShowFirstFrame() {
            pause()
            seek(0)
        }

        onPlaybackStateChanged: {
            if (playbackState === MediaPlayer.PlayingState && !shouldPlay)
                pauseAndShowFirstFrame()
            if (playbackState === MediaPlayer.StoppedState && root.useSafeBlurPipeline && root.wallpaperIsVideo && shouldPlay)
                play()
        }

        onShouldPlayChanged: {
            if (root.useSafeBlurPipeline && root.wallpaperIsVideo) {
                if (shouldPlay) play()
                else pauseAndShowFirstFrame()
            }
        }
        
        onErrorOccurred: (error, errorString) => {
            console.error("[LockSurface] Video wallpaper source error:", error, errorString, "source:", source)
        }
    }

    MultiEffect {
        id: backgroundWallpaperSafe
        anchors.fill: parent
        source: root.wallpaperIsGif ? gifWallpaperSource
              : root.wallpaperIsVideo ? videoWallpaperSource
              : backgroundWallpaperSource
        visible: root.useSafeBlurPipeline
        z: -1

        blurEnabled: root.blurEnabled
        blur: root.blurAmount
        blurMax: root.blurRadius
        saturation: 0.5

        transform: Scale {
            origin.x: backgroundWallpaperSafe.width / 2
            origin.y: backgroundWallpaperSafe.height / 2
            xScale: root.blurEnabled ? root.blurZoom : 1
            yScale: root.blurEnabled ? root.blurZoom : 1
        }
    }
    
    // Gradient overlay for better text readability
    Rectangle {
        anchors.fill: parent
        gradient: Gradient {
            GradientStop { position: 0.0; color: Qt.rgba(0, 0, 0, 0.1) }
            GradientStop { position: 0.5; color: Qt.rgba(0, 0, 0, 0.05) }
            GradientStop { position: 1.0; color: Qt.rgba(0, 0, 0, 0.3) }
        }
    }

    // Smoke overlay for login view (dims background)
    Rectangle {
        id: smokeOverlay
        anchors.fill: parent
        color: Qt.rgba(0, 0, 0, 0.4)
        opacity: root.showLoginView ? 1 : 0
        Behavior on opacity {
            NumberAnimation {
                duration: 350
                easing.type: Easing.OutCubic
            }
        }
    }
    
    // Unlock success overlay (fade to white/black on unlock)
    Rectangle {
        id: unlockOverlay
        anchors.fill: parent
        color: Appearance.colors.colLayer0
        opacity: 0
        z: 100
        
        NumberAnimation {
            id: unlockFadeAnim
            target: unlockOverlay
            property: "opacity"
            from: 0; to: 1
            duration: 300
            easing.type: Easing.InQuad
        }
    }
    
    // Trigger unlock animation before actually unlocking
    Connections {
        target: root.context
        function onUnlocked(action) {
            unlockFadeAnim.start()
        }
    }

    // Wallpaper dim overlay
    Rectangle {
        anchors.fill: parent
        color: Appearance.colors.colScrim
        opacity: (Config.family?.lock?.dim?.enable ?? false) ? (Config.family?.lock?.dim?.opacity ?? 0.3) : 0
        z: 0

        Behavior on opacity {
            NumberAnimation { duration: 300; easing.type: Easing.OutCubic }
        }
    }

    // ===== CLOCK VIEW (Initial) =====
    Item {
        id: clockView
        anchors.fill: parent
        opacity: root.showLoginView ? 0 : 1
        visible: opacity > 0
        scale: root.showLoginView ? 0.92 : 1
        
        Behavior on opacity {
            enabled: Appearance.animationsEnabled
            NumberAnimation {
                duration: Appearance.animation.elementMoveEnter.duration
                easing.type: Appearance.animation.elementMoveEnter.type
                easing.bezierCurve: Appearance.animation.elementMoveEnter.bezierCurve
            }
        }
        Behavior on scale {
            enabled: Appearance.animationsEnabled
            NumberAnimation {
                duration: Appearance.animation.elementMoveEnter.duration
                easing.type: Appearance.animation.elementMoveEnter.type
                easing.bezierCurve: Appearance.animation.elementMoveEnter.bezierCurve
            }
        }
        
        // Config-driven clock properties
        readonly property string clockStyle: Config.family?.lock?.clock?.style ?? "default"
        readonly property string clockPosition: Config.family?.lock?.clock?.position ?? "center"
        readonly property bool statusEnabled: Config.family?.lock?.status?.enable ?? true

        // Status row - compact indicators at top
        Loader {
            active: clockView.statusEnabled
            asynchronous: true
            anchors {
                top: parent.top
                topMargin: 24
                horizontalCenter: parent.horizontalCenter
            }

            sourceComponent: Row {
                spacing: 16

                // WiFi
                Revealer {
                    reveal: Network.ethernet || Network.wifiEnabled
                Row {
                    spacing: 4

                    MaterialSymbol {
                        anchors.verticalCenter: parent.verticalCenter
                        text: Network.materialSymbol ?? "signal_wifi_off"
                        iconSize: 16
                        color: root.statusInk

                        layer.enabled: root.castsShadow(color)
                        layer.effect: DropShadow {
                            horizontalOffset: 0; verticalOffset: 1; radius: 4; samples: 9
                            color: Qt.rgba(0, 0, 0, 0.4)
                        }
                    }

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: Network.ethernet ? Translation.tr("Ethernet") : (Network.networkName ?? "")
                        visible: text.length > 0 && text.length < 16
                        font.pixelSize: Appearance.font.pixelSize.smaller
                        font.family: Appearance.font.family.main
                        color: root.statusQuiet

                        layer.enabled: root.castsShadow(color)
                        layer.effect: DropShadow {
                            horizontalOffset: 0; verticalOffset: 1; radius: 4; samples: 9
                            color: Qt.rgba(0, 0, 0, 0.4)
                        }
                    }
                }
                }

                // Bluetooth
                Revealer {
                    reveal: BluetoothStatus.enabled
                MaterialSymbol {
                    anchors.verticalCenter: parent.verticalCenter
                    text: BluetoothStatus.connected ? "bluetooth_connected" : "bluetooth"
                    iconSize: 16
                    color: root.statusInk

                    layer.enabled: root.castsShadow(color)
                    layer.effect: DropShadow {
                        horizontalOffset: 0; verticalOffset: 1; radius: 4; samples: 9
                        color: Qt.rgba(0, 0, 0, 0.4)
                    }
                }
                }

                // Volume
                Row {
                    spacing: 4

                    MaterialSymbol {
                        anchors.verticalCenter: parent.verticalCenter
                        text: Audio.value <= 0 ? "volume_off"
                            : Audio.value < 0.33 ? "volume_mute"
                            : Audio.value < 0.66 ? "volume_down"
                            : "volume_up"
                        iconSize: 16
                        color: root.statusInk

                        layer.enabled: root.castsShadow(color)
                        layer.effect: DropShadow {
                            horizontalOffset: 0; verticalOffset: 1; radius: 4; samples: 9
                            color: Qt.rgba(0, 0, 0, 0.4)
                        }
                    }

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: Math.round(Audio.value * 100) + "%"
                        font.pixelSize: Appearance.font.pixelSize.smaller
                        font.family: Appearance.font.family.numbers
                        color: root.statusQuiet

                        layer.enabled: root.castsShadow(color)
                        layer.effect: DropShadow {
                            horizontalOffset: 0; verticalOffset: 1; radius: 4; samples: 9
                            color: Qt.rgba(0, 0, 0, 0.4)
                        }
                    }
                }

                // Battery (laptop only)
                Revealer {
                    reveal: UPower.displayDevice?.isPresent ?? false
                Row {
                    id: topBatteryRow
                    spacing: 4

                    readonly property int batteryLevel: Math.round((UPower.displayDevice?.percentage ?? 0) * 100)
                    readonly property bool isCharging: UPower.displayDevice?.state === UPowerDeviceState.Charging

                    MaterialSymbol {
                        anchors.verticalCenter: parent.verticalCenter
                        text: {
                            if (topBatteryRow.isCharging) return "battery_charging_full"
                            if (topBatteryRow.batteryLevel <= 10) return "battery_alert"
                            if (topBatteryRow.batteryLevel <= 30) return "battery_2_bar"
                            if (topBatteryRow.batteryLevel <= 60) return "battery_4_bar"
                            if (topBatteryRow.batteryLevel <= 80) return "battery_5_bar"
                            return "battery_full"
                        }
                        iconSize: 16
                        color: (topBatteryRow.batteryLevel <= 15 && !topBatteryRow.isCharging)
                            ? Appearance.colors.colError
                            : (root.statusInk)

                        layer.enabled: root.castsShadow(color)
                        layer.effect: DropShadow {
                            horizontalOffset: 0; verticalOffset: 1; radius: 4; samples: 9
                            color: Qt.rgba(0, 0, 0, 0.4)
                        }
                    }

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: topBatteryRow.batteryLevel + "%"
                        font.pixelSize: Appearance.font.pixelSize.smaller
                        font.family: Appearance.font.family.numbers
                        color: root.statusQuiet

                        layer.enabled: root.castsShadow(color)
                        layer.effect: DropShadow {
                            horizontalOffset: 0; verticalOffset: 1; radius: 4; samples: 9
                            color: Qt.rgba(0, 0, 0, 0.4)
                        }
                    }
                }
                }
            }
        }

        // Clock container - position-aware
        Item {
            id: clockContainer
            width: clockContent.implicitWidth
            height: clockContent.implicitHeight

            states: [
                State {
                    name: "center"; when: clockView.clockPosition === "center"
                    AnchorChanges {
                        target: clockContainer
                        anchors.horizontalCenter: clockView.horizontalCenter
                        anchors.verticalCenter: clockView.verticalCenter
                    }
                    PropertyChanges { target: clockContainer; anchors.verticalCenterOffset: -80 }
                },
                State {
                    name: "topLeft"; when: clockView.clockPosition === "topLeft"
                    AnchorChanges {
                        target: clockContainer
                        anchors.left: clockView.left
                        anchors.top: clockView.top
                    }
                    PropertyChanges { target: clockContainer; anchors.leftMargin: 48; anchors.topMargin: 80 }
                },
                State {
                    name: "bottomLeft"; when: clockView.clockPosition === "bottomLeft"
                    AnchorChanges {
                        target: clockContainer
                        anchors.left: clockView.left
                        anchors.bottom: clockView.bottom
                    }
                    PropertyChanges { target: clockContainer; anchors.leftMargin: 48; anchors.bottomMargin: 140 }
                }
            ]

            // Default digital clock
            ColumnLayout {
                id: clockContent
                visible: clockView.clockStyle !== "analog"
                spacing: 4

                Text {
                    id: clockText
                    Layout.alignment: clockView.clockPosition === "center" ? Qt.AlignHCenter : Qt.AlignLeft
                    text: DateTime.time
                    font.pixelSize: Math.round((clockView.clockStyle === "minimal" ? 72 : 112) * Appearance.fontSizeScale)
                    font.weight: root.editorial ? Font.Normal : Font.Light
                    font.family: Appearance.font.family.numbers
                    font.letterSpacing: root.editorial ? -1.2 : 0
                    color: root.clockInk

                    layer.enabled: root.castsShadow(color)
                    layer.effect: DropShadow {
                        horizontalOffset: 0
                        verticalOffset: 3
                        radius: 16
                        samples: 33
                        color: Qt.rgba(0, 0, 0, 0.5)
                    }
                }

                Text {
                    id: dateText
                    Layout.alignment: clockView.clockPosition === "center" ? Qt.AlignHCenter : Qt.AlignLeft
                    text: Translation.locale.toString(new Date(), "dddd, d MMMM")
                    font.pixelSize: Math.round((clockView.clockStyle === "minimal" ? 15 : 20) * Appearance.fontSizeScale)
                    font.weight: root.editorial ? Font.DemiBold : Font.Normal
                    font.family: root.editorial ? Appearance.editorial.displayFamily : Appearance.font.family.title
                    font.letterSpacing: root.editorial ? 1.1 : 0.5
                    font.capitalization: root.editorial ? Font.AllUppercase : Font.MixedCase
                    color: root.dateInk

                    layer.enabled: root.castsShadow(color)
                    layer.effect: DropShadow {
                        horizontalOffset: 0
                        verticalOffset: 1
                        radius: 8
                        samples: 17
                        color: Qt.rgba(0, 0, 0, 0.4)
                    }

                    Timer {
                        interval: 60000
                        running: true
                        repeat: true
                        onTriggered: dateText.text = Translation.locale.toString(new Date(), "dddd, d MMMM")
                    }
                }
            }

            // Analog clock - CookieClock from background widgets
            Loader {
                id: analogClockLoader
                active: clockView.clockStyle === "analog"
                asynchronous: true
                anchors.centerIn: parent

                sourceComponent: Item {
                    id: analogRoot
                    width: cookieClock.implicitSize + dateTextAnalog.implicitHeight + 20
                    height: width

                    BackgroundClock.CookieClock {
                        id: cookieClock
                        implicitSize: Math.round(230 * Appearance.fontSizeScale)
                        anchors.horizontalCenter: parent.horizontalCenter
                    }

                    Text {
                        id: dateTextAnalog
                        anchors {
                            horizontalCenter: parent.horizontalCenter
                            top: cookieClock.bottom
                            topMargin: 16
                        }
                        text: Translation.locale.toString(new Date(), "dddd, d MMMM")
                        font.pixelSize: Math.round(16 * Appearance.fontSizeScale)
                        font.weight: root.editorial ? Font.DemiBold : Font.Normal
                        font.family: root.editorial ? Appearance.editorial.displayFamily : Appearance.font.family.title
                        font.letterSpacing: root.editorial ? 1.1 : 0.5
                        font.capitalization: root.editorial ? Font.AllUppercase : Font.MixedCase
                        color: root.dateInk

                        layer.enabled: root.castsShadow(color)
                        layer.effect: DropShadow {
                            horizontalOffset: 0; verticalOffset: 1; radius: 8; samples: 17
                            color: Qt.rgba(0, 0, 0, 0.4)
                        }

                        Timer {
                            interval: 60000; running: true; repeat: true
                            onTriggered: dateTextAnalog.text = Translation.locale.toString(new Date(), "dddd, d MMMM")
                        }
                    }
                }
            }
        }

        // Media player widget (below clock) - only show if music is actually playing or paused
        Loader {
            id: mediaWidgetLoader
            asynchronous: true
            active: root.showMedia &&
                    MprisController.activePlayer !== null && 
                    MprisController.activePlayer.playbackState !== MprisPlaybackState.Stopped &&
                    (MprisController.titleOf(MprisController.activePlayer)?.length > 0 ?? false)
            anchors {
                horizontalCenter: parent.horizontalCenter
                top: parent.verticalCenter
                topMargin: 60
            }
            
            sourceComponent: LockMediaWidget {
                player: MprisController.activePlayer
                lyrics: root.showLyrics
                width: 360
                height: 120 + sheetShown
            }
        }

        // Lock screen notifications - grouped by app, read-only
        Loader {
            id: lockNotificationsLoader
            readonly property bool lockNotifEnabled: Config.family?.lock?.notifications?.enable ?? false
            readonly property int lockNotifMaxCount: Config.family?.lock?.notifications?.maxCount ?? 3
            readonly property bool lockNotifShowBody: Config.family?.lock?.notifications?.showBody ?? true
            readonly property string lockNotifPosition: {
                const pos = Config.family?.lock?.notifications?.position ?? "auto"
                return pos === "auto" ? "center" : pos
            }
            active: lockNotifEnabled && Notifications.list.length > 0
            asynchronous: true

            anchors {
                top: mediaWidgetLoader.active ? mediaWidgetLoader.bottom : parent.verticalCenter
                topMargin: mediaWidgetLoader.active ? 16 : 100
                bottom: parent.bottom
                bottomMargin: 80
            }
            width: Math.min(380, parent.width - 80)

            states: [
                State {
                    name: "center"; when: lockNotificationsLoader.lockNotifPosition === "center"
                    AnchorChanges {
                        target: lockNotificationsLoader
                        anchors.horizontalCenter: clockView.horizontalCenter
                    }
                },
                State {
                    name: "left"; when: lockNotificationsLoader.lockNotifPosition === "left"
                    AnchorChanges {
                        target: lockNotificationsLoader
                        anchors.left: clockView.left
                    }
                    PropertyChanges { target: lockNotificationsLoader; anchors.leftMargin: 40 }
                },
                State {
                    name: "right"; when: lockNotificationsLoader.lockNotifPosition === "right"
                    AnchorChanges {
                        target: lockNotificationsLoader
                        anchors.right: clockView.right
                    }
                    PropertyChanges { target: lockNotificationsLoader; anchors.rightMargin: 40 }
                }
            ]

            sourceComponent: Column {
                spacing: 8
                clip: true

                Repeater {
                    model: {
                        const apps = Notifications.appNameList
                        const max = lockNotificationsLoader.lockNotifMaxCount
                        return apps.length > max ? apps.slice(0, max) : apps
                    }

                    delegate: Item {
                        id: groupDelegate
                        required property var modelData
                        readonly property var group: Notifications.groupsByAppName[modelData] ?? null
                        readonly property var latestNotif: group?.notifications?.[0] ?? null
                        readonly property int groupCount: group?.notifications?.length ?? 0
                        property bool expanded: false

                        width: parent.width
                        height: groupCol.implicitHeight
                        visible: latestNotif !== null

                        Column {
                            id: groupCol
                            width: parent.width
                            spacing: 4

                            ZzzPlate {
                                anchors.fill: groupCard
                                visible: root._zzz
                                fillColor: groupMouseArea.containsMouse
                                    ? Appearance.colors.colLayer2Hover
                                    : Appearance.colors.colLayer1
                                strokeColor: Appearance.zzz.hairline
                                strokeWidth: Appearance.zzz.hairlineThick
                                chamfer: Appearance.zzz.cutCorner
                            }

                            Rectangle {
                                id: groupCard
                                width: parent.width
                                height: groupContent.implicitHeight + 16
                                radius: root._zzz ? Appearance.zzz.panelRadius
                                    : root.editorial ? Appearance.editorial.radius
                                    : Appearance.rounding.normal
                                border.width: 0
                                border.color: root._zzz ? Appearance.zzz.hairline : "transparent"
                                color: root._zzz
                                    ? "transparent"
                                    : root.editorial
                                        ? (groupMouseArea.containsMouse ? Appearance.colors.colLayer1Hover : Appearance.editorial.layer(1))
                                    : (groupMouseArea.containsMouse
                                        ? ColorUtils.transparentize(Appearance.colors.colLayer1, 0.04)
                                        : ColorUtils.transparentize(Appearance.colors.colLayer1, 0.08))

                                Behavior on color { ColorAnimation { duration: Appearance.animation.elementMoveFast.duration } }

                                layer.enabled: Appearance.effectsEnabled && !root._zzz && !root.editorial
                                layer.effect: DropShadow {
                                    horizontalOffset: 0
                                    verticalOffset: 2
                                    radius: 8
                                    samples: 17
                                    color: Qt.rgba(0, 0, 0, 0.3)
                                }

                                MouseArea {
                                    id: groupMouseArea
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: groupDelegate.groupCount > 1 ? Qt.PointingHandCursor : Qt.ArrowCursor
                                    onClicked: {
                                        if (groupDelegate.groupCount > 1) groupDelegate.expanded = !groupDelegate.expanded
                                    }
                                }

                                RowLayout {
                                    id: groupContent
                                    anchors {
                                        left: parent.left; right: parent.right
                                        verticalCenter: parent.verticalCenter
                                        margins: 12
                                    }
                                    spacing: 10

                                    // App icon
                                    Item {
                                        Layout.alignment: Qt.AlignTop
                                        Layout.preferredWidth: 32
                                        Layout.preferredHeight: 32

                                        NotificationAppIcon {
                                            anchors.fill: parent
                                            appIcon: groupDelegate.latestNotif?.appIcon ?? ""
                                            image: root.safeLockNotificationImage(groupDelegate.latestNotif?.image)
                                            summary: groupDelegate.latestNotif?.summary ?? ""
                                            urgency: groupDelegate.latestNotif?.urgency ?? 0
                                        }

                                        // Count badge
                                        Rectangle {
                                            visible: groupDelegate.groupCount > 1
                                            anchors {
                                                right: parent.right
                                                top: parent.top
                                                rightMargin: -4
                                                topMargin: -4
                                            }
                                            width: Math.max(16, badgeText.implicitWidth + 6)
                                            height: 16
                                            radius: Appearance.rounding.full
                                            color: Appearance.colors.colPrimary
                                            z: 1

                                            Text {
                                                id: badgeText
                                                anchors.centerIn: parent
                                                text: groupDelegate.groupCount
                                                font.pixelSize: 9
                                                font.weight: Font.Bold
                                                font.family: Appearance.font.family.numbers
                                                color: Appearance.colors.colOnPrimary
                                            }
                                        }
                                    }

                                    ColumnLayout {
                                        Layout.fillWidth: true
                                        spacing: 2

                                        RowLayout {
                                            Layout.fillWidth: true
                                            // App name
                                            Text {
                                                Layout.fillWidth: true
                                                text: groupDelegate.modelData ?? ""
                                                font.pixelSize: Appearance.font.pixelSize.smaller
                                                font.weight: Font.Medium
                                                font.family: Appearance.font.family.main
                                                color: root.editorial ? Appearance.editorial.muted : Appearance.colors.colOnSurfaceVariant
                                                elide: Text.ElideRight
                                                visible: text.length > 0
                                            }

                                            // Expand indicator
                                            MaterialSymbol {
                                                visible: groupDelegate.groupCount > 1
                                                text: groupDelegate.expanded ? "expand_less" : "expand_more"
                                                iconSize: 14
                                                color: Appearance.colors.colOnSurfaceVariant
                                            }
                                        }

                                        // Latest notification summary
                                        Text {
                                            Layout.fillWidth: true
                                            text: groupDelegate.latestNotif?.summary ?? ""
                                            font.pixelSize: Appearance.font.pixelSize.small
                                            font.weight: Font.Medium
                                            font.family: Appearance.font.family.main
                                                color: root.editorial ? Appearance.editorial.ink : Appearance.colors.colOnSurface
                                            elide: Text.ElideRight
                                            maximumLineCount: 1
                                        }

                                        // Body (optional)
                                        Text {
                                            Layout.fillWidth: true
                                            visible: lockNotificationsLoader.lockNotifShowBody && text.length > 0
                                            text: groupDelegate.latestNotif?.body ?? ""
                                            font.pixelSize: Appearance.font.pixelSize.smaller
                                            font.family: Appearance.font.family.main
                                            color: root.editorial ? Appearance.editorial.muted : Appearance.colors.colOnSurfaceVariant
                                            elide: Text.ElideRight
                                            maximumLineCount: 2
                                            wrapMode: Text.WordWrap
                                        }
                                    }
                                }
                            }

                            // Expanded notifications
                            Column {
                                id: expandedCol
                                width: parent.width - 16
                                anchors.horizontalCenter: parent.horizontalCenter
                                spacing: 3
                                visible: groupDelegate.expanded
                                clip: true

                                Repeater {
                                    model: groupDelegate.expanded ? (groupDelegate.group?.notifications?.slice(1) ?? []) : []

                                    delegate: Rectangle {
                                        id: expandedCard
                                        required property var modelData
                                        width: parent.width
                                        height: expandedContent.implicitHeight + 10
                                        radius: root._zzz ? Appearance.zzz.controlRadius : Appearance.rounding.small
                                        color: root._zzz
                                            ? "transparent"
                                            : root.editorial ? Appearance.editorial.layer(2)
                                            : ColorUtils.transparentize(Appearance.colors.colLayer1, 0.12)

                                        ZzzPlate {
                                            anchors.fill: parent
                                            visible: root._zzz
                                            fillColor: Appearance.colors.colLayer1
                                            strokeColor: Appearance.zzz.hairline
                                            strokeWidth: Appearance.zzz.hairlineThick
                                            chamfer: Appearance.zzz.cutCorner
                                        }

                                        RowLayout {
                                            id: expandedContent
                                            anchors {
                                                left: parent.left; right: parent.right
                                                verticalCenter: parent.verticalCenter
                                                margins: 8
                                            }
                                            spacing: 8

                                            NotificationAppIcon {
                                                Layout.alignment: Qt.AlignTop
                                                Layout.preferredWidth: 22
                                                Layout.preferredHeight: 22
                                                appIcon: expandedCard.modelData?.appIcon ?? ""
                                                image: root.safeLockNotificationImage(expandedCard.modelData?.image)
                                                summary: expandedCard.modelData?.summary ?? ""
                                                urgency: expandedCard.modelData?.urgency ?? 0
                                            }

                                            ColumnLayout {
                                                Layout.fillWidth: true
                                                spacing: 1

                                                Text {
                                                    Layout.fillWidth: true
                                                    text: expandedCard.modelData?.summary ?? ""
                                                    font.pixelSize: Appearance.font.pixelSize.smaller
                                                    font.weight: Font.Medium
                                                    font.family: Appearance.font.family.main
                                                    color: root.editorial ? Appearance.editorial.ink : Appearance.colors.colOnSurface
                                                    elide: Text.ElideRight
                                                    maximumLineCount: 1
                                                }

                                                Text {
                                                    Layout.fillWidth: true
                                                    visible: lockNotificationsLoader.lockNotifShowBody && text.length > 0
                                                    text: expandedCard.modelData?.body ?? ""
                                                    font.pixelSize: Appearance.font.pixelSize.smaller
                                                    font.family: Appearance.font.family.main
                                                    color: root.editorial ? Appearance.editorial.muted : Appearance.colors.colOnSurfaceVariant
                                                    elide: Text.ElideRight
                                                    maximumLineCount: 2
                                                    wrapMode: Text.WordWrap
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }

                // Overflow indicator for remaining app groups
                Text {
                    visible: Notifications.appNameList.length > lockNotificationsLoader.lockNotifMaxCount
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: "+" + (Notifications.appNameList.length - lockNotificationsLoader.lockNotifMaxCount) + " " + Translation.tr("more")
                    font.pixelSize: Appearance.font.pixelSize.smaller
                    font.family: root.editorial ? Appearance.font.family.numbers : Appearance.font.family.main
                    font.weight: root.editorial ? Font.DemiBold : Font.Normal
                    font.letterSpacing: root.editorial ? 0.6 : 0
                    color: root.noticeInk

                    layer.enabled: root.castsShadow(color)
                    layer.effect: DropShadow {
                        horizontalOffset: 0
                        verticalOffset: 1
                        radius: 4
                        samples: 9
                        color: Qt.rgba(0, 0, 0, 0.3)
                    }
                }
            }
        }
        
        // Bottom left: Weather widget
        Loader {
            active: root.showWeather && Weather.data?.temp && Weather.data.temp.length > 0
            asynchronous: true
            visible: active
            anchors {
                left: parent.left
                bottom: parent.bottom
                leftMargin: 40
                bottomMargin: 40
            }
            
            sourceComponent: Row {
                spacing: 12
                
                function isNightTime(): bool {
                    const now = new Date()
                    const currentHour = now.getHours()
                    const currentMinutes = now.getMinutes()
                    const currentTime = currentHour * 60 + currentMinutes
                    
                    function parseTime(timeStr: string): int {
                        if (!timeStr) return -1
                        const match = timeStr.match(/(\d+):(\d+)\s*(AM|PM)/i)
                        if (!match) return -1
                        let hours = parseInt(match[1])
                        const minutes = parseInt(match[2])
                        const isPM = match[3].toUpperCase() === "PM"
                        if (isPM && hours !== 12) hours += 12
                        if (!isPM && hours === 12) hours = 0
                        return hours * 60 + minutes
                    }
                    
                    const sunrise = parseTime(Weather.data?.sunrise ?? "")
                    const sunset = parseTime(Weather.data?.sunset ?? "")
                    
                    if (sunrise < 0 || sunset < 0) return currentHour < 6 || currentHour >= 20
                    return currentTime < sunrise || currentTime >= sunset
                }
                
                function getWeatherIconWithTime(code: string): string {
                    return Icons.getWeatherIcon(code, Weather.isNightNow()) ?? "cloud"
                }
                
                MaterialSymbol {
                    anchors.verticalCenter: parent.verticalCenter
                    text: parent.getWeatherIconWithTime(Weather.data?.wCode ?? "113")
                    iconSize: 44
                    fill: 0
                    color: root.footInk
                    
                    layer.enabled: root.castsShadow(color)
                    layer.effect: DropShadow {
                        horizontalOffset: 0
                        verticalOffset: 2
                        radius: 8
                        samples: 17
                        color: Qt.rgba(0, 0, 0, 0.4)
                    }
                }
                
                Column {
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 2
                    
                    Text {
                        text: Weather.withRain(Weather.data?.temp, true)
                        font.pixelSize: Math.round(26 * Appearance.fontSizeScale)
                        font.weight: root.editorial ? Font.Medium : Font.Light
                        font.family: root.editorial ? Appearance.font.family.numbers : Appearance.font.family.main
                        color: root.footInk

                        layer.enabled: root.castsShadow(color)
                        layer.effect: DropShadow {
                            horizontalOffset: 0
                            verticalOffset: 1
                            radius: 4
                            samples: 9
                            color: Qt.rgba(0, 0, 0, 0.4)
                        }
                    }
                    
                    Text {
                        text: Weather.visibleCity
                        visible: Weather.showVisibleCity
                        font.pixelSize: Appearance.font.pixelSize.small
                        font.family: Appearance.font.family.main
                        font.weight: root.editorial ? Font.DemiBold : Font.Normal
                        font.letterSpacing: root.editorial ? 0.7 : 0
                        font.capitalization: root.editorial ? Font.AllUppercase : Font.MixedCase
                        color: root.footQuiet

                        layer.enabled: root.castsShadow(color)
                        layer.effect: DropShadow {
                            horizontalOffset: 0
                            verticalOffset: 1
                            radius: 2
                            samples: 5
                            color: Qt.rgba(0, 0, 0, 0.3)
                        }
                    }
                }
            }
        }

        // Bottom hint text
        Text {
            id: hintText
            visible: root.showHintText && opacity > 0
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 40
            anchors.horizontalCenter: parent.horizontalCenter
            text: Translation.tr("Press any key or click to unlock")
            font.pixelSize: root.editorial ? Appearance.font.pixelSize.smallest : Appearance.font.pixelSize.normal
            font.family: root.editorial ? Appearance.editorial.displayFamily : Appearance.font.family.main
            font.weight: root.editorial ? Font.DemiBold : Font.Normal
            font.letterSpacing: root.editorial ? 1.2 : 0
            font.capitalization: root.editorial ? Font.AllUppercase : Font.MixedCase
            color: root.hintInk
            opacity: root.showHintText ? hintOpacity : 0
            
            property real hintOpacity: 1
            
            layer.enabled: root.castsShadow(color)
            layer.effect: DropShadow {
                horizontalOffset: 0
                verticalOffset: 1
                radius: 4
                samples: 9
                color: Qt.rgba(0, 0, 0, 0.3)
            }
            
            Timer {
                id: hintFadeTimer
                interval: 4000
                running: clockView.visible
                onTriggered: hintText.hintOpacity = 0
            }
            
            // Reset hint when returning to clock view
            Connections {
                target: clockView
                function onVisibleChanged() {
                    if (clockView.visible) {
                        hintText.hintOpacity = 1
                        hintFadeTimer.restart()
                    }
                }
            }
            
            Behavior on hintOpacity {
                NumberAnimation {
                    duration: Appearance.animation.elementMove.duration * 2
                    easing.type: Easing.OutCubic
                }
            }
        }
    }

    // ===== LOGIN VIEW =====
    Item {
        id: loginView
        anchors.fill: parent
        opacity: root.showLoginView ? 1 : 0
        visible: opacity > 0
        
        Behavior on opacity {
            NumberAnimation {
                duration: 400
                easing.type: Easing.OutCubic
            }
        }

        Rectangle {
            id: editorialLoginCard
            visible: root.editorial
            anchors.centerIn: parent
            width: Math.max(392, loginContent.implicitWidth + 72)
            height: loginContent.implicitHeight + 64
            radius: Appearance.editorial.radius
            color: Appearance.editorial.ink
            border.width: 1
            border.color: ColorUtils.applyAlpha(Appearance.editorial.paperOnInk, 0.18)

            MaterialShape {
                visible: Appearance.editorial.ornaments
                anchors.top: parent.top
                anchors.right: parent.right
                anchors.margins: 18
                implicitSize: 18
                shape: MaterialShape.Shape.Flower
                color: Appearance.editorial.paperOnInk
                opacity: 0.72
            }
        }

        // Centered login content with staggered animation
        ColumnLayout {
            id: loginContent
            anchors.centerIn: parent
            spacing: root.editorial ? Math.round(12 * Appearance.editorial.spacing) : 16
            
            // Animation properties for stagger effect
            property real animProgress: root.showLoginView ? 1 : 0
            Behavior on animProgress {
                NumberAnimation {
                    duration: 500
                    easing.type: Easing.OutCubic
                }
            }
            
            // User Avatar - Material You style (large circular with accent ring)
            Item {
                id: avatarContainer
                Layout.alignment: Qt.AlignHCenter
                width: root.editorial ? 78 : 100
                height: root.editorial ? 78 : 100
                
                // Stagger animation
                opacity: Math.min(1, loginContent.animProgress * 3)
                scale: 0.8 + (0.2 * Math.min(1, loginContent.animProgress * 3))
                transformOrigin: Item.Center
                
                Behavior on scale {
                    enabled: Appearance.animationsEnabled
                    NumberAnimation {
                        duration: Appearance.animation.elementMoveEnter.duration
                        easing.type: Appearance.animation.elementMoveEnter.type
                        easing.bezierCurve: Appearance.animation.elementMoveEnter.bezierCurve
                    }
                }
                
                Rectangle {
                    anchors.centerIn: parent
                    width: parent.width + 8
                    height: parent.height + 8
                    radius: root._zzz ? Appearance.zzz.panelRadius : width / 2
                    color: "transparent"
                    border.color: root._zzz ? Appearance.zzz.borderColor
                        : root.editorial ? Appearance.editorial.paperOnInk
                        : Appearance.colors.colPrimary
                    border.width: root._zzz ? Appearance.zzz.hairlineThick : (root.editorial ? 1 : 3)
                    opacity: root.editorial ? 0.45 : 0.8
                    
                    layer.enabled: Appearance.effectsEnabled && !root._zzz && !root.editorial
                    layer.effect: DropShadow {
                        horizontalOffset: 0
                        verticalOffset: 4
                        radius: 16
                        samples: 33
                        color: Qt.rgba(0, 0, 0, 0.4)
                    }
                }
                
                Rectangle {
                    id: avatarCircle
                    anchors.fill: parent
                    radius: root._zzz ? Appearance.zzz.panelRadius : width / 2
                    color: root._zzz ? Appearance.zzz.bg2
                        : root.editorial ? Appearance.editorial.paper
                        : Appearance.colors.colPrimary
                    clip: true
                    
                    Image {
                        id: avatarImage
                        anchors.fill: parent
                        source: lockAvatarResolver.resolvedSource
                        fillMode: Image.PreserveAspectCrop
                        asynchronous: true
                        cache: true
                        smooth: true
                        mipmap: true
                        sourceSize.width: avatarCircle.width * 2
                        sourceSize.height: avatarCircle.height * 2
                        visible: false
                        onStatusChanged: {
                            if (status === Image.Error)
                                lockAvatarResolver.advanceAfterError()
                        }
                    }

                    OpacityMask {
                        anchors.fill: avatarCircle
                        source: avatarImage
                        maskSource: Rectangle {
                            width: avatarCircle.width
                            height: avatarCircle.height
                            radius: avatarCircle.radius
                        }
                        visible: avatarImage.status === Image.Ready
                    }

                    QtObject {
                        id: lockAvatarResolver
                        property int avatarIndex: 0
                        readonly property string resolvedSource: Directories.avatarSourceAt(avatarIndex)
                        readonly property string primaryWatch: Directories.userAvatarSourcePrimary
                        onPrimaryWatchChanged: avatarIndex = 0

                        function advanceAfterError(): void {
                            const failedIndex = avatarIndex
                            Qt.callLater(() => {
                                if (avatarIndex !== failedIndex || avatarImage.status !== Image.Error)
                                    return
                                const nextIdx = failedIndex + 1
                                if (nextIdx < Directories.userAvatarPaths.length)
                                    avatarIndex = nextIdx
                            })
                        }
                    }
                    
                    // Fallback initial
                    Text {
                        anchors.centerIn: parent
                        text: (SystemInfo.displayName || SystemInfo.username || "?").charAt(0).toUpperCase()
                        font.pixelSize: Math.round((root.editorial ? 30 : 40) * Appearance.fontSizeScale)
                        font.weight: Font.Medium
                        font.family: root.editorial ? Appearance.editorial.displayFamily : Appearance.font.family.main
                        color: root.editorial ? Appearance.editorial.ink : Appearance.colors.colOnPrimary
                        visible: avatarImage.status !== Image.Ready
                    }
                }
            }
            
            // Display name
            Text {
                Layout.alignment: Qt.AlignHCenter
                Layout.topMargin: root.editorial ? 4 : 8
                text: SystemInfo.displayName || SystemInfo.username
                font.pixelSize: Math.round((root.editorial ? 28 * Appearance.editorial.titleScale : 22) * Appearance.fontSizeScale)
                font.weight: root.editorial ? Appearance.editorial.titleWeight : Font.Medium
                font.family: root.editorial ? Appearance.editorial.displayFamily : Appearance.font.family.main
                font.letterSpacing: root.editorial ? Appearance.editorial.titleTracking : 0
                color: root.editorial ? Appearance.editorial.paperOnInk : root.loginInk
                
                // Stagger animation (delayed)
                opacity: Math.min(1, Math.max(0, loginContent.animProgress * 3 - 0.3))
                transform: Translate { y: (1 - Math.min(1, Math.max(0, loginContent.animProgress * 3 - 0.3))) * 15 }
                
                layer.enabled: root.castsShadow(color)
                layer.effect: DropShadow {
                    horizontalOffset: 0
                    verticalOffset: 1
                    radius: 6
                    samples: 13
                    color: Qt.rgba(0, 0, 0, 0.4)
                }
            }

            Rectangle {
                id: passwordContainer
                Layout.alignment: Qt.AlignHCenter
                Layout.topMargin: root.editorial ? 8 : 12
                width: root.editorial ? 316 : 300
                height: root.editorial ? 48 : 52

                // Inside the container, not a sibling of it. As a sibling this
                // was a child of the ColumnLayout, so anchoring it to another
                // layout-managed item was undefined behavior — and it also
                // claimed a layout cell of its own. It inherits the container's
                // stagger transform here, which is what it always wanted.
                ZzzPlate {
                    anchors.fill: parent
                    z: -1
                    visible: root._zzz
                    fillColor: loginPasswordField.activeFocus
                        ? Appearance.colors.colLayer1Hover
                        : Appearance.colors.colLayer1
                    strokeColor: loginPasswordField.activeFocus
                        ? Appearance.zzz.accent
                        : Appearance.zzz.borderColor
                    strokeWidth: Appearance.zzz.hairlineThick
                    chamfer: Appearance.zzz.cutCorner
                }
                radius: root._zzz ? Appearance.zzz.controlRadius
                    : root.editorial ? Appearance.rounding.small
                    : height / 2
                color: root._zzz
                    ? "transparent"
                    : root.editorial ? Appearance.editorial.paper
                    : ColorUtils.transparentize(Appearance.colors.colLayer1, 0.2)
                border.color: root._zzz
                    ? (loginPasswordField.activeFocus ? Appearance.zzz.accent : Appearance.zzz.borderColor)
                    : root.editorial
                        ? (loginPasswordField.activeFocus ? Appearance.editorial.accent : Appearance.editorial.rule)
                    : (loginPasswordField.activeFocus
                        ? Appearance.colors.colPrimary
                        : ColorUtils.transparentize(Appearance.colors.colOnSurface, 0.7))
                border.width: root._zzz ? 0 : (loginPasswordField.activeFocus ? (root.editorial ? 1 : 2) : 1)
                
                // Stagger animation (more delayed)
                opacity: Math.min(1, Math.max(0, loginContent.animProgress * 3 - 0.5))
                
                // Combined transform for stagger Y + shake X
                property real staggerY: (1 - Math.min(1, Math.max(0, loginContent.animProgress * 3 - 0.5))) * 20
                property real shakeOffset: 0
                transform: Translate { x: passwordContainer.shakeOffset; y: passwordContainer.staggerY }
                
                Behavior on border.color {
                    animation: ColorAnimation { duration: Appearance.animation.elementMoveFast.duration; easing.type: Appearance.animation.elementMoveFast.type; easing.bezierCurve: Appearance.animation.elementMoveFast.bezierCurve }
                }
                
                layer.enabled: Appearance.effectsEnabled && !root._zzz && !root.editorial
                layer.effect: DropShadow {
                    horizontalOffset: 0
                    verticalOffset: 4
                    radius: 12
                    samples: 25
                    color: Qt.rgba(0, 0, 0, 0.3)
                }
                
                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 20
                    anchors.rightMargin: 8
                    spacing: 8
                    
                    // Fingerprint icon (if available)
                    Loader {
                        Layout.alignment: Qt.AlignVCenter
                        active: root.context.fingerprintsConfigured
                        visible: active
                        
                        sourceComponent: MaterialSymbol {
                            text: "fingerprint"
                            iconSize: 22
                            fill: 1
                            color: root.editorial ? Appearance.editorial.muted : Appearance.colors.colOnSurfaceVariant
                        }
                    }
                    
                    TextInput {
                        cursorDelegate: TextCursor {}
                        id: loginPasswordField
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        verticalAlignment: Text.AlignVCenter
                        
                        echoMode: TextInput.Password
                        inputMethodHints: Qt.ImhSensitiveData
                        font.pixelSize: Appearance.font.pixelSize.large
                        font.family: root.editorial ? Appearance.editorial.displayFamily : Appearance.font.family.main
                        color: materialShapeChars ? "transparent"
                            : root.editorial ? Appearance.editorial.ink
                            : Appearance.colors.colOnSurface
                        selectionColor: Appearance.colors.colPrimary
                        selectedTextColor: Appearance.colors.colOnPrimary
                        
                        enabled: !root.context.unlockInProgress
                        
                        property bool materialShapeChars: Config.family?.lock?.materialShapeChars ?? false
                        property string placeholder: GlobalStates.screenUnlockFailed 
                            ? Voice.wrongPassword(Translation.tr("Incorrect password"))
                            : Translation.tr("Password")
                        
                        Text {
                            anchors.fill: parent
                            verticalAlignment: Text.AlignVCenter
                            text: loginPasswordField.placeholder
                            font: loginPasswordField.font
                            color: GlobalStates.screenUnlockFailed 
                                ? Appearance.colors.colError 
                                : root.editorial ? Appearance.editorial.muted
                                : Appearance.colors.colOnSurfaceVariant
                            visible: loginPasswordField.text.length === 0 && !loginPasswordField.inputMethodComposing
                        }
                        
                        onTextChanged: root.context.currentText = text
                        onAccepted: {
                            root.hasAttemptedUnlock = true
                            root.context.tryUnlock(root.ctrlHeld)
                        }
                        
                        Connections {
                            target: root.context
                            function onCurrentTextChanged() {
                                loginPasswordField.text = root.context.currentText
                            }
                        }
                        
                        Keys.onPressed: event => {
                            root.context.resetClearTimer()
                        }
                        
                        // Material shape password chars overlay
                        Loader {
                            active: loginPasswordField.materialShapeChars && loginPasswordField.text.length > 0
                            anchors {
                                fill: parent
                                leftMargin: 4
                                rightMargin: 4
                            }
                            sourceComponent: PasswordChars {
                                length: root.context.currentText.length
                            }
                        }
                    }
                    
                    Rectangle {
                        id: submitButton
                        Layout.preferredWidth: 36
                        Layout.preferredHeight: 36
                        Layout.alignment: Qt.AlignVCenter
                        radius: root._zzz ? Appearance.zzz.controlRadius
                            : root.editorial ? Appearance.rounding.small
                            : width / 2
                        color: root._zzz
                            ? "transparent"
                            : (submitMouseArea.pressed
                                ? Appearance.colors.colPrimaryActive
                                : submitMouseArea.containsMouse
                                    ? Appearance.colors.colPrimaryHover
                                    : Appearance.colors.colPrimary)
                        
                        Behavior on color {
                            animation: ColorAnimation { duration: Appearance.animation.elementMoveFast.duration; easing.type: Appearance.animation.elementMoveFast.type; easing.bezierCurve: Appearance.animation.elementMoveFast.bezierCurve }
                        }

                        ZzzPlate {
                            anchors.fill: parent
                            visible: root._zzz
                            fillColor: submitMouseArea.pressed
                                ? Appearance.colors.colPrimaryActive
                                : submitMouseArea.containsMouse
                                    ? Appearance.colors.colPrimaryHover
                                    : Appearance.zzz.sticker
                            strokeColor: Appearance.zzz.hairlineStrong
                            strokeWidth: Appearance.zzz.hairlineThick
                            chamfer: Appearance.zzz.cutCorner
                        }
                        
                        MaterialSymbol {
                            anchors.centerIn: parent
                            text: {
                                if (root.context.targetAction === LockContext.ActionEnum.Unlock) {
                                    return root.ctrlHeld ? "emoji_food_beverage" : "arrow_forward"
                                } else if (root.context.targetAction === LockContext.ActionEnum.Poweroff) {
                                    return "power_settings_new"
                                } else if (root.context.targetAction === LockContext.ActionEnum.Reboot) {
                                    return "restart_alt"
                                }
                            }
                            iconSize: 20
                            color: root._zzz ? Appearance.zzz.inkOnSticker : Appearance.colors.colOnPrimary
                        }
                        
                        MouseArea {
                            id: submitMouseArea
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            enabled: !root.context.unlockInProgress
                            onClicked: {
                                root.hasAttemptedUnlock = true
                                root.context.tryUnlock(root.ctrlHeld)
                            }
                        }
                    }
                }
                
                // Shake animation
                SequentialAnimation {
                    id: wrongPasswordShakeAnim
                    NumberAnimation { target: passwordContainer; property: "shakeOffset"; to: -20; duration: 50 }
                    NumberAnimation { target: passwordContainer; property: "shakeOffset"; to: 20; duration: 50 }
                    NumberAnimation { target: passwordContainer; property: "shakeOffset"; to: -10; duration: 40 }
                    NumberAnimation { target: passwordContainer; property: "shakeOffset"; to: 10; duration: 40 }
                    NumberAnimation { target: passwordContainer; property: "shakeOffset"; to: 0; duration: 30 }
                }
                
                Connections {
                    target: GlobalStates
                    function onScreenUnlockFailedChanged() {
                        if (GlobalStates.screenUnlockFailed && root.hasAttemptedUnlock) {
                            wrongPasswordShakeAnim.restart()
                        }
                    }
                }
            }

            // Loading indicator
            Loader {
                Layout.alignment: Qt.AlignHCenter
                Layout.topMargin: 8
                active: root.context.unlockInProgress
                visible: active
                
                sourceComponent: StyledIndeterminateProgressBar {
                    width: 120
                }
            }
            
            // Fingerprint hint
            Loader {
                Layout.alignment: Qt.AlignHCenter
                Layout.topMargin: 8
                active: root.context.fingerprintsConfigured && !root.context.unlockInProgress
                visible: active
                
                sourceComponent: Text {
                    text: Translation.tr("Touch sensor to unlock")
                    font.pixelSize: Appearance.font.pixelSize.small
                    font.family: Appearance.font.family.main
                    color: root.editorial ? Appearance.editorial.paperOnInk : root.loginInk
                    
                    layer.enabled: root.castsShadow(color)
                    layer.effect: DropShadow {
                        horizontalOffset: 0
                        verticalOffset: 1
                        radius: 2
                        samples: 5
                        color: Qt.rgba(0, 0, 0, 0.3)
                    }
                }
            }
        }
        
        // Bottom right: Power options
        Row {
            visible: root.showPowerButtons
            anchors.bottom: parent.bottom
            anchors.right: parent.right
            anchors.bottomMargin: 24
            anchors.rightMargin: 24
            spacing: 8
            
            LockIconButton {
                icon: "dark_mode"
                tooltip: Translation.tr("Sleep")
                onClicked: Session.suspend()
            }
            
            LockIconButton {
                icon: "power_settings_new"
                tooltip: Translation.tr("Shut down")
                toggled: root.context.targetAction === LockContext.ActionEnum.Poweroff
                onClicked: {
                    if (!root.requirePasswordToPower) {
                        root.context.unlocked(LockContext.ActionEnum.Poweroff)
                        return
                    }
                    if (root.context.targetAction === LockContext.ActionEnum.Poweroff) {
                        root.context.resetTargetAction()
                    } else {
                        root.context.targetAction = LockContext.ActionEnum.Poweroff
                        loginPasswordField.forceActiveFocus()
                    }
                }
            }
            
            LockIconButton {
                icon: "restart_alt"
                tooltip: Translation.tr("Restart")
                toggled: root.context.targetAction === LockContext.ActionEnum.Reboot
                onClicked: {
                    if (!root.requirePasswordToPower) {
                        root.context.unlocked(LockContext.ActionEnum.Reboot)
                        return
                    }
                    if (root.context.targetAction === LockContext.ActionEnum.Reboot) {
                        root.context.resetTargetAction()
                    } else {
                        root.context.targetAction = LockContext.ActionEnum.Reboot
                        loginPasswordField.forceActiveFocus()
                    }
                }
            }
        }
        
        // Bottom left: Battery & keyboard layout
        Row {
            anchors.bottom: parent.bottom
            anchors.left: parent.left
            anchors.bottomMargin: 24
            anchors.leftMargin: 24
            spacing: 16
            
            // Battery
            Loader {
                active: UPower.displayDevice.isLaptopBattery
                asynchronous: true
                visible: active
                anchors.verticalCenter: parent.verticalCenter
                
                sourceComponent: Row {
                    spacing: 6
                    
                    MaterialSymbol {
                        anchors.verticalCenter: parent.verticalCenter
                        text: Battery.isCharging ? "bolt" : "battery_full"
                        iconSize: 20
                        fill: 1
                        color: (Battery.isLow && !Battery.isCharging) 
                            ? Appearance.colors.colError 
                            : root.loginFootInk
                        
                        layer.enabled: root.castsShadow(color)
                        layer.effect: DropShadow {
                            horizontalOffset: 0
                            verticalOffset: 1
                            radius: 3
                            samples: 7
                            color: Qt.rgba(0, 0, 0, 0.3)
                        }
                    }
                    
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: Math.round(Battery.percentage * 100) + "%"
                        font.pixelSize: Appearance.font.pixelSize.normal
                        font.family: root.editorial ? Appearance.font.family.numbers : Appearance.font.family.main
                        font.weight: root.editorial ? Font.DemiBold : Font.Normal
                        color: (Battery.isLow && !Battery.isCharging) 
                            ? Appearance.colors.colError 
                            : root.loginFootInk
                        
                        layer.enabled: root.castsShadow(color)
                        layer.effect: DropShadow {
                            horizontalOffset: 0
                            verticalOffset: 1
                            radius: 3
                            samples: 7
                            color: Qt.rgba(0, 0, 0, 0.3)
                        }
                    }
                }
            }
            
            // Keyboard layout
            Loader {
                active: typeof HyprlandXkb !== "undefined" && HyprlandXkb.currentLayoutCode.length > 0
                asynchronous: true
                visible: active
                anchors.verticalCenter: parent.verticalCenter
                
                sourceComponent: Row {
                    spacing: 4
                    
                    MaterialSymbol {
                        anchors.verticalCenter: parent.verticalCenter
                        text: "keyboard"
                        iconSize: 18
                        fill: 1
                        color: root.loginFootInk
                        
                        layer.enabled: root.castsShadow(color)
                        layer.effect: DropShadow {
                            horizontalOffset: 0
                            verticalOffset: 1
                            radius: 2
                            samples: 5
                            color: Qt.rgba(0, 0, 0, 0.3)
                        }
                    }
                    
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: HyprlandXkb.currentLayoutCode.toUpperCase()
                        font.pixelSize: Appearance.font.pixelSize.small
                        font.family: root.editorial ? Appearance.editorial.displayFamily : Appearance.font.family.main
                        font.weight: root.editorial ? Font.DemiBold : Font.Normal
                        font.letterSpacing: root.editorial ? 0.8 : 0
                        color: root.loginFootInk
                        
                        layer.enabled: root.castsShadow(color)
                        layer.effect: DropShadow {
                            horizontalOffset: 0
                            verticalOffset: 1
                            radius: 2
                            samples: 5
                            color: Qt.rgba(0, 0, 0, 0.3)
                        }
                    }
                }
            }
            
            // On-screen keyboard toggle
            LockIconButton {
                icon: "keyboard"
                tooltip: Translation.tr("Virtual keyboard")
                toggled: root.oskVisible
                anchors.verticalCenter: parent.verticalCenter
                onClicked: root.oskVisible = !root.oskVisible
            }
        }
    }

    // On-screen keyboard
    LockKeyboard {
        id: lockKeyboard
        visible: root.oskVisible
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 80
        anchors.horizontalCenter: parent.horizontalCenter
        width: Math.min(parent.width * 0.6, 640)

        onKeyClicked: key => {
            loginPasswordField.text += key
            loginPasswordField.forceActiveFocus()
        }
        onBackspaceClicked: {
            if (loginPasswordField.text.length > 0) {
                loginPasswordField.text = loginPasswordField.text.slice(0, -1)
            }
            loginPasswordField.forceActiveFocus()
        }
        onEnterClicked: {
            if (root.context.currentText.length > 0) {
                root.hasAttemptedUnlock = true
                root.context.tryUnlock(root.ctrlHeld)
            }
        }
        onCloseRequested: root.oskVisible = false
    }

    // ===== INPUT HANDLING =====
    
    hoverEnabled: true
    acceptedButtons: Qt.LeftButton
    focus: true
    activeFocusOnTab: true
    
    onClicked: mouse => {
        if (Brightness.asleep) {
            Brightness.restoreAfterWake()
            return
        }
        if (!root.showLoginView) {
            root.switchToLogin()
        } else {
            root.forceFieldFocus()
        }
    }
    
    onPositionChanged: mouse => {
        if (Brightness.asleep) {
            Brightness.restoreAfterWake()
            return
        }
        if (root.showLoginView) {
            root.forceFieldFocus()
        }
    }
    
    property bool ctrlHeld: false
    
    function forceFieldFocus(): void {
        if (root.showLoginView && loginView.visible) {
            loginPasswordField.forceActiveFocus()
        }
    }
    
    function switchToLogin(): void {
        root.currentView = "login"
        // Use Qt.callLater to ensure loginView is visible before focusing
        Qt.callLater(() => loginPasswordField.forceActiveFocus())
    }
    
    Connections {
        target: context
        function onShouldReFocus() {
            forceFieldFocus()
        }
    }
    
    Keys.onPressed: event => {
        if (Brightness.asleep) {
            Brightness.restoreAfterWake()
            event.accepted = true
            return
        }
        root.context.resetClearTimer()
        
        if (event.key === Qt.Key_Control) {
            root.ctrlHeld = true
            return
        }
        
        if (event.key === Qt.Key_Escape) {
            root.context.resetTargetAction()
            if (root.context.currentText.length > 0) {
                root.context.currentText = ""
            } else if (root.showLoginView && root.currentView === "login") {
                root.currentView = "clock"
            }
            return
        }
        
        // Switch to login view on any key press
        if (!root.showLoginView) {
            root.currentView = "login"
            // Capture printable character and add to password field
            const inputChar = event.text
            Qt.callLater(() => {
                loginPasswordField.forceActiveFocus()
                if (inputChar.length === 1 && inputChar.charCodeAt(0) >= 32) {
                    loginPasswordField.text += inputChar
                }
            })
            return
        }
        
        if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
            if (root.context.currentText.length > 0) {
                root.hasAttemptedUnlock = true
                root.context.tryUnlock(root.ctrlHeld)
            }
            event.accepted = true
            return
        }
        
        // Ensure field has focus
        if (!loginPasswordField.activeFocus) {
            loginPasswordField.forceActiveFocus()
        }
    }
    
    Keys.onReleased: event => {
        if (event.key === Qt.Key_Control) {
            root.ctrlHeld = false
        }
        forceFieldFocus()
    }
    
    Component.onCompleted: {
        // Start in clock view, will switch to login on interaction
        root.currentView = "clock"
        GlobalStates.screenUnlockFailed = false
        root.hasAttemptedUnlock = false
        // Force focus to receive keyboard events - use callLater to ensure component is fully ready
        Qt.callLater(() => root.forceActiveFocus())
        // Diagnostic logging for crash investigation (#168)
        console.info("[LockSurface] Component loaded — wallpaper:", root._wallpaperSource,
                     "isVideo:", root.wallpaperIsVideo, "isGif:", root.wallpaperIsGif,
                     "useSafeBlur:", root.useSafeBlurPipeline, "isNiri:", CompositorService.isNiri)
    }
    
    Component.onDestruction: {
        const message = ["[LockSurface] Component destroying — screenLocked:",
                         GlobalStates.screenLocked, "hasAttemptedUnlock:", root.hasAttemptedUnlock]
        if (GlobalStates.screenLocked)
            console.warn(...message)
        else
            console.info(...message)
    }
    
    // Reset state when lock screen is activated
    Connections {
        target: GlobalStates
        function onScreenLockedChanged() {
            if (GlobalStates.screenLocked) {
                root.currentView = "clock"
                root.hasAttemptedUnlock = false
                GlobalStates.screenUnlockFailed = false
                // Force focus when lock activates - delayed to ensure visibility
                Qt.callLater(() => root.forceActiveFocus())
            }
        }
    }
    
    // Ensure focus on first show (workaround for focus issues with Loader)
    Timer {
        id: focusEnsureTimer
        interval: 100
        running: GlobalStates.screenLocked && root.visible
        repeat: true
        property int attempts: 0
        onTriggered: {
            attempts++
            if (attempts > 30) {  // Stop after 3 seconds
                repeat = false
                return
            }
            if (!root.activeFocus && !loginPasswordField.activeFocus) {
                root.forceActiveFocus()
            } else {
                // Focus acquired, stop retrying
                repeat = false
            }
        }
        onRunningChanged: {
            if (running) attempts = 0
        }
    }
    
    // ===== COMPONENTS =====
    
    component LockIconButton: Rectangle {
        id: lockBtn
        required property string icon
        property string tooltip: ""
        property bool toggled: false

        signal clicked()

        width: 44
        height: 44
        radius: root._zzz ? Appearance.zzz.controlRadius
            : root.editorial ? Appearance.rounding.small
            : Appearance.rounding.normal
        border.width: root.editorial ? 1 : 0
        border.color: root._zzz ? Appearance.zzz.hairlineStrong
            : root.editorial ? Appearance.editorial.rule
            : "transparent"
        color: {
            if (root._zzz) {
                return "transparent"
            }
            if (root.editorial) {
                if (toggled) return Appearance.editorial.accent
                if (lockBtnMouse.pressed) return Appearance.colors.colLayer1Active
                if (lockBtnMouse.containsMouse) return Appearance.colors.colLayer1Hover
                return Appearance.editorial.layer(1)
            }
            if (toggled) return Appearance.colors.colPrimary
            if (lockBtnMouse.pressed) return ColorUtils.transparentize(Appearance.colors.colOnSurface, 0.7)
            if (lockBtnMouse.containsMouse) return ColorUtils.transparentize(Appearance.colors.colOnSurface, 0.85)
            return ColorUtils.transparentize(Appearance.colors.colLayer1, 0.3)
        }

        ZzzPlate {
            anchors.fill: parent
            visible: root._zzz
            fillColor: lockBtn.toggled
                ? Appearance.zzz.sticker
                : lockBtnMouse.pressed
                    ? Appearance.colors.colLayer2Active
                    : lockBtnMouse.containsMouse
                        ? Appearance.colors.colLayer2Hover
                        : Appearance.colors.colLayer1
            strokeColor: Appearance.zzz.hairlineStrong
            strokeWidth: Appearance.zzz.hairlineThick
            chamfer: Appearance.zzz.cutCorner
        }
        
        Behavior on color {
            animation: ColorAnimation { duration: Appearance.animation.elementMoveFast.duration; easing.type: Appearance.animation.elementMoveFast.type; easing.bezierCurve: Appearance.animation.elementMoveFast.bezierCurve }
        }
        
        layer.enabled: Appearance.effectsEnabled && !root._zzz && !root.editorial
        layer.effect: DropShadow {
            horizontalOffset: 0
            verticalOffset: 2
            radius: 8
            samples: 17
            color: Qt.rgba(0, 0, 0, 0.3)
        }
        
        MaterialSymbol {
            anchors.centerIn: parent
            text: lockBtn.icon
            iconSize: 22
            color: root._zzz
                ? (lockBtn.toggled ? Appearance.zzz.inkOnSticker : Appearance.zzz.onColor)
                : root.editorial
                    ? (lockBtn.toggled ? Appearance.editorial.accentInk : Appearance.editorial.ink)
                    : (lockBtn.toggled ? Appearance.colors.colOnPrimary : Appearance.colors.colOnSurface)
        }
        
        MouseArea {
            id: lockBtnMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: lockBtn.clicked()
        }
        
        StyledToolTip {
            visible: lockBtnMouse.containsMouse && lockBtn.tooltip.length > 0
            text: lockBtn.tooltip
        }
    }
}
