import { test, expect, describe } from "bun:test";
import { spawnSync } from "node:child_process";
import { chmodSync, existsSync, mkdtempSync, readFileSync, readdirSync, rmSync, statSync, writeFileSync } from "node:fs";
import { homedir, tmpdir } from "node:os";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";

const root = join(dirname(fileURLToPath(import.meta.url)), "..");
const harness = join(dirname(fileURLToPath(import.meta.url)), "recorder-config-harness.qml");
const pluginDir = join(root, "modules/shared/overlay/recorder");
const SECRET = "STREAM_SECRET_DO_NOT_LOG_12345";
const TARGET = "record.record_options.video_width";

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

function baseConfig() {
  return {
    main: {
      config_file_version: 3,
      show_hide_hotkey: { key: 0, modifiers: 0 },
    },
    record: {
      record_options: {
        video_width: 1920,
        video_height: 1080,
        record_cursor: true,
        record_area_option: "focused_monitor",
      },
    },
    replay: {
      start_stop_hotkey: { key: 95, modifiers: 17, keycode: -1 },
    },
    streaming: {
      service: "twitch",
      youtube: { key: SECRET },
      twitch: { key: "" },
      custom: { url: "" },
    },
    unknown: { keep: { nested: [1, 2, 3] }, unicode: "café 😀" },
  };
}

function runScenario(name, options = {}) {
  const dir = mkdtempSync(join(tmpdir(), "recorder-config-"));
  const configPath = join(dir, options.configName || "config_ui");
  if (options.initial !== undefined) {
    writeFileSync(configPath, options.initial);
    if (options.mode !== undefined) chmodSync(configPath, options.mode);
  }
  const qs = findQs();
  const proc = spawnSync(qs, ["-p", harness], {
    encoding: "utf8",
    timeout: 15000,
    env: {
      ...process.env,
      QT_QPA_PLATFORM: "offscreen",
      RC_SCENARIO: name,
      RC_CONFIG: configPath,
      RC_PLUGIN_DIR: pluginDir,
    },
  });
  const allOutput = String(proc.stdout || "") + String(proc.stderr || "");
  const results = [];
  for (const line of allOutput.split(/\r?\n/)) {
    const marker = line.indexOf("RCRESULT ");
    if (marker === -1) continue;
    try {
      results.push(JSON.parse(line.slice(marker + "RCRESULT ".length)));
    } catch {}
  }
  const result = results.length > 0 ? results[results.length - 1] : null;
  return {
    dir,
    configPath,
    proc,
    allOutput,
    result,
    readConfig: () => JSON.parse(readFileSync(configPath, "utf8")),
    readRaw: () => readFileSync(configPath, "utf8"),
    cleanup: () => rmSync(dir, { recursive: true, force: true }),
  };
}

function expectSuccess(run) {
  expect(run.proc.error).toBeUndefined();
  expect(run.result).not.toBeNull();
  expect(run.result?.fatal).toBeUndefined();
  expect(run.result?.timeout).not.toBe(true);
  expect(run.result?.writeCode ?? 0).toBe(0);
}

