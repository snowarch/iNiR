import { test, expect, describe } from "bun:test";
import { createRequire } from "module";
import { mkdtempSync, mkdirSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";

const require = createRequire(import.meta.url);
const RH = require("../modules/shared/overlay/recorder/recorderHotkeys.js");
const root = join(dirname(fileURLToPath(import.meta.url)), "..");
const schema = JSON.parse(readFileSync(join(root, "modules/shared/overlay/recorder/schema.json"), "utf8"));

function tempConfig(files) {
    const dir = mkdtempSync(join(tmpdir(), "inir-recorder-hotkeys-"));
    const niri = join(dir, ".config", "niri");
    mkdirSync(join(niri, "config.d"), { recursive: true });
    for (const [path, content] of Object.entries(files)) {
        const full = join(niri, path);
        mkdirSync(dirname(full), { recursive: true });
        writeFileSync(full, content);
    }
    return dir;
}

function treeFor(dir, home = "/home/tester") {
    return RH.readConfigTree({
        readFile(path) {
            try { return { ok: true, text: readFileSync(path, "utf8") }; }
            catch (error) { return { ok: false, error: String(error) }; }
        }
    }, home, join(dir, ".config"));
}

describe("recorder hotkey catalog", () => {
    test("covers every keyboard hotkey in the recorder schema", () => {
        const schemaPaths = schema.entries.filter(entry => entry.type === "hotkey").map(entry => entry.path).sort();
        expect(RH.CATALOG.map(entry => entry.path).sort()).toEqual(schemaPaths);
        for (const entry of RH.CATALOG) {
            expect(schema.hotkey_defaults[entry.path]).toEqual(entry.defaultHotkey);
            expect(RH.actionIdForPath(entry.path)).toBe(entry.id);
        }
    });

    test("writes only a direct inir ipc recorder action command", () => {
        expect(RH.actionCommand("record")).toBe('spawn "inir" "ipc" "recorder" "action" "record"');
        expect(RH.actionCommand("nope")).toBe(null);
        expect(RH.ownedActionId('spawn "inir" "ipc" "recorder" "action" "record";')).toBe("record");
        expect(RH.ownedActionId('spawn "inir" "ipc" "recorder" "action" "record" extra')).toBe(null);
        expect(RH.ownedActionId('spawn "other" "recorder" "action" "record";')).toBe(null);
        expect(RH.ownedActionId('spawn "inir" "ipc" "recorder" "status";')).toBe(null);
    });

    test("default shortcuts become valid niri chords without importing them", () => {
        const chords = Object.fromEntries(RH.CATALOG.map(entry => [entry.id, RH.chordFromHotkey(entry.defaultHotkey)]));
        expect(chords.record.chord).toBe("Alt+F9");
        expect(chords.pause.chord).toBe("Alt+F7");
        expect(chords.screenshot.chord).toBe("Print");
        expect(chords.screenshotRegion.chord).toBe("Ctrl+Print");
        expect(chords.replay.chord).toBe("Alt+Shift+F10");
        expect(chords.stream.chord).toBe("Alt+F8");
    });

    test("rejects unmodified letters and keycode-only values", () => {
        expect(RH.chordFromHotkey({ key: 1, modifiers: 0, keycode: -1 }).ok).toBe(false);
        expect(RH.chordFromHotkey({ key: 0, modifiers: 4, keycode: 30 }).ok).toBe(false);
        expect(RH.hotkeyFromChord("Alt+F9", "Super")).toEqual({ key: 94, modifiers: 16, keycode: -1 });
        expect(RH.hotkeyFromChord("Print", "Super")).toEqual({ key: 102, modifiers: 0, keycode: -1 });
    });
});

describe("niri chord normalization", () => {
    test("normalizes Mod, modifier order and case", () => {
        const mod = RH.parseChord("Mod+Shift+minus", "Super");
        expect(mod.ok).toBe(true);
        expect(mod.display).toBe("Shift+Super+Minus");
        expect(mod.matchKey).toBe("SHIFT+SUPER+MINUS");
        expect(RH.parseChord("Super+Ctrl+Alt+Shift+F12", "Super").display).toBe("Ctrl+Alt+Shift+Super+F12");
        expect(RH.parseChord("Ctrl+Print", "Super").matchKey).toBe("CTRL+PRINT");
        expect(RH.parseChord("Mod+G", "Super").matchKey).toBe("SUPER+G");
        expect(RH.parseChord("Super+G", "Super").matchKey).toBe("SUPER+G");
    });

    test("honours a non-default niri mod-key and rejects invalid shortcuts", () => {
        expect(RH.parseChord("Mod+G", "Alt").display).toBe("Alt+G");
        expect(RH.normalizeModKey("Super")).toEqual({ ok: true, value: "Super" });
        expect(RH.normalizeModKey("Bogus").ok).toBe(false);
        expect(RH.parseChord("Mod+", "Super").ok).toBe(false);
        expect(RH.parseChord("Mod+A+B", "Super").ok).toBe(false);
        expect(RH.parseChord("Bogus+G", "Super").ok).toBe(false);
        expect(RH.parseChord("Mod+Shift+Func", "Super").ok).toBe(false);
    });
});

describe("niri config scanning", () => {
    test("reads binds from every include, including nested binds and raw strings", () => {
        const dir = tempConfig({
            "config.kdl": [
                'mod-key "Super"',
                'include "config.d/70-binds.kdl"',
                'include "config.d/90-user-extra.kdl"',
                "window-rule {",
                '    match app-id=r#"^(inir|org\\.quickshell)$"#',
                "}",
            ].join("\n"),
            "config.d/70-binds.kdl": [
                "binds {",
                "    Mod+G { spawn \"inir\" \"overlay\" \"toggle\"; }",
                "    // Mod+Alt+X { spawn \"commented\"; }",
                "    Mod+Alt+Y repeat=false { spawn \"one\"; }",
                "}",
                "recent-windows {",
                "    binds {",
                "        Alt+Tab { next-window; }",
                "    }",
                "}",
            ].join("\n"),
            "config.d/90-user-extra.kdl": "binds {\n    Super+E { spawn \"nautilus\"; }\n}\n",
        });
        const tree = treeFor(dir);
        expect(tree.ok).toBe(true);
        expect(tree.modKey).toBe("Super");
        expect(tree.files).toHaveLength(3);
        expect(tree.binds.map(bind => bind.matchKey)).toEqual([
            "SUPER+G",
            "ALT+SUPER+Y",
            "ALT+TAB",
            "SUPER+E",
        ]);
        expect(tree.binds.some(bind => bind.chord === "Alt+Super+X")).toBe(false);
        rmSync(dir, { recursive: true, force: true });
    });

    test("finds duplicate chords in any included file", () => {
        const dir = tempConfig({
            "config.kdl": 'include "config.d/70-binds.kdl"\ninclude "config.d/90-user-extra.kdl"\n',
            "config.d/70-binds.kdl": "binds {\n    Print { screenshot; }\n}\n",
            "config.d/90-user-extra.kdl": "binds {\n    Print { spawn \"custom\"; }\n}\n",
        });
        const tree = treeFor(dir);
        expect(tree.ok).toBe(true);
        expect(tree.binds.filter(bind => bind.matchKey === "PRINT")).toHaveLength(2);
        const collision = RH.findChordCollision(tree, RH.parseChord("Print", "Super"));
        expect(collision.matchKey).toBe("PRINT");
        rmSync(dir, { recursive: true, force: true });
    });

    test("fails closed instead of guessing layouts it cannot read", () => {
        for (const [files, pattern] of [
            [{ "config.kdl": 'include "config.d/missing.kdl"\n' }, /missing\.kdl/],
            [{ "config.kdl": 'include "config.d/*.kdl"\n' }, /Wildcard include/],
            [{ "config.kdl": "binds {\n    Mod+G\n}\n" }, /without a body/],
            [{ "config.kdl": "binds {\n    Mod+G { spawn \"x\"; }\n}\n/- remove\n" }, /slashdash/],
            [{ "config.kdl": 'include "config.d/a.kdl"\ninclude "config.d/b.kdl"\n', "config.d/a.kdl": 'mod-key "Super"\n', "config.d/b.kdl": 'mod-key "Alt"\n' }, /Conflicting niri mod-key/],
        ]) {
            const dir = tempConfig(files);
            const tree = treeFor(dir);
            expect(tree.ok).toBe(false);
            expect(tree.error).toMatch(pattern);
            rmSync(dir, { recursive: true, force: true });
        }
    });
});

describe("recorder hotkey state", () => {
    const getBinds = {
        binds: [
            { key_combo: "Alt+F9", action_raw: 'spawn "inir" "ipc" "recorder" "action" "record";', commented: false, line_number: 10 },
            { key_combo: "Print", action_raw: "screenshot;", commented: false, line_number: 267 },
            { key_combo: "Mod+Alt+X", action_raw: 'spawn "other";', commented: true, line_number: 300 },
        ],
    };
    const tree = {
        ok: true,
        modKey: "Super",
        binds: [
            { chord: "Alt+F9", matchKey: "ALT+F9", key: "F9", modifiers: ["Alt"], file: "70-binds.kdl", line: 10 },
            { chord: "Print", matchKey: "PRINT", key: "Print", modifiers: [], file: "70-binds.kdl", line: 267 },
        ],
    };
    const config = { record: { start_stop_hotkey: { key: 94, modifiers: 16, keycode: -1 } } };

    test("treats only its exact action command as owned", () => {
        const live = RH.liveBindsFromGetBinds(getBinds, "Super");
        expect(live.record.chord).toBe("Alt+F9");
        expect(live.record.rawChord).toBe("Alt+F9");
        expect(Object.keys(live)).toEqual(["record"]);
    });

    test("reports the Print collision from the real niri bind set", () => {
        const treeWithPrint = {
            ok: true,
            modKey: "Super",
            binds: [
                { chord: "Print", matchKey: "PRINT", key: "Print", modifiers: [], file: "70-binds.kdl", line: 267 },
            ],
        };
        const bindings = RH.mapBindings(config, getBinds, treeWithPrint, "Super");
        expect(bindings["record.start_stop_hotkey"].owned).toBe(true);
        expect(bindings["record.start_stop_hotkey"].conflict).toBe(null);
        expect(bindings["screenshot.take_screenshot_hotkey"].conflict.chord).toBe("Print");
        expect(bindings["screenshot.take_screenshot_hotkey"].chord).toBe("Print");
        expect(bindings["record.pause_unpause_hotkey"].owned).toBe(false);
    });

    test("owned shortcut value follows the live niri binding, not stale config", () => {
        const staleConfig = { record: { start_stop_hotkey: { key: 95, modifiers: 17, keycode: -1 } } };
        const bindings = RH.mapBindings(staleConfig, getBinds, tree, "Super");
        expect(bindings["record.start_stop_hotkey"].owned).toBe(true);
        expect(bindings["record.start_stop_hotkey"].value).toEqual({ key: 94, modifiers: 16, keycode: -1 });
    });
});
