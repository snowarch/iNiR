import { test, expect, describe } from "bun:test";
import { spawnSync } from "node:child_process";
import { copyFileSync, existsSync, mkdtempSync, readFileSync, readdirSync, rmSync, writeFileSync } from "node:fs";
import { homedir, tmpdir } from "node:os";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";

const root = join(dirname(fileURLToPath(import.meta.url)), "..");
const harness = join(dirname(fileURLToPath(import.meta.url)), "persistent-harness.qml");
const fixtureDir = join(dirname(fileURLToPath(import.meta.url)), "fixtures/persistent");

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

function runScenario(name) {
  const dir = mkdtempSync(join(tmpdir(), "persistent-"));
  for (const file of ["Directories.qml", "TestFileView.qml", "qmldir"]) {
    copyFileSync(join(fixtureDir, file), join(dir, file));
  }
  const persistent = readFileSync(join(root, "modules/common/Persistent.qml"), "utf8")
    .replace(/^pragma Singleton\n/m, "")
    .replace(/^    FileView \{$/m, "    TestFileView {");
  writeFileSync(join(dir, "PersistentTest.qml"), persistent);
  const proc = spawnSync(findQs(), ["-p", harness], {
    encoding: "utf8",
    timeout: 15000,
    env: {
      ...process.env,
      QT_QPA_PLATFORM: "offscreen",
      PP_SCENARIO: name,
      PP_DIR: dir,
    },
  });
  const allOutput = String(proc.stdout || "") + String(proc.stderr || "");
  const results = [];
  for (const line of allOutput.split(/\r?\n/)) {
    const marker = line.indexOf("PPRESULT ");
    if (marker === -1) continue;
    try {
      results.push(JSON.parse(line.slice(marker + "PPRESULT ".length)));
    } catch {}
  }
  const result = results.length > 0 ? results[results.length - 1] : null;
  return {
    proc,
    result,
    allOutput,
    cleanup: () => rmSync(dir, { recursive: true, force: true }),
  };
}

function expectSuccess(run) {
  expect(run.proc.error).toBeUndefined();
  expect(run.result).not.toBeNull();
  expect(run.result?.fatal).toBeUndefined();
}

describe("Persistent write serialization", () => {
  test("re-writes an edit made while a save is in flight", () => {
    const run = runScenario("save_in_flight");
    try {
      expectSuccess(run);
      expect(run.result?.scenario).toBe("save_in_flight");
      expect(run.result?.pin_via_adapter).toBe(false);
      expect(run.result?.title).toBe("edited during save");
      expect(run.result?.writeAdapterCalls).toBe(1);
      expect(run.result?.setTextCalls).toBe(1);
      expect(run.result?.reloadCalls).toBe(0);
    } finally {
      run.cleanup();
    }
  });

  test("flushes an edit made during a failed save and runs the pending reload after it", () => {
    const run = runScenario("failed_save_reload");
    try {
      expectSuccess(run);
      expect(run.result?.scenario).toBe("failed_save_reload");
      expect(run.result?.writeAdapterCalls).toBe(1);
      expect(run.result?.setTextCalls).toBe(1);
      expect(run.result?.reloadCalls).toBe(1);
    } finally {
      run.cleanup();
    }
  });

  test("releases the in-flight state and reloads after a failed save without pending edits", () => {
    const run = runScenario("failed_save_only");
    try {
      expectSuccess(run);
      expect(run.result?.scenario).toBe("failed_save_only");
      expect(run.result?.writeAdapterCalls).toBe(1);
      expect(run.result?.setTextCalls).toBe(0);
      expect(run.result?.reloadCalls).toBe(1);
    } finally {
      run.cleanup();
    }
  });
});
