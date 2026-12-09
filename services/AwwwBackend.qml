pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io

import qs.modules.common
import qs.modules.common.functions
import qs.services

Singleton {
    id: root

    readonly property string provider: "awww"
    readonly property bool enabled: (Config.options?.background?.backend?.provider ?? "awww") === provider
    readonly property int transitionFps: Config.options?.background?.backend?.awww?.transitionFps ?? 60
    readonly property int simpleStep: Config.options?.background?.backend?.awww?.simpleStep ?? 5
    readonly property int spatialStep: Config.options?.background?.backend?.awww?.spatialStep ?? 30
    readonly property int transitionDurationMs: Config.options?.background?.transition?.duration ?? 800
    readonly property var transitionBezier: Config.options?.background?.transition?.bezier ?? [0.54, 0.0, 0.34, 0.99]
    readonly property bool transitionsEnabled: Config.options?.background?.transition?.enable ?? true
    readonly property string transitionType: Config.options?.background?.transition?.type ?? "crossfade"
    readonly property string transitionDirection: Config.options?.background?.transition?.direction ?? "right"
    readonly property bool internalShaderTransitionActive: transitionsEnabled
        && root.isInternalShaderTransitionType(transitionType)
    readonly property string fillMode: Config.options?.background?.fillMode ?? "fill"
    readonly property bool animationEnabled: Config.options?.background?.enableAnimation ?? true
    readonly property string panelFamily: Config.options?.panelFamily ?? "ii"
    // The active family's own wallpaper and backdrop, when it keeps them apart from the main ones (plugin.json `wallpaper`).
    readonly property var _ownBackground: {
        const key = Plugins.settingKey(panelFamily, "wallpaper")
        return key.length > 0 ? (Config.getNestedValue(key, null) ?? ({})) : null
    }
    readonly property string familyWallpaperPath: _ownBackground && !(_ownBackground.useMainWallpaper ?? true)
        ? (String(_ownBackground.wallpaperPath ?? "") || globalWallpaperPath) : ""
    readonly property bool hideMainWallpaper: {
        const backdrop = (_ownBackground ?? Config.options?.background)?.backdrop
        return (backdrop?.enable ?? false) && (backdrop?.hideWallpaper ?? false)
    }
    readonly property bool multiMonitorEnabled: WallpaperListener.multiMonitorEnabled
    readonly property var effectivePerMonitor: WallpaperListener.effectivePerMonitor
    readonly property string globalWallpaperPath: Config.options?.background?.wallpaperPath ?? ""

    // The desktop's own process paints; Settings and the other windows only read what is available.
    property bool started: false
    function start(): void {
        root.started = true
        root._sync()
    }

    property bool clientAvailable: false
    property bool daemonAvailable: false
    property string lastError: ""
    // Internal shaders are only a transient QML overlay. While a configured
    // target is being painted underneath, keep that overlay alive so it never
    // reveals the previous awww image at the end of the effect.
    property bool shaderHandoffPending: false

    readonly property bool available: clientAvailable && daemonAvailable
    readonly property bool active: enabled && available

    function supportsMainWallpaper(path: string): bool {
        const cleanPath = FileUtils.trimFileProtocol(String(path ?? ""))
        return active && cleanPath.length > 0
            && !WallpaperListener.isVideoPath(cleanPath) && !WallpaperListener.isGifPath(cleanPath)
    }

    // ─── Reconciler ───
    // `wanted` is what each output should show and `painted` what awww confirmed it shows; one worker closes the gap
    // and runs again while there is any. A picture awww does not take is in `failed` and the shell draws it until a
    // retry works.
    property var painted: ({})
    property var failed: ({})
    property int _attempts: 0
    property bool _verify: false
    property bool _stopped: false
    // What awww last showed on each output. The same picture painted again (a screen back from a game's mode, a daemon
    // started again) is put back at once: only a new one arrives with the transition.
    property var _shown: ({})

    // A picker shows a picture without writing Config: it stands over the configured one on its outputs. Adopted, it
    // stays until the configuration says the same.
    property var _override: null
    readonly property bool previewActive: root._override !== null && !root._override.adopted

    readonly property var _configured: {
        const result = {}
        if (!root.active || root.hideMainWallpaper)
            return result
        for (const screen of Quickshell.screens) {
            const name = WallpaperListener.getMonitorName(screen)
            if (!name)
                continue
            const ownPath = root.multiMonitorEnabled
                ? String(root.effectivePerMonitor[name]?.path ?? "") : root.familyWallpaperPath
            const path = FileUtils.trimFileProtocol(ownPath || root.globalWallpaperPath)
            if (root.supportsMainWallpaper(path))
                result[name] = path
        }
        return result
    }
    readonly property var wanted: {
        const result = {}
        const add = (name, path) => {
            const file = Wallpapers.stillPathFor(path)
            if (file.length > 0)
                result[name] = { file: file, key: [file, root.resizeModeForFillMode(root.fillMode), Wallpapers.stillRevision(path)].join("\n") }
        }
        for (const name in root._configured)
            add(name, root._configured[name])
        if (root._override && root.active) {
            for (const screen of Quickshell.screens) {
                const name = WallpaperListener.getMonitorName(screen)
                if (name && (!root._override.monitor || root._override.monitor === name))
                    add(name, root._override.path)
            }
        }
        return result
    }
    onWantedChanged: {
        if (root.internalShaderTransitionActive && root._pending().length > 0)
            root.shaderHandoffPending = true
        if (root.previewActive)
            Qt.callLater(root._sync)
        else
            root.scheduleSync()
    }

    function _pending(): var {
        return Object.keys(root.wanted).filter(name => root.painted[name] !== root.wanted[name].key)
    }

    function previewImage(path: string, monitorName = ""): void {
        const cleanPath = FileUtils.trimFileProtocol(String(path ?? ""))
        // A video is previewed by the shell: what is under it goes back to the configured picture.
        root._override = root.supportsMainWallpaper(cleanPath)
            ? { path: cleanPath, monitor: String(monitorName ?? ""), adopted: false } : null
    }

    function adoptPreview(path: string, monitorName = ""): bool {
        const cleanPath = FileUtils.trimFileProtocol(String(path ?? ""))
        const monitor = String(monitorName ?? "")
        if (!root.previewActive || root._override.path !== cleanPath || root._override.monitor !== monitor)
            return false
        root._override = { path: cleanPath, monitor: monitor, adopted: true }
        adoption.restart()
        return true
    }

    function _settleAdoption(): void {
        const held = root._override
        if (!held?.adopted)
            return
        const names = held.monitor ? [held.monitor] : Object.keys(root._configured)
        if (names.every(name => root._configured[name] === held.path))
            root._override = null
    }
    on_ConfiguredChanged: Qt.callLater(root._settleAdoption)

    Timer {
        id: adoption
        interval: 3000
        onTriggered: if (root._override?.adopted) root._override = null
    }

    function clearPreview(): void {
        if (root.previewActive)
            root._override = null
    }

    function cancelPreview(): void {
        root._override = null
    }

    // awww is the visible picture only for fill. Fit and center are drawn by the shell with its own black bars: handed
    // to awww, what showed was whatever sat under the transparent desktop (#284: fit looked like fill on two screens).
    function supportsFillMode(fillModeValue: string): bool {
        return fillModeValue === "fill"
    }

    function resizeModeForFillMode(fillModeValue: string): string {
        switch (fillModeValue) {
        case "fit":
            return "fit"
        case "center":
            return "no"
        case "tile":
            return "crop"
        default:
            return "crop"
        }
    }

    function supportsVisibleMainWallpaper(path: string, fillModeValue: string, dynamicParallax: bool, allowAnimatedEffects: bool, output = ""): bool {
        return supportsMainWallpaper(path) && supportsFillMode(fillModeValue) && !dynamicParallax
            && root.failed[output] === undefined
    }

    function scheduleSync(): void {
        syncDebounce.restart()
    }

    function forceSync(): void {
        root._verify = true
        syncDebounce.restart()
    }

    function isAwwwNativeTransitionType(type): bool {
        return ["none", "simple", "fade", "left", "right", "top", "bottom", "wipe", "wave", "grow", "center", "any", "outer", "random"].includes(String(type ?? ""))
    }

    function isInternalShaderTransitionType(type): bool {
        return [
            "circlePit", "circleSelect", "magic", "Doom", "Peel", "transition",
            "pixelate", "stripes", "crt", "dissolve", "glitch", "ripple",
            "shatter", "inirMelt", "inirVeil", "inirFracture", "inirInk",
            "inirPrism", "photoCutout", "cropRelay", "softWarp", "shaderRandom"
        ].includes(String(type ?? ""))
    }

    function normalizedAwwwTransitionType(type, directionValue = transitionDirection): string {
        const rawType = String(type ?? "crossfade")
        if (isAwwwNativeTransitionType(rawType))
            return rawType
        switch (rawType) {
        case "crossfade":
        case "fadeThrough":
        case "blurFade":
            return "fade"
        case "zoom":
            return "center"
        case "wipe":
            return "wipe"
        case "slide":
        case "push":
            return ["left", "right", "top", "bottom"].includes(directionValue) ? directionValue : "right"
        default:
            return "simple"
        }
    }

    function _mappedTransitionType(): string {
        if (!transitionsEnabled)
            return "none"
        // Shader transitions are drawn by the shared in-shell crossfader as a
        // transient overlay. awww still receives the final wallpaper, but must
        // switch it instantly underneath instead of running a second effect.
        if (isInternalShaderTransitionType(transitionType))
            return "none"
        return normalizedAwwwTransitionType(transitionType, transitionDirection)
    }

    function _mappedTransitionStep(): int {
        if (!transitionsEnabled)
            return 255
        const mappedType = _mappedTransitionType()
        if (mappedType === "none")
            return 255
        return mappedType === "simple" || mappedType === "fade"
            ? Math.max(1, simpleStep)
            : Math.max(1, spatialStep)
    }

    function _mappedTransitionDuration(): real {
        return Math.max(0, transitionDurationMs) / 1000
    }

    function _mappedTransitionBezier(): string {
        const raw = transitionBezier
        if (!raw || raw.length !== 4)
            return ".54,0,.34,.99"

        const values = []
        for (let index = 0; index < 4; index++) {
            const value = Number(raw[index])
            if (!Number.isFinite(value))
                return ".54,0,.34,.99"
            values.push(String(value))
        }
        return values.join(",")
    }

    function _mappedTransitionAngle(): int {
        switch (transitionDirection) {
        case "left":
            return 180
        case "top":
            return 90
        case "bottom":
            return 270
        default:
            return 0
        }
    }

    function _imgArguments(instant: bool): var {
        const transitionName = instant ? "none" : _mappedTransitionType()
        const args = ["--resize", resizeModeForFillMode(fillMode), "--transition-type", transitionName,
            "--transition-fps", String(Math.max(1, transitionFps)),
            "--transition-step", String(instant ? 255 : _mappedTransitionStep())]
        if (transitionName !== "simple" && transitionName !== "none")
            args.push("--transition-duration", String(_mappedTransitionDuration()))
        if (transitionName === "fade")
            args.push("--transition-bezier", _mappedTransitionBezier())
        if (transitionName === "wipe" || transitionName === "wave")
            args.push("--transition-angle", String(_mappedTransitionAngle()))
        return args
    }

    // Arguments: paint LIMIT [OUTPUTS FILE]... -- [awww img arguments], or stop.
    // A daemon is this session's by its display and its runtime dir, which its socket lives in: two sessions can both
    // be wayland-1. One that does not answer is killed and started again: every later picture would wait
    // behind it for ever. It starts without its cache: restoring the last picture raced the one being painted.
    // Answers `pid N`, `ok OUTPUTS file` (the one a link leads to, as awww names it) or `fail OUTPUTS reason`, and what the
    // daemon shows.
    readonly property string _workerScript: `
        export LC_ALL=C
        alive() { timeout -k 1 2 awww query >/dev/null 2>&1; }
        daemons() {
            local pid
            for pid in $(pgrep -u "$(id -u)" '^\\.?awww-daemon'); do
                grep -qzE '^(-n|--namespace)' "/proc/$pid/cmdline" 2>/dev/null && continue
                grep -qzFx "WAYLAND_DISPLAY=$WAYLAND_DISPLAY" "/proc/$pid/environ" 2>/dev/null &&
                    grep -qzFx "XDG_RUNTIME_DIR=$XDG_RUNTIME_DIR" "/proc/$pid/environ" 2>/dev/null && echo "$pid"
            done
        }
        slay() { local pids; pids=$(daemons); [ -z "$pids" ] || kill -9 $pids 2>/dev/null; }
        start() {
            if [ -S "\${XDG_RUNTIME_DIR:-}/systemd/private" ] && command -v systemd-run >/dev/null 2>&1 &&
               timeout 3 systemd-run --user --quiet --collect --property=Description="iNiR wallpaper daemon" \\
                   --setenv="WAYLAND_DISPLAY=$WAYLAND_DISPLAY" --setenv="XDG_RUNTIME_DIR=$XDG_RUNTIME_DIR" \\
                   -- "$(command -v awww-daemon)" --no-cache >/dev/null 2>&1; then :
            else
                nohup awww-daemon --no-cache >/dev/null 2>&1 </dev/null &
            fi
            for _ in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15; do alive && return; sleep 0.2; done
        }
        mode=$1; shift
        if [ "$mode" = stop ]; then timeout -k 1 2 awww kill >/dev/null 2>&1; sleep 0.2; slay; exit 0; fi
        limit=$1; shift
        if ! alive; then slay; start; fi
        jobs=()
        while [ $# -gt 0 ] && [ "$1" != -- ]; do jobs+=("$1" "$2"); shift 2; done
        shift
        for ((i = 0; i < \${#jobs[@]}; i += 2)); do
            if said=$(timeout -k 1 "$limit" awww img --outputs "\${jobs[i]}" "$@" -- "\${jobs[i+1]}" 2>&1 >/dev/null </dev/null); then
                printf 'ok %s %s\\n' "\${jobs[i]}" "$(readlink -f -- "\${jobs[i+1]}")"
            else
                printf 'fail %s %s\\n' "\${jobs[i]}" "$(printf %s "$said" | tr '\\n' ' ')"
            fi
        done
        daemons | head -n 1 | sed 's/^/pid /'
        timeout -k 1 2 awww query 2>/dev/null
        exit 0`

    function _sync(): void {
        if (worker.running || !root.started)
            return
        if (root.enabled && !root.available) {
            if (!probeProc.running)
                probeProc.running = true
            return
        }
        const names = Object.keys(root.wanted)
        if (names.length === 0) {
            root.shaderHandoffPending = false
            root.failed = ({})
            retry.stop()
            if (!root._stopped && root.available && !stopLater.running) {
                // A video takes over: the picture under it stays until it has a frame. A hidden wallpaper leaves now.
                stopLater.interval = root.hideMainWallpaper || !root.enabled ? 0 : 4000
                stopLater.start()
            }
            return
        }
        stopLater.stop()
        const jobs = root._pending().filter(name => root.failed[name] !== root.wanted[name].key || !retry.running)
        if (jobs.length === 0 && !root._verify) {
            root.shaderHandoffPending = root.shaderHandoffPending && root._pending().some(name => root.failed[name] === undefined)
            return
        }
        root._verify = false
        root._stopped = false
        const files = {}
        jobs.forEach(name => {
            const file = root.wanted[name].file
            files[file] = (files[file] ?? []).concat([name])
        })
        const limit = 20 + Math.ceil(root.transitionDurationMs / 1000)
        worker.jobs = {}
        jobs.forEach(name => worker.jobs[name] = root.wanted[name])
        worker.command = ["bash", "-c", root._workerScript, "awww", "paint", String(limit)]
            .concat(...Object.keys(files).map(file => [files[file].join(","), file]))
            .concat(["--"], root._imgArguments(jobs.every(name =>
                (root._shown[name] ?? root.wanted[name].key) === root.wanted[name].key)))
        patience.interval = 15000 + Object.keys(files).length * (limit + 1) * 1000
        worker.running = true
    }

    function _finish(output: string): void {
        const jobs = worker.jobs
        const shown = {}
        const refused = {}
        const files = {}
        let pid = 0
        for (const line of output.split("\n")) {
            const answer = /^(pid|ok|fail) (\S+) ?(.*)$/.exec(line)
            const shows = /^(?:\S*: )?([^:\s]+): \d+x\d+, .*currently displaying: (?:image: )?(.*)$/.exec(line)
            if (answer && answer[1] === "pid")
                pid = Number(answer[2])
            else if (answer)
                answer[2].split(",").forEach(name => (answer[1] === "ok" ? files : refused)[name] = answer[3])
            else if (shows)
                shown[shows[1]] = shows[2]
        }
        const painted = {}
        const failed = {}
        for (const name in root.wanted) {
            const want = root.wanted[name]
            const job = jobs[name]
            if (job && refused[name] === undefined && (shown[name] === job.file || shown[name] === files[name]))
                painted[name] = job.key
            else if (job) {
                failed[name] = job.key
                root.lastError = refused[name] || (shown[name] === undefined ? "awww does not answer for " + name
                    : "awww shows " + shown[name] + " on " + name)
            } else if (root.failed[name] !== undefined)
                failed[name] = root.failed[name]
            else if (shown[name] === want.file && root.painted[name] === want.key)
                painted[name] = want.key
        }
        root.painted = painted
        root.failed = failed
        root._shown = Object.assign({}, root._shown, painted)
        if (pid > 0 && pid !== watch.pid) {
            watch.running = false
            watch.pid = pid
            watch.command = ["tail", "-s", "2", "--pid=" + pid, "-f", "/dev/null"]
            watch.running = true
        }
        if (Object.keys(failed).length > 0) {
            if (root._attempts === 0)
                console.warn("[AwwwBackend]", root.lastError)
            retry.interval = [1000, 3000, 10000, 30000, 60000, 300000][Math.min(root._attempts, 5)]
            root._attempts++
            retry.restart()
        } else {
            root._attempts = 0
            root.lastError = ""
            retry.stop()
        }
        root._settleAdoption()
        root._sync()
    }

    Process {
        id: worker
        property var jobs: ({})
        stdout: StdioCollector { id: workerOut }
        onExited: root._finish(workerOut.text ?? "")
    }

    Timer {
        id: patience
        running: worker.running
        onTriggered: worker.signal(9)
    }

    Timer {
        id: retry
        onTriggered: root._sync()
    }

    Timer {
        id: stopLater
        onTriggered: {
            if (worker.running || Object.keys(root.wanted).length > 0)
                return
            root._stopped = true
            root._shown = ({})
            root.painted = ({})
            worker.jobs = ({})
            worker.command = ["bash", "-c", root._workerScript, "awww", "stop"]
            worker.running = true
        }
    }

    Process {
        id: watch
        property int pid: 0
        onExited: {
            watch.pid = 0
            if (root._stopped)
                return
            root._shown = ({})
            root.painted = ({})
            root.scheduleSync()
        }
    }

    Process {
        id: probeProc
        command: ["bash", "-c", "for name in awww awww-daemon; do command -v \"$name\" || ls /usr/bin/\"$name\" /usr/local/bin/\"$name\"; done 2>/dev/null; exit 0"]
        stdout: StdioCollector { id: probeOut }
        onExited: {
            const found = String(probeOut.text ?? "").split("\n").map(line => line.split("/").pop())
            root.clientAvailable = found.includes("awww")
            root.daemonAvailable = found.includes("awww-daemon")
            if (!root.available)
                console.warn("[AwwwBackend] awww is not installed: the shell draws the wallpaper itself")
        }
    }

    Timer {
        id: syncDebounce
        interval: 180
        onTriggered: root._sync()
    }

    onEnabledChanged: root.scheduleSync()
    onAvailableChanged: root.scheduleSync()
    onPanelFamilyChanged: root.forceSync()
    onTransitionTypeChanged: if (!root.internalShaderTransitionActive) root.shaderHandoffPending = false

    Connections {
        target: Quickshell
        function onScreensChanged() {
            root.forceSync()
        }
    }

    Component.onCompleted: probeProc.running = true
}
