pragma ComponentBehavior: Bound
import qs
import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import Qt5Compat.GraphicalEffects as GE
import Quickshell
import Quickshell.Wayland
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions

Scope {
    id: root
    readonly property bool editorial: Appearance.editorialEverywhere

    // Config shortcuts
    readonly property int autoDismissDelay: Config.options?.bootGreeting?.autoDismissDelay ?? 5000
    readonly property bool showWeather: (Config.options?.bootGreeting?.showWeather ?? true) && Weather.enabled && (Weather.data?.temp ?? "") !== ""
    readonly property bool showDate: Config.options?.bootGreeting?.showDate ?? true

    // Greeting based on time of day
    readonly property string greeting: {
        const hour = new Date().getHours()
        if (hour < 6) return Translation.tr("Good night")
        if (hour < 12) return Translation.tr("Good morning")
        if (hour < 18) return Translation.tr("Good afternoon")
        return Translation.tr("Good evening")
    }

    // Wallpaper
    readonly property string wallpaperPath: Config.options?.background?.wallpaperPath ?? ""
    readonly property string wallpaperPreviewPath: Wallpapers.stillUrlFor(wallpaperPath)

    Component.onCompleted: {
        if (GlobalStates.bootGreetingOpen)
            root.beginEntrance()
    }

    // ── Organic morphing: entrance cascade state ──
    property int _cascade: 0
    property bool _visible: false
    property bool _panelVisible: false  // stays true until cleanup finishes (covers exit animation)
    property bool _dismissing: false
    // The entrance has played: the shell builds the desktop under the welcome from here (GlobalStates.bootGreetingStill).
    property bool still: false

    Timer {
        id: cascadeTimer
        interval: 80
        repeat: true
        onTriggered: {
            if (root._cascade < 5) {
                root._cascade++
            } else {
                cascadeTimer.stop()
                stillTimer.restart()
            }
        }
    }
    Timer {
        id: stillTimer
        interval: Appearance.animation.elementMoveEnter.duration
        onTriggered: {
            root.still = true
            GlobalStates.bootGreetingStill = true
        }
    }

    Timer {
        id: autoDismissTimer
        interval: root.autoDismissDelay
        repeat: false
        onTriggered: root.dismissWhenReady()
    }
    // The desktop opens once it stands under the welcome: on its timing alone it opened onto a wallpaper with no bar.
    property bool held: false
    function dismissWhenReady(): void {
        root.held = !GlobalStates.desktopReady
        if (!root.held)
            root.dismiss()
    }
    Connections {
        target: GlobalStates
        enabled: root.held
        function onDesktopReadyChanged(): void {
            if (GlobalStates.desktopReady)
                root.dismiss()
        }
    }

    function beginEntrance(): void {
        if (root._panelVisible && root._visible)
            return
        root._panelVisible = true
        root._visible = true
        root._cascade = 0
        root._dismissing = false
        root.still = false
        // Start cascade after a brief frame to let the scrim morph in.
        Qt.callLater(() => cascadeTimer.start())
        autoDismissTimer.start()
    }

    // Begin entrance when greeting opens. Component.onCompleted mirrors this
    // state so an async loader cannot miss an earlier bootGreetingOpen change.
    Connections {
        target: GlobalStates
        function onBootGreetingOpenChanged() {
            if (GlobalStates.bootGreetingOpen)
                root.beginEntrance()
        }
    }

    function dismiss(): void {
        if (root._dismissing) return
        root._dismissing = true
        autoDismissTimer.stop()
        stillTimer.stop()
        GlobalStates.bootGreetingStill = true
        // Reverse: cascade collapses, then scrim fades
        root._cascade = 0
        _exitTimer.start()
    }

    Timer {
        id: _exitTimer
        interval: Appearance.animationsEnabled ? 500 : 0
        repeat: false
        onTriggered: {
            root._visible = false
            // Let the scrim fade finish before cleaning up
            _cleanupTimer.start()
        }
    }

    Timer {
        id: _cleanupTimer
        interval: Appearance.animationsEnabled ? 350 : 0
        repeat: false
        onTriggered: {
            root._panelVisible = false
            GlobalStates.bootGreetingOpen = false
            GlobalStates.bootGreetingDone = true
        }
    }

    PanelWindow {
        id: greetingPanel
        visible: root._panelVisible
        color: "transparent"
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.namespace: "quickshell:boot-greeting"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: PolkitService.active ? WlrKeyboardFocus.None : root._visible && !root._dismissing ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
        anchors { top: true; bottom: true; left: true; right: true }
        screen: GlobalStates.primaryScreen
        implicitWidth: screen?.width ?? 1920
        implicitHeight: screen?.height ?? 1080

        // ── Scrim: blurred wallpaper + darken ──
        Item {
            id: scrim
            anchors.fill: parent
            opacity: root._visible ? 1.0 : 0.0
            Behavior on opacity {
                enabled: Appearance.animationsEnabled
                NumberAnimation {
                    duration: Appearance.animation.elementMoveEnter.duration
                    easing.type: Easing.OutCubic
                }
            }

            readonly property int blurOverflow: 64

            // Drawn only through the blur: shown as well, the sharp wallpaper was one more full-screen pass a frame.
            Item {
                id: blurSource
                anchors.fill: parent
                anchors.margins: -scrim.blurOverflow
                visible: false

                Image {
                    anchors.fill: parent
                    anchors.margins: scrim.blurOverflow
                    source: root.wallpaperPreviewPath
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                    cache: true
                    sourceSize.width: greetingPanel.implicitWidth
                    sourceSize.height: greetingPanel.implicitHeight
                }
            }

            MultiEffect {
                source: blurSource
                anchors.fill: parent
                anchors.margins: -scrim.blurOverflow
                blurEnabled: Appearance.effectsEnabled
                blurMax: 64
                blur: Appearance.effectsEnabled ? 1.0 : 0
                saturation: Appearance.effectsEnabled ? 0.1 : 0
            }

            // The scheme's own surface, as thick as the wallpaper needs for the scheme's ink to read on it: a fixed dark
            // scrim left a light scheme's dark ink grey on near black over a dark wallpaper.
            Rectangle {
                anchors.fill: parent
                color: Appearance.colors.colLayer0
                opacity: {
                    const ink = Appearance.zzzEverywhere ? Appearance.zzz.onBg : Appearance.colors.colOnLayer0
                    const wall = Appearance.wallpaperDominantColor
                    for (let a = 0.25; a < 0.9; a += 0.05)
                        if (ColorUtils.contrastRatio(ink, ColorUtils.mix(Appearance.colors.colLayer0, wall, a)) >= 5) return a
                    return 0.9
                }
            }

            // Subtle vignette
            GE.RadialGradient {
                anchors.fill: parent
                gradient: Gradient {
                    GradientStop { position: 0.0; color: "transparent" }
                    GradientStop { position: 0.55; color: "transparent" }
                    GradientStop { position: 1.0; color: ColorUtils.applyAlpha(Appearance.colors.colScrim, 0.4) }
                }
            }
        }

        // ── Click/key to dismiss ──
        MouseArea {
            anchors.fill: parent
            onClicked: root.dismiss()
        }
        Item {
            focus: root._visible && !root._dismissing
            Keys.onPressed: (event) => {
                event.accepted = true
                root.dismiss()
            }
        }

        Rectangle {
            visible: root.editorial
            anchors.centerIn: parent
            width: Math.min(parent.width - 64, 680)
            height: greetingContent.implicitHeight + 64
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

        // ── Content: centered column with staggered entrance ──
        ColumnLayout {
            id: greetingContent
            anchors.centerIn: parent
            spacing: root.editorial ? Math.round(10 * Appearance.editorial.spacing) : 8
            width: Math.min(600, parent.width * 0.8)

            // ── Clock ──
            StyledText {
                id: clockText
                Layout.alignment: Qt.AlignHCenter
                text: DateTime.time
                font {
                    family: Appearance.font.family.numbers
                    pixelSize: root.editorial ? 88 : 96
                    weight: root.editorial ? Font.Normal : Font.Light
                    letterSpacing: root.editorial ? -1.2 : 0
                }
                color: Appearance.zzzEverywhere ? Appearance.zzz.onBg
                    : root.editorial ? Appearance.editorial.paperOnInk
                    : Appearance.colors.colOnLayer0
                Behavior on color {
                    enabled: Appearance.animationsEnabled
                    ColorAnimation { duration: Appearance.animation.elementMoveFast.duration; easing.type: Appearance.animation.elementMoveFast.type; easing.bezierCurve: Appearance.animation.elementMoveFast.bezierCurve }
                }

                opacity: root._cascade >= 1 ? 1.0 : 0.0
                scale: root._cascade >= 1 ? 1.0 : 0.85
                transformOrigin: Item.Center
                Behavior on opacity {
                    enabled: Appearance.animationsEnabled
                    NumberAnimation {
                        duration: Appearance.animation.elementMoveEnter.duration
                        easing.type: Easing.OutCubic
                    }
                }
                Behavior on scale {
                    enabled: Appearance.animationsEnabled
                    NumberAnimation {
                        duration: Appearance.animation.elementMove.duration
                        easing.type: Easing.OutBack
                    }
                }
            }

            // ── Mascot wave ──
            Item {
                Layout.alignment: Qt.AlignHCenter
                Layout.preferredWidth: root.editorial ? 92 : 132
                Layout.preferredHeight: root.editorial ? 92 : 132
                visible: greetingMascotAnim.active
                opacity: root._cascade >= 1 ? 1.0 : 0.0
                scale: root._cascade >= 1 ? 1.0 : 0.85
                transformOrigin: Item.Center
                Behavior on opacity {
                    enabled: Appearance.animationsEnabled
                    NumberAnimation {
                        duration: Appearance.animation.elementMoveEnter.duration
                        easing.type: Easing.OutCubic
                    }
                }
                Behavior on scale {
                    enabled: Appearance.animationsEnabled
                    NumberAnimation {
                        duration: Appearance.animation.elementMove.duration
                        easing.type: Easing.OutBack
                    }
                }

                // Rare dramatic boot: she arrives by rocket instead of waving
                readonly property bool dramaticBoot: Math.random() < 0.12

                MascotAnimation {
                    id: greetingMascotAnim
                    anchors.fill: parent
                    surface: "bootGreeting"
                    pose: "wave-loop"
                    visible: active && status !== Image.Error && !parent.dramaticBoot
                    // She waves through the entrance and rests at the end of her loop once the desktop is being built
                    // under the welcome: a loop held up by that work stuttered.
                    playing: active && visible && Appearance.animationsEnabled && !(root.still && currentFrame === 0)
                }

                MascotImage {
                    anchors.fill: parent
                    surface: "bootGreeting"
                    pose: "rocket-ride"
                    visible: active && parent.dramaticBoot
                }

                MascotImage {
                    anchors.fill: parent
                    surface: "bootGreeting"
                    pose: "welcome-wave"
                    visible: active && !parent.dramaticBoot && greetingMascotAnim.status === Image.Error
                }
            }

            // ── Greeting ──
            StyledText {
                id: greetingText
                Layout.alignment: Qt.AlignHCenter
                Layout.topMargin: 4
                text: Appearance.zzzEverywhere ? root.greeting.toUpperCase() : root.greeting
                font {
                    family: root.editorial ? Appearance.editorial.displayFamily : Appearance.font.family.title
                    pixelSize: root.editorial
                        ? Math.round(38 * Appearance.editorial.titleScale * Appearance.fontSizeScale)
                        : Appearance.font.pixelSize.hugeass
                    weight: Appearance.zzzEverywhere ? Font.Bold
                        : root.editorial ? Appearance.editorial.titleWeight
                        : Font.Normal
                    letterSpacing: Appearance.zzzEverywhere ? 2
                        : root.editorial ? Appearance.editorial.titleTracking
                        : 0
                }
                color: Appearance.zzzEverywhere ? Appearance.zzz.accent
                    : root.editorial ? Appearance.editorial.paperOnInk
                    : Appearance.colors.colPrimary
                Behavior on color {
                    enabled: Appearance.animationsEnabled
                    ColorAnimation { duration: Appearance.animation.elementMoveFast.duration; easing.type: Appearance.animation.elementMoveFast.type; easing.bezierCurve: Appearance.animation.elementMoveFast.bezierCurve }
                }

                opacity: root._cascade >= 2 ? 1.0 : 0.0
                transform: Translate {
                    y: root._cascade >= 2 ? 0 : 16
                    Behavior on y {
                        enabled: Appearance.animationsEnabled
                        NumberAnimation {
                            duration: Appearance.animation.elementMoveEnter.duration
                            easing.type: Easing.OutCubic
                        }
                    }
                }
                Behavior on opacity {
                    enabled: Appearance.animationsEnabled
                    NumberAnimation {
                        duration: Appearance.animation.elementMoveEnter.duration
                        easing.type: Easing.OutCubic
                    }
                }
            }

            // ── Date ──
            StyledText {
                id: dateText
                Layout.alignment: Qt.AlignHCenter
                Layout.topMargin: 2
                visible: root.showDate && opacity > 0
                text: DateTime.date
                font {
                    family: root.editorial ? Appearance.editorial.displayFamily : Appearance.font.family.main
                    pixelSize: root.editorial ? Appearance.font.pixelSize.small : Appearance.font.pixelSize.larger
                    weight: root.editorial ? Font.DemiBold : Font.Normal
                    letterSpacing: root.editorial ? 1.1 : 0
                    capitalization: root.editorial ? Font.AllUppercase : Font.Capitalize
                }
                color: Appearance.zzzEverywhere ? Appearance.zzz.ghostInk
                    : root.editorial ? Appearance.editorial.paperOnInk
                    : ColorUtils.transparentize(Appearance.colors.colOnLayer0, 0.2)
                opacity: root._cascade >= 3 ? (root.editorial ? 0.72 : 1.0) : 0.0
                Behavior on color {
                    enabled: Appearance.animationsEnabled
                    ColorAnimation { duration: Appearance.animation.elementMoveFast.duration; easing.type: Appearance.animation.elementMoveFast.type; easing.bezierCurve: Appearance.animation.elementMoveFast.bezierCurve }
                }

                transform: Translate {
                    y: root._cascade >= 3 ? 0 : 12
                    Behavior on y {
                        enabled: Appearance.animationsEnabled
                        NumberAnimation {
                            duration: Appearance.animation.elementMoveEnter.duration
                            easing.type: Easing.OutCubic
                        }
                    }
                }
                Behavior on opacity {
                    enabled: Appearance.animationsEnabled
                    NumberAnimation {
                        duration: Appearance.animation.elementMoveEnter.duration
                        easing.type: Easing.OutCubic
                    }
                }
            }

            // ── Weather row (optional) ──
            RowLayout {
                id: weatherRow
                Layout.alignment: Qt.AlignHCenter
                Layout.topMargin: 16
                spacing: 8
                visible: root.showWeather && opacity > 0

                opacity: root._cascade >= 4 ? 1.0 : 0.0
                transform: Translate {
                    y: root._cascade >= 4 ? 0 : 12
                    Behavior on y {
                        enabled: Appearance.animationsEnabled
                        NumberAnimation {
                            duration: Appearance.animation.elementMoveEnter.duration
                            easing.type: Easing.OutCubic
                        }
                    }
                }
                Behavior on opacity {
                    enabled: Appearance.animationsEnabled
                    NumberAnimation {
                        duration: Appearance.animation.elementMoveEnter.duration
                        easing.type: Easing.OutCubic
                    }
                }

                MaterialSymbol {
                    text: Icons.getWeatherIcon(Weather.data?.wCode, Weather.isNightNow()) ?? "thermostat"
                    iconSize: 22
                    color: Appearance.zzzEverywhere ? Appearance.zzz.onBg
                        : root.editorial ? Appearance.editorial.paperOnInk
                        : Appearance.colors.colOnLayer0
                    Behavior on color {
                        enabled: Appearance.animationsEnabled
                        ColorAnimation { duration: Appearance.animation.elementMoveFast.duration; easing.type: Appearance.animation.elementMoveFast.type; easing.bezierCurve: Appearance.animation.elementMoveFast.bezierCurve }
                    }
                }
                StyledText {
                    text: Weather.withRain(Weather.data?.temp, true)
                    font.pixelSize: Appearance.font.pixelSize.large
                    font.family: root.editorial ? Appearance.font.family.numbers : Appearance.font.family.main
                    font.weight: root.editorial ? Font.DemiBold : Font.Normal
                    color: Appearance.zzzEverywhere ? Appearance.zzz.onBg
                        : root.editorial ? Appearance.editorial.paperOnInk
                        : Appearance.colors.colOnLayer0
                    Behavior on color {
                        enabled: Appearance.animationsEnabled
                        ColorAnimation { duration: Appearance.animation.elementMoveFast.duration; easing.type: Appearance.animation.elementMoveFast.type; easing.bezierCurve: Appearance.animation.elementMoveFast.bezierCurve }
                    }
                }
                StyledText {
                    text: Weather.data?.description ?? ""
                    font.pixelSize: Appearance.font.pixelSize.normal
                    font.family: root.editorial ? Appearance.editorial.displayFamily : Appearance.font.family.main
                    color: Appearance.zzzEverywhere ? Appearance.zzz.ghostInk
                        : root.editorial ? Appearance.editorial.paperOnInk
                        : ColorUtils.transparentize(Appearance.colors.colOnLayer0, 0.3)
                    opacity: root.editorial ? 0.72 : 1
                    Behavior on color {
                        enabled: Appearance.animationsEnabled
                        ColorAnimation { duration: Appearance.animation.elementMoveFast.duration; easing.type: Appearance.animation.elementMoveFast.type; easing.bezierCurve: Appearance.animation.elementMoveFast.bezierCurve }
                    }
                }
            }

            // ── Dismiss hint ──
            StyledText {
                Layout.alignment: Qt.AlignHCenter
                Layout.topMargin: 40
                text: (Appearance.zzzEverywhere || root.editorial)
                    ? Translation.tr("Click or press any key to continue").toUpperCase()
                    : Translation.tr("Click or press any key to continue")
                font.pixelSize: root.editorial ? Appearance.font.pixelSize.smallest : Appearance.font.pixelSize.small
                font.family: root.editorial ? Appearance.editorial.displayFamily : Appearance.font.family.main
                font.weight: root.editorial ? Font.DemiBold : Font.Normal
                font.letterSpacing: Appearance.zzzEverywhere ? 1 : root.editorial ? 1.1 : 0
                color: Appearance.zzzEverywhere ? Appearance.zzz.ghostInk
                    : root.editorial ? Appearance.editorial.paperOnInk
                    : ColorUtils.transparentize(Appearance.colors.colOnLayer0, 0.5)
                Behavior on color {
                    enabled: Appearance.animationsEnabled
                    ColorAnimation { duration: Appearance.animation.elementMoveFast.duration; easing.type: Appearance.animation.elementMoveFast.type; easing.bezierCurve: Appearance.animation.elementMoveFast.bezierCurve }
                }

                opacity: root._cascade >= 5 ? 0.7 : 0.0
                Behavior on opacity {
                    enabled: Appearance.animationsEnabled
                    NumberAnimation {
                        duration: Appearance.animation.elementMoveEnter.duration
                        easing.type: Easing.OutCubic
                    }
                }
            }
        }
    }
}
