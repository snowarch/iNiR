import QtQuick
import Quickshell
import Quickshell.Io

// One GPU Screen Recorder child process plus its private -ipc Unix socket.
// No timers run while idle: connection retries only while starting, request
// timeouts only while a reply is pending. The socket itself proves readiness.
// Long-lived children launch through the shell's parent-bound wrapper
// (same contract as ShellExec.parentBoundArgs; kept local so loading this
// recorder module never requires host QML import mappings).
Scope {
    id: job

    property string kind: ""
    property string action: ""
    property var argv: []
    property var environment: ({})
    property string ipcPath: ""
    property string outputPath: ""
    property int replaySeconds: 0
    property bool ipc: true
    property bool isReady: false
    property bool running: false
    property string lastError: ""
    property string _stderrTail: ""

    property int startupTimeoutMs: 12000
    property int connectRetryMs: 80
    property int immediateTimeoutMs: 5000
    property int deferredTimeoutMs: 30000

    property int _nextId: 1
    property int _pendingId: -1
    property string _pendingName: ""
    property string _pendingAction: ""
    property double _startedAt: 0
    property string _cleanupPath: ""
    property bool _cleaning: false

    signal becameReady()
    signal startupFailed(string reason)
    signal requestSettled(string name, string action, string result, string data)
    signal ended(int exitCode, string reason)

    function _parentBoundArgs(args): var {
        var inir = Quickshell.env("INIR_CLI") || Quickshell.shellPath("scripts/inir");
        return [inir, "__parent-bound", String(Quickshell.processId), ...args];
    }

    function start(plan, logicalAction, useIpc, socketPath): bool {
        if (proc.running || job.running) return false;
        job.kind = String(plan.kind || "");
        job.action = String(logicalAction || "");
        job.argv = Array.from(plan.argv || []).map(function(arg) { return String(arg) });
        job.environment = plan.environment && typeof plan.environment === "object"
            ? plan.environment : ({});
        job.outputPath = String(plan.outputPath || "");
        job.replaySeconds = Number(plan.replaySeconds) || 0;
        job.ipc = Boolean(useIpc);
        job.ipcPath = job.ipc ? String(socketPath || "") : "";
        job.isReady = false;
        job.running = true;
        job.lastError = "";
        job._nextId = 1;
        job._pendingId = -1;
        job._pendingName = "";
        job._pendingAction = "";
        job._startedAt = 0;
        job._cleaning = false;
        job._stderrTail = "";
        if (job.argv.length === 0) {
            job.running = false;
            return false;
        }
        proc.command = _parentBoundArgs(job.argv);
        proc.environment = job.environment;
        proc.running = true;
        return true;
    }

    function request(name, logicalAction, data, timeoutMs): bool {
        if (!job.ipc || !job.isReady || !socket.connected || !job.running) return false;
        if (job._pendingId !== -1) return false;
        var id = job._nextId++;
        var message = { id: id, name: String(name) };
        if (data !== undefined && data !== null) message.data = data;
        job._pendingId = id;
        job._pendingName = String(name);
        job._pendingAction = String(logicalAction || "");
        socket.write(JSON.stringify(message) + "\n");
        socket.flush();
        requestTimeout.interval = timeoutMs > 0 ? timeoutMs : job.immediateTimeoutMs;
        requestTimeout.restart();
        return true;
    }

    // Best-effort termination when a stop was acknowledged but the child lingers.
    function abort(): void {
        connectTimer.stop();
        requestTimeout.stop();
        if (socket.connected) socket.connected = false;
        if (proc.running) proc.running = false;
        job._pendingId = -1;
        job._pendingName = "";
        job._pendingAction = "";
        job.isReady = false;
        job.running = false;
    }

    function _markReady(): void {
        if (job.isReady || !proc.running) return;
        connectTimer.stop();
        job.isReady = true;
        job.becameReady();
    }

    function _retryConnect(): void {
        if (!job.ipc || !proc.running || job.isReady) {
            connectTimer.stop();
            return;
        }
        if (Date.now() - job._startedAt > job.startupTimeoutMs) {
            connectTimer.stop();
            job.lastError = "Timed out waiting for the GPU Screen Recorder IPC socket";
            job.startupFailed(job.lastError);
            if (proc.running) proc.running = false;
            return;
        }
        if (!socket.connected) {
            socket.connected = false;
            socket.connected = true;
        }
    }

    function _onLine(line): void {
        var reply = null;
        try {
            reply = JSON.parse(String(line));
        } catch (e) {
            return;
        }
        if (!reply || reply.id !== job._pendingId) return;
        var name = job._pendingName;
        var action = job._pendingAction;
        job._pendingId = -1;
        job._pendingName = "";
        job._pendingAction = "";
        requestTimeout.stop();
        if (reply.result === "ok") {
            job.requestSettled(name, action, "ok", typeof reply.data === "string" ? reply.data : "");
        } else {
            var message = typeof reply.data === "string" && reply.data.length > 0
                ? reply.data : "GPU Screen Recorder rejected the request";
            job.lastError = message;
            job.requestSettled(name, action, "error", message);
        }
    }

    function _onRequestTimeout(): void {
        if (job._pendingId === -1) return;
        var name = job._pendingName;
        var action = job._pendingAction;
        job._pendingId = -1;
        job._pendingName = "";
        job._pendingAction = "";
        job.requestSettled(name, action, "uncertain", "GPU Screen Recorder did not reply");
    }

    function _onSocketStateChanged(): void {
        if (socket.connected) {
            if (job.ipc && job.running && !job.isReady) job._markReady();
            return;
        }
        if (job.ipc && job._pendingId !== -1 && job.running) {
            var name = job._pendingName;
            var action = job._pendingAction;
            job._pendingId = -1;
            job._pendingName = "";
            job._pendingAction = "";
            requestTimeout.stop();
            job.requestSettled(name, action, "uncertain", "IPC connection closed before reply");
        }
    }

    function _onProcStarted(): void {
        job._startedAt = Date.now();
        if (!job.ipc) {
            job._markReady();
            return;
        }
        socket.path = job.ipcPath;
        socket.connected = true;
        connectTimer.restart();
    }

    function _onProcExited(exitCode): void {
        connectTimer.stop();
        requestTimeout.stop();
        if (socket.connected) socket.connected = false;
        var wasRunning = job.running;
        job.isReady = false;
        job.running = false;

        var pendingName = job._pendingName;
        var pendingAction = job._pendingAction;
        job._pendingId = -1;
        job._pendingName = "";
        job._pendingAction = "";
        if (pendingName.length > 0) {
            job.requestSettled(pendingName, pendingAction, "uncertain",
                "GPU Screen Recorder exited before replying");
        }

        var reason = job.lastError;
        // Never surface raw stream stderr: FFmpeg may echo the full ingest URL/key.
        if (reason.length === 0 && job.kind !== "stream") reason = job._stderrTail;
        if (reason.length === 0 && job.kind === "stream") {
            reason = exitCode === 0 ? "" : "GPU Screen Recorder stream stopped unexpectedly";
        }
        if (exitCode === 127) reason = "gpu-screen-recorder is not installed";

        // Remove a socket left behind by an unclean exit. GSR normally unlinks
        // its own socket; unique per-job paths keep this race-free.
        if (job.ipcPath.length > 0) {
            job._cleanupPath = job.ipcPath;
            job._cleaning = true;
            cleanupProc.running = true;
        }
        if (wasRunning) job.ended(exitCode, reason);
    }

    Socket {
        id: socket
        path: job.ipcPath
        connected: false
        onConnectionStateChanged: job._onSocketStateChanged()
        parser: SplitParser {
            onRead: line => job._onLine(line)
        }
    }

    Timer {
        id: connectTimer
        interval: job.connectRetryMs
        repeat: true
        running: false
        onTriggered: job._retryConnect()
    }

    Timer {
        id: requestTimeout
        repeat: false
        running: false
        onTriggered: job._onRequestTimeout()
    }

    Process {
        id: proc
        command: []
        stdout: SplitParser {
            onRead: line => {}
        }
        stderr: SplitParser {
            onRead: line => {
                if (job.kind !== "stream") job._stderrTail = String(line || "").trim().slice(0, 240);
            }
        }
        onStarted: job._onProcStarted()
        onExited: (exitCode, exitStatus) => job._onProcExited(exitCode)
    }

    Process {
        id: cleanupProc
        command: ["rm", "-f", "--", job._cleanupPath]
        stdout: StdioCollector {}
        stderr: StdioCollector {}
        onExited: (exitCode, exitStatus) => job._cleaning = false
    }
}
