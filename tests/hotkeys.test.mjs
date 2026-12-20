import { test, expect, describe } from "bun:test";
import { createRequire } from "node:module";
import { readFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";

const require = createRequire(import.meta.url);
const root = join(dirname(fileURLToPath(import.meta.url)), "..");
const hotkeys = require("../modules/shared/overlay/recorder/hotkeys.js");

describe("modifier bits", () => {
  test("match HOTKEY_MOD constants in GlobalHotkeys.hpp", () => {
    expect(hotkeys.MOD_LSHIFT).toBe(1);
    expect(hotkeys.MOD_RSHIFT).toBe(2);
    expect(hotkeys.MOD_LCTRL).toBe(4);
    expect(hotkeys.MOD_RCTRL).toBe(8);
    expect(hotkeys.MOD_LALT).toBe(16);
    expect(hotkeys.MOD_RALT).toBe(32);
    expect(hotkeys.MOD_LSUPER).toBe(64);
    expect(hotkeys.MOD_RSUPER).toBe(128);
  });
});

describe("modifiersFromFlags", () => {
  test("maps plain flags to left modifiers by default", () => {
    expect(hotkeys.modifiersFromFlags(null)).toBe(0);
    expect(hotkeys.modifiersFromFlags({})).toBe(0);
    expect(hotkeys.modifiersFromFlags({ ctrl: true })).toBe(4);
    expect(hotkeys.modifiersFromFlags({ shift: true })).toBe(1);
    expect(hotkeys.modifiersFromFlags({ alt: true })).toBe(16);
    expect(hotkeys.modifiersFromFlags({ super: true })).toBe(64);
    expect(hotkeys.modifiersFromFlags({ ctrl: true, shift: true, alt: true, super: true })).toBe(85);
  });

  test("uses right modifiers with right:true, explicit right flags, or string values", () => {
    expect(hotkeys.modifiersFromFlags({ ctrl: true, right: true })).toBe(8);
    expect(hotkeys.modifiersFromFlags({ shift: true, alt: true, right: true })).toBe(34);
    expect(hotkeys.modifiersFromFlags({ super: true, right: true })).toBe(128);
    expect(hotkeys.modifiersFromFlags({ ctrl: true, left: true })).toBe(4);
    expect(hotkeys.modifiersFromFlags({ rightCtrl: true })).toBe(8);
    expect(hotkeys.modifiersFromFlags({ leftCtrl: true, rightShift: true, rightAlt: true })).toBe(4 | 2 | 32);
    expect(hotkeys.modifiersFromFlags({ ctrl: true, rightCtrl: true })).toBe(8);
    expect(hotkeys.modifiersFromFlags({ ctrl: "right" })).toBe(8);
    expect(hotkeys.modifiersFromFlags({ ctrl: true, left: true, right: true })).toBe(4 | 8);
  });
});

describe("evdevKeyName", () => {
  test("maps letters, digits and function keys like mgl key_to_string", () => {
    expect(hotkeys.evdevKeyName(20)).toBe("T");
    expect(hotkeys.evdevKeyName(22)).toBe("U");
    expect(hotkeys.evdevKeyName(30)).toBe("A");
    expect(hotkeys.evdevKeyName(44)).toBe("Z");
    expect(hotkeys.evdevKeyName(2)).toBe("1");
    expect(hotkeys.evdevKeyName(10)).toBe("9");
    expect(hotkeys.evdevKeyName(11)).toBe("0");
    expect(hotkeys.evdevKeyName(59)).toBe("F1");
    expect(hotkeys.evdevKeyName(67)).toBe("F9");
    expect(hotkeys.evdevKeyName(68)).toBe("F10");
    expect(hotkeys.evdevKeyName(87)).toBe("F11");
    expect(hotkeys.evdevKeyName(88)).toBe("F12");
    expect(hotkeys.evdevKeyName(99)).toBe("PrintScreen");
  });

  test("maps navigation, punctuation, modifiers and numpad", () => {
    expect(hotkeys.evdevKeyName(57)).toBe("Space");
    expect(hotkeys.evdevKeyName(15)).toBe("Tab");
    expect(hotkeys.evdevKeyName(1)).toBe("Escape");
    expect(hotkeys.evdevKeyName(14)).toBe("Backspace");
    expect(hotkeys.evdevKeyName(111)).toBe("Delete");
    expect(hotkeys.evdevKeyName(110)).toBe("Insert");
    expect(hotkeys.evdevKeyName(102)).toBe("Home");
    expect(hotkeys.evdevKeyName(107)).toBe("End");
    expect(hotkeys.evdevKeyName(104)).toBe("PageUp");
    expect(hotkeys.evdevKeyName(109)).toBe("PageDown");
    expect(hotkeys.evdevKeyName(103)).toBe("Up");
    expect(hotkeys.evdevKeyName(105)).toBe("Left");
    expect(hotkeys.evdevKeyName(106)).toBe("Right");
    expect(hotkeys.evdevKeyName(108)).toBe("Down");
    expect(hotkeys.evdevKeyName(12)).toBe("-");
    expect(hotkeys.evdevKeyName(13)).toBe("=");
    expect(hotkeys.evdevKeyName(26)).toBe("[");
    expect(hotkeys.evdevKeyName(27)).toBe("]");
    expect(hotkeys.evdevKeyName(43)).toBe("\\");
    expect(hotkeys.evdevKeyName(39)).toBe(";");
    expect(hotkeys.evdevKeyName(40)).toBe("'");
    expect(hotkeys.evdevKeyName(41)).toBe("`");
    expect(hotkeys.evdevKeyName(51)).toBe(",");
    expect(hotkeys.evdevKeyName(52)).toBe(".");
    expect(hotkeys.evdevKeyName(53)).toBe("/");
    expect(hotkeys.evdevKeyName(29)).toBe("Left Ctrl");
    expect(hotkeys.evdevKeyName(42)).toBe("Left Shift");
    expect(hotkeys.evdevKeyName(56)).toBe("Left Alt");
    expect(hotkeys.evdevKeyName(125)).toBe("Left System");
    expect(hotkeys.evdevKeyName(97)).toBe("Right Ctrl");
    expect(hotkeys.evdevKeyName(54)).toBe("Right Shift");
    expect(hotkeys.evdevKeyName(100)).toBe("Right Alt");
    expect(hotkeys.evdevKeyName(126)).toBe("Right System");
    expect(hotkeys.evdevKeyName(55)).toBe("Numpad *");
    expect(hotkeys.evdevKeyName(74)).toBe("Numpad -");
    expect(hotkeys.evdevKeyName(78)).toBe("Numpad +");
    expect(hotkeys.evdevKeyName(83)).toBe("Numpad .");
    expect(hotkeys.evdevKeyName(98)).toBe("Numpad /");
    expect(hotkeys.evdevKeyName(96)).toBe("Numpad enter");
  });

  test("uses Key N for unknown keycodes", () => {
    expect(hotkeys.evdevKeyName(69)).toBe("Key 69");
    expect(hotkeys.evdevKeyName(200)).toBe("Key 200");
    expect(hotkeys.evdevKeyName(0)).toBe("Key 0");
  });
});

describe("formatHotkey", () => {
  test("formats default hotkeys and empty cleared hotkeys", () => {
    expect(hotkeys.formatHotkey({ key: 94, modifiers: 16, keycode: -1 })).toBe("Left Alt + F9");
    expect(hotkeys.formatHotkey({ key: 102, modifiers: 0, keycode: -1 })).toBe("PrintScreen");
    expect(hotkeys.formatHotkey({ key: 0, modifiers: 0, keycode: -1 })).toBe("");
    expect(hotkeys.formatHotkey({ key: 0, modifiers: 0, keycode: 0 })).toBe("");
    expect(hotkeys.formatHotkey(null)).toBe("");
    expect(hotkeys.formatHotkey(undefined)).toBe("");
  });

  test("orders all modifier pairs per hotkey_modifiers_to_mgl_keys", () => {
    expect(hotkeys.formatHotkey({ key: 94, modifiers: 255, keycode: -1 })).toBe(
      "Left Ctrl + Left Shift + Left Alt + Left System + Right Ctrl + Right Shift + Right Alt + Right System + F9"
    );
    expect(hotkeys.formatHotkey({ key: 95, modifiers: 16 | 1, keycode: -1 })).toBe("Left Shift + Left Alt + F10");
    expect(hotkeys.formatHotkey({ key: 0, modifiers: 8 | 32, keycode: 30 })).toBe("Right Ctrl + Right Alt + A");
  });

  test("supports compact separators and keycode-only fallback", () => {
    expect(hotkeys.formatHotkey({ key: 94, modifiers: 16, keycode: -1 }, false)).toBe("Left Alt+F9");
    expect(hotkeys.formatHotkey({ key: 0, modifiers: 4, keycode: 30 })).toBe("Left Ctrl + A");
    expect(hotkeys.formatHotkey({ key: 0, modifiers: 0, keycode: 57 })).toBe("Space");
    expect(hotkeys.formatHotkey({ key: 0, modifiers: 4, keycode: 69 })).toBe("Left Ctrl + Key 69");
    expect(hotkeys.formatHotkey({ key: 0, modifiers: 4, keycode: 99 })).toBe("Left Ctrl + PrintScreen");
  });

  test("prefers logical mgl key name when present, matching ConfigHotkey::to_string", () => {
    expect(hotkeys.formatHotkey({ key: 94, modifiers: 16, keycode: 30 })).toBe("Left Alt + F9");
  });
});

describe("pinned MGL source parity", () => {
  const referenceRoot = process.env.GSR_UI_SOURCE ?? join(root, "reference/ui-src");
  const keyC = readFileSync(join(referenceRoot, "depends/mglpp/depends/mgl/src/window/key.c"), "utf8");
  const keyH = readFileSync(join(referenceRoot, "depends/mglpp/depends/mgl/include/mgl/window/key.h"), "utf8");
  const eventCodes = readFileSync("/usr/include/linux/input-event-codes.h", "utf8");
  const evdev = {};
  for (const line of eventCodes.split("\n")) {
    const match = line.match(/^#define\s+(KEY_[A-Z0-9_]+)\s+(0x[0-9a-fA-F]+|\d+)/);
    if (match) evdev[match[1]] = parseInt(match[2], match[2].toLowerCase().startsWith("0x") ? 16 : 10);
  }

  test("names and evdev map mirror mgl_key_to_string and mgl_evdev_keycode_map", () => {
    const enumBody = keyH.match(/typedef enum[^{]*\{([\s\S]*?)\}\s*mgl_key/)[1];
    const enumNames = enumBody.split("\n")
      .map(line => line.replace(/\/\/.*$/, "").trim().replace(/,$/, ""))
      .filter(line => line && !line.startsWith("/*") && !line.startsWith("*"))
      .filter(name => name !== "__MGL_NUM_KEYS__");
    const caseNames = {};
    for (const line of keyC.split("\n")) {
      const match = line.match(/case\s+(MGL_KEY_[A-Z0-9_]+)\s*:\s*return\s+("(?:[^"\\]|\\.)*")\s*;/);
      if (match) caseNames[match[1]] = JSON.parse(match[2]);
    }
    expect(enumNames.length).toBe(hotkeys.MGL_KEY_NAMES.length);
    expect(hotkeys.MGL_KEY_NAMES).toEqual(enumNames.map(name => caseNames[name] ?? ""));
    const mapBody = keyC.match(/mgl_evdev_keycode_map\[\]\s*=\s*\{([\s\S]*?)\};/)[1];
    const expected = {};
    for (const match of mapBody.matchAll(/\{\s*(KEY_[A-Z0-9_]+)\s*,\s*(MGL_KEY_[A-Z0-9_]+)\s*\}/g)) {
      expected[evdev[match[1]]] = enumNames.indexOf(match[2]);
    }
    expect(hotkeys.EVDEV_TO_MGL).toEqual(expected);
  });
});

describe("focused chord capture helpers", () => {
  test("reads Qt modifier masks and side-specific evdev modifier bits", () => {
    expect(hotkeys.modifiersFromQtFlags(0)).toBe(0);
    expect(hotkeys.modifiersFromQtFlags(0x02000000)).toBe(1);
    expect(hotkeys.modifiersFromQtFlags(0x04000000)).toBe(4);
    expect(hotkeys.modifiersFromQtFlags(0x08000000)).toBe(16);
    expect(hotkeys.modifiersFromQtFlags(0x10000000)).toBe(64);
    expect(hotkeys.modifiersFromQtFlags(0x1e000000)).toBe(1 | 4 | 16 | 64);
    expect(hotkeys.modifierBitFromEvdev(29)).toBe(4);
    expect(hotkeys.modifierBitFromEvdev(97)).toBe(8);
    expect(hotkeys.modifierBitFromEvdev(42)).toBe(1);
    expect(hotkeys.modifierBitFromEvdev(54)).toBe(2);
    expect(hotkeys.modifierBitFromEvdev(56)).toBe(16);
    expect(hotkeys.modifierBitFromEvdev(100)).toBe(32);
    expect(hotkeys.modifierBitFromEvdev(125)).toBe(64);
    expect(hotkeys.modifierBitFromEvdev(126)).toBe(128);
    expect(hotkeys.modifierBitFromEvdev(30)).toBe(0);
  });

  test("converts Wayland nativeScanCode (xkb keycode = evdev + 8) without guessing", () => {
    expect(hotkeys.evdevFromNativeScanCode(37)).toBe(29);
    expect(hotkeys.evdevFromNativeScanCode(38)).toBe(30);
    expect(hotkeys.evdevFromNativeScanCode(67)).toBe(59);
    expect(hotkeys.evdevFromNativeScanCode(105)).toBe(97);
    expect(hotkeys.evdevFromNativeScanCode(8)).toBe(0);
    expect(hotkeys.evdevFromNativeScanCode(0)).toBe(0);
    expect(hotkeys.evdevFromNativeScanCode(undefined)).toBe(0);
  });

  test("keeps held side-correct modifiers and fills missing groups from Qt flags", () => {
    expect(hotkeys.resolveModifiers(8, 0x04000000)).toBe(8);
    expect(hotkeys.resolveModifiers(0, 0x04000000)).toBe(4);
    expect(hotkeys.resolveModifiers(4, 0x06000000)).toBe(5);
    expect(hotkeys.resolveModifiers(8, 0x06000000)).toBe(9);
    expect(hotkeys.resolveModifiers(2, 0x02000000)).toBe(2);
  });

  test("builds GSR chords from physical key events and rejects missing or invalid codes", () => {
    expect(hotkeys.chordFromKeyEvent({ nativeScanCode: 38, modifiers: 0x04000000 }, 4)).toEqual({
      ok: true, chord: { key: 1, modifiers: 4, keycode: 30 }
    });
    expect(hotkeys.chordFromKeyEvent({ nativeScanCode: 30 + 8, modifiers: 0x08000000 }, 32)).toEqual({
      ok: true, chord: { key: 1, modifiers: 32, keycode: 30 }
    });
    expect(hotkeys.chordFromKeyEvent({ nativeScanCode: 2 + 8, modifiers: 0x02000000 }, 2)).toEqual({
      ok: true, chord: { key: 28, modifiers: 2, keycode: 2 }
    });
    const missing = hotkeys.chordFromKeyEvent({ nativeScanCode: 0, modifiers: 0 }, 0);
    expect(missing.ok).toBe(false);
    expect(missing.error).toContain("no physical scan code");
    expect(missing.chord).toBeUndefined();
    const tooHigh = hotkeys.chordFromKeyEvent({ nativeScanCode: 8 + 256, modifiers: 0 }, 0);
    expect(tooHigh.ok).toBe(false);
    expect(tooHigh.error).toContain("evdev keycode range");
    const bare = hotkeys.chordFromKeyEvent({ nativeScanCode: 38, modifiers: 0 }, 0);
    expect(bare.ok).toBe(false);
    expect(bare.error).toContain("Alpha-numerical");
    const bareF1 = hotkeys.chordFromKeyEvent({ nativeScanCode: 59 + 8, modifiers: 0 }, 0);
    expect(bareF1).toEqual({ ok: true, chord: { key: hotkeys.evdevToMgl(59), modifiers: 0, keycode: 59 } });
    expect(hotkeys.clearedHotkey()).toEqual({ key: 0, modifiers: 0, keycode: -1 });
  });

  test("formats side-aware and side-free modifier names", () => {
    expect(hotkeys.formatHotkey({ key: 94, modifiers: 8 | 2, keycode: -1 }, true, true)).toBe(
      "Right Ctrl + Right Shift + F9"
    );
    expect(hotkeys.formatHotkey({ key: 94, modifiers: 8 | 2, keycode: -1 }, true, false)).toBe(
      "Ctrl + Shift + F9"
    );
  });

  test("conflicts follow hotkeys_conflict over legacy logical keys and physical keycodes", () => {
    const leftAlt = 16;
    expect(hotkeys.hotkeysConflict(
      { key: 94, modifiers: leftAlt, keycode: -1 },
      { key: 94, modifiers: leftAlt, keycode: 67 }
    )).toBe(true);
    expect(hotkeys.hotkeysConflict(
      { key: 26, modifiers: leftAlt, keycode: -1 },
      { key: 102, modifiers: leftAlt, keycode: 26 }
    )).toBe(false);
    expect(hotkeys.hotkeysConflict(
      { key: 5, modifiers: 4, keycode: 30 },
      { key: 19, modifiers: 4, keycode: 30 }
    )).toBe(true);
    expect(hotkeys.hotkeysConflict(
      { key: 0, modifiers: 4, keycode: 30 },
      { key: 19, modifiers: 4, keycode: 30 }
    )).toBe(true);
    expect(hotkeys.hotkeysConflict(
      { key: 94, modifiers: leftAlt, keycode: -1 },
      { key: 102, modifiers: leftAlt, keycode: 59 }
    )).toBe(false);
    expect(hotkeys.hotkeysConflict(
      { key: 1, modifiers: 4, keycode: 30 },
      { key: 1, modifiers: 8, keycode: 30 }
    )).toBe(false);
    expect(hotkeys.hotkeysConflict(
      { key: 0, modifiers: 0, keycode: -1 },
      { key: 0, modifiers: 0, keycode: -1 }
    )).toBe(false);
    expect(hotkeys.hotkeysConflict(
      { key: 0, modifiers: 0, keycode: 0 },
      { key: 0, modifiers: 0, keycode: 0 }
    )).toBe(false);
    expect(hotkeys.hotkeysConflict(null, null)).toBe(false);
  });
});

describe("isKeyAllowed", () => {
  test("rejects bare alphanumeric keys by keycode or mgl key", () => {
    for (const keycode of [2, 3, 10, 11, 30, 35, 44]) {
      expect(hotkeys.isKeyAllowed({ key: 0, modifiers: 0, keycode })).toBe(false);
    }
    expect(hotkeys.isKeyAllowed({ key: 1, modifiers: 0, keycode: -1 })).toBe(false);
    expect(hotkeys.isKeyAllowed({ key: 26, modifiers: 0, keycode: -1 })).toBe(false);
    expect(hotkeys.isKeyAllowed({ key: 27, modifiers: 0, keycode: -1 })).toBe(false);
    expect(hotkeys.isKeyAllowed({ key: 36, modifiers: 0, keycode: -1 })).toBe(false);
  });

  test("allows F-keys, PrintScreen, arrows, numpad, navigation and empty hotkeys", () => {
    for (const keycode of [59, 67, 68, 87, 88, 99, 103, 105, 106, 108, 71, 79, 96, 1, 15, 57, 110, 111, 69, 200]) {
      expect(hotkeys.isKeyAllowed({ key: 0, modifiers: 0, keycode })).toBe(true);
    }
    expect(hotkeys.isKeyAllowed({ key: 94, modifiers: 0, keycode: -1 })).toBe(true);
    expect(hotkeys.isKeyAllowed({ key: 0, modifiers: 0, keycode: -1 })).toBe(true);
    expect(hotkeys.isKeyAllowed({ key: 0, modifiers: 0, keycode: 0 })).toBe(true);
    expect(hotkeys.isKeyAllowed(null)).toBe(true);
    expect(hotkeys.isKeyAllowed(undefined)).toBe(true);
  });

  test("allows any alphanumeric with a modifier", () => {
    expect(hotkeys.isKeyAllowed({ key: 1, modifiers: 4, keycode: 30 })).toBe(true);
    expect(hotkeys.isKeyAllowed({ key: 0, modifiers: 16, keycode: 2 })).toBe(true);
    expect(hotkeys.isKeyAllowed({ key: 27, modifiers: 1, keycode: 11 })).toBe(true);
  });

  test("checks the logical key before the physical fallback like GlobalHotkeysLinux", () => {
    expect(hotkeys.isKeyAllowed({ key: 1, modifiers: 0, keycode: 59 })).toBe(false);
    expect(hotkeys.isKeyAllowed({ key: 94, modifiers: 0, keycode: 30 })).toBe(true);
    expect(hotkeys.isKeyAllowed({ key: 0, modifiers: 0, keycode: 59 })).toBe(true);
    expect(hotkeys.isKeyAllowed({ key: 0, modifiers: 0, keycode: 20 })).toBe(false);
    expect(hotkeys.isKeyAllowed({ key: 0, modifiers: 0, keycode: 22 })).toBe(false);
    expect(hotkeys.isKeyAllowed({ key: 0, modifiers: 0, keycode: 97 })).toBe(true);
  });
});

describe("toGsrHotkey", () => {
  test("normalizes key/modifiers/keycode with key defaulting to 0", () => {
    expect(hotkeys.toGsrHotkey({ keycode: 30, modifiers: 4 })).toEqual({ key: 0, modifiers: 4, keycode: 30 });
    expect(hotkeys.toGsrHotkey({ key: 1, keycode: 30, modifiers: 4 })).toEqual({ key: 1, modifiers: 4, keycode: 30 });
    expect(hotkeys.toGsrHotkey({ keycode: 57, modifiers: 0 })).toEqual({ key: 0, modifiers: 0, keycode: 57 });
    expect(hotkeys.toGsrHotkey({ key: 94, modifiers: 16, keycode: 67 })).toEqual({ key: 94, modifiers: 16, keycode: 67 });
  });

  test("allows cleared representations including GSR-UI's {0,0,-1}", () => {
    expect(hotkeys.toGsrHotkey({ key: 0, modifiers: 0, keycode: -1 })).toEqual({ key: 0, modifiers: 0, keycode: -1 });
    expect(hotkeys.toGsrHotkey({ key: 0, modifiers: 0, keycode: 0 })).toEqual({ key: 0, modifiers: 0, keycode: 0 });
    expect(hotkeys.toGsrHotkey({})).toEqual({ key: 0, modifiers: 0, keycode: -1 });
  });

  test("requires non-negative keycode when modifiers are set and rejects invalid shapes", () => {
    expect(hotkeys.toGsrHotkey({ keycode: -1, modifiers: 4 })).toBeNull();
    expect(hotkeys.toGsrHotkey({ modifiers: 16 })).toBeNull();
    expect(hotkeys.toGsrHotkey({ keycode: -2, modifiers: 0 })).toBeNull();
    expect(hotkeys.toGsrHotkey({ key: -1, modifiers: 0, keycode: 30 })).toBeNull();
    expect(hotkeys.toGsrHotkey({ modifiers: -1, keycode: 30 })).toBeNull();
    expect(hotkeys.toGsrHotkey({ modifiers: 1.5, keycode: 30 })).toBeNull();
    expect(hotkeys.toGsrHotkey({ keycode: 30.5, modifiers: 0 })).toBeNull();
    expect(hotkeys.toGsrHotkey(null)).toBeNull();
    expect(hotkeys.toGsrHotkey([])).toBeNull();
  });
});

describe("joystick hotkeys", () => {
  test("parses valid button combos in canonical ControllerButton order", () => {
    expect(hotkeys.parseJoystickButtons("")).toEqual([]);
    expect(hotkeys.parseJoystickButtons("guide")).toEqual(["guide"]);
    expect(hotkeys.parseJoystickButtons("view")).toEqual(["view"]);
    expect(hotkeys.parseJoystickButtons("share")).toEqual(["share"]);
    expect(hotkeys.parseJoystickButtons("guide+menu")).toEqual(["guide", "menu"]);
    expect(hotkeys.parseJoystickButtons("guide+dpad_down")).toEqual(["guide", "dpad_down"]);
    expect(hotkeys.parseJoystickButtons("dpad_down+guide")).toEqual(["guide", "dpad_down"]);
    expect(hotkeys.parseJoystickButtons("a+guide")).toEqual(["guide", "a"]);
    expect(hotkeys.parseJoystickButtons("a+b")).toEqual(["a", "b"]);
    expect(hotkeys.parseJoystickButtons("guide + dpad_down")).toEqual(["guide", "dpad_down"]);
  });

  test("rejects invalid joystick strings", () => {
    for (const bad of [
      "a", "menu", "dpad_up", "left_bumper",
      "guide+guide", "guide+a+b", "guide+", "+guide", "guide++a", "guide + ", " ",
      "start+guide", "back+a", "guide+unknown", "GUIDE+a"
    ]) {
      expect(hotkeys.parseJoystickButtons(bad)).toBeNull();
    }
    expect(hotkeys.parseJoystickButtons(null)).toBeNull();
    expect(hotkeys.parseJoystickButtons(undefined)).toBeNull();
    expect(hotkeys.parseJoystickButtons(42)).toBeNull();
  });

  test("formats joystick hotkeys with spaced pluses and canonical helper", () => {
    expect(hotkeys.formatJoystick({ buttons: "guide+dpad_down", hold: false })).toBe("guide + dpad_down");
    expect(hotkeys.formatJoystick({ buttons: "dpad_down+guide", hold: true })).toBe("guide + dpad_down");
    expect(hotkeys.formatJoystick({ buttons: "guide+menu", hold: false })).toBe("guide + menu");
    expect(hotkeys.formatJoystick({ buttons: "", hold: false })).toBe("");
    expect(hotkeys.formatJoystick({ buttons: "guide+invalid", hold: false })).toBe("");
    expect(hotkeys.formatJoystick("guide + dpad_up")).toBe("guide + dpad_up");
    expect(hotkeys.formatJoystick(null)).toBe("");
    expect(hotkeys.joystickButtonsString({ buttons: "dpad_down+guide" })).toBe("guide+dpad_down");
    expect(hotkeys.joystickButtonsString({ buttons: "" })).toBe("");
    expect(hotkeys.joystickButtonsString({ buttons: "guide+bad" })).toBe("");
  });
});

describe("DEFAULTS and retired hotkeys", () => {
  test("keyboard defaults match Config::set_hotkeys_to_default with default keycode -1", () => {
    expect(hotkeys.DEFAULTS.keyboard).toEqual({
      "streaming.start_stop_hotkey": { key: 93, modifiers: 16, keycode: -1 },
      "record.start_stop_hotkey": { key: 94, modifiers: 16, keycode: -1 },
      "record.pause_unpause_hotkey": { key: 92, modifiers: 16, keycode: -1 },
      "record.start_stop_region_hotkey": { key: 94, modifiers: 4, keycode: -1 },
      "record.start_stop_window_hotkey": { key: 94, modifiers: 1, keycode: -1 },
      "replay.start_stop_hotkey": { key: 95, modifiers: 17, keycode: -1 },
      "replay.save_hotkey": { key: 95, modifiers: 16, keycode: -1 },
      "replay.save_1_min_hotkey": { key: 96, modifiers: 16, keycode: -1 },
      "replay.save_10_min_hotkey": { key: 97, modifiers: 16, keycode: -1 },
      "screenshot.take_screenshot_hotkey": { key: 102, modifiers: 0, keycode: -1 },
      "screenshot.take_screenshot_region_hotkey": { key: 102, modifiers: 4, keycode: -1 },
      "screenshot.take_screenshot_window_hotkey": { key: 102, modifiers: 1, keycode: -1 },
      "main.show_hide_hotkey": { key: 26, modifiers: 16, keycode: -1 }
    });
  });

  test("joystick defaults match Config::set_joystick_hotkeys_to_default", () => {
    expect(hotkeys.DEFAULTS.joystick).toEqual({
      "main.joystick_toggle_show_hotkey": { buttons: "guide+menu", hold: false },
      "main.joystick_toggle_replay_hotkey": { buttons: "guide+dpad_right", hold: false },
      "main.joystick_save_replay_hotkey": { buttons: "guide+dpad_down", hold: false },
      "main.joystick_save_1_min_replay_hotkey": { buttons: "guide+a", hold: false },
      "main.joystick_save_10_min_replay_hotkey": { buttons: "guide+y", hold: false },
      "main.joystick_toggle_record_hotkey": { buttons: "guide+dpad_left", hold: false },
      "main.joystick_record_pause_unpause_hotkey": { buttons: "", hold: false },
      "main.joystick_stream_start_stop_hotkey": { buttons: "", hold: false },
      "main.joystick_take_screenshot_hotkey": { buttons: "guide+dpad_up", hold: false }
    });
  });

  test("defaultJoystickHotkeys lists every joystick default for reset", () => {
    expect(hotkeys.defaultJoystickHotkeys.length).toBe(9);
    const byPath = {};
    for (const entry of hotkeys.defaultJoystickHotkeys) {
      byPath[entry.path] = { buttons: entry.buttons, hold: entry.hold };
    }
    expect(byPath).toEqual(hotkeys.DEFAULTS.joystick);
  });

  test("retired show/hide hotkey is excluded while still present in defaults", () => {
    expect(hotkeys.RETIRED_HOTKEYS).toEqual(["main.show_hide_hotkey"]);
    expect(hotkeys.DEFAULTS.keyboard["main.show_hide_hotkey"]).toBeDefined();
    expect(Object.keys(hotkeys.DEFAULTS.keyboard).length).toBe(13);
  });
});
