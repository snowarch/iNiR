pragma Singleton
pragma ComponentBehavior: Bound

import qs.modules.common
import qs.modules.common.functions
import QtQuick
import Quickshell
import Quickshell.Io

/**
 * Automatically reloads generated material colors.
 * It is necessary to run reapplyTheme() on startup because Singletons are lazily loaded.
 * 
 * When a manual theme is selected (Config.options.appearance.theme !== "auto"),
 * this loader will not apply wallpaper colors, allowing the manual theme to remain active.
 *
 * Scheme variant generation (applySchemeVariant) runs switchwall.sh with a seed color.
 * Colors are force-applied from colors.json when the process exits, bypassing the
 * isAutoTheme gate to ensure variant colors always reach Appearance.m3colors.
 */
Singleton {
    id: root
    property string filePath: Directories.generatedMaterialThemePath
    property bool ready: false
    signal recoloured()

    // Set to true ONLY when a variant generation process exits successfully.
    // Consumed by the next applyColors call. Unlike the old _schemeVariantPending
    // (set at start, consumed by any file-change callback), this flag cannot be
    // prematurely cleared by unrelated file-watch events.
    property bool _forceApply: false

    readonly property bool defaultApplyExternal: (Quickshell.env("INIR_STANDALONE_WINDOW") ?? "") !== "1"

    // Check if auto theme is selected (reads directly from Config to avoid circular dependency with ThemeService)
    readonly property bool isAutoTheme: (Config.options?.appearance?.theme ?? "auto") === "auto"

    function reapplyTheme() {
        _log("[MaterialThemeLoader] reapplyTheme called, filePath:", root.filePath)
        reloadDebounce.restart()
    }

    function colorToHex(c: color): string {
        return "#" + ((1 << 24) | (Math.round(c.r * 255) << 16) | (Math.round(c.g * 255) << 8) | Math.round(c.b * 255)).toString(16).slice(1)
    }

    // A manual mode choice is persisted before the shared auto generator runs.
    function setDarkMode(dark: bool): void {
        Config.setNestedValue("appearance.customTheme.darkmode", dark)
        // A switch by hand is the last word: the wallpaper's brightness would decide again on the very next regeneration
        // (the seed of the new mode starts one) and undo it. The Settings switch shows it off; the person turns it back on.
        if (Config.options?.appearance?.wallpaperTheming?.autoDarkLightMode ?? false)
            Config.setNestedValue("appearance.wallpaperTheming.autoDarkLightMode", false)
        // A scheme the family was told to keep is the mode: leaving it behind would put the shell and the apps in different
        // ones on the next regeneration. A light scheme by another name (iRiS's ink) stays itself.
        const schemeKey = Plugins.settingKey(Plugins.active, "scheme")
        const scheme = String(Plugins.setting(Plugins.active, "scheme", "auto"))
        // While a picture gives the family its mode, the same: asking for the other one holds the family to it.
        if (schemeKey.length > 0 && (scheme !== "auto" || ThemeService.familyMode.length > 0))
            Config.setNestedValue(schemeKey, dark ? "dark" : scheme === "dark" ? "light" : scheme)
        if (root.isAutoTheme) {
            ThemeService.regenerateAutoTheme()
            return
        }
        darkModeProc.command = [...Directories.wallpaperSwitchCommand,
            "--mode", dark ? "dark" : "light",
            "--noswitch"
        ]
        darkModeProc.running = true
    }

    // Apply a scheme variant using a seed color.
    // Works for both auto and static themes. Persists seed in config, then runs
    // the color generation script. Colors are force-applied on process exit.
    // `mode` must be "dark" or "light" — without it, switchwall.sh falls back to
    // gsettings which is typically "prefer-dark", breaking light presets.
    function applySchemeVariant(seedColor: string, variant: string, mode: string): void {
        // Clear any stale force flag from a previous run
        root._forceApply = false
        Config.setNestedValue("appearance.palette.accentColor", seedColor)
        schemeVariantProc.command = [...Directories.wallpaperSwitchCommand,
            "--noswitch",
            "--skip-accent-write",
            "--color", seedColor,
            "--type", variant,
            "--mode", mode
        ]
        schemeVariantProc.running = true
    }

    Process {
        id: schemeVariantProc
        running: false
        onExited: (code, status) => {
            if (code === 0) {
                // Script succeeded — colors.json is ready. Set force flag so the
                // next applyColors call bypasses the isAutoTheme gate.
                root._forceApply = true
                // Route through reloadDebounce so this doesn't race the
                // onFileChanged that the script's own write is about to fire.
                reloadDebounce.restart()
            }
            // Safety net: poll for file changes in case the immediate reload misses
            root.scheduleReload()
            // Apply external app theming (terminals, GTK, etc.) after generation
            delayedExternalApply.restart()
        }
    }

    Process {
        id: darkModeProc
        running: false
        onExited: (code, status) => {
            if (code === 0) {
                root._forceApply = true
            }
            root.scheduleReload()
            delayedExternalApply.restart()
        }
    }

    function _log(...args): void {
        if (Quickshell.env("QS_DEBUG") === "1") console.log(...args);
    }

    function applyColors(fileContent) {
        _log("[MaterialThemeLoader] applyColors called, isAutoTheme:", root.isAutoTheme, "_forceApply:", root._forceApply)
        // Gate: only apply when auto theme is active OR we have an explicit
        // force flag from a completed variant/dark-mode generation.
        if (!root.isAutoTheme && !root._forceApply) {
            _log("[MaterialThemeLoader] BLOCKED by gate (not auto, no force)")
            return;
        }
        if (!fileContent || fileContent.trim().length === 0) {
            _log("[MaterialThemeLoader] BLOCKED — empty file content (keeping _forceApply for retry)")
            return
        }

        let json
        try {
            json = JSON.parse(fileContent)
        } catch (e) {
            _log("[MaterialThemeLoader] BLOCKED — JSON parse error (keeping _forceApply for retry):", e)
            return
        }

        if (!json || typeof json !== "object" || !json.background) {
            _log("[MaterialThemeLoader] BLOCKED — invalid JSON structure (no background key)")
            return
        }

        // Consume _forceApply only after successful validation — failed reads
        // must keep the flag so the poll timer can retry.
        root._forceApply = false

        _log("[MaterialThemeLoader] Applying", Object.keys(json).length, "color keys, bg:", json.background, "primary:", json.primary)
        // Every role is worked out first and written once, only if it moved: secondary and tertiary used to be set raw
        // and then harmonized, so even a re-read of the same file restyled the whole shell twice.
        const next = {}
        for (const key in json) {
            if (!json.hasOwnProperty(key)) continue
            const camelCaseKey = key.replace(/_([a-z])/g, (g) => g[1].toUpperCase())
            if (camelCaseKey === "darkmode") continue
            const noPrefix = camelCaseKey.startsWith("term") || camelCaseKey === "transparent"
            const m3Key = noPrefix ? camelCaseKey : `m3${camelCaseKey}`
            if (Appearance.m3colors[m3Key] !== undefined)
                next[m3Key] = json[key]
        }
        if (root.swapAccents)
            root.swapAccentRoles(next)
        root.harmonize(next)
        let anyChanged = false
        for (const key in next) {
            const now = Appearance.m3colors[key]
            const same = typeof now === "boolean" ? now === Boolean(next[key]) : Qt.colorEqual(now, next[key])
            if (!same) {
                anyChanged = true
                break
            }
        }
        const dark = typeof json.darkmode === "boolean" ? json.darkmode
            : typeof json.darkmode === "string" ? json.darkmode === "true"
            : Qt.color(json.background).hslLightness < 0.5
        if (Appearance.m3colors.darkmode !== dark)
            anyChanged = true
        // The first palette lands at once; from then on every change turns with the rest of the shell.
        if (anyChanged && root.ready) Recolour.turn("material", () => root._commitColors(next, dark))
        else root._commitColors(next, dark)
    }

    // The turn of these colours (Recolour): from what they showed to what landed. A family with a palette of its own shows
    // none of them, it only hands them to the apps, so there they land at once.
    readonly property bool seen: !Plugins.flag(Plugins.active, "appsPalette")
    property var _left: null
    property var _landed: null
    function _shown(): var {
        const out = {}
        for (const key in Appearance.m3colors)
            if (key.startsWith("m3") && Appearance.m3colors[key]?.hslHue !== undefined) out[key] = Appearance.m3colors[key]
        return out
    }
    function _wear(colours: var): void {
        for (const key in colours) Appearance.m3colors[key] = colours[key]
    }
    Connections {
        target: Recolour
        enabled: root.ready
        function onTurning(): void {
            root._left = root.seen ? root._shown() : null
            if (root._landed) root._wear(root._landed)
            root._landed = null
        }
        function onLanded(): void {
            if (!root._left) return
            const next = root._shown(), changed = {}
            for (const key in next) if (!Qt.colorEqual(next[key], root._left[key])) changed[key] = next[key]
            root._landed = Object.keys(changed).length > 0 ? changed : null
            root._wear(Recolour.shade(root._left, root._landed ?? ({}), Recolour.way))
        }
        function onWayChanged(): void {
            if (!root._landed || !root._left) return
            root._wear(Recolour.shade(root._left, root._landed, Recolour.way))
            if (Recolour.way >= 1) { root._left = null; root._landed = null }
        }
    }

    function _commitColors(next, dark) {
        let changed = false
        for (const key in next) {
            const now = Appearance.m3colors[key]
            const same = typeof now === "boolean" ? now === Boolean(next[key]) : Qt.colorEqual(now, next[key])
            if (same) continue
            Appearance.m3colors[key] = next[key]
            changed = true
        }

        if (Appearance.m3colors.darkmode !== dark) Appearance.m3colors.darkmode = dark
        root.ready = true
        if (changed) root.recoloured()
        _log("[MaterialThemeLoader] Colors applied successfully, darkmode:", Appearance.m3colors.darkmode)
    }

    // One family of colour (appearance.palette.harmony "accent"): the secondary and tertiary roles keep their tone and
    // saturation but move next to the accent's hue, a step cool and a step warm. A wallpaper scheme often puts tertiary
    // a quadrant away, and a blue card beside a red one made the widgets, chips and buttons look unrelated.
    readonly property string harmony: Config.options?.appearance?.palette?.harmony ?? "accent"
    onHarmonyChanged: {
        const content = themeFileView.text()
        if (!root.isAutoTheme || !content) return
        root._forceApply = true
        root.applyColors(content)
    }
    // Swapped (appearance.palette.swapAccents), the accent and the scheme's third colour trade roles, every tone with
    // them, so the wallpaper's second colour leads. Before harmony, which then gathers the rest around the new accent.
    // The shell only: apps keep the scheme as generated.
    readonly property bool swapAccents: Config.options?.appearance?.palette?.swapAccents ?? false
    onSwapAccentsChanged: {
        const variant = (Config.options?.appearance?.palette?.type ?? "auto") !== "auto"
        if (!root.isAutoTheme && !variant) {
            ThemePresets.applyPreset(Config.options?.appearance?.theme ?? "", false, true)
            return
        }
        const content = themeFileView.text()
        if (!content) return
        root._forceApply = true
        root.applyColors(content)
    }
    function swapAccentRoles(next: var): void {
        for (const key in next) {
            if (!/^m3(on)?[Pp]rimary/.test(key)) continue
            const twin = key.replace("primary", "tertiary").replace("Primary", "Tertiary")
            if (next[twin] === undefined) continue
            const held = next[key]
            next[key] = next[twin]
            next[twin] = held
        }
        if (next.m3surfaceTint !== undefined && next.m3primary !== undefined)
            next.m3surfaceTint = next.m3primary
        const hue = Qt.color(next.m3primary ?? "transparent").hslHue
        if (next.m3inversePrimary !== undefined && hue >= 0)
            next.m3inversePrimary = ColorUtils.atHue(next.m3inversePrimary, hue)
    }
    // A preset's colours as the shell shows them: a plain copy with the roles traded.
    function swappedAccents(colors: var): var {
        const next = {}
        for (const key in colors) {
            const value = colors[key]
            if (typeof value !== "function") next[key] = value
        }
        root.swapAccentRoles(next)
        return next
    }

    function harmonize(next: var): void {
        const primary = Qt.color(next.m3primary ?? Appearance.m3colors.m3primary)
        if (root.harmony !== "accent" || primary.hslHue < 0 || primary.hslSaturation < 0.08)
            return
        const hue = primary.hslHue
        for (const key in next) {
            const low = key.toLowerCase()
            if (!low.startsWith("m3") || low.startsWith("m3term")) continue
            const shift = low.includes("tertiary") ? 14 / 360 : low.includes("secondary") ? -20 / 360 : null
            if (shift !== null) next[key] = ColorUtils.atHue(next[key], hue + shift)
        }
    }

    function resetFilePathNextTime() {
        resetFilePathNextWallpaperChange.enabled = !!(Config.options?.background)
    }

    // Force a re-read of colors.json via polling, as a safety net when
    // file-change notifications are missed on some systems.
    function scheduleReload() {
        reloadPollTimer.remainingAttempts = 6
        reloadPollTimer.restart()
    }

    Timer {
        id: reloadPollTimer
        interval: 800
        repeat: true
        running: false
        property int remainingAttempts: 0
        onTriggered: {
            if (remainingAttempts <= 0) {
                running = false
                return
            }
            remainingAttempts--
            themeFileView.reload()
            const content = themeFileView.text()
            if (content && content.trim().length > 0) {
                root.applyColors(content)
                if (remainingAttempts <= 0) running = false
            }
        }
    }

    Connections {
        id: resetFilePathNextWallpaperChange
        enabled: false
        target: Config.options?.background ?? null
        function onWallpaperPathChanged() {
            root.filePath = ""
            root.filePath = Directories.generatedMaterialThemePath
            resetFilePathNextWallpaperChange.enabled = false
        }
    }

    // Reactive colorInvert toggle: regenerate colors from wallpaper with
    // --invert-hue flag. The motor recalculates optimal tones for the
    // complementary hue, producing a natural palette.
    Connections {
        target: Config.options?.appearance ?? null
        function onColorInvertChanged() {
            if (!Config.ready || !root.isAutoTheme) return
            root._log("[MaterialThemeLoader] colorInvert changed, regenerating from wallpaper")
            colorInvertProc.running = true
        }
    }

    Process {
        id: colorInvertProc
        running: false
        command: [...Directories.wallpaperSwitchCommand,
            "--noswitch",
            "--skip-accent-write"
        ]
        onExited: (code, status) => {
            if (code === 0) {
                root._forceApply = true
            }
            root.scheduleReload()
            delayedExternalApply.restart()
        }
    }

    Timer {
        id: delayedFileRead
        interval: Config.options?.hacks?.arbitraryRaceConditionDelay ?? 100
        repeat: false
        running: false
        onTriggered: {
            root.applyColors(themeFileView.text())
        }
    }

    // Single owner of external theme application. Every path that used to spawn
    // applycolor.sh on its own (ThemeService's auto branch, ThemePresets' preset
    // fan-out, variant/dark-mode process exits) routes here instead, so the
    // debounce collapses them into one run and the style overlay below is
    // guaranteed to land before any module reads the palette.
    function requestExternalApply(): void {
        delayedExternalApply.restart()
    }

    Timer {
        id: delayedExternalApply
        interval: 600
        repeat: false
        running: false
        onTriggered: root._applyExternalTheming()
    }

    // Re-apply external theming when the global style changes. The Material
    // palette is unchanged, so a full switchwall.sh re-extraction would be
    // wasted work — only the surface ramp the overlay writes has to catch up.
    Connections {
        target: Appearance
        function onStyleIdChanged() {
            root._log("[MaterialThemeLoader] globalStyle changed, re-applying external theming")
            root.requestExternalApply()
        }
    }

    function _shq(value: string): string {
        return "'" + String(value).replace(/'/g, "'\\''") + "'"
    }

    // Flatten a token onto its backdrop. Style tokens are free to carry alpha
    // (cookie's hairline and inkMuted do); app-palette.json consumers are not.
    function _solid(value, backdrop): color {
        const c = Qt.color(value)
        if (!c.valid || c.a <= 0.001) return Qt.color(backdrop)
        if (c.a >= 0.999) return c
        return ColorUtils.mix(c, backdrop, c.a)
    }

    // Family switches and accent changes also affect apps when the Material
    // palette stays unchanged. Use the same debounce as the generator.
    readonly property var _familyAppPalette: root.isAutoTheme || FamilyStyle.overTheme ? FamilyStyle.appPalette : null
    on_FamilyAppPaletteChanged: {
        if (Config.ready && root.defaultApplyExternal) root.requestExternalApply()
    }

    // A family's own sixteen stand in terminal.json, signed with its name, over the generated ones: colors.json keeps
    // those, and they go back once no family asks.
    readonly property var _familyTerminal: FamilyStyle.terminalPalette
    on_FamilyTerminalChanged: {
        if (Config.ready && root.defaultApplyExternal) root.requestExternalApply()
    }
    function _terminalDocument(): string {
        if (terminalView.path.toString().length === 0) return ""
        const held = JSON.parse(terminalView.text() || "{}")
        if (root._familyTerminal) return JSON.stringify(Object.assign({}, root._familyTerminal, { family: Plugins.active }), null, 2)
        if (held.family === undefined) return ""
        const generated = JSON.parse(themeFileView.text() || "{}")
        const back = {}
        for (let i = 0; i < 16; i++) back["term" + i] = generated["term" + i]
        return back.term0 ? JSON.stringify(back, null, 2) : ""
    }

    // The effective surface ramp of the active global style, in the shape
    // build_app_palette() emits. Same derivations as the generator — only the
    // input ramp differs, because Regalia, ZZZ, and Cookie replace the Material
    // containers with their own plates and every other style resolves back to
    // the Material roles.
    function _styleAppPaletteOverlay(): var {
        // A family that hands its own surface to the generator (flag `appsPalette`, iRiS's IrisAppsSync): the Material
        // style's layers are another family's, and overwrote the apps' ramp with them (#242122 over iRiS's #221f20).
        if (Plugins.flag(Plugins.active, "appsPalette")) return null
        const c = root._familyAppPalette ?? Appearance.colors
        if (!c) return null

        const l0 = _solid(c.colLayer0Base, Appearance.m3colors.m3background)
        const l1 = _solid(c.colLayer1Base, l0)
        const l2 = _solid(c.colLayer2Base, l1)
        const l3 = _solid(c.colLayer3Base, l2)
        const l4 = _solid(c.colLayer4Base, l3)

        const on0 = _solid(c.colOnLayer0, l0)
        const on1 = _solid(c.colOnLayer1, l1)
        const on2 = _solid(c.colOnLayer2, l2)
        const on3 = _solid(c.colOnLayer3, l3)
        const on4 = _solid(c.colOnLayer4, l4)

        const outline = _solid(c.colOutline, l1)
        const outlineVariant = _solid(c.colOutlineVariant, l1)
        const accent = _solid(c.colPrimary, l1)
        const onAccent = _solid(c.colOnPrimary, accent)
        const accentContainer = _solid(c.colPrimaryContainer, l2)
        const onAccentContainer = _solid(c.colOnPrimaryContainer, accentContainer)

        const subtext = ColorUtils.ensureReadable(ColorUtils.mix(on1, l1, 0.75), l1, 3.0)
        const selection = ColorUtils.mix(l3, accent, 0.82)
        const selectionHover = ColorUtils.mix(l3, accent, 0.74)
        const onSelection = ColorUtils.ensureReadable(on3, selection, 4.5)

        const hex = root.colorToHex
        return {
            "background": hex(l0),
            "on_background": hex(on0),
            "surface": hex(l0),
            "on_surface": hex(on1),
            "surface_dim": hex(l0),
            "surface_bright": hex(l3),
            "surface_container_lowest": hex(l0),
            "surface_container_low": hex(l1),
            "surface_container": hex(l2),
            "surface_container_high": hex(l3),
            "surface_container_highest": hex(l4),
            "outline": hex(outline),
            "outline_variant": hex(outlineVariant),
            "primary": hex(accent),
            "on_primary": hex(onAccent),
            "primary_container": hex(accentContainer),
            "on_primary_container": hex(onAccentContainer),
            "app_background": hex(l0),
            "app_foreground": hex(on0),
            "app_subtext": hex(subtext),
            "app_surface": hex(l1),
            "app_surface_hover": hex(ColorUtils.mix(l1, on1, 0.92)),
            "app_surface_active": hex(ColorUtils.mix(l1, on1, 0.85)),
            "app_surface_elevated": hex(l2),
            "app_surface_elevated_hover": hex(ColorUtils.mix(l2, on2, 0.90)),
            "app_surface_elevated_active": hex(ColorUtils.mix(l2, on2, 0.80)),
            "app_surface_popup": hex(l3),
            "app_surface_popup_hover": hex(ColorUtils.mix(l3, on3, 0.90)),
            "app_surface_popup_active": hex(ColorUtils.mix(l3, on3, 0.80)),
            "app_on_surface": hex(on1),
            "app_on_surface_elevated": hex(on2),
            "app_on_surface_popup": hex(on3),
            "app_on_surface_highest": hex(on4),
            "app_border": hex(outline),
            "app_border_subtle": hex(outlineVariant),
            "app_accent": hex(accent),
            "app_on_accent": hex(onAccent),
            "app_accent_container": hex(accentContainer),
            "app_selection": hex(selection),
            "app_selection_hover": hex(selectionHover),
            "app_on_selection": hex(onSelection),
            "app_window_bg": hex(l0),
            "app_view_bg": hex(l0),
            "app_headerbar_bg": hex(l0),
            "app_sidebar_bg": hex(l0),
            "app_card_bg": hex(l1),
            "app_popover_bg": hex(l2),
            "app_dialog_bg": hex(l3),
            "app_thumbnail_bg": hex(l4)
        }
    }

    readonly property string _appTargetsKey: {
        const t = Config.options?.appearance?.wallpaperTheming
        if (!t) return ""
        return [t.enableTerminal, t.enableVesktop, t.enableZed, t.enableVSCode, t.enableChrome, t.enableFirefox, t.enableSpicetify,
                t.spicetifyTheme, t.enableSteam, t.enablePearDesktop, t.enableLimusic, t.enableOpenCode,
                t.enableNeovim, t.enableCava, t.enableClaudeCode].join("|")
    }
    // What the config held once loaded: the load itself sets these one by one and must not apply anything.
    property string _appliedAppTargetsKey: ""
    Connections {
        target: Config
        function onReadyChanged() {
            if (!Config.ready) return
            root._appliedAppTargetsKey = root._appTargetsKey
            root._syncedLoginScreenKey = root._loginScreenKey
        }
    }
    Component.onCompleted: if (Config.ready) {
        root._appliedAppTargetsKey = root._appTargetsKey
        root._syncedLoginScreenKey = root._loginScreenKey
    }
    on_AppTargetsKeyChanged: {
        if (!Config.ready || root._appliedAppTargetsKey === root._appTargetsKey) return
        root._appliedAppTargetsKey = root._appTargetsKey
        root.requestExternalApply()
    }

    // The login screen (SDDM) copies the lock and follows the family. A palette change reaches it with the other apps;
    // its look, the lock it mirrors and the family re-sync it here. The sync writes only what differs.
    property var loginEditor: null
    function editLogin(): void {
        if (!loginEditor) {
            const component = Qt.createComponent(Qt.resolvedUrl("../modules/shared/lock/LoginEditor.qml"))
            if (component.status !== Component.Ready) {
                console.warn("[Login editor]", component.errorString())
                return
            }
            loginEditor = component.createObject(root)
            if (!loginEditor) return
        }
    }
    readonly property bool loginScreenInstalled: loginThemeView.loaded
    FileView {
        id: loginThemeView
        path: "/usr/share/sddm/themes/ii-pixel/theme.conf"
        printErrors: false
    }
    readonly property string _loginScreenKey: {
        const o = Config.options
        if (!o) return ""
        return JSON.stringify([o.lock?.loginScreen, o.lock?.loginStyle, o.lock?.loginDesigns, o.panelFamily, o.lock?.materialShapeChars]
            .concat(Plugins.loginReads.map(key => Config.getNestedValue(key, null))))
    }
    // What the config held once loaded, like _appliedAppTargetsKey below.
    property string _syncedLoginScreenKey: ""
    on_LoginScreenKeyChanged: {
        if (!Config.ready || !root.loginScreenInstalled || !root.defaultApplyExternal) return
        if (root._syncedLoginScreenKey !== root._loginScreenKey) loginScreenSync.restart()
    }
    Timer {
        id: loginScreenSync
        interval: 1500
        onTriggered: {
            root._syncedLoginScreenKey = root._loginScreenKey
            Quickshell.execDetached([Directories.accelPath, "app-target-native", Directories.colorsPath, "sddm"])
        }
    }
    /// The login screen you see after starting the computer. It wears your wallpaper and colours.
    IpcHandler {
        target: "loginScreen"
        /// Edit the login layout and presets of each family.
        function edit(): void { root.editLogin() }
        /// `auto` (the look of the family you use), `classic`, or a family's own look (`iris`, `waffle`, `nihil`, `ansi`)
        function set(look: string): string {
            const looks = ["auto", "classic"].concat(Plugins.loginScreens)
            if (looks.indexOf(look) < 0) return "unknown look: " + look + " (" + looks.join(", ") + ")"
            Config.setNestedValue("lock.loginScreen", look)
            return look
        }
        /// How a look with layouts is composed; iRiS: `cover` (your picture sharp, the clock in a corner), `frame` (the
        /// picture hung in a mat) or `lens` (the time cut out of the picture)
        function style(name: string): string {
            const styles = Plugins.loginScreens.reduce((all, look) => all.concat(Plugins.loginStyles(look)), [])
            if (styles.indexOf(name) < 0) return "unknown style: " + name + " (" + styles.join(", ") + ")"
            Config.setNestedValue("lock.loginStyle", name)
            return name
        }
        /// Print the choice and the look it gives (e.g. `auto (iris, lens)`), or `not installed`
        function status(): string {
            if (!root.loginScreenInstalled) return "not installed"
            const look = String(Config.options?.lock?.loginScreen ?? "auto")
            const worn = look === "auto" ? (Plugins.loginScreen(Plugins.active) || "classic") : look
            const styles = Plugins.loginStyles(worn)
            const style = String(Config.options?.lock?.loginStyle ?? "")
            const shown = !Plugins.loginScreens.includes(worn) ? "classic"
                : styles.length > 0 ? worn + ", " + (styles.includes(style) ? style : styles[styles.length - 1]) : worn
            return look === "auto" ? "auto (" + shown + ")" : shown
        }
        /// Copy the current colours, wallpaper and style to the login screen now
        function sync(): void { loginScreenSync.restart() }
    }

    // Apps are not restyled under a game: Spotify, Steam and the terminals reload their theme on every
    // run, mid-match. The shell's own colours still follow; the apps catch up once, when Game mode ends.
    property bool _externalApplyHeld: false
    Connections {
        target: GameMode
        function onActiveChanged() {
            if (!GameMode.active && root._externalApplyHeld) {
                root._externalApplyHeld = false
                root.requestExternalApply()
            }
        }
    }

    // iRiS hands the generator a surface of its own (ThemeService.appsSurfaceSeed). A new wallpaper is generated at
    // once with the surface of the old one, and again once iRiS has read the new wallpaper: applying both restyled
    // every app twice, first with the wrong body. Apps wait for the generation that carries the wanted surface, or
    // 10 s if none comes.
    readonly property var _generatedThemeMeta: {
        try { return JSON.parse(themeMetaView.text() || "{}") } catch (e) { return ({}) }
    }
    readonly property string _generatedSurfaceSeed: String(root._generatedThemeMeta.surface_seed ?? "").toLowerCase()
    readonly property bool surfacePending: root.isAutoTheme && (ThemeService.appsRoleGeneration.length > 0
        ? root._generatedThemeMeta.washi_generation !== ThemeService.appsRoleGeneration
        : ThemeService.appsSurfaceSeed.length > 0 && root._generatedSurfaceSeed !== ThemeService.appsSurfaceSeed.toLowerCase())
    property bool _surfaceHeld: false
    onSurfacePendingChanged: if (!root.surfacePending && root._surfaceHeld) root.requestExternalApply()
    Timer {
        id: surfaceHoldLimit
        interval: 10000
        onTriggered: {
            if (!root._surfaceHeld) return
            if (ThemeService.appsRoleGeneration.length > 0 && root._generatedThemeMeta.washi_generation !== undefined) {
                console.warn("[MaterialThemeLoader] Waiting for the current iRiS app roles")
                return
            }
            root._applyExternalTheming(true)
        }
    }
    FileView {
        id: themeMetaView
        path: `${Directories.stateUserPath}/generated/theme-meta.json`
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
    }

    // iRiS can finish its terminal palette after colors.json, or without a
    // Material palette change. Coalesce both events through the same timer.
    property var _heldCommand: null
    FileView {
        id: terminalView
        path: root.defaultApplyExternal && Config.options?.appearance?.wallpaperTheming?.enableTerminal
            ? `${Directories.stateUserPath}/generated/terminal.json` : ""
        watchChanges: true
        preload: false
        blockLoading: true
        printErrors: false
        onFileChanged: { reload(); root.requestExternalApply() }
        onSaved: root._applyHeld()
        onSaveFailed: root._applyHeld()
    }
    function _applyHeld(): void {
        if (!root._heldCommand) return
        Quickshell.execDetached(root._heldCommand)
        root._heldCommand = null
    }

    function _applyExternalTheming(surfaceWaitOver = false): void {
        if (!root.defaultApplyExternal) return;
        if (ThemePresets.publicationPending) {
            delayedExternalApply.restart()
            return
        }
        if (GameMode.active) {
            root._externalApplyHeld = true
            return
        }
        if (root.surfacePending && !surfaceWaitOver) {
            if (!root._surfaceHeld) surfaceHoldLimit.restart()
            root._surfaceHeld = true
            return
        }
        root._surfaceHeld = false
        surfaceHoldLimit.stop()
        const command = [Directories.accelPath, "applycolor-native", Directories.colorsPath]
        const overlay = root._styleAppPaletteOverlay()
        if (overlay)
            command.push("--overlay", JSON.stringify(overlay))
        // The apps read the terminals' colours from the file: they start once it is written.
        const terminal = root._terminalDocument()
        root._heldCommand = command
        if (terminal.length > 0 && terminal !== terminalView.text().trim()) terminalView.setText(terminal + "\n")
        else root._applyHeld()
    }

    // Debounce file-change notifications: theme pipeline writes the JSON
    // multiple times during boot (regenerateAutoTheme + applyCurrentTheme +
    // external scripts). Each onFileChanged calling reload() races the
    // previous reload op and drops it ("got operation finished from dropped
    // operation" warning). The timer batches rapid changes into one reload.
    Timer {
        id: reloadDebounce
        interval: 50
        repeat: false
        onTriggered: {
            themeFileView.reload()
            delayedFileRead.start()
            delayedExternalApply.restart()
        }
    }

    FileView {
        id: themeFileView
        path: Qt.resolvedUrl(root.filePath)
        watchChanges: true
        onFileChanged: {
            root._log("[MaterialThemeLoader] onFileChanged fired")
            reloadDebounce.restart()
        }
        onLoadedChanged: {
            root._log("[MaterialThemeLoader] onLoadedChanged fired, loaded:", themeFileView.loaded)
            const fileContent = themeFileView.text()
            root._log("[MaterialThemeLoader] file content length:", fileContent ? fileContent.length : 0)
            root.applyColors(fileContent)
            root.ready = true
        }
        onLoadFailed: root.resetFilePathNextTime();
    }
}
