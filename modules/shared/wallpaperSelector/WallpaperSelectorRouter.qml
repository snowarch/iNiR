pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import qs
import qs.modules.common
import qs.modules.common.functions
import qs.services

Scope {
    id: root
    readonly property var focusedScreen: GlobalStates.focusedScreen
    readonly property string focusedMonitorName: focusedScreen?.name ?? ""
    readonly property var defaultScreen: focusedScreen ?? GlobalStates.primaryScreen
    readonly property string defaultMonitorName: defaultScreen?.name ?? focusedMonitorName
    property string _pendingSurface: ""
    property string _pendingLauncherMode: ""

    Process {
        id: niriOutputDetector
        property string _buffer: ""
        stdout: SplitParser { onRead: data => niriOutputDetector._buffer += data + "\n" }
        onExited: (code, status) => {
            let monitorName = ""
            if (code === 0 && niriOutputDetector._buffer) {
                try { monitorName = JSON.parse(niriOutputDetector._buffer).name || "" }
                catch (error) {}
            }
            niriOutputDetector._buffer = ""
            if (!monitorName) monitorName = root.defaultMonitorName
            const surface = root._pendingSurface
            const launcherMode = root._pendingLauncherMode
            root._pendingSurface = ""
            root._pendingLauncherMode = ""
            root._openResolvedSurface(surface, monitorName, launcherMode)
        }
    }

    function _openResolvedSurface(surface: string, monitorName: string,
            launcherMode: string): void {
        if (surface === "coverflow")
            root._toggleCoverflowWithMonitor(monitorName)
        else if (surface === "launcher")
            root._commitLauncher(launcherMode, monitorName)
        else
            root._openWithMonitor(monitorName)
    }

    function _openOnFocusedMonitor(surface: string,
            launcherMode: string): void {
        // Umbriel's and Hyprland's focused output is already in the model; Niri's is asked for (the model lags a
        // pointer move).
        if (CompositorService.isNiri && !CompositorService.niriNative) {
            root._openResolvedSurface(surface, NiriService.currentOutput || root.defaultMonitorName, launcherMode)
            return
        }
        if (CompositorService.isNiri) {
            if (niriOutputDetector.running)
                return
            root._pendingSurface = surface
            root._pendingLauncherMode = launcherMode
            niriOutputDetector.exec(["niri", "msg", "-j", "focused-output"])
            return
        }
        root._openResolvedSurface(surface, root.defaultMonitorName, launcherMode)
    }

    function _openWithMonitor(monitorName: string): void {
        GlobalStates.wallpaperSelectorTargetMonitor = monitorName || ""
        Config.setNestedValue("wallpaperSelector.targetMonitor", monitorName || "")
        GlobalStates.wallpaperSelectorOpen = true
    }

    function _toggleCoverflowWithMonitor(monitorName: string): void {
        GlobalStates.wallpaperSelectorOpen = false
        GlobalStates.wallpaperSelectorTargetMonitor = monitorName || ""
        Config.setNestedValue("wallpaperSelector.targetMonitor", monitorName || "")
        GlobalStates.coverflowSelectorOpen = !GlobalStates.coverflowSelectorOpen
    }

    function toggleCoverflow(): void {
        if (GlobalStates.coverflowSelectorOpen) {
            GlobalStates.coverflowSelectorOpen = false
            return
        }
        const explicitMonitor = GlobalStates.wallpaperSelectorTargetMonitor
            || (Config.options?.wallpaperSelector?.targetMonitor ?? "")
        if (explicitMonitor)
            root._toggleCoverflowWithMonitor(explicitMonitor)
        else
            root._openOnFocusedMonitor("coverflow", "")
    }

    function toggle(): void {
        if (Wallhaven.browser) { Wallhaven.browser.dismiss(); return }
        if (GlobalStates.wallpaperLauncherOpen) {
            GlobalStates.wallpaperLauncherOpen = false
            return
        }
        if (Config.options?.wallpaperSelector?.useSystemFileDialog ?? false) {
            Wallpapers.openFallbackPicker(Appearance.m3colors.darkmode)
            return
        }
        const selectorStyle = Config.options?.wallpaperSelector?.style ?? "grid"
        if (selectorStyle === "launcher") {
            root._openLauncher("", "")
            return
        }
        if (selectorStyle === "coverflow") {
            GlobalStates.wallpaperSelectorOpen = false
            root.toggleCoverflow()
            return
        }
        GlobalStates.coverflowSelectorOpen = false
        if (GlobalStates.wallpaperSelectorOpen) {
            GlobalStates.wallpaperSelectorOpen = false
            return
        }
        const explicitMonitor = GlobalStates.wallpaperSelectorTargetMonitor
            || (Config.options?.wallpaperSelector?.targetMonitor ?? "")
        const explicitTarget = Config.options?.wallpaperSelector?.selectionTarget ?? "main"
        if (!explicitMonitor && explicitTarget === "main")
            Config.setNestedValue("wallpaperSelector.selectionTarget", Wallpapers.familyTarget())
        if (explicitMonitor)
            root._openWithMonitor(explicitMonitor)
        else
            root._openOnFocusedMonitor("grid", "")
    }

    // An empty mode means "match what is on screen": opening the picker while a
    // video wallpaper is applied must land on Animated, not on Static where the
    // current wallpaper cannot even appear.
    function _resolveLauncherMode(mode: string, monitorName: string): string {
        if (mode === "animated" || mode === "static")
            return mode
        const currentPath = Wallpapers.currentWallpaperPathForTarget(
            Wallpapers.currentSelectionTarget(),
            (Config.options?.background?.multiMonitor?.enable ?? false)
                ? monitorName : "")
        return WallpaperListener.isAnimatedPath(currentPath) ? "animated" : "static"
    }

    function _commitLauncher(mode: string, monitorName: string): void {
        const nextMode = root._resolveLauncherMode(mode, monitorName)
        GlobalStates.wallpaperSelectorOpen = false
        GlobalStates.coverflowSelectorOpen = false
        // Opening the launcher makes it the active picker, so the wallpaper
        // shortcut keeps opening it instead of falling back to the grid.
        // The grid button inside the launcher is the way back out.
        Config.setNestedValue("wallpaperSelector.style", "launcher")
        GlobalStates.wallpaperLauncherMode = nextMode
        const target = Wallpapers.currentSelectionTarget()
        GlobalStates.wallpaperSelectionTarget = target
        Config.setNestedValue("wallpaperSelector.selectionTarget", target)
        GlobalStates.wallpaperSelectorTargetMonitor = monitorName || ""
        Config.setNestedValue("wallpaperSelector.targetMonitor", monitorName || "")
        GlobalStates.wallpaperLauncherOpen = true
    }

    function _openLauncher(mode: string, requestedMonitor: string): void {
        const configuredMonitor = GlobalStates.wallpaperSelectorTargetMonitor
            || (Config.options?.wallpaperSelector?.targetMonitor ?? "")
        const monitorName = requestedMonitor || configuredMonitor
        if (monitorName)
            root._commitLauncher(mode, monitorName)
        else
            root._openOnFocusedMonitor("launcher", mode)
    }

    function openLauncher(mode: string): void {
        root._openLauncher(mode, "")
    }

    /// Wallpaper picker with grid, coverflow and compact launcher styles.
    ///
    /// ```kdl
    /// Ctrl+Alt+T { spawn "inir" "wallpaperSelector" "toggle"; }
    /// Ctrl+Alt+L { spawn "inir" "wallpaperSelector" "browse" "live" "-"; }
    /// Ctrl+Alt+A { spawn "inir" "wallpaperSelector" "openLauncher" "animated"; }
    /// ```
    IpcHandler {
        target: "wallpaperSelector"
        /// Open/close wallpaper selector
        function toggle(): void { root.toggle() }
        /// Open wallpaper selector
        function open(): void {
            if (!GlobalStates.wallpaperSelectorOpen
                    && !GlobalStates.wallpaperLauncherOpen
                    && !GlobalStates.coverflowSelectorOpen)
                root.toggle()
        }
        /// Close wallpaper selector
        function close(): void {
            Wallhaven.browser?.dismiss()
            GlobalStates.wallpaperSelectorOpen = false
            GlobalStates.wallpaperLauncherOpen = false
            GlobalStates.coverflowSelectorOpen = false
        }
        /// Open the compact launcher in `static` or `animated` mode
        function openLauncher(mode: string): void { root.openLauncher(mode) }
        /// Open wallpaper selector on a specific monitor
        function toggleOnMonitor(monitorName: string): void {
            if ((Config.options?.wallpaperSelector?.style ?? "grid") === "launcher") {
                root._openLauncher("", monitorName)
                return
            }
            if (monitorName) {
                GlobalStates.wallpaperSelectorTargetMonitor = monitorName
                Config.setNestedValue("wallpaperSelector.targetMonitor", monitorName)
            }
            root.toggle()
        }
        /// Pick a random wallpaper from the current folder
        function random(): void { Wallpapers.randomFromCurrentFolder() }
        /// Next wallpaper as the desktop menu does it: from the current wallpaper's folder, or the shuffle's own
        /// folder; prints the file
        function next(): string { return Wallpapers.nextWallpaper() || "no wallpaper in " + Wallpapers.shuffleFolder }
        /// A new wallpaper from the folder every few minutes: `on`, `off`, a number of minutes (turns it on) or
        /// `status`
        function shuffle(value: string): string {
            const minutes = parseInt(value)
            if (value === "on" || value === "off")
                Config.setNestedValue("background.autoWallpaper.enable", value === "on")
            else if (minutes >= 1 && minutes <= 1440)
                Config.setNestedValues({ "background.autoWallpaper.enable": true, "background.autoWallpaper.intervalMinutes": minutes })
            else if (value !== "status" && value !== "")
                return "Use on, off, a number of minutes (1-1440) or status"
            const enabled = value === "on" || minutes >= 1 || (value !== "off" && Wallpapers.autoWallpaperEnabled)
            const every = minutes >= 1 ? minutes : Wallpapers.autoWallpaperInterval
            return enabled ? `on, every ${every} min, from ${Wallpapers.shuffleFolder} (${Wallpapers.shuffleCount} wallpapers)` : "off"
        }
        /// Apply a wallpaper (picture, GIF or video) by path, the same way the picker does
        function set(path: string): void { Wallpapers.select(path) }
        /// Show a wallpaper on the desktop without applying it: no config write, no recoloring
        function preview(path: string): void { Wallpapers.previewWallpaper(path, "") }
        /// Drop the preview and go back to the applied wallpaper
        function cancelPreview(): void { Wallpapers.cancelWallpaperPreview() }
        /// Open the wider gallery of pictures and live wallpapers. Choose a source or pass `-` for Wallhaven.
        function online(source: string): void {
            // A family with an online picker of its own opens that one.
            const verb = GlobalStates.familyVerb("wallpaperSelector", "online")
            if (verb) verb(source === "-" || !source ? "wallhaven" : source)
            else Wallhaven.openBrowser(source === "-" || !source ? "wallhaven" : source, "", root.focusedMonitorName)
        }
        /// Open the picker on `library`, `favorites`, `wallhaven`, `commons`, `konachan`, `yandere`, `live`, `moewalls`, `lw4f`, `safebooru`, `danbooru`, `desktophut`, `sakuga` or `commonsvideo`, with a search or a folder. Pass `-` for no search.
        function browse(source: string, query: string): void {
            // The search first: an open picker takes the request the moment the source changes.
            GlobalStates.wallpaperSelectorQuery = query === "-" ? "" : query
            GlobalStates.wallpaperSelectorSource = ["library", "favorites", "live", ...Wallhaven.wallpaperProviderIds].includes(source) ? source : "library"
            if (GlobalStates.wallpaperSelectorOpen) return
            if (!GlobalStates.wallpaperLauncherOpen && !GlobalStates.coverflowSelectorOpen)
                root.toggle()
        }
        /// Heart a wallpaper or take the heart back: a file, or `-` for the one on the focused screen. Prints `added`
        /// or `removed` and the path; favourites are a source of the iRiS picker
        function favorite(path: string): string {
            const file = FileUtils.trimFileProtocol(path === "-" || path === "" ? Wallpapers.desktopWallpaperPath(root.focusedMonitorName) : path)
            if (file.length === 0) return "No wallpaper to favourite"
            const name = file.split("/").pop()
            return Wallpapers.toggleFavorite({ key: file, path: file, title: name.replace(/\.[^.]+$/, ""), video: Wallpapers.isVideoFile(file) })
                ? "added " + file : "removed " + file
        }
        /// JSON list of the hearted wallpapers: files, or the page of a web one not downloaded yet
        function favorites(): string { return JSON.stringify(Wallpapers.favorites.map(entry => entry.web && !entry.path ? entry.page || entry.file : entry.path)) }
        /// Show only one kind of wallpaper in the library: `all`, `still`, `live` (videos) or `gif`. iRiS only; the
        /// filter also sits beside the search field whenever the folder holds more than one kind
        function kind(name: string): string {
            if (!["all", "still", "live", "gif"].includes(name))
                return "Unknown kind: all, still, live or gif"
            GlobalStates.wallpaperSelectorKind = ""
            GlobalStates.wallpaperSelectorKind = name
            return name
        }
        /// Move the picker's selection by that many wallpapers, as the arrow keys do (negative goes back); the
        /// desktop preview follows. iRiS only, while the picker is open
        function move(step: int): string {
            if (!GlobalStates.wallpaperSelectorOpen && !GlobalStates.coverflowSelectorOpen) return "The picker is closed"
            GlobalStates.wallpaperSelectorMoveRequested(step)
            return "moved " + step
        }
        /// Return picker style, open surface, target monitor and selection target as JSON
        function status(): string {
            return JSON.stringify({
                style: Config.options?.wallpaperSelector?.style ?? "grid",
                gridOpen: GlobalStates.wallpaperSelectorOpen,
                launcherOpen: GlobalStates.wallpaperLauncherOpen,
                coverflowOpen: GlobalStates.coverflowSelectorOpen,
                targetMonitor: GlobalStates.wallpaperSelectorTargetMonitor
                    || (Config.options?.wallpaperSelector?.targetMonitor ?? ""),
                focusedMonitor: root.focusedMonitorName,
                selectionTarget: Wallpapers.currentSelectionTarget(),
                multiMonitor: Config.options?.background?.multiMonitor?.enable ?? false,
                kind: GlobalStates.wallpaperSelectorKindActive,
                shown: root.shownWallpapers()
            })
        }
    }

    function shownWallpapers(): var {
        const out = {}
        const map = WallpaperListener.effectivePerMonitor ?? {}
        for (const name in map)
            out[name] = map[name]?.path ?? ""
        return out
    }

    /// Wallpaper coverflow (3D card) picker.
    IpcHandler {
        target: "coverflowSelector"
        /// Open/close coverflow selector
        function toggle(): void { root.toggleCoverflow() }
        /// Open coverflow selector
        function open(): void {
            if (!GlobalStates.coverflowSelectorOpen)
                root.toggleCoverflow()
        }
        /// Close coverflow selector
        function close(): void { GlobalStates.coverflowSelectorOpen = false }
    }
}
