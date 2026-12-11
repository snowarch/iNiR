pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import qs
import qs.modules.common
import qs.modules.common.functions
import qs.services

/**
 * Game-aware performance telemetry for the Super+G overlay.
 *
 * FPS and frametime are only authoritative when a game is instrumented by
 * MangoHud. ResourceUsage remains the safe fallback for machine-wide load.
 */
Singleton {
    id: root

    // Who holds it, not how many: across a reload the old holder's release reached the new instance and dropped the
    // new holder's claim (ResourceUsage froze every reading that way).
    property var _holders: []
    property int _anonymousHolders: 0
    readonly property int _consumers: root._holders.length + root._anonymousHolders
    property bool mangoHudInstalled: false

    property bool gameDetected: false
    property string gameName: ""
    property string gameAppId: ""
    property int gamePid: 0
    property string _jayPidWindowId: ""
    property int _jayPid: 0
    property var _jayPidProbe: null

    property bool telemetryAvailable: false
    property real _mangoFps: -1
    property real _mangoFrametime: -1
    property real _mangoCpuLoad: -1
    property real _mangoCpuPower: -1
    property real _mangoCpuFrequencyMhz: -1
    property real _mangoGpuLoad: -1
    property real _mangoCpuTemp: -1
    property real _mangoGpuTemp: -1
    property real _mangoGpuCoreClockMhz: -1
    property real _mangoGpuMemoryClockMhz: -1
    property real _mangoVramUsedGb: -1
    property real _mangoGpuPower: -1
    property real _mangoGpuVoltage: -1
    property real _mangoRamUsedGb: -1
    property real _mangoSwapUsedGb: -1
    property real _mangoProcessMemoryGb: -1
    property string _mangoGraphicsApi: ""
    property string _mangoWineProton: ""
    property string _mangoFexStats: ""
    property string _mangoHudVersion: ""
    property string _mangoCpuName: ""
    property string _mangoGpuName: ""
    property string _mangoGpuDriver: ""
    property string _rigCpuName: ""
    property int _rigCpuCores: 0
    property string _rigGpuName: ""
    property string _rigGpuDriver: ""
    property real _rigVramTotalGb: -1
    property real _rigRamTotalGb: -1
    property string _rigKernelVersion: ""
    property string _rigDistroName: ""
    property int _lastSampleAgeMs: -1
    property string _lastSampleId: ""
    property string _gameTargetKey: ""
    property bool _allowDirectoryTitleMatch: false
    property string gameResolution: ""
    property var _lastGameWindow: null

    property list<real> fpsHistory: []
    property list<real> frametimeHistory: []
    readonly property int historyLength: 60

    readonly property real fps: telemetryAvailable ? _mangoFps : -1
    readonly property real frametime: telemetryAvailable ? _mangoFrametime : -1
    readonly property real cpuLoad: _validMetric(_mangoCpuLoad)
        ? _mangoCpuLoad : ResourceUsage.cpuUsage * 100
    readonly property real cpuPower: _mangoCpuPower > 0 ? _mangoCpuPower : -1
    readonly property real cpuFrequencyMhz: _mangoCpuFrequencyMhz > 0
        ? _mangoCpuFrequencyMhz : ResourceUsage.cpuFrequencyMhz
    readonly property list<real> cpuCoreLoads:
        ResourceUsage.cpuCoreUsage.map(value => value >= 0 ? value * 100 : -1)
    readonly property int cpuCoreCount: _rigCpuCores > 0
        ? _rigCpuCores : ResourceUsage.cpuCoreUsage.length
    readonly property real gpuLoad: _preferSystemMetric(_mangoGpuLoad,
        ResourceUsage.gpuUsage * 100)
    readonly property real cpuTemp: _mangoCpuTemp > 0
        ? _mangoCpuTemp : (ResourceUsage.cpuTemp > 0 ? ResourceUsage.cpuTemp : -1)
    readonly property real gpuTemp: _preferSystemMetric(_mangoGpuTemp,
        ResourceUsage.gpuTemp > 0 ? ResourceUsage.gpuTemp : -1)
    readonly property real gpuCoreClockMhz: _preferSystemMetric(_mangoGpuCoreClockMhz,
        ResourceUsage.gpuCoreClockMhz)
    readonly property real gpuMemoryClockMhz: _preferSystemMetric(_mangoGpuMemoryClockMhz,
        ResourceUsage.gpuMemoryClockMhz)
    readonly property real gpuPower: _preferSystemMetric(_mangoGpuPower,
        ResourceUsage.gpuPower)
    readonly property real gpuVoltage: _mangoGpuVoltage > 0 ? _mangoGpuVoltage : -1
    readonly property real ramUsedGb: _validMetric(_mangoRamUsedGb)
        ? _mangoRamUsedGb : ResourceUsage.memoryUsed / (1024 * 1024)
    readonly property real ramTotalGb: ResourceUsage.memoryTotal > 0
        ? ResourceUsage.memoryTotal / (1024 * 1024) : _rigRamTotalGb
    readonly property real vramUsedGb: _validMetric(ResourceUsage.gpuMemoryUsedGb)
        ? ResourceUsage.gpuMemoryUsedGb : _mangoVramUsedGb
    readonly property real vramTotalGb: _validMetric(ResourceUsage.gpuMemoryTotalGb)
        ? ResourceUsage.gpuMemoryTotalGb : _rigVramTotalGb
    readonly property real vramUsagePercent: _validMetric(root.vramUsedGb)
        && root.vramTotalGb > 0
        ? Math.min(100, root.vramUsedGb / root.vramTotalGb * 100) : -1
    readonly property real processMemoryGb: _validMetric(_mangoProcessMemoryGb)
        ? _mangoProcessMemoryGb : -1
    readonly property real swapUsedGb: _validMetric(_mangoSwapUsedGb)
        ? _mangoSwapUsedGb : ResourceUsage.swapUsed / (1024 * 1024)
    readonly property real swapTotalGb: ResourceUsage.swapTotal / (1024 * 1024)
    readonly property real diskUsedGb: ResourceUsage.diskUsed / (1024 * 1024 * 1024)
    readonly property real diskTotalGb: ResourceUsage.diskTotal / (1024 * 1024 * 1024)
    readonly property real diskUsagePercent: ResourceUsage.diskUsedPercentage * 100
    readonly property int sampleAgeMs: _lastSampleAgeMs
    readonly property string graphicsApi: _mangoGraphicsApi.length > 0 ? _mangoGraphicsApi : "--"
    readonly property string wineProtonVersion: _mangoWineProton.length > 0 ? _mangoWineProton : "--"
    readonly property string fexStats: _mangoFexStats.length > 0 ? _mangoFexStats : "--"
    readonly property string mangoHudVersion: _mangoHudVersion.length > 0 ? _mangoHudVersion : "--"
    readonly property string cpuName: _mangoCpuName.length > 0
        ? _mangoCpuName : (_rigCpuName.length > 0 ? _rigCpuName : "--")
    readonly property string gpuName: _mangoGpuName.length > 0
        ? _mangoGpuName : (_rigGpuName.length > 0 ? _rigGpuName : "--")
    readonly property string gpuDriver: _mangoGpuDriver.length > 0
        ? _mangoGpuDriver : (_rigGpuDriver.length > 0 ? _rigGpuDriver : "--")
    readonly property string kernelVersion: _rigKernelVersion.length > 0 ? _rigKernelVersion : "--"
    readonly property string distroName: SystemInfo.distroName !== "Unknown"
        ? SystemInfo.distroName : (_rigDistroName.length > 0 ? _rigDistroName : "--")
    readonly property string displayResolution: {
        const screen = GlobalStates.primaryScreen ?? Quickshell.screens[0]
        return screen && screen.width > 0 && screen.height > 0
            ? `${screen.width}x${screen.height}` : "--"
    }
    readonly property string mangoHudLogDirectory:
        `${Directories.stateUserPath}/mangohud`

    // Both gaming tools use the same config candidates, in read priority.
    // Goverlay's bgmod can set MANGOHUD_CONFIGFILE only for its game, so its
    // global file is also a candidate even when that variable is not in qs.
    readonly property string _defaultMangoHudConfig: Directories.configPath + "/MangoHud/MangoHud.conf"
    readonly property var _mangoHudPaths: [...new Set([
        root._mangoHudPath(Quickshell.env("MANGOHUD_CONFIGFILE")),
        root._defaultMangoHudConfig,
        FileUtils.trimFileProtocol(Directories.genericData) + "/goverlay/gameconfig/global/MangoHud.conf"
    ].filter(path => path.length > 0))]
    property var _limiterHolders: []
    property var _mangoHudViews: []
    readonly property var _existingMangoHudViews: root._mangoHudPaths
        .map(path => root._mangoHudViews.find(view => view.modelData === path))
        .filter(view => view && view.readStatus === 0)
    readonly property bool _mangoHudReady: root._mangoHudViews.length === root._mangoHudPaths.length
        && root._mangoHudViews.every(view => view.readStatus >= 0)
    readonly property int mangoHudLimit: root._existingMangoHudViews.length > 0
        ? (root._parseMangoHudLimit(root._existingMangoHudViews[0].contents)?.values[0] ?? 0) : 0
    property int mangoHudDraft: -1
    property string mangoHudSaveState: ""
    property int _mangoHudPending: 0
    property int _mangoHudSavingValue: -1
    property bool _mangoHudFailed: false
    readonly property var mangoHudLogDirectories: [...new Set([root.mangoHudLogDirectory, Directories.homePath]
        .concat(root._existingMangoHudViews.map(view => root._mangoHudOutputFolder(view.contents)))
        .filter(path => path.startsWith("/")).map(path => path.replace(/\/+$/, "") || "/"))]
    readonly property string _mangoHudLogKey: root.mangoHudLogDirectories.join("\n")
    on_MangoHudLogKeyChanged: {
        if (root._consumers > 0 && root.gamePid > 0) root._restartTelemetryMonitor()
    }
    on_MangoHudReadyChanged: {
        if (root._mangoHudReady && root.mangoHudDraft >= 0) mangoHudWriteTimer.restart()
    }

    function _mangoHudPath(path: string): string {
        const value = path.startsWith("~/") ? Directories.homePath + path.slice(1) : path
        return value.startsWith("/") ? value.replace(/\/{2,}/g, "/") : ""
    }
    function _mangoHudOutputFolder(text: string): string {
        const lines = text.split("\n")
        for (let i = lines.length - 1; i >= 0; i--) {
            const match = /^\s*output_folder\s*=\s*([^#]*)/.exec(lines[i])
            if (match) return root._mangoHudPath(match[1].trim())
        }
        return ""
    }

    // Preserve the last uncommented cap list and every other config key.
    function _parseMangoHudLimit(text: string): var {
        const lines = text.split("\n")
        for (let i = lines.length - 1; i >= 0; i--) {
            const match = /^(\s*fps_limit\s*=\s*)([0-9, \t]*)(\s*(?:#.*)?\r?)$/.exec(lines[i])
            if (!match) continue
            const values = match[2].split(",").map(v => parseInt(v.trim())).filter(v => !isNaN(v))
            return { index: i, values: values.length > 0 ? values : [0], prefix: match[1], suffix: match[3] }
        }
        return null
    }
    function _composeMangoHudLimit(text: string, value: int): string {
        const found = root._parseMangoHudLimit(text)
        if (!found) return text + (text.length === 0 || text.endsWith("\n") ? "" : "\n") + "fps_limit=" + value + "\n"
        const old = found.values
        const list = old.includes(value) ? [value].concat(old.filter(v => v !== value)) : [value].concat(old.slice(1))
        const lines = text.split("\n")
        lines[found.index] = found.prefix + list.join(",") + found.suffix
        return lines.join("\n")
    }

    function holdMangoHudLimiter(holder: var, active: bool): void {
        if (active && !root._limiterHolders.includes(holder)) root._limiterHolders = root._limiterHolders.concat([holder])
        else if (!active) root._limiterHolders = root._limiterHolders.filter(other => other !== holder)
    }
    function setMangoHudLimit(value: int): void {
        root.mangoHudDraft = Math.max(0, Math.min(1000, value))
        root.mangoHudSaveState = "saving"
        mangoHudWriteTimer.restart()
    }
    function _writeMangoHudLimit(): void {
        if (!root._mangoHudReady || root._mangoHudPending > 0 || root.mangoHudDraft < 0) return
        const targets = root._existingMangoHudViews.length > 0 ? root._existingMangoHudViews
            : root._mangoHudViews.filter(view => view.modelData === root._defaultMangoHudConfig && view.readStatus === FileViewError.FileNotFound)
        root._mangoHudFailed = root._mangoHudViews.some(view => view.readStatus !== 0 && view.readStatus !== FileViewError.FileNotFound)
        root._mangoHudSavingValue = root.mangoHudDraft
        root._mangoHudPending = targets.length
        if (targets.length === 0) {
            root.mangoHudSaveState = "failed"
            root.mangoHudDraft = -1
            return
        }
        for (const view of targets) {
            view.pendingText = root._composeMangoHudLimit(view.contents, root._mangoHudSavingValue)
            view.writing = true
            view.setText(view.pendingText)
        }
    }
    function _mangoHudSaved(ok: bool): void {
        if (!ok) root._mangoHudFailed = true
        if (--root._mangoHudPending > 0) return
        if (root.mangoHudDraft !== root._mangoHudSavingValue) {
            mangoHudWriteTimer.restart()
            return
        }
        root.mangoHudDraft = -1
        root.mangoHudSaveState = root._mangoHudFailed ? "failed" : "saved"
        mangoHudSavedTimer.restart()
    }

    Timer { id: mangoHudWriteTimer; interval: 280; onTriggered: root._writeMangoHudLimit() }
    Timer {
        id: mangoHudSavedTimer
        interval: 1600
        onTriggered: if (root.mangoHudSaveState === "saved") root.mangoHudSaveState = ""
    }
    Instantiator {
        model: root._consumers > 0 || root._limiterHolders.length > 0 || root.mangoHudDraft >= 0 || root._mangoHudPending > 0
            ? root._mangoHudPaths : []
        onObjectAdded: (index, object) => root._mangoHudViews = root._mangoHudViews.concat([object])
        onObjectRemoved: (index, object) => root._mangoHudViews = root._mangoHudViews.filter(view => view !== object)
        delegate: FileView {
            id: mangoHudFile
            required property string modelData
            property string contents: ""
            property int readStatus: -1
            property bool writing: false
            property string pendingText: ""
            path: modelData
            printErrors: false
            watchChanges: readStatus === 0
            onFileChanged: if (!writing) reload()
            onLoaded: { contents = text(); readStatus = 0 }
            onLoadFailed: error => { contents = ""; readStatus = error }
            onSaved: {
                contents = pendingText
                readStatus = 0
                writing = false
                root._mangoHudSaved(true)
            }
            onSaveFailed: error => {
                writing = false
                console.warn("[Overlay FPS] Could not write", modelData, error)
                root._mangoHudSaved(false)
            }
        }
    }

    readonly property real averageFps: {
        if (root.fpsHistory.length === 0) return -1
        let total = 0
        for (const value of root.fpsHistory) total += value
        return total / root.fpsHistory.length
    }
    readonly property real minimumFps: root.fpsHistory.length > 0
        ? Math.min(...root.fpsHistory) : -1
    readonly property real maximumFps: root.fpsHistory.length > 0
        ? Math.max(...root.fpsHistory) : -1
    readonly property real averageFrametime: root.frametimeHistory.length > 0
        ? root.frametimeHistory.reduce((total, value) => total + value, 0)
            / root.frametimeHistory.length : -1
    readonly property real minimumFrametime: root.frametimeHistory.length > 0
        ? Math.min(...root.frametimeHistory) : -1
    readonly property real maximumFrametime: root.frametimeHistory.length > 0
        ? Math.max(...root.frametimeHistory) : -1
    readonly property real framePacingJitterMs: {
        if (root.frametimeHistory.length === 0) return -1
        const average = root.averageFrametime
        let squaredDelta = 0
        for (const value of root.frametimeHistory)
            squaredDelta += Math.pow(value - average, 2)
        return Math.sqrt(squaredDelta / root.frametimeHistory.length)
    }
    readonly property real framePacingPercent: root.averageFrametime > 0
        ? root.framePacingJitterMs / root.averageFrametime * 100 : -1
    readonly property real fpsGraphScale: {
        let highest = 60
        for (const value of root.fpsHistory) highest = Math.max(highest, value)
        return Math.max(60, Math.ceil(highest / 30) * 30)
    }
    readonly property real frametimeGraphScale: {
        let highest = 16
        for (const value of root.frametimeHistory) highest = Math.max(highest, value)
        return Math.max(16, Math.ceil(highest / 4) * 4)
    }
    readonly property var fpsGraphValues: {
        const scale = root.fpsGraphScale
        return root.fpsHistory.map(value => Math.max(0, Math.min(1, value / scale)))
    }
    readonly property var frametimeGraphValues: {
        const scale = root.frametimeGraphScale
        return root.frametimeHistory.map(value => Math.max(0, Math.min(1, value / scale)))
    }

    readonly property string telemetryState: {
        if (!root.gameDetected) return "no-game"
        if (root.telemetryAvailable) return "live"
        return root.mangoHudInstalled ? "logging-not-configured" : "mangohud-missing"
    }
    readonly property string monitorCommand: Quickshell.shellPath("scripts/lib/accel-run")

    function _validMetric(value: real): bool {
        return value >= 0 && isFinite(value)
    }

    function _preferSystemMetric(mango: real, system: real): real {
        return _validMetric(system) && (!_validMetric(mango) || mango <= 0 && system > 0)
            ? system : mango
    }

    function acquire(holder: var): void {
        const before = root._consumers
        if (!holder) root._anonymousHolders++
        else if (!root._holders.includes(holder)) root._holders = root._holders.concat([holder])
        if (before !== 0 || root._consumers !== 1) return
        if (!rigInfoProcess.running) rigInfoProcess.running = true
        if (!root.mangoHudInstalled && !mangoHudProbe.running)
            mangoHudProbe.running = true
        if (CompositorService.isJay) CompositorService.setJayGeometryConsumer("performance", true)
        root._refreshTarget()
    }

    function release(holder: var): void {
        const before = root._consumers
        if (!holder) root._anonymousHolders = Math.max(0, root._anonymousHolders - 1)
        else root._holders = root._holders.filter(other => other !== holder)
        if (before === 0 || root._consumers !== 0) return
        if (CompositorService.isJay) CompositorService.setJayGeometryConsumer("performance", false)
        root._jayPidProbe = null
        jayXClients.running = false
        jayXWindow.running = false
        root._jayPidWindowId = ""
        root._jayPid = 0
        if (telemetryProcess.running) telemetryProcess.running = false
        telemetryRestartTimer.stop()
        root._resetTelemetry()
        root.gameDetected = false
        root.gameName = ""
        root.gameAppId = ""
        root.gamePid = 0
        root.gameResolution = ""
        root._gameTargetKey = ""
        root._allowDirectoryTitleMatch = false
        root._lastGameWindow = null
    }

    function _focusedWindow(): var {
        if (CompositorService.isJay) return CompositorService.jayActiveWindow
        if (CompositorService.isNiri) {
            const windows = NiriService.windows
            if (!Array.isArray(windows)) return null
            const focused = windows.find(window => window.is_focused) ?? null
            if (focused) return focused
            const active = NiriService.activeWindow
            const activeId = active?.id
            if (activeId !== undefined && activeId !== null) {
                const activeWindow = windows.find(window => window.id === activeId) ?? null
                if (activeWindow) return activeWindow
            }
            const previousId = NiriService.mruWindowIds?.[0]
            return !GlobalStates.overlayOpen || previousId === undefined || previousId === null
                ? null : windows.find(window => window.id === previousId) ?? null
        }

        return ToplevelManager.activeToplevel
    }

    function _preservedWindow(): var {
        const previous = root._lastGameWindow
        if (!previous) return null

        if (CompositorService.isJay) return CompositorService.jayWindows.find(window => window.id === previous.id && window.visible) ?? null

        if (CompositorService.isNiri && Array.isArray(NiriService.windows)) {
            const id = previous?.id
            return NiriService.windows.find(window => window.id === id) ?? null
        }
        return previous
    }

    function _isLikelyGame(window: var): bool {
        const appId = String(window?.app_id ?? window?.appId
            ?? window?.class ?? window?.initialClass ?? "").toLowerCase()
        const title = String(window?.title ?? window?.initialTitle ?? "").toLowerCase()
        const identity = `${appId} ${title}`
        return /(steam_app_|steam_proton|proton|wine|lutris|heroic|gamescope|godot|unity|unreal|minecraft|counter[- ]strike|dota\s?2|overwatch|warframe|dirt|rally)/.test(identity)
    }

    function _allowsDirectoryTitleMatch(window: var): bool {
        const appId = String(window?.app_id ?? window?.appId
            ?? window?.class ?? window?.initialClass ?? "").toLowerCase()
        return /(steam_app_|steam_proton|proton|wine|lutris|heroic|gamescope)/.test(appId)
    }

    function _windowAppId(window: var): string {
        return String(window?.app_id ?? window?.appId ?? window?.class
            ?? window?.initialClass ?? "").trim()
    }

    function _windowPid(window: var): int {
        if (CompositorService.isJay && window?.xwayland && !window.pid)
            return root._jayPidWindowId === window.id ? root._jayPid : 0
        return Number(window?.pid ?? 0)
    }

    function _windowTargetKey(window: var, appId: string, pid: int): string {
        const niriId = window?.id
        if (niriId !== undefined && niriId !== null)
            return `${CompositorService.isJay ? "jay" : "niri"}:${niriId}`

        const hyprlandAddress = String(window?.address ?? "").trim()
        if (hyprlandAddress.length > 0)
            return `hyprland:${hyprlandAddress}`

        const title = String(window?.title ?? window?.initialTitle ?? "")
        return `${pid}:${appId}:${title}`
    }

    function _windowResolution(window: var): string {
        const size = window?.layout?.window_size ?? window?.size
        if (Array.isArray(size) && size.length >= 2) {
            const width = Number(size[0])
            const height = Number(size[1])
            if (width > 0 && height > 0)
                return `${Math.round(width)}x${Math.round(height)}`
        }

        const width = Number(window?.width ?? 0)
        const height = Number(window?.height ?? 0)
        return width > 0 && height > 0
            ? `${Math.round(width)}x${Math.round(height)}` : ""
    }

    function _displayName(window: var, appId: string): string {
        const title = String(window?.title ?? "").trim()
        if (title.length > 0 && !/^steam_app_\d+$/i.test(title)) return title
        const desktopEntry = AppSearch.lookupDesktopEntry(appId)
        return String(desktopEntry?.name ?? appId ?? "").trim()
    }

    function _refreshTarget(): void {
        if (root._consumers === 0) return

        const focusedWindow = root._focusedWindow()
        const window = GlobalStates.overlayOpen && !focusedWindow
            ? (root._preservedWindow() ?? (CompositorService.isJay ? CompositorService.activeWindowOnOutput(GlobalStates.focusedScreen?.name ?? "") : null)) : focusedWindow
        if (CompositorService.isJay) root._resolveJayPid(window)
        const appId = root._windowAppId(window)
        const pid = root._windowPid(window)
        const hasCandidate = !!window && pid > 0

        if (!hasCandidate) {
            root._lastGameWindow = null
            root.gameDetected = false
            root.gameName = ""
            root.gameAppId = ""
            root.gamePid = 0
            root.gameResolution = ""
            root._gameTargetKey = ""
            root._allowDirectoryTitleMatch = false
            root._resetTelemetry()
            if (telemetryProcess.running) telemetryProcess.running = false
            telemetryRestartTimer.stop()
            if (CompositorService.isJay && window) {
                root._lastGameWindow = window
                root.gameDetected = root._isLikelyGame(window)
                root.gameName = root._displayName(window, appId)
                root.gameAppId = appId
                root.gameResolution = root._windowResolution(window)
            }
            return
        }

        const targetKey = root._windowTargetKey(window, appId, pid)
        const gameName = root._displayName(window, appId)
        const allowTitleMatch = root._allowsDirectoryTitleMatch(window)
        const discoveryChanged = appId !== root.gameAppId
            || allowTitleMatch && gameName !== root.gameName
            || allowTitleMatch !== root._allowDirectoryTitleMatch
        const monitorTargetChanged = targetKey !== root._gameTargetKey
            || (discoveryChanged && !root.telemetryAvailable)
        root._gameTargetKey = targetKey
        root._allowDirectoryTitleMatch = allowTitleMatch
        root.gameAppId = appId
        root.gameName = gameName
        root.gameResolution = root._windowResolution(window)
        root._lastGameWindow = window

        if (monitorTargetChanged) {
            root.gamePid = pid
            root._resetTelemetry()
            root.gameDetected = root._isLikelyGame(window)
            root._restartTelemetryMonitor()
        } else if (root._isLikelyGame(window)) {
            root.gameDetected = true
        }

        if (!telemetryProcess.running && !telemetryRestartTimer.running)
            telemetryProcess.running = true
    }

    function _resolveJayPid(window: var): void {
        if (!window || !window.xwayland || window.pid || !Quickshell.env("DISPLAY")) return
        if (root._jayPidWindowId === window.id || root._jayPidProbe) return
        root._jayPidWindowId = window.id
        root._jayPid = 0
        if (!window.xClass || !window.title) return
        root._jayPidProbe = { window: window, ids: [], matches: [] }
        jayXClients.running = true
    }

    function _nextJayXWindow(): void {
        const job = root._jayPidProbe
        if (!job || root._consumers === 0) return
        if (job.ids.length > 0) {
            const id = job.ids.shift()
            jayXWindow.command = ["xprop", "-notype", "-id", id, "_NET_WM_PID", "WM_CLASS", "_NET_WM_NAME", "WM_NAME"]
            jayXWindow.running = true
            return
        }
        root._jayPidProbe = null
        const pids = [...new Set(job.matches)]
        if (pids.length === 1 && root._jayPidWindowId === job.window.id) root._jayPid = pids[0]
        root._refreshTarget()
    }

    function _jayXWindowPid(info: string, window: var): int {
        const classes = info.match(/^WM_CLASS\s*=\s*("(?:[^"\\]|\\.)*"),\s*("(?:[^"\\]|\\.)*")\s*$/m)
        const title = info.match(/^_NET_WM_NAME\s*=\s*("(?:[^"\\]|\\.)*")\s*$/m) ?? info.match(/^WM_NAME\s*=\s*("(?:[^"\\]|\\.)*")\s*$/m)
        const pid = Number(info.match(/^_NET_WM_PID\s*=\s*(\d+)\s*$/m)?.[1] ?? 0)
        if (!classes || !title || !Number.isInteger(pid) || pid <= 0 || pid > 2147483647) return 0
        try {
            return JSON.parse(classes[2]) === window.xClass && (!window.xInstance || JSON.parse(classes[1]) === window.xInstance)
                && JSON.parse(title[1]) === window.title ? pid : 0
        } catch (e) { return 0 }
    }

    Process {
        id: jayXClients
        command: ["xprop", "-notype", "-root", "_NET_CLIENT_LIST"]
        environment: ({ LC_ALL: "C" })
        stdout: StdioCollector { id: jayXClientOutput }
        onExited: code => {
            if (!root._jayPidProbe) return
            root._jayPidProbe.ids = code === 0 ? [...new Set(jayXClientOutput.text.match(/0x[0-9a-f]+/gi) ?? [])] : []
            root._nextJayXWindow()
        }
    }

    Process {
        id: jayXWindow
        environment: ({ LC_ALL: "C" })
        stdout: StdioCollector { id: jayXWindowOutput }
        onExited: code => {
            const job = root._jayPidProbe
            if (!job) return
            if (code === 0) {
                const pid = root._jayXWindowPid(jayXWindowOutput.text, job.window)
                if (pid > 0) job.matches.push(pid)
            }
            root._nextJayXWindow()
        }
    }

    function _restartTelemetryMonitor(): void {
        telemetryRestartTimer.stop()
        if (telemetryProcess.running) {
            telemetryRestartTimer.restart()
            telemetryProcess.running = false
        } else if (root._consumers > 0 && root.gamePid > 0) {
            telemetryProcess.running = true
        }
    }

    function _resetTelemetry(): void {
        root.telemetryAvailable = false
        root._mangoFps = -1
        root._mangoFrametime = -1
        root._mangoCpuLoad = -1
        root._mangoCpuPower = -1
        root._mangoCpuFrequencyMhz = -1
        root._mangoGpuLoad = -1
        root._mangoCpuTemp = -1
        root._mangoGpuTemp = -1
        root._mangoGpuCoreClockMhz = -1
        root._mangoGpuMemoryClockMhz = -1
        root._mangoVramUsedGb = -1
        root._mangoGpuPower = -1
        root._mangoGpuVoltage = -1
        root._mangoRamUsedGb = -1
        root._mangoSwapUsedGb = -1
        root._mangoProcessMemoryGb = -1
        root._mangoGraphicsApi = ""
        root._mangoWineProton = ""
        root._mangoFexStats = ""
        root._mangoHudVersion = ""
        root._mangoCpuName = ""
        root._mangoGpuName = ""
        root._mangoGpuDriver = ""
        root._lastSampleAgeMs = -1
        root._lastSampleId = ""
        root.fpsHistory = []
        root.frametimeHistory = []
    }

    function _markTelemetryUnavailable(): void {
        root.telemetryAvailable = false
        root._mangoFps = -1
        root._mangoFrametime = -1
        root._mangoCpuLoad = -1
        root._mangoCpuPower = -1
        root._mangoCpuFrequencyMhz = -1
        root._mangoGpuLoad = -1
        root._mangoCpuTemp = -1
        root._mangoGpuTemp = -1
        root._mangoGpuCoreClockMhz = -1
        root._mangoGpuMemoryClockMhz = -1
        root._mangoVramUsedGb = -1
        root._mangoGpuPower = -1
        root._mangoGpuVoltage = -1
        root._mangoRamUsedGb = -1
        root._mangoSwapUsedGb = -1
        root._mangoProcessMemoryGb = -1
        root._mangoGraphicsApi = ""
        root._mangoWineProton = ""
        root._mangoFexStats = ""
        root._mangoHudVersion = ""
        root._mangoCpuName = ""
        root._mangoGpuName = ""
        root._mangoGpuDriver = ""
        root._lastSampleAgeMs = -1
        root._lastSampleId = ""
    }

    function _payloadMetric(payload: var, key: string): real {
        const raw = payload?.[key]
        if (raw === null || raw === undefined || raw === "")
            return -1
        const value = Number(raw)
        return isFinite(value) ? value : -1
    }

    function _consumeRigInfo(output: string): void {
        const line = output.trim().split("\n").find(value => value.trim().length > 0) ?? ""
        if (line.length === 0) return

        const fields = line.split("\t").map(value => value.trim())
        root._rigCpuName = fields[0] ?? ""
        root._rigCpuCores = Number(fields[1] ?? 0)
        root._rigGpuName = fields[2] ?? ""
        root._rigGpuDriver = fields[3] ?? ""
        const vramMb = Number(fields[4] ?? -1)
        const ramKb = Number(fields[5] ?? -1)
        root._rigVramTotalGb = vramMb > 0 ? vramMb / 1024 : -1
        root._rigRamTotalGb = ramKb > 0 ? ramKb / (1024 * 1024) : -1
        root._rigKernelVersion = fields[6] ?? ""
        root._rigDistroName = fields[7] ?? ""
    }

    function _appendTelemetrySample(fps: real, frametime: real, sampleId: string): void {
        if (!root._validMetric(fps) || !root._validMetric(frametime)
            || sampleId.length > 0 && sampleId === root._lastSampleId)
            return
        let nextFps = [...root.fpsHistory, fps]
        let nextFrametime = [...root.frametimeHistory, frametime]
        while (nextFps.length > root.historyLength) nextFps.shift()
        while (nextFrametime.length > root.historyLength) nextFrametime.shift()
        root.fpsHistory = nextFps
        root.frametimeHistory = nextFrametime
        if (sampleId.length > 0) root._lastSampleId = sampleId
    }

    function _consumeTelemetry(output: string): void {
        if (root._consumers === 0 || root.gamePid <= 0) return
        const lines = output.trim().split("\n").filter(line => line.trim().length > 0)
        if (lines.length === 0) {
            root._markTelemetryUnavailable()
            return
        }

        let payload
        try {
            payload = JSON.parse(lines[lines.length - 1])
        } catch (error) {
            root._markTelemetryUnavailable()
            return
        }

        if (Number(payload?.pid ?? 0) !== root.gamePid
            || String(payload?.targetKey ?? "") !== root._gameTargetKey)
            return
        telemetryWatchdog.restart()
        const fps = root._payloadMetric(payload, "fps")
        const frametime = root._payloadMetric(payload, "frametime")
        const age = root._payloadMetric(payload, "logAgeMs")
        const live = payload?.available === true && root._validMetric(fps)
            && root._validMetric(frametime) && age >= 0 && age <= 3000

        root.telemetryAvailable = live
        if (!live) {
            root._markTelemetryUnavailable()
            return
        }

        root.gameDetected = true
        root._mangoFps = fps
        root._mangoFrametime = frametime
        root._lastSampleAgeMs = age
        root._mangoCpuLoad = root._payloadMetric(payload, "cpu_load")
        root._mangoCpuPower = root._payloadMetric(payload, "cpu_power")
        root._mangoCpuFrequencyMhz = root._payloadMetric(payload, "cpu_mhz")
        root._mangoGpuLoad = root._payloadMetric(payload, "gpu_load")
        root._mangoCpuTemp = root._payloadMetric(payload, "cpu_temp")
        root._mangoGpuTemp = root._payloadMetric(payload, "gpu_temp")
        root._mangoGpuCoreClockMhz = root._payloadMetric(payload, "gpu_core_clock")
        root._mangoGpuMemoryClockMhz = root._payloadMetric(payload, "gpu_mem_clock")
        root._mangoVramUsedGb = root._payloadMetric(payload, "gpu_vram_used")
        root._mangoGpuPower = root._payloadMetric(payload, "gpu_power")
        root._mangoGpuVoltage = root._payloadMetric(payload, "gpu_voltage")
        root._mangoRamUsedGb = root._payloadMetric(payload, "ram_used")
        root._mangoSwapUsedGb = root._payloadMetric(payload, "swap_used")
        root._mangoProcessMemoryGb = root._payloadMetric(payload, "process_rss")
        root._mangoGraphicsApi = String(payload?.graphicsApi ?? "").trim()
        root._mangoWineProton = String(payload?.wineProton ?? "").trim()
        root._mangoFexStats = String(payload?.fexStats ?? "").trim()
        root._mangoHudVersion = String(payload?.mangoHudVersion ?? "").trim()
        root._mangoCpuName = String(payload?.cpuName ?? "").trim()
        root._mangoGpuName = String(payload?.gpuName ?? "").trim()
        root._mangoGpuDriver = String(payload?.gpuDriver ?? "").trim()
        root._appendTelemetrySample(fps, frametime, String(payload?.sampleId ?? ""))
    }

    Connections {
        target: NiriService
        enabled: root._consumers > 0 && CompositorService.isNiri

        function onActiveWindowChanged(): void { root._refreshTarget() }
        function onWindowsChanged(): void { root._refreshTarget() }
    }

    Connections {
        target: ToplevelManager
        enabled: root._consumers > 0 && !CompositorService.isNiri && !CompositorService.isJay

        function onActiveToplevelChanged(): void { root._refreshTarget() }
    }
    Connections {
        target: CompositorService
        enabled: root._consumers > 0 && CompositorService.isJay
        function onJayActiveWindowChanged(): void { root._refreshTarget() }
        function onJayWindowsChanged(): void { root._refreshTarget() }
    }

    Connections {
        target: GlobalStates
        enabled: root._consumers > 0

        function onOverlayOpenChanged(): void { root._refreshTarget() }
    }

    Process {
        id: rigInfoProcess
        command: ["bash", "-c", `
            cpu_model=$(awk -F: '/^model name/{gsub(/^[[:space:]]+/, "", $2); print $2; exit}' /proc/cpuinfo)
            cpu_cores=$(getconf _NPROCESSORS_ONLN 2>/dev/null || printf '0')
            ram_kb=$(awk '/^MemTotal:/{print $2; exit}' /proc/meminfo)
            kernel=$(uname -r)
            distro=$(awk -F= '/^PRETTY_NAME=/{gsub(/^"|"$/, "", $2); print $2; exit}' /etc/os-release)
            gpu_name=""
            gpu_driver=""
            gpu_vram_mb=""
            if command -v nvidia-smi >/dev/null 2>&1; then
                gpu_row=$(nvidia-smi --query-gpu=name,driver_version,memory.total --format=csv,noheader,nounits 2>/dev/null | awk 'NR == 1 {print; exit}')
                IFS=',' read -r gpu_name gpu_driver gpu_vram_mb <<< "$gpu_row"
            fi
            printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' \
                "$cpu_model" "$cpu_cores" "$gpu_name" "$gpu_driver" "$gpu_vram_mb" \
                "$ram_kb" "$kernel" "$distro"
        `]
        running: false
        stdout: StdioCollector {
            id: rigInfoCollector
            onStreamFinished: root._consumeRigInfo(rigInfoCollector.text)
        }
    }

    Process {
        id: mangoHudProbe
        command: ["bash", "-c", "command -v mangohud >/dev/null 2>&1"]
        running: false
        onExited: (exitCode, exitStatus) => root.mangoHudInstalled = exitCode === 0
    }

    Process {
        id: telemetryProcess
        command: {
            const result = [
                root.monitorCommand, "game-performance-monitor",
                "--pid", String(root.gamePid),
                "--target-key", root._gameTargetKey,
                "--target-app-id", root.gameAppId,
                "--target-name", root.gameName,
                "--watch",
                "--interval-ms", "500"
            ]
            for (const directory of root.mangoHudLogDirectories) result.push("--log-dir", directory)
            result.push("--allow-directory-fallback")
            if (root._allowDirectoryTitleMatch)
                result.push("--allow-title-match")
            return result
        }
        running: false
        stdout: SplitParser {
            onRead: line => root._consumeTelemetry(line)
        }
        onRunningChanged: {
            if (telemetryProcess.running)
                telemetryWatchdog.restart()
            else
                telemetryWatchdog.stop()
        }
        onExited: {
            if (root._consumers > 0 && root.gamePid > 0) {
                root._markTelemetryUnavailable()
                telemetryRestartTimer.restart()
            }
        }
    }

    Timer {
        id: telemetryWatchdog
        interval: 3500
        onTriggered: {
            root._markTelemetryUnavailable()
            root._restartTelemetryMonitor()
        }
    }

    Timer {
        id: telemetryRestartTimer
        interval: 500
        onTriggered: {
            if (root._consumers > 0 && root.gamePid > 0 && !telemetryProcess.running)
                telemetryProcess.running = true
        }
    }
}