describe("RecorderConfig", () => {
  test("exposes schema and config, then refresh reads external changes fresh", () => {
    const run = runScenario("expose_and_refresh", {
      initial: JSON.stringify(baseConfig(), null, 2) + "\n",
    });
    try {
      expectSuccess(run);
      expect(run.result.initial.entries).toBeGreaterThan(150);
      expect(run.result.initial.hasWidthEntry).toBe(true);
      expect(run.result.initial.width).toBe(1920);
      expect(run.result.initial.keep).toEqual({ nested: [1, 2, 3] });
      expect(run.result.initial.error).toBe("");
      expect(run.result.initial.busy).toBe(false);
      expect(run.result.hasSecretsPath).toBe(true);
      expect(run.result.width).toBe(1440);
      expect(run.result.keep).toBe("from-disk");
      expect(run.result.external).toBe(7);
      expect(run.result.error).toBe("");
      expect(run.result.busy).toBe(false);
      expect(run.allOutput).not.toContain(SECRET);
    } finally {
      run.cleanup();
    }
  });

  test("edit commits atomically, preserves unknown keys and 0600 permissions, reveals no secret", () => {
    const run = runScenario("edit_confirm", {
      initial: JSON.stringify(baseConfig(), null, 2) + "\n",
      mode: 0o600,
    });
    try {
      expectSuccess(run);
      expect(run.result.accepted).toBe(true);
      expect(run.result.busyAfter).toBe(true);
      expect(run.result.paths).toEqual([TARGET]);
      expect(run.result.busyAtCommit).toBe(false);
      expect(run.result.width).toBe(2560);
      expect(run.result.keep).toEqual({ nested: [1, 2, 3] });
      expect(run.result.error).toBe("");

      const disk = run.readConfig();
      expect(disk.record.record_options.video_width).toBe(2560);
      expect(disk.unknown).toEqual({
        keep: { nested: [1, 2, 3] },
        unicode: "café 😀",
      });
      expect(disk.streaming.youtube.key).toBe(SECRET);
      expect(disk.main.show_hide_hotkey).toEqual({ key: 0, modifiers: 0 });
      expect(statSync(run.configPath).mode & 0o777).toBe(0o600);
      expect(readdirSync(run.dir)).toEqual([optionsBaseName(run)]);

      const raw = run.readRaw();
      expect(raw).toContain(SECRET);
      expect(run.allOutput).not.toContain(SECRET);
    } finally {
      run.cleanup();
    }
  });

  test("invalid single and batch edits are rejected without writing", () => {
    const initial = JSON.stringify(baseConfig(), null, 2) + "\n";
    const run = runScenario("invalid_edits", { initial });
    try {
      expectSuccess(run);
      expect(run.result.commits).toEqual([]);
      expect(run.result.busy).toBe(false);
      for (const entry of run.result.results) {
        expect(entry.ok).toBe(false);
        expect(typeof entry.error).toBe("string");
        expect(entry.error.length).toBeGreaterThan(0);
      }
      expect(run.readRaw()).toBe(initial);
      expect(run.allOutput).not.toContain(SECRET);
    } finally {
      run.cleanup();
    }
  });

  test("QML signal arrays normalize at ingress while strict audio track validation still rejects wrong shapes", () => {
    const run = runScenario("qml_sequence_ingress", {
      initial: JSON.stringify(baseConfig(), null, 2) + "\n",
    });
    try {
      expectSuccess(run);
      expect(run.result.forwardedEdit.ok).toBe(false);
      expect(run.result.forwardedEdit.error).toContain("expected an array of audio tracks");
      expect(run.result.forwardedBatch.ok).toBe(true);
      expect(run.result.forwardedBatch.error).toBe("");
      expect(run.result.paths).toEqual([
        "record.record_options.audio_track_item",
        "record.record_options.record_area_option",
      ]);
      expect(run.result.audioTracks).toEqual([
        { name: "", audio_inputs: ["device:default_output"], application_audio_invert: false },
        { name: "", audio_inputs: ["device:aec_mic"], application_audio_invert: false },
      ]);
      expect(run.result.area).toBe("eDP-1");
      expect(run.result.error).toBe("");
      expect(run.result.busy).toBe(false);
      expect(run.result.schemaUnchanged).toBe(true);
      const disk = run.readConfig();
      expect(disk.record.record_options.audio_track_item).toEqual(run.result.audioTracks);
      expect(disk.record.record_options.record_area_option).toBe("eDP-1");
      expect(run.allOutput).not.toContain(SECRET);
    } finally {
      run.cleanup();
    }
  });

  test("corrupt config on load blocks edits and is never overwritten", () => {
    const initial = "{ not valid json\n";
    const run = runScenario("corrupt_initial", { initial });
    try {
      expectSuccess(run);
      expect(run.result.initialError.length).toBeGreaterThan(0);
      expect(run.result.error.length).toBeGreaterThan(0);
      expect(run.result.commits).toEqual([]);
      expect(run.result.busy).toBe(false);
      expect(run.readRaw()).toBe(initial);
    } finally {
      run.cleanup();
    }
  });

  test("corrupt config appearing after load blocks edits and is never overwritten", () => {
    const run = runScenario("corrupt_external", {
      initial: JSON.stringify(baseConfig(), null, 2) + "\n",
    });
    try {
      expectSuccess(run);
      expect(run.result.initialError).toBe("");
      expect(run.result.error.length).toBeGreaterThan(0);
      expect(run.result.commits).toEqual([]);
      expect(run.result.busy).toBe(false);
      expect(run.readRaw()).toBe("{ not valid json\n");
    } finally {
      run.cleanup();
    }
  });

  test("missing config blocks edits and is not created", () => {
    const run = runScenario("missing_file");
    try {
      expectSuccess(run);
      expect(run.result.initialError.length).toBeGreaterThan(0);
      expect(run.result.error.length).toBeGreaterThan(0);
      expect(run.result.commits).toEqual([]);
      expect(existsSync(run.configPath)).toBe(false);
    } finally {
      run.cleanup();
    }
  });

  test("batchEdit applies all listed edits in one confirmed save", () => {
    const run = runScenario("batch_atomic", {
      initial: JSON.stringify(baseConfig(), null, 2) + "\n",
      mode: 0o600,
    });
    try {
      expectSuccess(run);
      expect(run.result.accepted).toBe(true);
      expect(run.result.busyAfter).toBe(true);
      expect(run.result.paths).toEqual([
        "record.record_options.record_cursor",
        TARGET,
      ]);
      expect(run.result.busyAtCommit).toBe(false);
      expect(run.result.width).toBe(2560);
      expect(run.result.cursor).toBe(false);
      expect(run.result.keep).toEqual({ nested: [1, 2, 3] });
      const disk = run.readConfig();
      expect(disk.record.record_options.video_width).toBe(2560);
      expect(disk.record.record_options.record_cursor).toBe(false);
      expect(disk.streaming.youtube.key).toBe(SECRET);
      expect(statSync(run.configPath).mode & 0o777).toBe(0o600);
      expect(readdirSync(run.dir)).toEqual([optionsBaseName(run)]);
      expect(run.allOutput).not.toContain(SECRET);
    } finally {
      run.cleanup();
    }
  });

  test("edit applies to freshly read JSON and preserves external keys and secret", () => {
    const run = runScenario("fresh_merge_unknown", {
      initial: JSON.stringify(baseConfig(), null, 2) + "\n",
      mode: 0o600,
    });
    try {
      expectSuccess(run);
      expect(run.result.accepted).toBe(true);
      expect(run.result.paths).toEqual([TARGET]);
      expect(run.result.width).toBe(2560);
      expect(run.result.keep).toBe("orig");
      expect(run.result.external).toBe(42);
      const disk = run.readConfig();
      expect(disk.record.record_options.video_width).toBe(2560);
      expect(disk.unknown).toEqual({ keep: "orig", external: 42 });
      expect(disk.streaming.youtube.key).toBe(SECRET);
      expect(statSync(run.configPath).mode & 0o777).toBe(0o600);
      expect(run.allOutput).not.toContain(SECRET);
    } finally {
      run.cleanup();
    }
  });

  test("newer conflicting edit on the same path is rejected, not overwritten", () => {
    const run = runScenario("conflict", {
      initial: JSON.stringify(baseConfig(), null, 2) + "\n",
    });
    try {
      expectSuccess(run);
      expect(run.result.error.length).toBeGreaterThan(0);
      expect(run.result.error.toLowerCase()).toContain("changed");
      expect(run.result.commits).toEqual([]);
      expect(run.result.busy).toBe(false);
      const disk = run.readConfig();
      expect(disk.record.record_options.video_width).toBe(1280);
      expect(disk.unknown.external).toBe("newer");
      expect(disk.streaming.youtube.key).toBe(SECRET);
      expect(run.allOutput).not.toContain(SECRET);
    } finally {
      run.cleanup();
    }
  });

  test("two rapid edits queue and both commit without losing either", () => {
    const run = runScenario("queued", {
      initial: JSON.stringify(baseConfig(), null, 2) + "\n",
      mode: 0o600,
    });
    try {
      expectSuccess(run);
      expect(run.result.acceptedA).toBe(true);
      expect(run.result.acceptedB).toBe(true);
      expect(run.result.busyAfter).toBe(true);
      expect(run.result.busyFinal).toBe(false);
      expect(run.result.commits).toEqual([
        ["record.record_options.video_width"],
        ["record.record_options.video_height"],
      ]);
      expect(run.result.width).toBe(2560);
      expect(run.result.height).toBe(1440);
      expect(run.result.keep).toEqual({ nested: [1, 2, 3] });
      const disk = run.readConfig();
      expect(disk.record.record_options.video_width).toBe(2560);
      expect(disk.record.record_options.video_height).toBe(1440);
      expect(disk.unknown.unicode).toBe("café 😀");
      expect(disk.streaming.youtube.key).toBe(SECRET);
      expect(statSync(run.configPath).mode & 0o777).toBe(0o600);
      expect(run.allOutput).not.toContain(SECRET);
    } finally {
      run.cleanup();
    }
  });
  test("dynamic monitor runtime choice eDP-1 round-trips while canonical schema stays intact", () => {
    const run = runScenario("runtime_monitor", {
      initial: JSON.stringify(baseConfig(), null, 2) + "\n",
      mode: 0o600,
    });
    try {
      expectSuccess(run);
      expect(run.result.accepted).toBe(true);
      expect(run.result.paths).toEqual(["record.record_options.record_area_option"]);
      expect(run.result.value).toBe("eDP-1");
      expect(run.result.error).toBe("");
      expect(run.result.busy).toBe(false);
      expect(run.result.schemaUnchanged).toBe(true);
      expect(run.result.schemaChoices).toEqual([
        "window",
        "focused",
        "region",
        "focused_monitor",
        "portal",
        "screen",
      ]);
      expect(run.result.schemaDefault).toBe("focused_monitor");
      expect(run.result.schemaLabel).toBe("Capture source");
      expect(run.result.schemaNote).toContain("eDP-1");

      const disk = run.readConfig();
      expect(disk.record.record_options.record_area_option).toBe("eDP-1");
      expect(disk.streaming.youtube.key).toBe(SECRET);
      expect(disk.unknown.unicode).toBe("café 😀");
      expect(statSync(run.configPath).mode & 0o777).toBe(0o600);
      expect(run.allOutput).not.toContain(SECRET);
    } finally {
      run.cleanup();
    }
  });

  test("runtimeChoices reject unavailable/outside/non-dynamic values but keep canonical dynamic choices", () => {
    const run = runScenario("runtime_rules", {
      initial: JSON.stringify(baseConfig(), null, 2) + "\n",
    });
    try {
      expectSuccess(run);
      expect(run.result.rejections.map(r => [r.name, r.ok])).toEqual([
        ["unavailable", false],
        ["outside-authoritative-set", false],
        ["non-dynamic-enum", false],
      ]);
      for (const rejection of run.result.rejections) {
        expect(typeof rejection.error).toBe("string");
        expect(rejection.error.length).toBeGreaterThan(0);
      }
      expect(run.result.acceptedCanonical).toBe(true);
      expect(run.result.paths).toEqual(["record.record_options.record_area_option"]);
      expect(run.result.value).toBe("screen");
      expect(run.result.error).toBe("");
      expect(run.result.busy).toBe(false);
      expect(run.result.schemaUnchanged).toBe(true);
      const disk = run.readConfig();
      expect(disk.record.record_options.record_area_option).toBe("screen");
      expect(disk.streaming.youtube.key).toBe(SECRET);
      expect(run.allOutput).not.toContain(SECRET);
    } finally {
      run.cleanup();
    }
  });

  test("batchEdit carries per-edit runtimeChoices for a dynamic monitor and scalar edit", () => {
    const run = runScenario("runtime_batch", {
      initial: JSON.stringify(baseConfig(), null, 2) + "\n",
      mode: 0o600,
    });
    try {
      expectSuccess(run);
      expect(run.result.accepted).toBe(true);
      expect(run.result.paths).toEqual([
        "record.record_options.record_area_option",
        "record.record_options.video_width",
      ]);
      expect(run.result.value).toBe("eDP-1");
      expect(run.result.width).toBe(2560);
      expect(run.result.error).toBe("");
      expect(run.result.busy).toBe(false);
      expect(run.result.schemaUnchanged).toBe(true);
      const disk = run.readConfig();
      expect(disk.record.record_options.record_area_option).toBe("eDP-1");
      expect(disk.record.record_options.video_width).toBe(2560);
      expect(disk.streaming.youtube.key).toBe(SECRET);
      expect(statSync(run.configPath).mode & 0o777).toBe(0o600);
      expect(run.allOutput).not.toContain(SECRET);
    } finally {
      run.cleanup();
    }
  });
  test("initialize creates first-run config_ui as 0600 empty JSON object only when missing, then edits work", () => {
    const run = runScenario("initialize_first_run", {
      configName: "provisioned/nested/config_ui",
    });
    try {
      expectSuccess(run);
      expect(run.result.before).toEqual({
        missing: true,
        error: "config_ui not found",
        busy: false,
        config: "{}",
      });
      expect(run.result.blocked).toBe(false);
      expect(run.result.blockedError).toContain("not found");
      expect(run.result.blockedBusy).toBe(false);
      expect(run.result.started).toBe(true);
      expect(run.result.busyAfterStart).toBe(true);
      expect(run.result.secondStart).toBe(false);
      expect(run.result.afterInit).toEqual({
        missing: false,
        error: "",
        busy: false,
        config: "{}",
        raw: "{}",
      });
      expect(run.result.accepted).toBe(true);
      expect(run.result.paths).toEqual(["record.record_options.video_width"]);
      expect(run.result.width).toBe(2560);
      expect(run.result.error).toBe("");
      expect(run.result.busy).toBe(false);
      expect(existsSync(run.configPath)).toBe(true);
      expect(statSync(run.configPath).mode & 0o777).toBe(0o600);
      expect(readdirSync(dirname(run.configPath))).toEqual(["config_ui"]);
      expect(run.readConfig()).toEqual({
        record: { record_options: { video_width: 2560 } },
      });
      expect(run.allOutput).not.toContain(SECRET);
    } finally {
      run.cleanup();
    }
  });

  test("initialize never overwrites malformed config_ui", () => {
    const corrupt = "{ not valid json\n";
    const run = runScenario("initialize_existing", {
      initial: corrupt,
      mode: 0o640,
    });
    try {
      expectSuccess(run);
      expect(run.result.before.missing).toBe(false);
      expect(run.result.before.error.length).toBeGreaterThan(0);
      expect(run.result.started).toBe(false);
      expect(run.result.busyAfterStart).toBe(false);
      expect(run.result.missing).toBe(false);
      expect(run.result.error.length).toBeGreaterThan(0);
      expect(run.result.busy).toBe(false);
      expect(run.result.commits).toEqual([]);
      expect(run.result.config).toEqual({});
      expect(statSync(run.configPath).mode & 0o777).toBe(0o640);
      expect(run.readRaw()).toBe(corrupt);
    } finally {
      run.cleanup();
    }
  });

  test("initialize never overwrites an existing valid config_ui", () => {
    const raw = JSON.stringify(baseConfig(), null, 2) + "\n";
    const run = runScenario("initialize_existing", {
      initial: raw,
      mode: 0o600,
    });
    try {
      expectSuccess(run);
      expect(run.result.before).toEqual({
        missing: false,
        error: "",
        busy: false,
        commits: 0,
      });
      expect(run.result.started).toBe(false);
      expect(run.result.busyAfterStart).toBe(false);
      expect(run.result.missing).toBe(false);
      expect(run.result.error).toBe("");
      expect(run.result.busy).toBe(false);
      expect(run.result.commits).toEqual([]);
      expect(run.result.config.record.record_options.video_width).toBe(1920);
      expect(statSync(run.configPath).mode & 0o777).toBe(0o600);
      expect(run.readRaw()).toBe(raw);
    } finally {
      run.cleanup();
    }
  });

  test("initialize never overwrites or claims missing for an unreadable config_ui", () => {
    const existing = '{"x":1}\n';
    const run = runScenario("initialize_existing", {
      initial: existing,
      mode: 0o000,
    });
    try {
      expectSuccess(run);
      expect(run.result.before.missing).toBe(false);
      expect(run.result.before.error.length).toBeGreaterThan(0);
      expect(run.result.started).toBe(false);
      expect(run.result.missing).toBe(false);
      expect(run.result.error.length).toBeGreaterThan(0);
      expect(run.result.busy).toBe(false);
      expect(run.result.commits).toEqual([]);
      expect(statSync(run.configPath).mode & 0o777).toBe(0);
      chmodSync(run.configPath, 0o600);
      expect(run.readRaw()).toBe(existing);
    } finally {
      run.cleanup();
    }
  });

  test("no-clobber initializer preserves a concurrently existing config_ui", () => {
    const existing = JSON.stringify({
      record: { record_options: { video_width: 1440 } },
      external: { keep: true },
    }, null, 2) + "\n";
    const run = runScenario("init_no_clobber", {
      initial: existing,
      mode: 0o640,
    });
    try {
      expectSuccess(run);
      expect(run.result.exitCode).toBe(75);
      expect(run.result.exitStatus).toBe(0);
      expect(statSync(run.configPath).mode & 0o777).toBe(0o640);
      expect(readdirSync(run.dir).sort()).toEqual(["config_ui"]);
      expect(run.readRaw()).toBe(existing);
    } finally {
      run.cleanup();
    }
  });
});

function optionsBaseName(run) {
  return run.configPath.split("/").pop();
}
