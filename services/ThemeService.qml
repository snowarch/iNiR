pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import qs.modules.common
import qs.services

Singleton {
    id: root

    function _log(...args): void {
        if (Quickshell.env("QS_DEBUG") === "1") console.log(...args);
    }

    property bool ready: false
    readonly property string currentTheme: Config.options?.appearance?.theme ?? "auto"
    readonly property bool isAutoTheme: currentTheme === "auto"
    readonly property bool isStandaloneSettingsWindow: (Quickshell.env("INIR_STANDALONE_WINDOW") ?? "") === "1"
    readonly property bool defaultApplyExternal: !isStandaloneSettingsWindow
    readonly property bool vesktopEnabled: (Config.options?.appearance?.wallpaperTheming?.enableVesktop ?? true) !== false
    readonly property var wallpaperThemingCfg: Config.options?.appearance?.wallpaperTheming ?? null
    readonly property var terminalAdjCfg: wallpaperThemingCfg?.terminalColorAdjustments ?? null
    readonly property string panelFamily: Config.options?.panelFamily ?? "ii"
    readonly property bool familyUsesMainWallpaper: {
        const key = Plugins.settingKey(panelFamily, "wallpaper")
        return key.length === 0 || (Config.getNestedValue(key + ".useMainWallpaper", true) ?? true)
    }
    // What the active family asks of the system's mode and of the apps' surfaces (its plugin.json settings `scheme`,
    // `appsSurface`): both are read by switchwall.sh, so a change regenerates.
    readonly property string familySchemeChoice: String(Plugins.setting(panelFamily, "scheme", "auto"))
    readonly property bool familyAppsSurface: Boolean(Plugins.setting(panelFamily, "appsSurface", false))
    // "dark" or "light" while the family's own surfaces take it from a picture (iRiS's Album): the apps and the shared
    // panels follow it instead of the saved preference, which stays as it was. Empty: the scheme decides.
    property string familyMode: ""
    property string appsSurfaceSeed: ""
    property string appsRoleGeneration: ""
    // A scheme the person picks is also their saved preference, so Auto keeps what they last saw instead of an older toggle.
    // After the change has gone out: written from inside it, the config write woke this very binding (a binding loop on
    // every scheme switch). Walking into a family that keeps a scheme picks nothing: the preference stays for the others.
    onFamilySchemeChoiceChanged: Qt.callLater(root.keepSchemePreference)
    property bool _familyMoved: false
    onPanelFamilyChanged: {
        root._familyMoved = true
        Qt.callLater(root.keepSchemePreference)
    }
    function keepSchemePreference(): void {
        const moved = root._familyMoved
        root._familyMoved = false
        if (moved || !Config.ready || root.familySchemeChoice === "auto") return
        const wantDark = root.familySchemeChoice === "dark"
        if ((Config.options?.appearance?.customTheme?.darkmode ?? true) !== wantDark)
            Config.setNestedValue("appearance.customTheme.darkmode", wantDark)
    }
    readonly property string liveRegenSignature: JSON.stringify({
        theme: currentTheme,
        panelFamily: root.panelFamily,
        familyUsesMainWallpaper: root.familyUsesMainWallpaper,
        paletteType: Config.options?.appearance?.palette?.type ?? "auto",
        themingWallpaperPath: Wallpapers.effectiveWallpaperPath ?? "",
        enableAppsAndShell: wallpaperThemingCfg?.enableAppsAndShell ?? true,
        enableTerminal: wallpaperThemingCfg?.enableTerminal ?? true,
        enableVesktop: wallpaperThemingCfg?.enableVesktop ?? true,
        enableChrome: wallpaperThemingCfg?.enableChrome ?? true,
        enableFirefox: wallpaperThemingCfg?.enableFirefox ?? true,
        enableZed: wallpaperThemingCfg?.enableZed ?? true,
        enableVSCode: wallpaperThemingCfg?.enableVSCode ?? true,
        enableNeovim: wallpaperThemingCfg?.enableNeovim ?? false,
        useBackdropForColors: wallpaperThemingCfg?.useBackdropForColors ?? false,
        forceTerminalDarkMode: wallpaperThemingCfg?.terminalGenerationProps?.forceDarkMode ?? false,
        termSaturation: terminalAdjCfg?.saturation ?? 0.65,
        termBrightness: terminalAdjCfg?.brightness ?? 0.6,
        termHarmony: terminalAdjCfg?.harmony ?? 0.4,
        termBackgroundBrightness: terminalAdjCfg?.backgroundBrightness ?? 0.5,
        softenColors: Config.options?.appearance?.softenColors ?? true,
        autoDarkLightMode: wallpaperThemingCfg?.autoDarkLightMode ?? false,
        // Light schemes by another name (iRiS's ink) regenerate nothing.
        familyScheme: ["auto", "dark"].includes(root.familySchemeChoice) ? root.familySchemeChoice : "light",
        preferredDarkMode: root.familySchemeChoice === "auto" && !(wallpaperThemingCfg?.autoDarkLightMode ?? false)
            ? (Config.options?.appearance?.customTheme?.darkmode ?? true) : null,
        familyAppsSurface: root.familyAppsSurface,
        familyMode: root.familyMode,
    })
    property string _lastLiveRegenSignature: ""
    property string _lastPanelFamily: ""
    property real _lastRegenTimestamp: 0
    property bool _regenPending: false
    readonly property int _regenCooldownMs: 700
    readonly property bool autoRegenBlocked: !Config.ready || Config.persistencePending
        || Wallpapers._applyInProgress || autoRegenProc.running
    onAutoRegenBlockedChanged: {
        if (!root.autoRegenBlocked && root._regenPending)
            Qt.callLater(root.regenerateAutoTheme)
    }

    Process {
        id: autoRegenProc
        onExited: (code, status) => {
            if (code !== 0)
                console.warn("[ThemeService] Auto palette generation failed:", code)
        }
    }

    onCurrentThemeChanged: {
        if (Config.ready) {
            if (!root.isAutoTheme && autoRegenProc.running) root._regenPending = true
            root._log("[ThemeService] currentTheme changed to:", currentTheme, "- applying");
            Qt.callLater(() => applyCurrentTheme(defaultApplyExternal));
        }
    }

    function setTheme(themeId, applyExternal = true): void {
        root._log("[ThemeService] setTheme called with:", themeId);
        Config.setNestedValue(["appearance", "theme"], themeId)
        
        // Update recent themes (max 4, no duplicates)
        let recent = Config.options?.appearance?.recentThemes ?? []
        recent = recent.filter(t => t !== themeId)
        recent.unshift(themeId)
        if (recent.length > 4) recent = recent.slice(0, 4)
        Config.setNestedValue("appearance.recentThemes", recent)
        
        root._log("[ThemeService] Config updated, now applying theme");
        if (themeId === "auto") {
            root._log("[ThemeService] Auto theme, scheduling wallpaper regeneration");
            // Delay switchwall.sh so Config.setNestedValue flushes to disk first
            // (50ms FileView timer). Without this, switchwall.sh reads the OLD
            // theme from config.json and may erroneously use the accent color.
            setAutoRegenTimer.restart()
        } else {
            root._log("[ThemeService] Manual theme, calling ThemePresets.applyPreset");
            const paletteType = Config.options?.appearance?.palette?.type ?? "auto"
            if (paletteType !== "auto") {
                // Variant active: apply preset instantly, then regenerate variant colors
                ThemePresets.applyPreset(themeId, false, true);
                const seedColor = MaterialThemeLoader.colorToHex(Appearance.m3colors.m3primary)
                const mode = Appearance.m3colors.darkmode ? "dark" : "light"
                root._log("[ThemeService] setTheme with variant", paletteType, "seed", seedColor, "mode", mode);
                MaterialThemeLoader.applySchemeVariant(seedColor, paletteType, mode)
            } else {
                ThemePresets.applyPreset(themeId, applyExternal);
            }
        }
        // A picked preset is also the saved preference, so Auto keeps what was last seen.
        if (!["auto", "custom"].includes(themeId) && Config.ready
            && typeof Appearance.m3colors.darkmode === "boolean"
            && (Config.options?.appearance?.customTheme?.darkmode ?? true) !== Appearance.m3colors.darkmode)
            Config.setNestedValue("appearance.customTheme.darkmode", Appearance.m3colors.darkmode)
        root._log("[ThemeService] setTheme completed");
    }

    // A saved or Hub colour theme: its colours become the custom theme. ThemesConfig and the Hub
    // pages of every family apply through here, so a theme looks the same wherever it was chosen.
    function applyCustomColors(colors: var): void {
        const current = Config.options?.appearance?.customTheme ?? ({})
        const updates = ({})
        for (const key in colors) {
            if (current.hasOwnProperty(key))
                updates[`appearance.customTheme.${key}`] = colors[key]
        }
        Config.setNestedValues(updates)
        if (root.currentTheme !== "custom")
            root.setTheme("custom")
        else
            ThemePresets.applyPreset("custom")
    }

    // ── Global style ────────────────────────────────────────────────────
    // Single owner of "what does selecting style X write to config". This
    // lived in three places (both settings families and the action registry)
    // that had already drifted: waffle ignored the per-style corner defaults
    // entirely, and the action registry had no cookie branch at all, so cookie
    // silently inherited material's corner style.

    function cornerStyleForGlobalStyle(styleId: string): int {
        const styles = Appearance.styleConfig?.globalStyleCornerStyles
        switch (styleId) {
        case "cards": return styles?.cards ?? 3
        case "aurora": return styles?.aurora ?? 1
        case "liquid": return styles?.liquid ?? 1
        case "inir": return styles?.inir ?? 1
        case "angel": return styles?.angel ?? 1
        case "regalia": return styles?.regalia ?? 1
        case "zzz": return styles?.zzz ?? 0
        case "cookie": return styles?.cookie ?? 1
        case "editorial": return styles?.editorial ?? 1
        default: return styles?.material ?? 1
        }
    }

    function setGlobalStyle(styleId: string): void {
        root._log("[ThemeService] setGlobalStyle:", styleId)
        const cards = styleId === "cards"
        let cornerStyle = root.cornerStyleForGlobalStyle(styleId)
        // Hug (0) leaves no float gap for angel's escalonado shadows to land in.
        if (styleId === "angel" && cornerStyle === 0)
            cornerStyle = 1
        // The style lives where the active family keeps it (plugin.json settings.globalStyle); its cards and corner
        // presets go to the bar, dock and sidebars of the family that owns that style.
        const styleKey = Plugins.settingKey(Plugins.active, "globalStyle")
        if (styleKey.length === 0)
            return
        const owner = styleKey.split(".")[0]
        const values = {}
        values[`${styleKey}.globalStyle`] = styleId
        values[`${owner}.dock.cardStyle`] = cards
        values[`${owner}.sidebar.cardStyle`] = cards
        values[`${owner}.bar.cornerStyle`] = cornerStyle
        Config.setNestedValues(values)
    }

    readonly property var globalStyles: ["material", "cards", "aurora", "liquid", "inir", "angel", "regalia", "zzz", "cookie", "editorial"]

    /// The Global Style every Material surface and desktop widget follows: material, cards, aurora, liquid, inir,
    /// angel, regalia, zzz, cookie or editorial.
    ///
    /// ```kdl
    /// Mod+Alt+S { spawn "inir" "globalStyle" "set" "aurora"; }
    /// ```
    IpcHandler {
        target: "globalStyle"
        /// Switch to a style by name, with its bar corner and card defaults
        function set(style: string): string {
            const id = String(style ?? "").trim().toLowerCase()
            if (!root.globalStyles.includes(id))
                return "Unknown style: " + root.globalStyles.join(", ")
            root.setGlobalStyle(id)
            return id
        }
        /// Return the active style
        function get(): string { return Appearance.styleId }
        /// List the styles
        function list(): string { return root.globalStyles.join(", ") }
    }

    /// The system's light or dark mode, the one the shell and your apps share. With iRiS keeping a scheme (Dark, Ink
    /// or Light), `set` moves that scheme too.
    ///
    /// ```kdl
    /// Mod+Alt+L { spawn "inir" "colorMode" "set" "toggle"; }
    /// ```
    IpcHandler {
        target: "colorMode"
        /// `dark`, `light` or `toggle`
        function set(mode: string): string {
            const wanted = String(mode ?? "").trim().toLowerCase()
            if (wanted === "toggle") { Appearance.toggleDarkMode(); return "toggled" }
            if (!["dark", "light"].includes(wanted)) return "Unknown mode: dark, light or toggle"
            if (root.isAutoTheme) MaterialThemeLoader.setDarkMode(wanted === "dark")
            else if (Appearance.m3colors.darkmode !== (wanted === "dark")) Appearance.toggleDarkMode()
            return wanted
        }
        /// JSON: the mode in use, the colour theme, the saved choice, whether the wallpaper decides and iRiS's scheme
        function get(): string {
            return JSON.stringify({
                mode: Appearance.m3colors.darkmode ? "dark" : "light",
                colourTheme: root.currentTheme,
                saved: (Config.options?.appearance?.customTheme?.darkmode ?? true) ? "dark" : "light",
                fromWallpaper: wallpaperThemingCfg?.autoDarkLightMode ?? false,
                familyScheme: root.familySchemeChoice,
                // v2.33's name for it: scripts written against it keep reading.
                irisScheme: root.familySchemeChoice
            })
        }
    }

    function _triggerVesktopThemeGeneration(): void {
        root._log("[ThemeService] Triggering Vesktop theme generation wrapper")
        Qt.callLater(() => {
            Quickshell.execDetached([
                Directories.accelPath, "system24-themegen"
            ]);
        });
    }

    function applyCurrentTheme(applyExternal = defaultApplyExternal): void {
        root._log("[ThemeService] applyCurrentTheme called, currentTheme:", currentTheme, "isAutoTheme:", isAutoTheme);
        if (isAutoTheme) {
            root._log("[ThemeService] Delegating to MaterialThemeLoader");
            MaterialThemeLoader.reapplyTheme();

            // Apply terminal colors if they exist (from previous generation).
            // MaterialThemeLoader owns the run: spawning applycolor.sh here as
            // well doubled every user action into two parallel module waves.
            if (applyExternal) {
                MaterialThemeLoader.requestExternalApply();
            }

            if (applyExternal && vesktopEnabled) {
                root._triggerVesktopThemeGeneration()
            }
        } else {
            const paletteType = Config.options?.appearance?.palette?.type ?? "auto"
            root._log("[ThemeService] Applying manual theme:", currentTheme, "paletteType:", paletteType);
            if (paletteType !== "auto") {
                // Variant active: apply preset colors instantly (skip colors.json — variant will overwrite)
                ThemePresets.applyPreset(currentTheme, false, true);
                const configAccent = Config.options?.appearance?.palette?.accentColor ?? ""
                const seedColor = configAccent.length > 0
                    ? configAccent
                    : MaterialThemeLoader.colorToHex(Appearance.m3colors.m3primary)
                const mode = Appearance.m3colors.darkmode ? "dark" : "light"
                root._log("[ThemeService] Re-applying variant", paletteType, "with seed", seedColor, "mode", mode);
                MaterialThemeLoader.applySchemeVariant(seedColor, paletteType, mode)
                if (applyExternal && vesktopEnabled) {
                    root._triggerVesktopThemeGeneration()
                }
            } else {
                ThemePresets.applyPreset(currentTheme, applyExternal);
            }
        }
        root.ready = true;
    }

    function regenerateAutoTheme(): void {
        root._log("[ThemeService] regenerateAutoTheme called");
        // Do not acknowledge a request until its config is on disk and
        // the preceding wallpaper/palette job has finished.
        if (root.isAutoTheme && root.autoRegenBlocked) {
            root._regenPending = true
            return
        }
        const now = Date.now()
        const elapsed = now - root._lastRegenTimestamp
        if (elapsed < root._regenCooldownMs) {
            root._regenPending = true
            regenCooldownTimer.interval = Math.max(80, root._regenCooldownMs - elapsed)
            regenCooldownTimer.restart()
            root._log("[ThemeService] regenerateAutoTheme deferred — cooldown active");
            return
        }

        // Sync the live-regen signature now so the debounce path that
        // tails an explicit regen call (config write + manual call from a
        // settings widget) doesn't fire a redundant second switchwall.sh
        // once the cooldown lifts.
        root._lastLiveRegenSignature = root.liveRegenSignature
        root._lastPanelFamily = root.panelFamily
        root._regenPending = false
        regenCooldownTimer.stop()
        root._lastRegenTimestamp = now
        if (isAutoTheme) {
            // Force full regeneration from wallpaper (includes terminals, GTK, etc)
            const themingPath = Wallpapers.currentThemingWallpaperPath()
            const paletteType = Config.options?.appearance?.palette?.type ?? "auto"
            const command = [...Directories.wallpaperSwitchCommand, "--noswitch", "--auto-only"]
            if (paletteType !== "auto")
                command.push("--type", paletteType)
            if (themingPath && themingPath.length > 0)
                command.push("--image", themingPath)
            // A scheme the family keeps is the mode of its apps too, whatever the shared preference says.
            const mode = root.familyMode.length > 0 ? root.familyMode
                : root.familySchemeChoice === "auto" ? "" : root.familySchemeChoice === "dark" ? "dark" : "light"
            if (mode.length > 0)
                command.push("--mode", mode)
            autoRegenProc.exec(command)
        } else {
            // For manual presets, re-apply (variant-aware)
            const paletteType = Config.options?.appearance?.palette?.type ?? "auto"
            if (paletteType !== "auto") {
                ThemePresets.applyPreset(currentTheme, false, true);
                const configAccent = Config.options?.appearance?.palette?.accentColor ?? ""
                const seedColor = configAccent.length > 0
                    ? configAccent
                    : MaterialThemeLoader.colorToHex(Appearance.m3colors.m3primary)
                const mode = Appearance.m3colors.darkmode ? "dark" : "light"
                MaterialThemeLoader.applySchemeVariant(seedColor, paletteType, mode)
            } else {
                ThemePresets.applyPreset(currentTheme, true);
            }
        }
    }

    function _tryLiveRegenerateFromConfig(): void {
        if (!Config.ready) return
        if (root.liveRegenSignature === root._lastLiveRegenSignature) return
        // Manual presets only need a new application on a family change.
        const familyChanged = root.panelFamily !== root._lastPanelFamily
        if (!root.isAutoTheme && !familyChanged) {
            root._lastLiveRegenSignature = root.liveRegenSignature
            return
        }
        // A direct wallpaper apply covers a change of source alone. It
        // must not swallow a simultaneous scheme, role or target change.
        if (root.isAutoTheme && Wallpapers._applyInProgress && !familyChanged && root._lastLiveRegenSignature.length > 0) {
            const previous = JSON.parse(root._lastLiveRegenSignature)
            const next = JSON.parse(root.liveRegenSignature)
            previous.themingWallpaperPath = next.themingWallpaperPath
            if (JSON.stringify(previous) === root.liveRegenSignature) {
                root._lastLiveRegenSignature = root.liveRegenSignature
                return
            }
        }
        root.regenerateAutoTheme()
    }

    Connections {
        target: Config
        function onConfigChanged() {
            liveRegenerateDebounce.restart()
        }
        function onReadyChanged() {
            root._primeLiveRegen()
        }
    }
    // Prime the signature to current value so the first config write
    // doesn't get treated as a delta-from-empty.  The forced regen on
    // shell startup is still done explicitly by shell.qml via
    // ThemeService.applyCurrentTheme() — no need to do it here too.
    // Standalone settings windows must NEVER run a phantom regen on
    // open: they're observers, not orchestrators.
    // Config is usually ready before this singleton is first imported, and then readyChanged never comes.
    function _primeLiveRegen(): void {
        if (!Config.ready) return
        root._lastLiveRegenSignature = root.liveRegenSignature
        root._lastPanelFamily = root.panelFamily
    }
    Component.onCompleted: root._primeLiveRegen()

    Timer {
        id: liveRegenerateDebounce
        interval: 260
        repeat: false
        running: false
        onTriggered: root._tryLiveRegenerateFromConfig()
    }

    Timer {
        id: regenCooldownTimer
        interval: root._regenCooldownMs
        repeat: false
        running: false
        onTriggered: {
            if (root._regenPending)
                root.regenerateAutoTheme()
        }
    }

    Timer {
        id: setAutoRegenTimer
        interval: 100  // > Config FileView 50ms flush timer
        repeat: false
        running: false
        // Route through regenerateAutoTheme so the signature stays in sync —
        // this prevents the configChanged debounce 260ms later from firing a
        // duplicate switchwall.sh.
        onTriggered: root.regenerateAutoTheme()
    }

    // Theme Scheduling
    readonly property bool scheduleEnabled: Config.options?.appearance?.themeSchedule?.enabled ?? false
    
    function isNightTime(): bool {
        const now = new Date()
        const currentMinutes = now.getHours() * 60 + now.getMinutes()
        
        const dayStart = Config.options?.appearance?.themeSchedule?.dayStart ?? "06:00"
        const nightStart = Config.options?.appearance?.themeSchedule?.nightStart ?? "18:00"
        
        const [dayH, dayM] = dayStart.split(":").map(Number)
        const [nightH, nightM] = nightStart.split(":").map(Number)
        
        const dayMinutes = dayH * 60 + dayM
        const nightMinutes = nightH * 60 + nightM
        
        // Night if before day start or after night start
        return currentMinutes < dayMinutes || currentMinutes >= nightMinutes
    }
    
    function applyScheduledTheme(): void {
        if (!scheduleEnabled) return
        
        const schedule = Config.options?.appearance?.themeSchedule
        const targetTheme = isNightTime() ? schedule?.nightTheme : schedule?.dayTheme
        
        if (targetTheme && targetTheme !== currentTheme) {
            root._log("[ThemeService] Schedule: switching to", targetTheme)
            setTheme(targetTheme, true)
        }
    }
    
    Timer {
        interval: 60000  // Check every minute
        running: root.scheduleEnabled
        repeat: true
        triggeredOnStart: true
        onTriggered: root.applyScheduledTheme()
    }
}
