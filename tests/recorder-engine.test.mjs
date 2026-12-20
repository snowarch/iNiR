import { test, expect, describe } from "bun:test";
import { spawnSync } from "node:child_process";
import {
    chmodSync,
    createWriteStream,
    existsSync,
    mkdirSync,
    mkdtempSync,
    readFileSync,
    readdirSync,
    rmSync,
    symlinkSync,
    writeFileSync,
} from "node:fs";
import { homedir, tmpdir } from "node:os";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";

const root = join(dirname(fileURLToPath(import.meta.url)), "..");
const harness = join(dirname(fileURLToPath(import.meta.url)), "recorder-engine-harness.qml");

const FAKE_GSR = `#!/usr/bin/env python3
import sys, os, socket, json, time

args = sys.argv[1:]
log_path = os.environ.get("FAKE_GSR_LOG", "")
def log(obj):
    if not log_path:
        return
    with open(log_path, "a", encoding="utf-8") as fh:
        fh.write(json.dumps(obj) + "\\n")

mode = os.environ.get("FAKE_GSR_MODE", "normal")
log({"event": "start", "argv": args, "mode": mode})
if mode == "exit-early":
    print("fake gsr startup error", file=sys.stderr)
    sys.exit(2)

ipc = args[args.index("-ipc") + 1] if "-ipc" in args else None
out = args[args.index("-o") + 1] if "-o" in args else ""
if not ipc:
    log({"event": "screenshot_done", "out": out})
    sys.exit(0)

if os.path.exists(ipc):
    os.unlink(ipc)
srv = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
srv.bind(ipc)
srv.listen(4)
srv.settimeout(0.2)
log({"event": "listening", "ipc": ipc})
stop_rejected = False
running = True
while running:
    try:
        conn, _ = srv.accept()
    except socket.timeout:
        continue
    f = conn.makefile("rwb", buffering=0)
    while running:
        line = f.readline()
        if not line:
            break
        req = json.loads(line.decode())
        rid = req.get("id")
        name = req.get("name")
        log({"event": "request", "name": name, "data": req.get("data")})
        if name == "stop":
            if mode == "reject-stop-once" and not stop_rejected:
                stop_rejected = True
                f.write((json.dumps({"id": rid, "result": "error", "data": "stop refused by test"}) + "\\n").encode())
                continue
            resp = {"id": rid, "result": "ok"}
            if "-r" not in args:
                resp["data"] = out
            f.write((json.dumps(resp) + "\\n").encode())
            running = False
            break
        if name == "toggle-pause":
            if "-r" in args:
                f.write((json.dumps({"id": rid, "result": "error", "data": "pausing is not supported when recording a replay"}) + "\\n").encode())
            else:
                f.write((json.dumps({"id": rid, "result": "ok"}) + "\\n").encode())
            continue
        if name == "start-replay-recording":
            f.write((json.dumps({"id": rid, "result": "ok"}) + "\\n").encode())
            continue
        if name == "stop-replay-recording":
            f.write((json.dumps({"id": rid, "result": "ok", "data": os.path.join(os.path.dirname(out), "Video_replay_session.mp4")}) + "\\n").encode())
            continue
        if name == "save-replay":
            if mode == "drop-save-reply":
                os.unlink(ipc)
                os._exit(3)
            f.write((json.dumps({"id": rid, "result": "ok", "data": os.environ.get("FAKE_GSR_SAVE_PATH", "/tmp/fake-replay.mkv")}) + "\\n").encode())
            continue
        f.write((json.dumps({"id": rid, "result": "error", "data": "unknown"}) + "\\n").encode())
    try:
        conn.close()
    except OSError:
        pass
srv.close()
try:
    os.unlink(ipc)
except OSError:
    pass
log({"event": "exit"})
`;

const FAKE_INIR = `#!/bin/sh
if [ -n "$FAKE_INIR_LOG" ]; then
    printf '%s\\n' "$*" >> "$FAKE_INIR_LOG"
fi
if [ "$1" = "__parent-bound" ]; then
    shift 1
    shift 1
fi
if [ -n "$FAKE_INIR_MISSING" ]; then
    echo "not installed" >&2
    exit 127
fi
exec "$@"
`;

