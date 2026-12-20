pragma Singleton
pragma ComponentBehavior: Bound

// Persistent native gpu-screen-recorder capture controller. No gsr-ui/gsr-ui-cli
// calls, no daemon and no idle polling: each tracked job owns one child process
// and its private -ipc socket, and answers arrive as acknowledged IPC replies.

import QtQuick
import Quickshell
import Quickshell.Io
import "gsr.js" as Gsr
import "directGsr.js" as DirectGsr

Singleton {
    id: root

    // ---------------------------------------------------------------- public API
    property var state: ({ record: false, replay: false, stream: false, idle: true, paused: false })
    property string statusText: {
        if (!root.available) return "Not installed";
        var s = root.state || ({});
        if (s.paused) return "Paused";
        var labels = [];
        if (s.replay) labels.push("Replay active");
        if (s.record) labels.push("Recording");
        if (s.stream) labels.push("Streaming");
        return labels.length > 0 ? labels.join(" + ") : "Off";
    }
    property bool busy: false
    property bool available: true
    property real runningBufferSeconds: 0
    property string lastError: ""
    property string lastOutputPath: ""
    // Optional parsed config_ui fallback; dispatch(..., null, ...) reads disk.
    property var config: null

    // outcome: "started" | "stopped" | "saved" | "sent" | "failed" | "uncertain" | "skipped"
    signal actionOutcome(string action, string outcome, var state)

    property var _captureJob: null
    property string _captureKind: ""
    property bool _captureStarted: false
    property bool _paused: false
    property bool _replayRecording: false
    property var _pending: null
    property bool _suppressEndOutcome: false
    property double _replayReadyAt: 0
    property var _lastConfig: null
    property int _socketSeq: 0
    property int _configReadStatus: -1

    readonly property string _defaultConfigPath: (Quickshell.env("XDG_CONFIG_HOME")
        || ((Quickshell.env("HOME") || "") + "/.config")) + "/gpu-screen-recorder/config_ui"

    // ---------------------------------------------------------------- helpers
    function actionLabel(name, cfg): var {
        return Gsr.actionLabel(name, cfg);
    }

    function isToggleAction(action): bool {
        var a = String(action ?? "");
        return a === "record" || a === "recordRegion" || a === "recordWindow"
            || a === "replay" || a === "stream";
    }

    function willToggleOff(action): bool {
        if (root._captureJob === null || !root._captureJob.isReady) return false;
        var a = String(action ?? "");
        if (root._captureKind === "record") return a === "record" || a === "recordRegion" || a === "recordWindow";
        if (root._captureKind === "replay") {
            if (a === "replay") return true;
            if (root._replayRecording) return a === "record" || a === "recordRegion" || a === "recordWindow";
        }
        if (root._captureKind === "stream") return a === "stream";
        return false;
    }

    // "" | "region" | "window" for callers deciding whether to open a picker.
    function pickerFor(logicalName, cfg): string {
        var action = String(logicalName ?? "");
        if (root.willToggleOff(action)) return "";
        if (action === "recordRegion" || action === "screenshotRegion") return "region";
        if (action === "recordWindow" || action === "screenshotWindow") return "window";
        if (action === "record") {
            var config = root._resolveConfig(cfg);
            var source = config && config.record && config.record.record_options
                ? String(config.record.record_options.record_area_option ?? "") : "";
            if (source === "region") return "region";
            if (source === "window") return "window";
        } else if (action === "screenshot") {
            var sconfig = root._resolveConfig(cfg);
            var ssource = sconfig && sconfig.screenshot
                ? String(sconfig.screenshot.record_area_option ?? "") : "";
            if (ssource === "region") return "region";
            if (ssource === "window") return "window";
        }
        return "";
    }

    function needsSelection(logicalName, cfg): bool {
        return root.pickerFor(logicalName, cfg) !== "";
    }

    function _readConfigFromDisk(): var {
        root._configReadStatus = -1;
        configReader.path = root._defaultConfigPath;
        configReader.reload();
        var raw = configReader.text();
        var status = root._configReadStatus;
        configReader.path = "";
        if (status !== 0) return ({});
        try {
            var parsed = JSON.parse(raw);
            return parsed && typeof parsed === "object" && !Array.isArray(parsed) ? parsed : ({});
        } catch (e) {
            return ({});
        }
    }

    function _resolveConfig(cfg): var {
        if (cfg && typeof cfg === "object" && !Array.isArray(cfg)) {
            root._lastConfig = cfg;
            return cfg;
        }
        if (cfg === undefined && root.config && typeof root.config === "object" && !Array.isArray(root.config))
            return root.config;
        var fresh = root._readConfigFromDisk();
        root._lastConfig = fresh;
        return fresh;
    }

    function _nextSocketPath(): string {
        root._socketSeq += 1;
        var dir = String(Quickshell.env("XDG_RUNTIME_DIR") || "");
        if (dir.length === 0) {
            var uid = String(Quickshell.env("UID") || "");
            if (uid.length > 0) dir = "/run/user/" + uid;
        }
        if (dir.length === 0) dir = String(Quickshell.env("HOME") || "/tmp") + "/.cache";
        dir = dir.replace(/\/+$/, "");
        return dir + "/inir-gsr-" + Date.now().toString(36) + "-" + String(root._socketSeq) + ".sock";
    }

    function _buildContext(ctx): var {
        var input = ctx && typeof ctx === "object" ? ctx : ({});
        var out = {};
        for (var key in input) out[key] = input[key];
        if (out.timestamp === undefined || out.timestamp === null) out.timestamp = Date.now();
        out.home = String(Quickshell.env("HOME") || "");
        out.ipcPath = root._nextSocketPath();
        var screens = Quickshell.screens;
        var fallbackName = screens && screens.length > 0 && screens[0] ? String(screens[0].name || "") : "";
        if ((out.monitor === undefined || out.monitor === null || String(out.monitor).length === 0) && fallbackName.length > 0)
            out.monitor = fallbackName;
        if ((out.screenshotMonitor === undefined || out.screenshotMonitor === null || String(out.screenshotMonitor).length === 0) && fallbackName.length > 0)
            out.screenshotMonitor = fallbackName;
        if (out.displayServer === undefined) {
            var session = String(Quickshell.env("XDG_SESSION_TYPE") || "");
            if (session.length > 0) out.displayServer = session;
            else if (String(Quickshell.env("WAYLAND_DISPLAY") || "").length > 0) out.displayServer = "wayland";
            else if (String(Quickshell.env("DISPLAY") || "").length > 0) out.displayServer = "x11";
        }
        return out;
    }

    function _kindForAction(action): string {
        if (action === "record" || action === "recordRegion" || action === "recordWindow") return "record";
        if (action === "replay") return "replay";
        if (action === "stream") return "stream";
        if (action === "screenshot" || action === "screenshotRegion" || action === "screenshotWindow") return "screenshot";
        return "";
    }

    function _jobFor(kind): var {
        if (kind === "record") return recordJob;
        if (kind === "replay") return replayJob;
        if (kind === "stream") return streamJob;
        if (kind === "screenshot") return screenshotJob;
        return null;
    }

    function _syncState(): void {
        var job = root._captureJob;
        var ready = job !== null && job.isReady;
        var record = ready && (root._captureKind === "record"
            || (root._captureKind === "replay" && root._replayRecording));
        var replay = ready && root._captureKind === "replay";
        var stream = ready && root._captureKind === "stream";
        root.state = {
            record: record,
            replay: replay,
            stream: stream,
            idle: !(record || replay || stream),
            paused: record && root._captureKind === "record" && root._paused
        };
    }

    function _clearCapture(): void {
        stopExitTimer.stop();
        root._captureJob = null;
        root._captureKind = "";
        root._captureStarted = false;
        root._paused = false;
        root._replayRecording = false;
        root._replayReadyAt = 0;
        root.runningBufferSeconds = 0;
    }

    function _updateReplayClock(): void {
        var job = root._captureJob;
        if (job === null || root._captureKind !== "replay" || !job.isReady) {
            root.runningBufferSeconds = 0;
            return;
        }
        var elapsed = (Date.now() - root._replayReadyAt) / 1000;
        var cap = Number(job.replaySeconds) || 0;
        if (cap > 0 && elapsed > cap) elapsed = cap;
        root.runningBufferSeconds = Math.max(0, elapsed);
    }

    // ---------------------------------------------------------------- dispatch
    function dispatch(logicalName, cfg, context): bool {
        var action = String(logicalName ?? "");
        if (action.length === 0) return false;

        if (action === "reloadConfig") {
            root.lastError = "";
            root.actionOutcome("reloadConfig", "skipped", root.state);
            return false;
        }

        root.lastError = "";
        root.lastOutputPath = "";

        if (root.busy) {
            root.lastError = "Another recorder action is in progress";
            root.actionOutcome(action, "skipped", root.state);
            return false;
        }
        if (!root.available) {
            root.lastError = "gpu-screen-recorder is not installed";
            root.actionOutcome(action, "failed", root.state);
            return false;
        }

        var config = root._resolveConfig(cfg);
        var ctx = context && typeof context === "object" ? context : ({});

        var kind = root._kindForAction(action);
        if (kind === "record" || kind === "replay" || kind === "stream")
            return root._dispatchCapture(action, kind, config, ctx);
        if (kind === "screenshot")
            return root._dispatchScreenshot(action, config, ctx);
        if (action === "pause")
            return root._dispatchPause(action);
        if (action === "replaySave" || action === "replaySave1Min" || action === "replaySave10Min")
            return root._dispatchReplaySave(action);

        root.lastError = "Unsupported recorder action '" + action + "'";
        root.actionOutcome(action, "skipped", root.state);
        return false;
    }

    function reloadConfig(): bool {
        return root.dispatch("reloadConfig", root._lastConfig, {});
    }

    function _dispatchCapture(action, kind, config, ctx): bool {
        if (root._captureJob !== null) {
            if (root._captureKind === kind) {
                if (kind === "replay" && root._replayRecording) {
                    // Stopping the replay process itself stops replay-session recording too.
                    return root._requestStop(action, kind);
                }
                return root._requestStop(action, kind);
            }
            if (kind === "record" && root._captureKind === "replay") {
                if (root._replayRecording) return root._requestStopReplayRecording(action);
                // Recording inside a replay session shares the replay source; a
                // region/window selection cannot be honored without replacing it.
                if (action !== "record" || (ctx && ctx.selection)) {
                    root.lastError = "Stop replay before recording a region or window";
                    root.actionOutcome(action, "skipped", root.state);
                    return false;
                }
                return root._startReplayRecording(action);
            }
            if (root._captureKind === "record" && kind === "replay") {
                root.lastError = "Stop recording before starting replay";
            } else if (root._captureKind === "stream" || kind === "stream") {
                root.lastError = "Streaming cannot run together with " + root._captureKind;
            } else {
                root.lastError = "Stop the active " + root._captureKind + " capture first";
            }
            root.actionOutcome(action, "skipped", root.state);
            return false;
        }

        var fullContext = root._buildContext(ctx);
        var plan = DirectGsr.capturePlan(action, config, fullContext);
        if (!plan || typeof plan !== "object" || plan.error || !Array.isArray(plan.argv) || plan.argv.length === 0 || plan.kind !== kind) {
            root.lastError = plan && plan.error ? String(plan.error) : "Unable to plan " + action;
            root.actionOutcome(action, "failed", root.state);
            return false;
        }

        var job = root._jobFor(kind);
        if (!job || job.running) {
            root.lastError = "GPU Screen Recorder is already running";
            root.actionOutcome(action, "failed", root.state);
            return false;
        }

        root._captureJob = job;
        root._captureKind = kind;
        root._captureStarted = false;
        root._paused = false;
        root._pending = { type: "start", action: action, kind: kind, job: job };
        root.busy = true;
        var started = job.start(plan, action, true, fullContext.ipcPath);
        if (!started) {
            root._pending = null;
            root.busy = false;
            root._clearCapture();
            root.lastError = "Could not start gpu-screen-recorder";
            root._syncState();
            root.actionOutcome(action, "failed", root.state);
            return false;
        }
        return true;
    }

    function _startReplayRecording(action): bool {
        var job = root._captureJob;
        if (job === null || root._captureKind !== "replay" || !job.isReady) {
            root.lastError = "Replay is not active";
            root.actionOutcome(action, "skipped", root.state);
            return false;
        }
        if (!job.request("start-replay-recording", action, undefined, job.immediateTimeoutMs)) {
            root.lastError = "Replay IPC is not ready";
            root.actionOutcome(action, "failed", root.state);
            return false;
        }
        root._pending = { type: "recordStart", action: action, kind: "record", job: job };
        root.busy = true;
        return true;
    }

    function _requestStopReplayRecording(action): bool {
        var job = root._captureJob;
        if (job === null || root._captureKind !== "replay" || !job.isReady) {
            root.lastError = "Replay is not active";
            root.actionOutcome(action, "skipped", root.state);
            return false;
        }
        if (!job.request("stop-replay-recording", action, undefined, job.deferredTimeoutMs)) {
            root.lastError = "Replay IPC is not ready";
            root.actionOutcome(action, "failed", root.state);
            return false;
        }
        root._pending = { type: "stopReplayRecording", action: action, kind: "record", job: job };
        root.busy = true;
        return true;
    }

    function _dispatchScreenshot(action, config, ctx): bool {
        if (screenshotJob.running || root._captureJob === screenshotJob) {
            root.lastError = "A screenshot is already in progress";
            root.actionOutcome(action, "skipped", root.state);
            return false;
        }
        var fullContext = root._buildContext(ctx);
        var plan = DirectGsr.capturePlan(action, config, fullContext);
        if (!plan || typeof plan !== "object" || plan.error || !Array.isArray(plan.argv) || plan.argv.length === 0 || plan.kind !== "screenshot") {
            root.lastError = plan && plan.error ? String(plan.error) : "Unable to plan " + action;
            root.actionOutcome(action, "failed", root.state);
            return false;
        }
        root._pending = { type: "screenshot", action: action, job: screenshotJob };
        root.busy = true;
        var started = screenshotJob.start(plan, action, false, "");
        if (!started) {
            root._pending = null;
            root.busy = false;
            root.lastError = "Could not start gpu-screen-recorder";
            root.actionOutcome(action, "failed", root.state);
            return false;
        }
        return true;
    }

    function _dispatchPause(action): bool {
        var job = root._captureJob;
        if (job === null || root._captureKind === "replay" && root._replayRecording) {
            root.lastError = "Pausing is not supported while replay is active";
            root.actionOutcome(action, "skipped", root.state);
            return false;
        }
        if (job === null || root._captureKind !== "record" || !job.isReady) {
            root.lastError = "No recording is active";
            root.actionOutcome(action, "skipped", root.state);
            return false;
        }
        if (!job.request("toggle-pause", action, undefined, job.immediateTimeoutMs)) {
            root.lastError = "Recording IPC is not ready";
            root.actionOutcome(action, "failed", root.state);
            return false;
        }
        root._pending = { type: "pause", action: action, kind: "record", job: job };
        root.busy = true;
        return true;
    }

    function _dispatchReplaySave(action): bool {
        var job = root._captureJob;
        if (job === null || root._captureKind !== "replay" || !job.isReady) {
            root.lastError = "Replay is not active";
            root.actionOutcome(action, "skipped", root.state);
            return false;
        }
        var activeSeconds = Number(job.replaySeconds) || 0;
        var seconds = 0;
        if (action === "replaySave") {
            if (activeSeconds <= 0) {
                root.lastError = "Replay buffer duration is not configured";
                root.actionOutcome(action, "skipped", root.state);
                return false;
            }
        } else if (action === "replaySave1Min") {
            if (activeSeconds < 60) {
                root.lastError = "Replay buffer is shorter than 1 minute";
                root.actionOutcome(action, "skipped", root.state);
                return false;
            }
            seconds = 60;
        } else if (action === "replaySave10Min") {
            if (activeSeconds < 600) {
                root.lastError = "Replay buffer is shorter than 10 minutes";
                root.actionOutcome(action, "skipped", root.state);
                return false;
            }
            seconds = 600;
        }
        var data = seconds > 0 ? { seconds: seconds } : undefined;
        if (!job.request("save-replay", action, data, job.deferredTimeoutMs)) {
            root.lastError = "Replay IPC is not ready";
            root.actionOutcome(action, "failed", root.state);
            return false;
        }
        root._pending = { type: "save", action: action, kind: "replay", job: job };
        root.busy = true;
        return true;
    }

    function _requestStop(action, kind): bool {
        var job = root._captureJob;
        if (job === null || !job.isReady) {
            root.lastError = "Capture is not ready to stop";
            root.actionOutcome(action, "skipped", root.state);
            return false;
        }
        if (!job.request("stop", action, undefined, job.deferredTimeoutMs)) {
            root.lastError = "Capture IPC is not ready";
            root.actionOutcome(action, "failed", root.state);
            return false;
        }
        root._pending = { type: "stop", action: action, kind: kind, job: job, ackOk: false, ackData: "" };
        root.busy = true;
        return true;
    }

    // ---------------------------------------------------------------- job events
    function _onJobReady(job): void {
        if (job === screenshotJob) return;
        var pending = root._pending;
        if (pending && pending.type === "start" && pending.job === job) {
            root._pending = null;
            root.busy = false;
            root._captureStarted = true;
            if (root._captureKind === "replay") {
                root._replayReadyAt = Date.now();
                root.runningBufferSeconds = 0;
            }
            root._syncState();
            root.actionOutcome(pending.action, "started", root.state);
        }
    }

    function _onStartupFailed(job, reason): void {
        if (job === screenshotJob) return;
        var pending = root._pending;
        if (!pending || pending.job !== job || pending.type !== "start") return;
        root._pending = null;
        root.busy = false;
        root.lastError = String(reason || "GPU Screen Recorder did not become ready");
        root._clearCapture();
        root._syncState();
        root.actionOutcome(pending.action, "failed", root.state);
    }

    function _onRequestSettled(job, name, action, result, data): void {
        var pending = root._pending;
        if (!pending) return;
        if (pending.job !== job) return;

        if (pending.type === "recordStart") {
            root._pending = null;
            root.busy = false;
            if (result === "ok") {
                root._replayRecording = true;
                root._syncState();
                root.actionOutcome(pending.action, "started", root.state);
            } else if (result === "error") {
                root.lastError = String(data || "GPU Screen Recorder rejected starting a recording");
                root.actionOutcome(pending.action, "failed", root.state);
            } else {
                root.lastError = String(data || "Recording start was not confirmed");
                root.actionOutcome(pending.action, "uncertain", root.state);
            }
            return;
        }

        if (pending.type === "stopReplayRecording") {
            root._pending = null;
            root.busy = false;
            if (result === "ok") {
                root._replayRecording = false;
                root.lastOutputPath = String(data || "");
                root._syncState();
                root.actionOutcome(pending.action, "stopped", root.state);
            } else if (result === "error") {
                // GSR stops the replay-session recording before reporting a save failure.
                root._replayRecording = false;
                root._syncState();
                root.lastError = String(data || "Failed to save the recording");
                root.actionOutcome(pending.action, "failed", root.state);
            } else {
                root.lastError = String(data || "Stopping the recording was not confirmed");
                root.actionOutcome(pending.action, "uncertain", root.state);
            }
            return;
        }

        if (pending.type === "stop") {
            if (result === "ok") {
                pending.ackOk = true;
                pending.ackData = String(data || "");
                stopExitTimer.restart();
                return;
            }
            if (result === "error") {
                root._pending = null;
                root.busy = false;
                root.lastError = String(data || "GPU Screen Recorder rejected the stop");
                root.actionOutcome(pending.action, "failed", root.state);
                return;
            }
            root._pending = null;
            root.busy = false;
            root._suppressEndOutcome = true;
            root.lastError = String(data || "Stop was not confirmed");
            root.actionOutcome(pending.action, "uncertain", root.state);
            return;
        }

        if (pending.type === "pause") {
            root._pending = null;
            root.busy = false;
            if (result === "ok") {
                root._paused = !root._paused;
                root._syncState();
                root.actionOutcome(pending.action, "sent", root.state);
            } else if (result === "error") {
                root.lastError = String(data || "Pause request failed");
                root.actionOutcome(pending.action, "failed", root.state);
            } else {
                root.lastError = String(data || "Pause request was not confirmed");
                root.actionOutcome(pending.action, "uncertain", root.state);
            }
            return;
        }

        if (pending.type === "save") {
            root._pending = null;
            root.busy = false;
            if (result === "ok") {
                root.lastOutputPath = String(data || "");
                root.actionOutcome(pending.action, "saved", root.state);
            } else if (result === "error") {
                root.lastError = String(data || "GPU Screen Recorder rejected saving the replay");
                root.actionOutcome(pending.action, "failed", root.state);
            } else {
                root._suppressEndOutcome = true;
                root.lastError = String(data || "Replay save was not confirmed");
                root.actionOutcome(pending.action, "uncertain", root.state);
            }
        }
    }

    function _onStopExitTimeout(): void {
        var pending = root._pending;
        if (!pending || pending.type !== "stop" || !pending.ackOk) return;
        var job = pending.job;
        var action = pending.action;
        root._pending = null;
        root.busy = false;
        if (root._captureKind !== "stream") root.lastOutputPath = String(pending.ackData || "");
        root._suppressEndOutcome = true;
        root._clearCapture();
        root._syncState();
        if (job) job.abort();
        root.actionOutcome(action, "stopped", root.state);
    }

    function _onJobEnded(job, exitCode, reason): void {
        if (job === screenshotJob) {
            var sp = root._pending;
            if (!sp || sp.type !== "screenshot" || sp.job !== screenshotJob) return;
            root._pending = null;
            root.busy = false;
            if (exitCode === 0) {
                root.lastOutputPath = String(job.outputPath || "");
                root.actionOutcome(sp.action, "saved", root.state);
            } else {
                root.lastError = String(reason || ("Screenshot failed (exit " + exitCode + ")"));
                if (exitCode === 127) root.available = false;
                root.actionOutcome(sp.action, "failed", root.state);
            }
            return;
        }

        if (job !== root._captureJob) return;
        var pending = root._pending;

        if (pending && pending.job === job && pending.type === "start") {
            root._pending = null;
            root.busy = false;
            root._clearCapture();
            root.lastError = String(reason || ("GPU Screen Recorder failed to start (exit " + exitCode + ")"));
            if (exitCode === 127) root.available = false;
            root._syncState();
            root.actionOutcome(pending.action, "failed", root.state);
            return;
        }

        if (pending && pending.job === job && pending.type === "stop") {
            var stopAction = pending.action;
            var result;
            if (pending.ackOk) {
                result = "stopped";
                if (pending.kind !== "stream") root.lastOutputPath = String(pending.ackData || "");
            } else if (exitCode === 0) {
                result = "uncertain";
                root.lastError = String(reason || "GPU Screen Recorder exited before confirming the stop");
            } else {
                result = "failed";
                root.lastError = String(reason || ("GPU Screen Recorder exited before confirming the stop (exit " + exitCode + ")"));
            }
            root._pending = null;
            root.busy = false;
            root._suppressEndOutcome = false;
            root._clearCapture();
            root._syncState();
            root.actionOutcome(stopAction, result, root.state);
            return;
        }

        if (pending && pending.job === job) {
            // A save/pause request was still pending; the job layer already
            // settled it as uncertain before ended() fired.
            root._pending = null;
            root.busy = false;
        }

        var wasStarted = root._captureStarted;
        var wasKind = root._captureKind;
        var suppress = root._suppressEndOutcome;
        root._suppressEndOutcome = false;
        root._clearCapture();
        root._syncState();
        if (wasStarted && !suppress) {
            if (exitCode === 0) {
                root.actionOutcome(wasKind, "stopped", root.state);
            } else {
                root.lastError = String(reason || ("GPU Screen Recorder exited (exit " + exitCode + ")"));
                if (exitCode === 127) root.available = false;
                root.actionOutcome(wasKind, "failed", root.state);
            }
        }
    }

    // ---------------------------------------------------------------- tracked jobs
    GsrCaptureJob {
        id: recordJob
        kind: "record"
    }

    GsrCaptureJob {
        id: replayJob
        kind: "replay"
    }

    GsrCaptureJob {
        id: streamJob
        kind: "stream"
    }

    GsrCaptureJob {
        id: screenshotJob
        kind: "screenshot"
    }

    Connections {
        target: recordJob
        function onBecameReady() { root._onJobReady(recordJob) }
        function onStartupFailed(reason) { root._onStartupFailed(recordJob, reason) }
        function onRequestSettled(name, action, result, data) { root._onRequestSettled(recordJob, name, action, result, data) }
        function onEnded(exitCode, reason) { root._onJobEnded(recordJob, exitCode, reason) }
    }
    Connections {
        target: replayJob
        function onBecameReady() { root._onJobReady(replayJob) }
        function onStartupFailed(reason) { root._onStartupFailed(replayJob, reason) }
        function onRequestSettled(name, action, result, data) { root._onRequestSettled(replayJob, name, action, result, data) }
        function onEnded(exitCode, reason) { root._onJobEnded(replayJob, exitCode, reason) }
    }
    Connections {
        target: streamJob
        function onBecameReady() { root._onJobReady(streamJob) }
        function onStartupFailed(reason) { root._onStartupFailed(streamJob, reason) }
        function onRequestSettled(name, action, result, data) { root._onRequestSettled(streamJob, name, action, result, data) }
        function onEnded(exitCode, reason) { root._onJobEnded(streamJob, exitCode, reason) }
    }
    Connections {
        target: screenshotJob
        function onBecameReady() { root._onJobReady(screenshotJob) }
        function onStartupFailed(reason) { root._onStartupFailed(screenshotJob, reason) }
        function onRequestSettled(name, action, result, data) { root._onRequestSettled(screenshotJob, name, action, result, data) }
        function onEnded(exitCode, reason) { root._onJobEnded(screenshotJob, exitCode, reason) }
    }

    Timer {
        id: replayClock
        interval: 1000
        repeat: true
        running: root._captureJob !== null && root._captureKind === "replay" && root._captureJob.isReady
        onTriggered: root._updateReplayClock()
    }

    Timer {
        id: stopExitTimer
        interval: 8000
        repeat: false
        running: false
        onTriggered: root._onStopExitTimeout()
    }

    FileView {
        id: configReader
        preload: false
        blockAllReads: true
        blockWrites: true
        printErrors: false
        onLoaded: root._configReadStatus = 0
        onLoadFailed: error => root._configReadStatus = error
    }
}
