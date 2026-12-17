//@ pragma UseQApplication
//@ pragma AppId inir
//@ pragma Env QS_NO_RELOAD_POPUP=1
//@ pragma Env INIR_STANDALONE_WINDOW=1
//@ pragma Env QT_QUICK_CONTROLS_STYLE=Basic
//@ pragma Env QT_QUICK_FLICKABLE_WHEEL_DECELERATION=10000

import QtQuick
import QtQuick.Controls
import QtQuick.Effects
import QtQuick.Layouts
import QtQuick.Shapes
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Widgets
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.glyph
import qs.modules.common.functions
import qs.modules.common.welcome
import qs.modules.shared.background.edit as Edit

Scope {
    id: root
    property bool previewing: false
    property bool _markFirstRun: false
    property string _openAfterClose: ""
    property int currentStep: 0

    component PageMask: MultiEffect {
        maskEnabled: true
        maskThresholdMin: 0.5
        maskSpreadAtMin: 1
    }

    // ─── Responsive scale ───
    readonly property real screenWidth: focusedScreen?.width ?? 1920
    readonly property real screenHeight: focusedScreen?.height ?? 1080
    readonly property bool compact: screenHeight < 1000
    readonly property bool veryCompact: screenHeight < 720
    readonly property int screenPadding: veryCompact ? 12 : compact ? 24 : 60
    property real cardWidth: 0
    /// The room a family's frame leaves for the step, set by the frame on screen.
    property real stepWidth: 0
    readonly property int totalSteps: 5
    property var focusedScreen: GlobalStates.primaryScreen
    readonly property real screenAspect: root.screenWidth / Math.max(1, root.screenHeight)

    property string requestedFamily: ""
    readonly property string family: root.requestedFamily.length > 0
        ? root.requestedFamily : (Config.options?.panelFamily ?? "ii")
    readonly property string familyTitle: String(Plugins.manifests[root.family]?.name ?? root.family)
    // The chosen family's part `welcome`: its look tokens, and its own steps when it ships pages.
    readonly property var familyWelcome: familyWelcomeLoader.item
    readonly property var familyLook: root.familyWelcome
    // the stack holds three middle steps: a family brings all three (pages and their texts) or none
    readonly property bool customSteps: (root.familyWelcome?.pages?.length ?? 0) === 3
        && (root.familyWelcome?.steps?.length ?? 0) === 3
    property var _familyEntered: ({})

    // Onboarding follows the selected family, independently of ii's Global Style.
    readonly property color welcomeSurfaceRaised: root.familyLook?.welcomeSurfaceRaised ?? Appearance.m3colors.m3surfaceContainer
    readonly property color welcomeSurfaceHigh: root.familyLook?.welcomeSurfaceHigh ?? Appearance.m3colors.m3surfaceContainerHigh
    readonly property color welcomeSurfaceHighest: root.familyLook?.welcomeSurfaceHighest ?? Appearance.m3colors.m3surfaceContainerHighest
    readonly property color welcomeSurfaceRaisedHover: root.familyLook?.welcomeSurfaceRaisedHover ?? ColorUtils.mix(welcomeSurfaceRaised, welcomeOnSurface, 0.94)
    readonly property color welcomeOnSurface: root.familyLook?.welcomeOnSurface ?? Appearance.m3colors.m3onSurface
    readonly property color welcomeOnSurfaceVariant: root.familyLook?.welcomeOnSurfaceVariant ?? Appearance.m3colors.m3onSurfaceVariant
    readonly property color welcomeOutline: root.familyLook?.welcomeOutline ?? Appearance.m3colors.m3outlineVariant
    readonly property color welcomeScrim: Appearance.m3colors.m3scrim
    readonly property color welcomePrimary: root.familyLook?.welcomePrimary ?? Appearance.m3colors.m3primary
    readonly property color welcomeOnPrimary: root.familyLook?.welcomeOnPrimary ?? Appearance.m3colors.m3onPrimary
    readonly property color welcomePrimaryContainer: root.familyLook?.welcomePrimaryContainer ?? ColorUtils.mix(Appearance.m3colors.m3surfaceContainerHigh, Appearance.m3colors.m3primaryContainer, 0.72)
    readonly property color welcomeOnPrimaryContainer: root.familyLook?.welcomeOnPrimaryContainer ?? Appearance.m3colors.m3onSurface
    readonly property color welcomeSecondary: root.familyLook?.welcomeSecondary ?? Appearance.m3colors.m3secondary
    readonly property color welcomeSecondaryContainer: root.familyLook?.welcomeSecondaryContainer ?? Appearance.m3colors.m3surfaceContainer
    readonly property color welcomeOnSecondaryContainer: root.familyLook?.welcomeOnSecondaryContainer ?? Appearance.m3colors.m3onSurface
    readonly property color welcomeTertiary: root.familyLook?.welcomeTertiary ?? Appearance.m3colors.m3tertiary
    readonly property color welcomeTertiaryContainer: root.familyLook?.welcomeTertiaryContainer ?? ColorUtils.mix(Appearance.m3colors.m3surfaceContainer, Appearance.m3colors.m3tertiaryContainer, 0.84)
    readonly property color welcomeOnTertiaryContainer: root.familyLook?.welcomeOnTertiaryContainer ?? Appearance.m3colors.m3onSurfaceVariant
    // Wallpaper colour provides feedback without switching ii's wizard dialect.
    readonly property color welcomeAccent: welcomePrimary
    readonly property color welcomeAccentAlt: welcomeTertiary
    readonly property color welcomeAccentContainer: welcomePrimaryContainer
    readonly property color welcomeAccentHover: root.familyLook?.welcomeAccentHover ?? ColorUtils.mix(Appearance.m3colors.m3surfaceContainerHighest, Appearance.m3colors.m3primaryContainer, 0.68)
    readonly property color welcomeOnAccent: welcomeOnPrimary
    readonly property color welcomeOnAccentContainer: welcomeOnPrimaryContainer
    readonly property color welcomeGuideContainer: welcomeTertiaryContainer
    readonly property color welcomeGuideText: welcomeOnTertiaryContainer
    readonly property string welcomeFontMain: root.familyLook?.welcomeFontMain ?? (Config.options?.appearance?.typography?.mainFont ?? "Roboto Flex")
    readonly property string welcomeFontTitle: root.familyLook?.welcomeFontTitle ?? (Config.options?.appearance?.typography?.titleFont ?? "Gabarito")
    readonly property string welcomeFontNumbers: root.familyLook?.welcomeFontNumbers ?? "Rubik"
    readonly property string welcomeFontExpressive: "Space Grotesk"
    readonly property int welcomeFontMeta: Math.max(13, Appearance.font.pixelSize.smallest)
    readonly property int welcomeFontCaption: Math.max(14, Appearance.font.pixelSize.smaller)
    readonly property int welcomeFontBody: Math.max(15, Appearance.font.pixelSize.small)
    readonly property int welcomeFontSection: Math.max(17, Appearance.font.pixelSize.normal)
    readonly property color welcomeSecondaryText: ColorUtils.ensureReadable(
        welcomeOnSurfaceVariant, welcomeSurfaceRaised, 4.5)
    readonly property color welcomeTertiaryText: ColorUtils.ensureReadable(
        ColorUtils.applyAlpha(welcomeOnSurfaceVariant, 0.86), welcomeSurfaceRaised, 4.0)
    readonly property real welcomePanelRadius: root.familyLook?.welcomePanelRadius ?? 24
    readonly property real welcomeControlRadius: root.familyLook?.welcomeControlRadius ?? 12
    readonly property real welcomeChoiceRadius: root.familyLook?.welcomeChoiceRadius ?? 14
    readonly property real welcomeCardRadius: root.familyLook?.welcomeCardRadius ?? 16
    readonly property real welcomeKeyRadius: root.familyLook?.welcomeKeyRadius ?? 7
    readonly property bool welcomeBorderless: root.familyLook?.welcomeBorderless ?? false
    readonly property real welcomePlateRadius: root.familyLook?.welcomePlateRadius ?? 16
    readonly property color welcomeQuietFill: root.familyLook?.welcomeQuietFill ?? "transparent"
    // What the active family offers on the base steps (its welcome part): starting profiles and style presets, each
    // answering the config values it writes (`profileValues(id)`, `styleValues(id, profile)`). A family with neither
    // keeps only Effects and the wallpaper on those steps; one with its own pages sums them up (`startSummary`).
    readonly property var profileChoices: Array.from(root.familyWelcome?.profileChoices ?? [])
    readonly property var stylePresets: Array.from(root.familyWelcome?.stylePresets ?? [])
    readonly property bool welcomeProfiles: root.profileChoices.length > 0 || root.familyWelcome?.startSummary !== undefined
    readonly property bool welcomeStyles: root.stylePresets.length > 0 || root.familyWelcome?.styleSummary !== undefined

    readonly property string selectedProfile: Config.options?.welcomeWizard?.profile ?? "balanced"
    readonly property string selectedStylePreset: Config.options?.welcomeWizard?.stylePreset ?? (root.stylePresets[0]?.id ?? "")
    readonly property string selectedPerformancePreset: Config.options?.welcomeWizard?.performancePreset ?? "balanced"
    property bool profileCustomized: false
    property bool initialProfileApplied: false
    property bool initialPerformanceApplied: false
    readonly property bool firstRunSetup: !(Config.options?.welcomeWizard?.completed ?? false)
        && !(Config.options?.welcomeWizard?.skipped ?? false)

    readonly property var selectedProfileChoice: root.profileChoices.find(choice => choice.id === root.selectedProfile)
        ?? root.profileChoices[0] ?? ({})
    readonly property string selectedProfileTitle: String(root.selectedProfileChoice.name ?? "")
    readonly property string selectedProfileDescription: String(root.selectedProfileChoice.description ?? "")

    readonly property var performancePresets: [
        {
            id: "minimum", name: Translation.tr("Save power"), icon: "energy_savings_leaf",
            description: Translation.tr("Cuts heavy effects and reduces motion for battery-first or lower-end systems."),
            values: {
                "performance.lowPower": true,
                "performance.reduceAnimations": true,
                "performance.blurBackend": "auto",
                "performance.compositorBlur": false,
                "performance.blurAreas.bar": "inherit",
                "performance.blurAreas.dock": "inherit",
                "performance.blurAreas.panels": "inherit",
                "performance.blurAreas.islands": "inherit",
                "performance.blurAreas.widgets": "inherit"
            }
        },
        {
            id: "efficient", name: Translation.tr("Fewer effects"), icon: "speed",
            description: Translation.tr("Keeps normal motion while avoiding expensive blur."),
            values: {
                "performance.lowPower": false,
                "performance.reduceAnimations": false,
                "performance.blurBackend": "auto",
                "performance.compositorBlur": false,
                "performance.blurAreas.bar": "inherit",
                "performance.blurAreas.dock": "inherit",
                "performance.blurAreas.panels": "inherit",
                "performance.blurAreas.islands": "inherit",
                "performance.blurAreas.widgets": "inherit"
            }
        },
        {
            id: "balanced", name: Translation.tr("Full style"), icon: "tune",
            description: Translation.tr("Uses the selected style's full motion and effects. Game Mode can still scale them back."),
            values: {
                "performance.lowPower": false,
                "performance.reduceAnimations": false,
                "performance.blurBackend": "auto",
                "performance.compositorBlur": true,
                "performance.blurAreas.bar": "inherit",
                "performance.blurAreas.dock": "inherit",
                "performance.blurAreas.panels": "inherit",
                "performance.blurAreas.islands": "inherit",
                "performance.blurAreas.widgets": "inherit"
            }
        }
    ]

    function presetById(list: var, id: string): var {
        return list.find(preset => preset.id === id) ?? list[0]
    }

    function valuesMatch(values: var): bool {
        const keys = Object.keys(values ?? {})
        for (const key of keys) {
            const current = Config.getNestedValue(key, undefined)
            if (JSON.stringify(current) !== JSON.stringify(values[key]))
                return false
        }
        return true
    }

    function stylePresetMatches(id: string): bool {
        const preset = root.stylePresets.find(entry => entry.id === id)
        return !!preset && Appearance.styleId === (preset.globalStyle ?? Appearance.styleId)
            && root.valuesMatch(root.familyWelcome.styleValues(id, root.selectedProfile))
    }

    function performancePresetMatches(id: string): bool {
        return root.valuesMatch(root.presetById(root.performancePresets, id).values)
    }

    readonly property string effectiveStylePreset: root.welcomeStyles && root.stylePresetMatches(root.selectedStylePreset)
        ? root.selectedStylePreset : "custom"
    readonly property string effectivePerformancePreset: root.performancePresetMatches(root.selectedPerformancePreset)
        ? root.selectedPerformancePreset : "custom"
    readonly property var currentStylePreset: root.presetById(root.stylePresets, root.selectedStylePreset)
        ?? ({ name: "", icon: "auto_awesome" })
    readonly property var currentPerformancePreset: root.presetById(root.performancePresets, root.selectedPerformancePreset)
    readonly property string currentStylePresetDescription: root.effectiveStylePreset === "custom"
        ? Translation.tr("Your current settings mix styles. Pick a preset to bring the shell back into sync.")
        : root.currentStylePreset.description
    readonly property string currentPerformancePresetDescription: root.effectivePerformancePreset === "custom"
        ? Translation.tr("Your effects settings are custom. Pick a mode to restore a matched setup.")
        : root.currentPerformancePreset.description

    function applyProfile(profile: string): void {
        if (root.profileChoices.length === 0)
            return
        DesktopWidgetLayout.restoreSnapshot(Object.assign({}, root.familyWelcome.profileValues(profile), {
            "welcomeWizard.profile": profile
        }))
        root.profileCustomized = false
    }

    function applyStylePreset(id: string): void {
        const preset = root.stylePresets.find(entry => entry.id === id)
        if (!preset)
            return
        if (preset.globalStyle)
            ThemeService.setGlobalStyle(preset.globalStyle)
        Config.setNestedValues(Object.assign({}, root.familyWelcome.styleValues(id, root.selectedProfile), {
            "welcomeWizard.stylePreset": preset.id
        }))
    }

    function applyPerformancePreset(id: string): void {
        const preset = root.presetById(root.performancePresets, id)
        Config.setNestedValues(Object.assign({}, preset.values, {
            "welcomeWizard.performancePreset": preset.id
        }))
    }

    function setProfileFeature(path: string, value: var): void {
        root.profileCustomized = true
        Config.setNestedValue(path, value)
    }

    // The wizard is the family chosen: its frame, its controls, its type. The one on screen leaves in glyphs from where
    // the choice was made, with the next already under it.
    signal changing(string id, var from)
    function chooseFamily(id: string, from: var): void {
        if (id === root.family) return
        root.changing(id, from ?? null)
    }
    function wear(id: string): void {
        root.requestedFamily = id
        Glyph.family = id
        ShellExec.ipc("panelFamily", "wear", [id])
    }

    readonly property bool lastStep: root.currentStep === root.totalSteps - 1
    function go(step: int): void {
        if (!root._closing && step >= 0 && step < root.currentStep)
            root.currentStep = step
    }
    function back(): void { root.go(root.currentStep - 1) }
    function next(): void {
        if (root._closing) return
        if (root.lastStep) root.finish(false)
        else root.currentStep++
    }

    onCurrentStepChanged: if (root.firstRunSetup) root._enterStep(root.currentStep)
    // a family picked mid-run enters the step on screen too
    onFamilyWelcomeChanged: if (root.firstRunSetup) root._enterStep(root.currentStep)

    // What arriving at a step sets (its recommended pick), once per family and step in a run: switching
    // families and back must not reapply its defaults.
    function _enterStep(step: int): void {
        if (step === 1) {
            if (!root.customSteps && root.welcomeProfiles && !root.initialProfileApplied) {
                root.initialProfileApplied = true
                root.applyProfile(root.selectedProfile)
            }
            if (!root.initialPerformanceApplied) {
                root.initialPerformanceApplied = true
                // Keep reduced motion selected on the first screen or before setup.
                if (!Config.options.performance.reduceAnimations)
                    root.applyPerformancePreset(root.selectedPerformancePreset)
            }
        }
        const entry = `${root.family}:${step}`
        if (typeof root.familyWelcome?.entered === "function" && !root._familyEntered[entry]) {
            root._familyEntered[entry] = true
            root.familyWelcome.entered(step)
        }
    }

    // Skip lands where Continue would: every step not reached yet sets its recommended pick.
    function skipRest(): void {
        if (root.firstRunSetup) {
            for (let step = root.currentStep + 1; step < root.totalSteps - 1; step++)
                root._enterStep(step)
        }
        root.finish(true)
    }

    // ─── Entry/exit animation state (gate pattern) ───
    property bool _entryReady: false
    property bool _contentReady: false
    property bool _closing: false

    // The base steps when the family brings no words of its own; its placement rows fill the Layout step.
    readonly property var baseSteps: [
        {
            icon: "tune", title: Translation.tr("Starting point"),
            headline: Translation.tr("Choose your effects"),
            subtitle: Translation.tr("How much motion and blur the desktop uses.")
        },
        {
            icon: "palette", title: Translation.tr("Appearance"),
            headline: Translation.tr("Make it yours"),
            subtitle: Translation.tr("Wallpaper sets the colors across the shell and your apps.")
        },
        {
            icon: "dashboard", title: Translation.tr("Layout"),
            headline: Translation.tr("Arrange the desktop"),
            subtitle: Translation.tr("Choose the shell family that matches how you want the desktop to work.")
        }
    ]
    readonly property var placementRows: root.familyWelcome?.placementRows ?? []
    readonly property string familyArt: String(Plugins.manifests[root.family]?.art ?? "bloom")

    readonly property var steps: [
        {
            icon: "waving_hand", title: Translation.tr("Welcome"),
            headline: Translation.tr("Welcome to iNiR"),
            subtitle: Translation.tr("Pick the desktop you want to start with. The next steps adapt to it.")
        },
        ...((root.familyWelcome?.steps?.length ?? 0) === 3 ? root.familyWelcome.steps : root.baseSteps),
        {
            icon: "celebration", title: Translation.tr("Ready"),
            headline: Translation.tr("You're all set"),
            subtitle: Translation.tr("A few shortcuts and actions to get you moving.")
        }
    ]

    // All families offer the same commands and the bindings shipped for this compositor.
    readonly property var readyActions: [
        { glyph: "search", name: Translation.tr("App launcher"), line: Translation.tr("Apps, files and actions"), keys: Translation.tr("Super+Space").split("+"), verb: ["ipc", "overview", "open"] },
        { glyph: "tune", name: Translation.tr("Quick settings"), line: Translation.tr("Network, audio and brightness"), keys: [], verb: ["ipc", "controlPanel", "open"] },
        { glyph: "content_paste", name: Translation.tr("Clipboard history"), line: Translation.tr("Everything you copied"), keys: ["Super", "V"], verb: ["ipc", "clipboard", "open"] },
        { glyph: "wallpaper", name: Translation.tr("Wallpapers"), line: Translation.tr("Choose a background"), keys: CompositorService.isJay ? [] : ["Ctrl", "Alt", "T"], verb: ["ipc", "wallpaperSelector", "open"] },
        { glyph: "settings", name: Translation.tr("Settings"), line: Translation.tr("Every option, searchable"), keys: CompositorService.isJay ? ["Super", "S"] : ["Super", ","], verb: ["ipc", "settings", "open"] },
        { glyph: "keyboard", name: Translation.tr("Show all shortcuts"), line: Translation.tr("Open the full shortcut list"), keys: ["Super", "/"], verb: ["ipc", "cheatsheet", "open"] }
    ]

    readonly property var readyLinks: [
        { label: Translation.tr("Docs"), glyph: "menu_book", url: "https://inir.space/docs/" },
        { label: Translation.tr("Troubleshoot"), glyph: "build", url: "https://inir.space/docs/limitations/" },
        { label: Translation.tr("Report a bug"), glyph: "bug_report", url: "https://github.com/snowarch/inir/issues" }
    ]

    // The final page's actions leave onboarding before opening another surface, so its
    // full-screen input region and exclusive keyboard cannot cover the destination.
    property var _launchAfterClose: []
    function finishWith(command: var): void {
        if (root._closing) return
        root._launchAfterClose = Array.from(command ?? [])
        root.finish(false)
    }

    function finishWithUrl(url: string): void {
        if (root._closing) return
        root._openAfterClose = url
        root.finish(false)
    }

    function finish(skipped: bool): void {
        if (root._closing) return
        root._closing = true
        _entryTimer.stop()
        _contentEntryTimer.stop()
        root._markFirstRun = root.firstRunSetup
        if (!skipped || root.firstRunSetup)
            Config.setNestedValues({ "welcomeWizard.completed": !skipped, "welcomeWizard.skipped": skipped })
        // Reverse the entry animation
        root._contentReady = false
        root._entryReady = false
        _exitTimer.start()
    }

    property bool _exitReady: false
    function _finishExit(): void {
        // Reduced motion has no exit delay. The selected setup still needs to reach
        // disk before the process exits or the destination reads it.
        if (!root._exitReady || Config.persistencePending) return
        root._exitReady = false
        if (root._markFirstRun) FirstRunExperience.disableNextTime()
        if (root._openAfterClose.length > 0) Qt.openUrlExternally(root._openAfterClose)
        else if (root._launchAfterClose.length > 0) ShellExec.inir(root._launchAfterClose)
        else if (root._markFirstRun)
            Quickshell.execDetached(["notify-send", Translation.tr("Welcome to iNiR"), Translation.tr("Press Super+/ for all keyboard shortcuts."), "-a", "iNiR"])
        Qt.quit()
    }
    Connections {
        target: Config
        function onPersistencePendingChanged(): void { Qt.callLater(root._finishExit) }
    }
    Timer {
        id: _exitTimer
        interval: Appearance.animationsEnabled ? 400 : 0
        repeat: false
        onTriggered: { root._exitReady = true; root._finishExit() }
    }

    Loader {
        id: familyWelcomeLoader
        active: WelcomeHost.wizard === root
        source: Plugins.ready ? Plugins.part(root.family, "welcome") : ""
    }

    Component.onCompleted: {
        WelcomeHost.wizard = root
        Quickshell.watchFiles = false
        ThemeService.applyCurrentTheme()
        Config.readWriteDelay = 0
        // Staggered entry: scrim first, then card content
        if (Appearance.animationsEnabled) {
            _entryTimer.start()
        } else {
            root._entryReady = true
            root._contentReady = true
        }
    }

    Timer {
        id: _entryTimer
        interval: 80
        repeat: false
        onTriggered: {
            root._entryReady = true
            _contentEntryTimer.start()
        }
    }
    Timer {
        id: _contentEntryTimer
        interval: 120
        repeat: false
        onTriggered: root._contentReady = true
    }

    LazyLoader {
        active: WelcomeHost.wizard === root
        PanelWindow {
            id: wizardPanel
            screen: root.focusedScreen
            visible: Config.ready && Plugins.ready && Translation.ready
            color: "transparent"
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.namespace: "quickshell:welcome"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: root._closing ? WlrKeyboardFocus.None : WlrKeyboardFocus.Exclusive
            anchors { top: true; bottom: true; left: true; right: true }
            implicitWidth: root.focusedScreen?.width ?? 1920
            implicitHeight: root.focusedScreen?.height ?? 1080

            // Keep the live desktop readable behind onboarding. Re-rendering and blurring
            // the wallpaper hid the bar/dock changes being configured and paid a full-screen
            // GPU cost for no useful first-run information.
            Item {
                id: scrim
                anchors.fill: parent
                opacity: root._entryReady && !root.previewing ? 1.0 : 0.0
                Behavior on opacity {
                    enabled: Appearance.animationsEnabled
                    NumberAnimation {
                        duration: Appearance.calcEffectiveDuration(320)
                        easing.type: Easing.OutCubic
                    }
                }

                Rectangle {
                    anchors.fill: parent
                    color: root.welcomeScrim
                    opacity: 0.28
                }
            }

            // Click outside does NOT dismiss — just absorb clicks
            MouseArea {
                anchors.fill: parent
            }

            // Outside the wizard the desktop stays in sight, and answers the pointer with a faint print of the chosen hand.
            GlyphField {
                anchors.fill: parent
                opacity: scrim.opacity
                visible: opacity > 0
                surface: "settings"
                reach: 150
                ground: 0.34
                tint: root.welcomePrimary
                warmth: root.welcomeSecondary
            }

            Item {
                id: wizardCard
                // One size for every family and step: the surface changes, not its place.
                readonly property real preferredHeight: root.compact ? 780 : 820
                anchors.centerIn: parent
                width: Math.max(360, Math.min(1200, root.screenWidth - 2 * root.screenPadding))
                height: Math.max(360, Math.min(root.screenHeight - 2 * root.screenPadding, preferredHeight))
                focus: true
                onWidthChanged: root.cardWidth = width

                transformOrigin: Item.Center
                enabled: !root._closing && !root.previewing
                visible: opacity > 0
                scale: root._contentReady ? 1.0 : 0.96
                opacity: root._contentReady && !root.previewing ? 1.0 : 0.0
                Behavior on scale {
                    enabled: Appearance.animationsEnabled
                    NumberAnimation {
                        duration: Appearance.calcEffectiveDuration(260)
                        easing.type: Appearance.animation.elementMoveEnter.type
                        easing.bezierCurve: Appearance.animation.elementMoveEnter.bezierCurve
                    }
                }
                Behavior on opacity {
                    enabled: Appearance.animationsEnabled
                    NumberAnimation { duration: Appearance.calcEffectiveDuration(220); easing.type: Easing.OutCubic }
                }

                Keys.onEscapePressed: root.finish(true)
                Keys.onSpacePressed: root.previewing = true
                Keys.onLeftPressed: root.back()
                Keys.onRightPressed: if (!root.lastStep) root.next()
                Keys.onReturnPressed: root.next()
                Keys.onEnterPressed: root.next()

                // Tab and arrow navigation must also reach controls below the fold.
                Connections {
                    target: wizardCard.Window.window
                    function onActiveFocusItemChanged(): void {
                        const control = target.activeFocusItem
                        if (!control || (control instanceof Control && !control.visualFocus)) return
                        for (let parent = control.parent; parent && parent !== stepHost; parent = parent.parent) {
                            if (!(parent instanceof Flickable) || !parent.interactive) continue
                            const y = control.mapToItem(parent, 0, 0).y
                            const bottom = y + control.height
                            if (y < 0 || bottom > parent.height) {
                                parent.contentY += y < 0 ? y - 8 : bottom - parent.height + 8
                                parent.returnToBounds()
                            }
                        }
                    }
                }

                // The family's frame holds the step in its `stage`; the step itself outlives a change of family.
                Item {
                    id: worn
                    anchors.fill: parent
                    Loader {
                        id: frameLoader
                        anchors.fill: parent
                        sourceComponent: root.familyWelcome?.shell ?? null
                    }
                    Item {
                        id: stepHost
                        parent: frameLoader.item?.stage ?? worn
                        anchors.fill: parent
                        clip: true
                        onWidthChanged: root.stepWidth = width
                        // A family may supply a complete page, including its own edge treatment.
                        // Keep only the current page alive, particularly the wallpaper and theme previews.
                        Loader {
                            id: stepStack
                            anchors.fill: parent
                            focus: true
                            readonly property int step: root.currentStep
                            readonly property bool ownPage: root.lastStep ? !!root.familyWelcome?.readyPage
                                : step > 0 && root.customSteps
                            readonly property var defaults: [intro, features, theme, layout, ready]
                            sourceComponent: ownPage ? (root.lastStep ? root.familyWelcome.readyPage
                                : root.familyWelcome.pages[step - 1]) : defaults[step]
                            property int prevStep: 0
                            onStepChanged: {
                                if (Appearance.animationsEnabled && item) {
                                    stepTranslate.x = step > prevStep ? 18 : -18
                                    stepFade.restart()
                                } else {
                                    stepFade.stop()
                                    opacity = 1
                                    stepTranslate.x = 0
                                }
                                prevStep = step
                            }
                            transform: Translate { id: stepTranslate }
                            ParallelAnimation {
                                id: stepFade
                                NumberAnimation { target: stepStack; property: "opacity"; from: 0.55; to: 1; duration: 190; easing.type: Easing.OutCubic }
                                NumberAnimation { target: stepTranslate; property: "x"; to: 0; duration: 220; easing.type: Easing.OutCubic }
                            }
                            layer.enabled: edge.item?.active ?? false
                            layer.effect: PageMask { maskSource: edge.item?.mask ?? null }
                        }
                        Loader {
                            id: edge
                            anchors.fill: parent
                            active: stepStack.item instanceof Flickable
                            sourceComponent: Edit.ScrollEdgeFade { flick: stepStack.item; blurs: false }
                        }
                        Component { id: intro; WelcomeIntroPage {} }
                        Component { id: features; WelcomeFeaturesPage {} }
                        Component { id: theme; WelcomeThemePage {} }
                        Component { id: layout; WelcomeLayoutPage {} }
                        Component { id: ready; WelcomeReadyPage {} }
                    }
                }
                GlyphVeil {
                    id: veil
                    anchors.fill: parent
                    target: worn
                    hand: "type"
                    tint: root.welcomePrimary
                    warmth: root.welcomeSecondary
                    duration: 1100
                }
                Connections {
                    target: root
                    function onChanging(id: string, from: var): void {
                        veil.origin = from ? Qt.point((veil.mapFromItem(from, from.width / 2, 0).x) / Math.max(1, veil.width),
                            veil.mapFromItem(from, 0, from.height / 2).y / Math.max(1, veil.height)) : Qt.point(0.5, 0.5)
                        veil.take(() => root.wear(id))
                    }
                }
            }

            // Reveal the real shell without passing clicks or keys through to it.
            MouseArea {
                id: preview
                anchors.fill: parent
                visible: root.previewing
                onVisibleChanged: {
                    if (visible) forceActiveFocus()
                    else if (!root._closing) wizardCard.forceActiveFocus()
                }
                onClicked: root.previewing = false
                Keys.onPressed: event => {
                    event.accepted = true
                    if (!event.isAutoRepeat) root.previewing = false
                }
                WelcomeActionButton {
                    anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: Math.round(parent.height * 0.16) }
                    primary: true
                    label: Translation.tr("Back")
                    onClicked: root.previewing = false
                }
            }
        }
    }
}