function findQs() {
    if (process.env.QS_BIN) return process.env.QS_BIN;
    const runtimeRoot = join(homedir(), ".local/share/inir/runtime");
    if (existsSync(runtimeRoot)) {
        const versions = readdirSync(runtimeRoot).sort().reverse();
        for (const version of versions) {
            const candidate = join(runtimeRoot, version, "bin/qs");
            if (existsSync(candidate)) return candidate;
        }
    }
    const inPath = spawnSync("which", ["qs"], { encoding: "utf8" });
    if (inPath.status === 0 && inPath.stdout.trim().length > 0) return inPath.stdout.trim();
    throw new Error("Quickshell binary not found; set QS_BIN");
}

function makeScenario(scenario, options = {}) {
    const dir = mkdtempSync(join(tmpdir(), `recorder-engine-${scenario}-`));
    const runtimeDir = join(dir, "run");
    const homeDir = join(dir, "home");
    const configHome = join(dir, "config");
    const binDir = join(dir, "bin");
    const modulesRoot = join(dir, "modules");
    const qsRoot = join(modulesRoot, "qs");
    for (const d of [runtimeDir, homeDir, configHome, binDir, join(configHome, "gpu-screen-recorder"), qsRoot]) {
        mkdirSync(d, { recursive: true });
        chmodSync(d, 0o700);
    }
    symlinkSync(join(root, "modules"), join(qsRoot, "modules"));
    writeFileSync(join(binDir, "gpu-screen-recorder"), FAKE_GSR);
    chmodSync(join(binDir, "gpu-screen-recorder"), 0o755);
    writeFileSync(join(binDir, "fake-inir.sh"), FAKE_INIR);
    chmodSync(join(binDir, "fake-inir.sh"), 0o755);

    if (options.diskConfig) {
        writeFileSync(join(configHome, "gpu-screen-recorder", "config_ui"), JSON.stringify(options.diskConfig, null, 2));
    }

    const env = {
        ...process.env,
        QT_QPA_PLATFORM: "offscreen",
        QML2_IMPORT_PATH: modulesRoot,
        PATH: `${binDir}:${process.env.PATH}`,
        INIR_CLI: join(binDir, "fake-inir.sh"),
        XDG_RUNTIME_DIR: runtimeDir,
        XDG_CONFIG_HOME: configHome,
        HOME: homeDir,
        RE_HOME: homeDir,
        RE_SCENARIO: scenario,
        FAKE_GSR_LOG: join(dir, "fake-gsr.log"),
        FAKE_INIR_LOG: join(dir, "fake-inir.log"),
        FAKE_GSR_SAVE_PATH: join(dir, "Replay_saved.mkv"),
    };
    if (options.mode) env.FAKE_GSR_MODE = options.mode;
    if (options.missing) env.FAKE_INIR_MISSING = "1";

    const qs = findQs();
    const proc = spawnSync(qs, ["-p", harness], {
        encoding: "utf8",
        timeout: options.timeout || 20000,
        env,
    });
    const allOutput = String(proc.stdout || "") + String(proc.stderr || "");
    const results = [];
    for (const line of allOutput.split(/\r?\n/)) {
        const marker = line.indexOf("RERESULT ");
        if (marker === -1) continue;
        try {
            results.push(JSON.parse(line.slice(marker + "RERESULT ".length)));
        } catch {}
    }
    const readLog = (name) => {
        const path = join(dir, name);
        if (!existsSync(path)) return [];
        return readFileSync(path, "utf8").split(/\r?\n/).filter(Boolean).map(line => {
            try { return JSON.parse(line); } catch { return { raw: line }; }
        });
    };
    const readText = (name) => {
        const path = join(dir, name);
        return existsSync(path) ? readFileSync(path, "utf8") : "";
    };
    return {
        dir,
        runtimeDir,
        proc,
        allOutput,
        result: results.length > 0 ? results[results.length - 1] : null,
        gsrLog: readLog("fake-gsr.log"),
        inirLog: readText("fake-inir.log"),
        cleanup: () => rmSync(dir, { recursive: true, force: true }),
    };
}

