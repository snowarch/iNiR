pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import QtCore
import Quickshell
import Quickshell.Io
import Quickshell.Services.Pipewire
import qs.modules.common
import qs.modules.common.functions
import qs.services

// Single cava process shared across all visualizers (waveform/spectrum widgets,
// media player cards, lock screen, background visualizer, etc).
//
// Before this service, every CavaProcess instance spawned its own subprocess
// even though they all read the same PipeWire stream with identical config —
// 2+ cava processes idle-running at ~1.4% CPU each. See #160.
//
// Consumers subscribe()/unsubscribe() to drive lifecycle. While `_subscribers > 0`
// one process runs; bars are broadcast via the `points` property.
//
// Framerate, sensitivity, sample count and channel layout are global, so a
// single process satisfies every consumer with identical output.
Singleton {
    id: root

    property int _legacySubscribers: 0
    property var _sampleRequests: []
    // Ids start somewhere new per instance: across a reload the old consumer's release carried id 1 and dropped
    // the new consumer's id 1, and the visualiser froze.
    property int _nextSampleRequestId: 1 + Math.floor(Math.random() * 1000000000)
    property bool _suppressConfigRestart: false
    property int _generationBars: 0
    property int _processBars: 0
    property bool _pendingConfigGeneration: false
    property bool _nativeConfigAvailable: true
    readonly property int _subscribers: _legacySubscribers + _sampleRequests.length
    readonly property bool active: _subscribers > 0

    property list<real> points: []
    property real framePeak: 0
    property real frameAverage: 0
    property real normalizationCeiling: 100
    property bool audioSignalActive: false
    // Real PipeWire streams frequently peak in the 20-100 range even though
    // cava's ASCII output can represent 0-1000. Keep silence restrained without
    // flattening ordinary playback to a one-pixel line.
    readonly property real normalizationFloor: 20

    readonly property string configPath: FileUtils.trimFileProtocol(StandardPaths.writableLocation(StandardPaths.RuntimeLocation))
        + "/inir-cava-" + Quickshell.processId + "-" + Date.now() + ".conf"
    Component.onDestruction: Quickshell.execDetached(["rm", "-f", "--", root.configPath])
    readonly property string scriptPath: FileUtils.trimFileProtocol(Directories.scriptPath) + "/cava/generate_config.sh"

    // Mirror CavaProcess's previous config schema reading
    readonly property int cfgFramerate: Config.options?.appearance?.cava?.framerate ?? 60
    readonly property int cfgSensitivity: Config.options?.appearance?.cava?.sensitivity ?? 100
    readonly property int cfgBars: Config.options?.appearance?.cava?.bars ?? 0
    readonly property bool cfgStereo: Config.options?.appearance?.cava?.stereo ?? true
    readonly property var cfgBlockedApps: Config.options?.appearance?.cava?.blockedApps ?? []
    readonly property string cfgBlockedAppsJson: JSON.stringify(root.cfgBlockedApps)
    readonly property int requestedBars: {
        let requested = 0
        for (let i = 0; i < root._sampleRequests.length; ++i)
            requested = Math.max(requested, root._sampleRequests[i].bars ?? 0)
        return requested
    }
    readonly property int effectiveBars: {
        let count = root.cfgBars > 0
            ? Math.max(2, Math.round(root.cfgBars))
            : Math.min(320, Math.max(50, root.requestedBars))
        if (root.cfgStereo && count % 2 !== 0)
            count++
        return count
    }

    readonly property string playerDesktopEntry: {
        if (YtMusic.isPlaying)
            return "mpv ytmusic youtube-music"
        const player = MprisController.activePlayer
        return player?.desktopEntry || player?.identity || "__inir_music_player__"
    }

    // Observe playback routing, not the visualizer's own capture stream.
    // State changes also cover pause/resume from players without MPRIS.
    readonly property string _sourceTopology: {
        if (!root.active) return ""
        const nativeState = SystemInfo.runtimeHas(["pipewire-node-state"])
        const streams = Audio.outputAppNodes.map(node => [node.id, nativeState ? node.state : 0].join(":")).sort()
        const routes = Pipewire.links.values.filter(link =>
            link.source?.isStream && link.source?.isSink &&
            link.target?.isSink && !link.target?.isStream
        ).map(link => [link.source.id, link.target.id].join(":")).sort()
        return JSON.stringify([Audio.rawSink?.id ?? -1, streams, routes])
    }
    property bool _sourceUnavailable: false
    property string _processConfig: ""
    on_SourceTopologyChanged: {
        if (!root.active) return
        if (root.cfgBlockedApps.length > 0) root._invalidateSource()
        sourceRefresh.restart()
    }

    function _invalidateSource(): void {
        root._sourceUnavailable = true
        root._pendingRestart = false
        if (configGen.running) root._pendingConfigGeneration = true
        cavaProc.running = false
        root._clearFrame()
    }

    function _afterSubscriptionChange(wasActive: bool): void {
        if (!wasActive && root.active) {
            stopDebounce.stop()
            frameClear.stop()
            if (!cavaProc.running)
                root._generateConfig()
        } else if (wasActive && !root.active) {
            stopDebounce.restart()
        }
    }

    function subscribe(requestedBars): int {
        const wasActive = root.active
        if (requestedBars === undefined) {
            root._legacySubscribers++
            root._afterSubscriptionChange(wasActive)
            return 0
        }

        const requestId = root._nextSampleRequestId++
        const previousBars = root.effectiveBars
        const next = root._sampleRequests.slice()
        next.push({
            id: requestId,
            bars: Math.max(0, Math.round(Number(requestedBars) || 0))
        })
        root._suppressConfigRestart = true
        root._sampleRequests = next
        root._suppressConfigRestart = false
        root._afterSubscriptionChange(wasActive)
        if (wasActive && root.active && root.effectiveBars !== previousBars)
            configRestart.restart()
        return requestId
    }

    function updateSubscription(requestId: int, requestedBars): void {
        if (requestId <= 0)
            return
        const previousBars = root.effectiveBars
        const bars = Math.max(0, Math.round(Number(requestedBars) || 0))
        const next = root._sampleRequests.map(request =>
            request.id === requestId ? { id: request.id, bars: bars } : request)
        root._suppressConfigRestart = true
        root._sampleRequests = next
        root._suppressConfigRestart = false
        if (root.active && root.effectiveBars !== previousBars)
            configRestart.restart()
    }

    function unsubscribe(requestId): void {
        const wasActive = root.active
        const previousBars = root.effectiveBars
        if (requestId === undefined || requestId === 0) {
            root._legacySubscribers = Math.max(0, root._legacySubscribers - 1)
        } else {
            root._suppressConfigRestart = true
            root._sampleRequests = root._sampleRequests.filter(request => request.id !== requestId)
            root._suppressConfigRestart = false
        }
        root._afterSubscriptionChange(wasActive)
        if (wasActive && root.active && root.effectiveBars !== previousBars)
            configRestart.restart()
    }

    // Live config changes — restart cava with new parameters
    onCfgFramerateChanged: if (active) configRestart.restart()
    onCfgSensitivityChanged: if (active) configRestart.restart()
    onCfgStereoChanged: if (active) configRestart.restart()
    onCfgBlockedAppsJsonChanged: if (active) {
        root._invalidateSource()
        configRestart.restart()
    }
    onEffectiveBarsChanged: if (active && !root._suppressConfigRestart) configRestart.restart()
    onPlayerDesktopEntryChanged: if (active) sourceRefresh.restart()

    function _publishFrame(parsed): void {
        // Wave renderers stretch short input across their full width. The raw
        // stream contract is one value per configured bar, so reject anything
        // that is not a complete frame for the running process configuration.
        if (root._sourceUnavailable || parsed.length !== root._processBars)
            return

        let peak = 0
        let sum = 0
        for (let i = 0; i < parsed.length; ++i) {
            const value = Number(parsed[i]) || 0
            peak = Math.max(peak, value)
            sum += value
        }

        const target = Math.max(root.normalizationFloor, peak * 1.15)
        const nextCeiling = target >= root.normalizationCeiling
            ? target
            : Math.max(root.normalizationFloor, root.normalizationCeiling * 0.995)
        const ceilingRises = nextCeiling > root.normalizationCeiling

        // Canvas.Threaded may paint as soon as either binding changes. Raise
        // the ceiling before stronger points, and lower it only after weaker
        // points, so no paint can pair a loud frame with a stale low ceiling.
        if (ceilingRises)
            root.normalizationCeiling = nextCeiling
        root.framePeak = peak
        root.frameAverage = sum / parsed.length
        root.points = parsed
        if (!ceilingRises)
            root.normalizationCeiling = nextCeiling

        if (peak >= 2 || root.frameAverage >= 0.35) {
            signalRelease.stop()
            root.audioSignalActive = true
        } else if (root.audioSignalActive && !signalRelease.running) {
            signalRelease.restart()
        }
    }

    property bool _pendingRestart: false

    function _generateConfig(): void {
        if (!root.active)
            return
        if (configGen.running) {
            root._pendingConfigGeneration = true
            return
        }
        root._generationBars = root.effectiveBars
        configGen.running = true
    }

    function _clearFrame(): void {
        signalRelease.stop()
        frameClear.stop()
        root.points = []
        root.framePeak = 0
        root.frameAverage = 0
        root.normalizationCeiling = root.normalizationFloor
        root.audioSignalActive = false
    }

    Connections {
        target: MprisController
        function onTrackChanged(): void {
            if (root.active)
                sourceRefresh.restart()
        }
    }

    Connections {
        target: YtMusic
        function onCurrentVideoIdChanged(): void {
            if (root.active)
                sourceRefresh.restart()
        }
    }

    Timer {
        id: sourceRefresh
        interval: 800
        repeat: false
        onTriggered: if (root.active) configRestart.restart()
    }

    Timer {
        id: signalRelease
        interval: 1800
        repeat: false
        onTriggered: root.audioSignalActive = false
    }

    Timer {
        id: frameClear
        interval: 2600
        repeat: false
        onTriggered: {
            if (!root.active && !cavaProc.running) {
                root.points = []
                root.framePeak = 0
                root.frameAverage = 0
                root.normalizationCeiling = root.normalizationFloor
            }
        }
    }

    Timer {
        id: configRestart
        interval: 300
        onTriggered: root._generateConfig()
    }

    // Defer process teardown so brief unsubscribe/subscribe cycles
    // (e.g. panel close + immediate reopen) don't churn the subprocess.
    Timer {
        id: stopDebounce
        interval: 800
        repeat: false
        onTriggered: {
            if (!root.active) {
                root._pendingRestart = false
                root._pendingConfigGeneration = false
                configGen.running = false
                cavaProc.running = false
                signalRelease.restart()
                frameClear.restart()
            }
        }
    }

    Process {
        id: configGen
        running: false
        command: (root._nativeConfigAvailable
            ? [Quickshell.shellPath("scripts/lib/accel-run"), "cava-config"]
            : ["bash", root.scriptPath]).concat([root.configPath,
            String(root.cfgFramerate), String(root.cfgSensitivity),
            String(root._generationBars), String(root.cfgStereo),
            root.playerDesktopEntry, root.cfgBlockedAppsJson])
        stdout: StdioCollector { id: configOutput }
        onExited: (code, status) => {
            if (root._pendingConfigGeneration && root.active) {
                root._pendingConfigGeneration = false
                root._generateConfig()
            } else if (root.active && root._nativeConfigAvailable && (code === 127
                || (code === 0 && configOutput.text.startsWith("inir-accel ") && configOutput.text.includes("Usage:")))) {
                // Published older accel prints help for an unknown command.
                // A real source refusal must never fall back to a wider capture.
                root._nativeConfigAvailable = false
                root._generateConfig()
            } else if (code === 0 && root.active) {
                const prefix = root._nativeConfigAvailable ? "CAVA_CONFIG\n" : ""
                if (!configOutput.text.startsWith(prefix + "[general]\n")) {
                    root._invalidateSource()
                    return
                }
                const nextConfig = configOutput.text.slice(prefix.length)
                if (cavaProc.running) {
                    if (root._processConfig !== nextConfig) {
                        root._pendingRestart = true
                        cavaProc.running = false
                    }
                    return
                }
                root._sourceUnavailable = false
                root._processConfig = nextConfig
                root._processBars = root._generationBars
                cavaProc.running = true
            } else if (root.active) {
                // A missing or filtered source must never retain the old capture.
                root._invalidateSource()
            }
        }
    }

    Process {
        id: cavaProc
        running: false
        command: ShellExec.parentBoundArgs(["cava", "-p", root.configPath])
        // A source that goes away (the one stream captured beside a filtered app, an unplugged sink) ends cava
        // instead of PipeWire relinking it to the microphone; the exit re-resolves the source.
        environment: ({ PIPEWIRE_PROPS: "{ node.dont-reconnect = true }" })
        onRunningChanged: {
            if (!running) {
                if (root._pendingRestart && root.active) {
                    root._pendingRestart = false
                    root._generateConfig()
                } else if (root.active && !root._sourceUnavailable) {
                    signalRelease.restart()
                    sourceRefresh.restart()
                } else if (!root.active) {
                    signalRelease.restart()
                    frameClear.restart()
                }
            }
        }
        stdout: SplitParser {
            onRead: data => {
                const fields = data.split(";")
                const parsed = []
                for (let i = 0; i < fields.length; ++i) {
                    const value = parseFloat(fields[i])
                    if (!isNaN(value))
                        parsed.push(value)
                }
                root._publishFrame(parsed)
            }
        }
    }
}