function expectSuccess(run) {
    expect(run.proc.error).toBeUndefined();
    expect(run.result).not.toBeNull();
    if (run.result === null) throw new Error("no RERESULT\n" + run.allOutput + "\nGSR:" + JSON.stringify(run.gsrLog) + "\nINIR:" + run.inirLog);
    if (run.result.timeout) throw new Error("timeout " + JSON.stringify(run.result) + "\nGSR:" + JSON.stringify(run.gsrLog) + "\nINIR:" + run.inirLog + "\nOUT:" + run.allOutput);
    if (run.result.failed) {
        throw new Error(`scenario failed: ${run.result.failed} :: ${JSON.stringify(run.result)}\n${run.allOutput}`);
    }
    for (const check of run.result.checks || []) {
        if (!check.ok) throw new Error(`check failed: ${check.name} :: ${JSON.stringify(check.detail)}`);
    }
}

describe("RecorderEngine direct GSR controller", () => {
    test("toggles a persistent record job with acknowledged start and stop via private IPC socket", () => {
        const run = makeScenario("record_toggle");
        try {
            expectSuccess(run);
            const starts = run.gsrLog.filter(e => e.event === "start");
            expect(starts.length).toBe(1);
            const argv = starts[0].argv;
            expect(argv[0]).toBe("-w");
            expect(argv).toContain("-ipc");
            const ipc = argv[argv.indexOf("-ipc") + 1];
            expect(ipc.startsWith(run.runtimeDir + "/")).toBe(true);
            expect(argv).toContain("-restore-portal-session");
            expect(argv[argv.indexOf("-o") + 1]).toContain("/Videos/Video_2026-01-02_03-04-05.mp4");
            const requests = run.gsrLog.filter(e => e.event === "request").map(e => e.name);
            expect(requests).toEqual(["stop"]);
            // Launched through the shell parent-bound wrapper, never gsr-ui.
            expect(run.inirLog).toContain("__parent-bound");
            expect(run.inirLog).not.toContain("gsr-ui");
            expect(run.gsrLog.some(e => e.event === "exit")).toBe(true);
            // Socket path is cleaned by GSR/fake after exit.
            expect(readdirSync(run.runtimeDir).filter(n => n.endsWith(".sock"))).toEqual([]);
        } finally {
            run.cleanup();
        }
    });

    test("toggles a distinct stream job and rejects a conflicting capture", () => {
        const run = makeScenario("stream_toggle");
        try {
            expectSuccess(run);
            const starts = run.gsrLog.filter(e => e.event === "start");
            expect(starts.length).toBe(1);
            expect(starts[0].argv).toContain("-o");
            expect(starts[0].argv[starts[0].argv.indexOf("-o") + 1]).toContain("twitch");
            expect(run.gsrLog.filter(e => e.event === "request").map(e => e.name)).toEqual(["stop"]);
        } finally {
            run.cleanup();
        }
    });

    test("recording during replay uses same process and retains replay buffer", () => {
        const run = makeScenario("replay_record");
        try {
            expectSuccess(run);
            const starts = run.gsrLog.filter(e => e.event === "start");
            expect(starts.length).toBe(1);
            const argv = starts[0].argv;
            expect(argv).toContain("-r");
            expect(argv).toContain("-ro");
            const requests = run.gsrLog.filter(e => e.event === "request").map(e => e.name);
            expect(requests).toEqual(["start-replay-recording", "stop-replay-recording", "stop"]);
            expect(run.result.outcomes.map(o => `${o.action}:${o.outcome}`)).toEqual([
                "replay:started",
                "record:started",
                "pause:skipped",
                "record:stopped",
                "replay:stopped",
            ]);
        } finally {
            run.cleanup();
        }
    });

    test("failed stop keeps recording active and safe to retry", () => {
        const run = makeScenario("record_stop_reject_once", { mode: "reject-stop-once" });
        try {
            expectSuccess(run);
            expect(run.gsrLog.filter(e => e.event === "request").map(e => e.name)).toEqual(["stop", "stop"]);
        } finally {
            run.cleanup();
        }
    });

    test("replay guards 60/600 saves by active configured duration and saves full buffer", () => {
        const run30 = makeScenario("replay_time_30");
        try {
            expectSuccess(run30);
            const starts = run30.gsrLog.filter(e => e.event === "start");
            expect(starts[0].argv[starts[0].argv.indexOf("-r") + 1]).toBe("30");
            expect(run30.gsrLog.filter(e => e.event === "request").map(e => e.name)).toEqual(["save-replay", "stop"]);
            expect(run30.result.outcomes.find(o => o.action === "replaySave").lastOutputPath).toContain("Replay_saved.mkv");
        } finally {
            run30.cleanup();
        }
        const run600 = makeScenario("replay_time_600");
        try {
            expectSuccess(run600);
            expect(run600.gsrLog.filter(e => e.event === "request").map(e => e.name))
                .toEqual(["save-replay", "save-replay", "save-replay", "stop"]);
            expect(run600.result.outcomes.filter(o => o.outcome === "saved").length).toBe(3);
        } finally {
            run600.cleanup();
        }
    });

    test("one-shot screenshot saves and exits without IPC", () => {
        const run = makeScenario("screenshot");
        try {
            expectSuccess(run);
            const starts = run.gsrLog.filter(e => e.event === "start");
            expect(starts.length).toBe(1);
            expect(starts[0].argv).not.toContain("-ipc");
            expect(starts[0].argv).toContain("-region");
            expect(starts[0].argv[starts[0].argv.indexOf("-region") + 1]).toBe("640x360+10+20");
            expect(run.result.lastOutputPath).toContain("/Pictures/Screenshot_2026-01-02_03-04-05.png");
            expect(run.gsrLog.some(e => e.event === "request")).toBe(false);
        } finally {
            run.cleanup();
        }
    });

    test("dropped save reply settles uncertain once, then clears state without retry", () => {
        const run = makeScenario("uncertain_save", { mode: "drop-save-reply" });
        try {
            expectSuccess(run);
            const requests = run.gsrLog.filter(e => e.event === "request");
            expect(requests.length).toBe(1);
            expect(requests[0].name).toBe("save-replay");
            expect(run.result.outcomes.filter(o => o.action === "replaySave").length).toBe(1);
            expect(run.result.finalState.idle).toBe(true);
            expect(run.result.finalBusy).toBe(false);
            expect(run.result.finalState.replay).toBe(false);
        } finally {
            run.cleanup();
        }
    });

    test("null config reads config_ui from disk; pickerFor/willToggleOff reflect state", () => {
        const diskConfig = {
            main: { exclude_metadata: false },
            record: {
                save_directory: "/tmp/Videos",
                container: "mp4",
                record_options: {
                    record_area_option: "region",
                    video_quality: "custom",
                    video_bitrate: 4000,
                    codec: "h264",
                    audio_codec: "opus",
                    fps: 30,
                    framerate_mode: "auto",
                    color_range: "limited",
                    pixel_format: "yuv420",
                    record_cursor: true
                }
            },
            screenshot: {
                record_area_option: "window",
                save_directory: "/tmp/Pictures",
                image_format: "png",
                image_quality: "high",
                record_cursor: true
            }
        };
        const run = makeScenario("disk_config", { diskConfig });
        try {
            expectSuccess(run);
            expect(run.result.extra.pickerRecord).toBe("region");
            expect(run.result.extra.pickerScreenshot).toBe("window");
            expect(run.gsrLog.filter(e => e.event === "start").length).toBe(1);
            expect(run.gsrLog.filter(e => e.event === "request").map(e => e.name)).toEqual(["stop"]);
        } finally {
            run.cleanup();
        }
    });

    test("early process exit fails startup cleanly", () => {
        const run = makeScenario("startup_fail", { mode: "exit-early" });
        try {
            expectSuccess(run);
            expect(run.result.outcomes.length).toBe(1);
            expect(run.result.outcomes[0].outcome).toBe("failed");
            expect(run.result.finalState.idle).toBe(true);
            expect(run.result.finalBusy).toBe(false);
        } finally {
            run.cleanup();
        }
    });
});
