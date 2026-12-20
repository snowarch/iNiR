// Pure helpers for GSR-UI keyboard and controller hotkeys.
// Loads in QML (import "hotkeys.js" as Hotkeys) and in Bun via createRequire.
// Values and names mirror reference/ui-src (Config.cpp, GlobalHotkeys.hpp,
// ControllerHotkeys.cpp, and mglpp/depends/mgl/src/window/key.c).

var MOD_LSHIFT = 1;
var MOD_RSHIFT = 2;
var MOD_LCTRL = 4;
var MOD_RCTRL = 8;
var MOD_LALT = 16;
var MOD_RALT = 32;
var MOD_LSUPER = 64;
var MOD_RSUPER = 128;

var RETIRED_HOTKEYS = ["main.show_hide_hotkey"];

// mgl::Keyboard::Key enum values (Keyboard.hpp) and mgl::Keyboard::key_to_string (key.c).
var MGL_KEY_NAMES = [
    "",
    "A", "B", "C", "D", "E", "F", "G", "H", "I", "J", "K", "L", "M",
    "N", "O", "P", "Q", "R", "S", "T", "U", "V", "W", "X", "Y", "Z",
    "0", "1", "2", "3", "4", "5", "6", "7", "8", "9",
    "Escape",
    "Left Ctrl", "Left Shift", "Left Alt", "Left System",
    "Right Ctrl", "Right Shift", "Right Alt", "Right System",
    "Menu",
    "[", "]", ";", ",", ".", "'", "/", "\\", "~", "=", "-",
    "Space", "Enter", "Backspace", "Tab",
    "PageUp", "PageDown", "End", "Home", "Insert", "Delete",
    "Add", "Subtract", "Multiply", "Divide",
    "Left", "Right", "Up", "Down",
    "Numpad0", "Numpad1", "Numpad2", "Numpad3", "Numpad4",
    "Numpad5", "Numpad6", "Numpad7", "Numpad8", "Numpad9",
    "F1", "F2", "F3", "F4", "F5", "F6", "F7", "F8", "F9", "F10", "F11", "F12",
    "F13", "F14", "F15",
    "Pause", "PrintScreen", "Numpad enter",
    "Audio Lower", "Audio Raise", "Audio Play", "Audio Stop", "Audio Pause",
    "Audio Mute", "Audio Prev", "Audio Next", "Audio Rewind", "Audio Forward",
    "´", "'",
    "F16", "F17", "F18", "F19", "F20", "F21", "F22", "F23", "F24",
    "!", "\"", "#", "$", "%", "&", "(", ")", "*", "+", "-", ":", "<", ">", "?",
    "[", "]", "^", "_", "`",
    "Numpad /", "Numpad *", "Numpad -", "Numpad +", "Numpad .",
    "Caps Lock", "Scroll Lock"
];

// Physical Linux evdev keycode -> mgl::Keyboard::Key, from key.c's
// mgl_evdev_keycode_map (mgl_key_from_evdev_keycode).
var EVDEV_TO_MGL = {
    1: 37, 2: 28, 3: 29, 4: 30, 5: 31, 6: 32, 7: 33, 8: 34, 9: 35, 10: 36, 11: 27,
    12: 135, 13: 56, 14: 60, 15: 61,
    16: 17, 17: 23, 18: 5, 19: 18, 20: 20, 21: 25, 22: 21, 23: 9, 24: 15, 25: 16,
    26: 140, 27: 141, 28: 59, 29: 38,
    30: 1, 31: 19, 32: 4, 33: 6, 34: 7, 35: 8, 36: 10, 37: 11, 38: 12,
    39: 49, 40: 115, 41: 144, 42: 39, 43: 54,
    44: 26, 45: 24, 46: 3, 47: 22, 48: 2, 49: 14, 50: 13,
    51: 50, 52: 51, 53: 53, 54: 43, 55: 146, 56: 40, 57: 58, 58: 150,
    59: 86, 60: 87, 61: 88, 62: 89, 63: 90, 64: 91, 65: 92, 66: 93, 67: 94, 68: 95,
    70: 151,
    71: 83, 72: 84, 73: 85, 74: 147, 75: 80, 76: 81, 77: 82, 78: 148,
    79: 77, 80: 78, 81: 79, 82: 76, 83: 149,
    87: 96, 88: 97,
    96: 103, 97: 42, 98: 145, 99: 102, 100: 44,
    102: 65, 103: 74, 104: 62, 105: 72, 106: 73, 107: 64, 108: 75, 109: 63,
    110: 66, 111: 67,
    113: 109, 114: 104, 115: 105, 119: 101,
    125: 41, 126: 45, 127: 46, 139: 46,
    163: 111, 164: 106, 165: 110, 166: 107, 168: 112, 201: 108, 208: 113,
    183: 98, 184: 99, 185: 100,
    186: 116, 187: 117, 188: 118, 189: 119, 190: 120, 191: 121, 192: 122, 193: 123, 194: 124
};

// Same order as Config.cpp hotkey_modifiers_to_mgl_keys.
var MODIFIER_PARTS = [
    { bit: MOD_LCTRL, name: "Left Ctrl" },
    { bit: MOD_LSHIFT, name: "Left Shift" },
    { bit: MOD_LALT, name: "Left Alt" },
    { bit: MOD_LSUPER, name: "Left System" },
    { bit: MOD_RCTRL, name: "Right Ctrl" },
    { bit: MOD_RSHIFT, name: "Right Shift" },
    { bit: MOD_RALT, name: "Right Alt" },
    { bit: MOD_RSUPER, name: "Right System" }
];

// Same order as ControllerButton in ControllerHotkeys.hpp/ControllerHotkeys.cpp.
var JOYSTICK_BUTTONS = [
    "guide", "menu", "view", "share",
    "a", "b", "x", "y",
    "left_bumper", "right_bumper",
    "left_trigger", "right_trigger",
    "left_stick", "right_stick",
    "dpad_up", "dpad_down", "dpad_left", "dpad_right"
];
var JOYSTICK_BUTTON_INDEX = {};
var JOYSTICK_ALONE = { guide: true, view: true, share: true };
(function() {
    for (var i = 0; i < JOYSTICK_BUTTONS.length; i++)
        JOYSTICK_BUTTON_INDEX[JOYSTICK_BUTTONS[i]] = i;
})();

var DEFAULTS = {
    keyboard: {
        "streaming.start_stop_hotkey": { key: 93, modifiers: MOD_LALT, keycode: -1 },
        "record.start_stop_hotkey": { key: 94, modifiers: MOD_LALT, keycode: -1 },
        "record.pause_unpause_hotkey": { key: 92, modifiers: MOD_LALT, keycode: -1 },
        "record.start_stop_region_hotkey": { key: 94, modifiers: MOD_LCTRL, keycode: -1 },
        "record.start_stop_window_hotkey": { key: 94, modifiers: MOD_LSHIFT, keycode: -1 },
        "replay.start_stop_hotkey": { key: 95, modifiers: MOD_LALT | MOD_LSHIFT, keycode: -1 },
        "replay.save_hotkey": { key: 95, modifiers: MOD_LALT, keycode: -1 },
        "replay.save_1_min_hotkey": { key: 96, modifiers: MOD_LALT, keycode: -1 },
        "replay.save_10_min_hotkey": { key: 97, modifiers: MOD_LALT, keycode: -1 },
        "screenshot.take_screenshot_hotkey": { key: 102, modifiers: 0, keycode: -1 },
        "screenshot.take_screenshot_region_hotkey": { key: 102, modifiers: MOD_LCTRL, keycode: -1 },
        "screenshot.take_screenshot_window_hotkey": { key: 102, modifiers: MOD_LSHIFT, keycode: -1 },
        "main.show_hide_hotkey": { key: 26, modifiers: MOD_LALT, keycode: -1 }
    },
    joystick: {
        "main.joystick_toggle_show_hotkey": { buttons: "guide+menu", hold: false },
        "main.joystick_toggle_replay_hotkey": { buttons: "guide+dpad_right", hold: false },
        "main.joystick_save_replay_hotkey": { buttons: "guide+dpad_down", hold: false },
        "main.joystick_save_1_min_replay_hotkey": { buttons: "guide+a", hold: false },
        "main.joystick_save_10_min_replay_hotkey": { buttons: "guide+y", hold: false },
        "main.joystick_toggle_record_hotkey": { buttons: "guide+dpad_left", hold: false },
        "main.joystick_record_pause_unpause_hotkey": { buttons: "", hold: false },
        "main.joystick_stream_start_stop_hotkey": { buttons: "", hold: false },
        "main.joystick_take_screenshot_hotkey": { buttons: "guide+dpad_up", hold: false }
    }
};

var defaultJoystickHotkeys = [];
(function() {
    var keys = Object.keys(DEFAULTS.joystick);
    for (var i = 0; i < keys.length; i++) {
        var path = keys[i];
        defaultJoystickHotkeys.push({
            path: path,
            buttons: DEFAULTS.joystick[path].buttons,
            hold: DEFAULTS.joystick[path].hold
        });
    }
})();

function isInt(value) {
    return typeof value === "number" && isFinite(value) && Math.floor(value) === value;
}

function hasOwn(obj, key) {
    return Object.prototype.hasOwnProperty.call(obj, key);
}

function modifiersFromFlags(flags) {
    if (!flags || typeof flags !== "object") return 0;
    var result = 0;
    var bothSides = flags.left === true && flags.right === true;
    var globalRight = flags.right === true && flags.left !== true;
    var mods = [
        { name: "ctrl", leftName: "leftCtrl", rightName: "rightCtrl", left: MOD_LCTRL, right: MOD_RCTRL },
        { name: "shift", leftName: "leftShift", rightName: "rightShift", left: MOD_LSHIFT, right: MOD_RSHIFT },
        { name: "alt", leftName: "leftAlt", rightName: "rightAlt", left: MOD_LALT, right: MOD_RALT },
        { name: "super", leftName: "leftSuper", rightName: "rightSuper", left: MOD_LSUPER, right: MOD_RSUPER }
    ];
    for (var i = 0; i < mods.length; i++) {
        var mod = mods[i];
        var plain = flags[mod.name] === true || flags[mod.name] === "left" || flags[mod.name] === "right";
        var explicitLeft = flags[mod.leftName] === true;
        var explicitRight = flags[mod.rightName] === true;
        if (flags[mod.name] === "left") explicitLeft = true;
        if (flags[mod.name] === "right") explicitRight = true;
        if (plain) {
            if (explicitLeft || explicitRight) {
                if (explicitLeft) result |= mod.left;
                if (explicitRight) result |= mod.right;
            } else if (bothSides) {
                result |= mod.left | mod.right;
            } else if (globalRight) {
                result |= mod.right;
            } else {
                result |= mod.left;
            }
        } else {
            if (explicitLeft) result |= mod.left;
            if (explicitRight) result |= mod.right;
        }
    }
    return result;
}

function evdevToMgl(keycode) {
    if (typeof keycode !== "number" || !hasOwn(EVDEV_TO_MGL, keycode)) return 0;
    return EVDEV_TO_MGL[keycode];
}

function mglKeyName(key) {
    if (!isInt(key) || key <= 0 || key >= MGL_KEY_NAMES.length) return null;
    var name = MGL_KEY_NAMES[key];
    return name ? name : null;
}

function evdevKeyName(keycode) {
    var key = evdevToMgl(keycode);
    var name = mglKeyName(key);
    if (name) return name;
    return "Key " + keycode;
}

function formatHotkey(hotkey, spaces, modifierSide) {
    if (spaces === undefined) spaces = true;
    if (modifierSide === undefined) modifierSide = true;
    if (!hotkey || typeof hotkey !== "object") return "";
    var separator = spaces ? " + " : "+";
    var result = "";
    var modifiers = typeof hotkey.modifiers === "number" ? hotkey.modifiers : 0;
    for (var i = 0; i < MODIFIER_PARTS.length; i++) {
        var part = MODIFIER_PARTS[i];
        if ((modifiers & part.bit) === 0) continue;
        if (result) result += separator;
        result += modifierSide ? part.name : part.name.replace(/^(Left|Right) /, "");
    }

    var keyName = null;
    var key = typeof hotkey.key === "number" ? hotkey.key : 0;
    var keycode = typeof hotkey.keycode === "number" ? hotkey.keycode : -1;
    if (key > 0) {
        keyName = mglKeyName(key);
        if (!keyName && keycode > 0) keyName = evdevKeyName(keycode);
    } else if (keycode > 0) {
        keyName = evdevKeyName(keycode);
    }
    if (keyName) {
        if (result) result += separator;
        result += keyName;
    }
    return result;
}

function isKeyAllowed(hotkey) {
    if (!hotkey || typeof hotkey !== "object") return true;
    var modifiers = typeof hotkey.modifiers === "number" ? hotkey.modifiers : 0;
    if (modifiers !== 0) return true;
    var key = typeof hotkey.key === "number" ? hotkey.key : 0;
    // GlobalHotkeysLinux prefers the logical key (App.cpp turns it into an X11
    // keysym; mgl keys A..Z and Num0..Num9 become alpha-numerical keysyms).
    if (key > 0 && mglKeyName(key) !== null)
        return !(key >= 1 && key <= 36);
    // Otherwise it falls back to the physical evdev keycode and checks
    // linux_keycode_is_alpha_numerical: from_evdev_keycode(keycode) in A..Num9.
    var keycode = typeof hotkey.keycode === "number" ? hotkey.keycode : -1;
    if (keycode > 0) {
        var physical = evdevToMgl(keycode);
        return !(physical >= 1 && physical <= 36);
    }
    return true;
}

// Linux evdev modifier keycodes (input-event-codes.h) -> GSR modifier bits.
var EVDEV_MODIFIER_BITS = {
    29: MOD_LCTRL, 42: MOD_LSHIFT, 56: MOD_LALT, 125: MOD_LSUPER,
    97: MOD_RCTRL, 54: MOD_RSHIFT, 100: MOD_RALT, 126: MOD_RSUPER
};

// Qt::KeyboardModifier masks delivered in QML KeyEvent.modifiers (for the
// logical modifier fallback; side-correct bits come from the modifier keycode).
var QT_MOD_SHIFT = 0x02000000;
var QT_MOD_CTRL = 0x04000000;
var QT_MOD_ALT = 0x08000000;
var QT_MOD_META = 0x10000000;

function modifierBitFromEvdev(keycode) {
    if (!isInt(keycode) || !hasOwn(EVDEV_MODIFIER_BITS, keycode)) return 0;
    return EVDEV_MODIFIER_BITS[keycode];
}

function modifiersFromQtFlags(flags) {
    if (typeof flags !== "number") return 0;
    var result = 0;
    if ((flags & QT_MOD_SHIFT) !== 0) result |= MOD_LSHIFT;
    if ((flags & QT_MOD_CTRL) !== 0) result |= MOD_LCTRL;
    if ((flags & QT_MOD_ALT) !== 0) result |= MOD_LALT;
    if ((flags & QT_MOD_META) !== 0) result |= MOD_LSUPER;
    return result;
}

// Qt's Wayland QKeyEvent.nativeScanCode is the xkb keycode (evdev + 8).
function evdevFromNativeScanCode(nativeScanCode) {
    if (!isInt(nativeScanCode) || nativeScanCode <= 8) return 0;
    return nativeScanCode - 8;
}

// Side-accurate held bits win; Qt's logical modifier flags fill gaps (for
// example when a modifier was already down as capture gained focus).
function resolveModifiers(heldModifiers, qtFlags) {
    var result = isInt(heldModifiers) ? (heldModifiers & 255) : 0;
    var fallback = modifiersFromQtFlags(qtFlags);
    var groups = [
        MOD_LSHIFT | MOD_RSHIFT,
        MOD_LCTRL | MOD_RCTRL,
        MOD_LALT | MOD_RALT,
        MOD_LSUPER | MOD_RSUPER
    ];
    for (var i = 0; i < groups.length; i++) {
        var group = groups[i];
        if ((result & group) === 0 && (fallback & group) !== 0) result |= fallback & group;
    }
    return result & 255;
}

function chordFromKeyEvent(event, heldModifiers) {
    if (!event || typeof event !== "object")
        return { ok: false, error: "No key event was received; no shortcut was saved." };
    var keycode = evdevFromNativeScanCode(event.nativeScanCode);
    if (keycode <= 0)
        return { ok: false, error: "This key reported no physical scan code, so no shortcut was saved. Try another key or press Esc." };
    if (keycode > 255)
        return { ok: false, error: "This key is outside GSR's evdev keycode range, so no shortcut was saved." };
    var chord = {
        key: evdevToMgl(keycode),
        modifiers: resolveModifiers(heldModifiers, event.modifiers),
        keycode: keycode
    };
    if (!isKeyAllowed(chord))
        return { ok: false, error: "Alpha-numerical keys need Ctrl, Shift, Alt, or Super." };
    return { ok: true, chord: chord };
}

function clearedHotkey() {
    return { key: 0, modifiers: 0, keycode: -1 };
}

// Same predicate as GlobalSettingsPage hotkeys_conflict: identical modifiers
// plus either the same logical mgl key (legacy keycode -1 bindings) or the same
// positive physical evdev keycode.
function hotkeysConflict(a, b) {
    if (!a || !b || typeof a !== "object" || typeof b !== "object") return false;
    var aMod = typeof a.modifiers === "number" ? a.modifiers : 0;
    var bMod = typeof b.modifiers === "number" ? b.modifiers : 0;
    if (aMod !== bMod) return false;
    var aKey = typeof a.key === "number" ? a.key : 0;
    var bKey = typeof b.key === "number" ? b.key : 0;
    if (aKey === bKey && aKey !== 0) return true;
    var aCode = typeof a.keycode === "number" ? a.keycode : -1;
    var bCode = typeof b.keycode === "number" ? b.keycode : -1;
    return aCode > 0 && bCode > 0 && aCode === bCode;
}

function toGsrHotkey(hotkey) {
    if (!hotkey || typeof hotkey !== "object" || Array.isArray(hotkey)) return null;
    var key = hotkey.key === undefined ? 0 : hotkey.key;
    var modifiers = hotkey.modifiers === undefined ? 0 : hotkey.modifiers;
    var keycode = hotkey.keycode === undefined || hotkey.keycode === null ? -1 : hotkey.keycode;
    if (!isInt(key) || key < 0) return null;
    if (!isInt(modifiers) || modifiers < 0) return null;
    if (!isInt(keycode) || keycode < -1) return null;
    if (modifiers > 0 && keycode < 0) return null;
    return { key: key, modifiers: modifiers, keycode: keycode };
}

function parseJoystickButtons(str) {
    if (typeof str !== "string") return null;
    if (str === "") return [];
    var rawParts = str.split("+");
    var mask = 0;
    var count = 0;
    for (var i = 0; i < rawParts.length; i++) {
        var token = rawParts[i].replace(/^\s+|\s+$/g, "");
        if (!hasOwn(JOYSTICK_BUTTON_INDEX, token)) return null;
        var index = JOYSTICK_BUTTON_INDEX[token];
        var bit = 1 << index;
        if (mask & bit) return null;
        mask |= bit;
        count++;
    }
    if (count < 1 || count > 2) return null;
    if (count === 1) {
        var single = rawParts[0].replace(/^\s+|\s+$/g, "");
        if (!JOYSTICK_ALONE[single]) return null;
    }
    var result = [];
    for (var j = 0; j < JOYSTICK_BUTTONS.length; j++) {
        if (mask & (1 << j)) result.push(JOYSTICK_BUTTONS[j]);
    }
    return result;
}

function joystickButtonsString(hotkey) {
    var raw = "";
    if (typeof hotkey === "string") {
        raw = hotkey;
    } else if (Array.isArray(hotkey)) {
        raw = hotkey.join("+");
    } else if (hotkey && typeof hotkey === "object") {
        raw = typeof hotkey.buttons === "string" ? hotkey.buttons : "";
    }
    var tokens = parseJoystickButtons(raw);
    if (tokens === null || tokens.length === 0) return "";
    return tokens.join("+");
}

function formatJoystick(hotkey) {
    var canonical = joystickButtonsString(hotkey);
    if (!canonical) return "";
    return canonical.split("+").join(" + ");
}

if (typeof module !== "undefined" && module.exports) {
    module.exports = {
        MOD_LSHIFT: MOD_LSHIFT,
        MOD_RSHIFT: MOD_RSHIFT,
        MOD_LCTRL: MOD_LCTRL,
        MOD_RCTRL: MOD_RCTRL,
        MOD_LALT: MOD_LALT,
        MOD_RALT: MOD_RALT,
        MOD_LSUPER: MOD_LSUPER,
        MOD_RSUPER: MOD_RSUPER,
        RETIRED_HOTKEYS: RETIRED_HOTKEYS,
        DEFAULTS: DEFAULTS,
        defaultJoystickHotkeys: defaultJoystickHotkeys,
        modifiersFromFlags: modifiersFromFlags,
        evdevKeyName: evdevKeyName,
        evdevToMgl: evdevToMgl,
        mglKeyName: mglKeyName,
        EVDEV_TO_MGL: EVDEV_TO_MGL,
        MGL_KEY_NAMES: MGL_KEY_NAMES,
        modifierBitFromEvdev: modifierBitFromEvdev,
        modifiersFromQtFlags: modifiersFromQtFlags,
        evdevFromNativeScanCode: evdevFromNativeScanCode,
        resolveModifiers: resolveModifiers,
        chordFromKeyEvent: chordFromKeyEvent,
        clearedHotkey: clearedHotkey,
        hotkeysConflict: hotkeysConflict,
        formatHotkey: formatHotkey,
        isKeyAllowed: isKeyAllowed,
        toGsrHotkey: toGsrHotkey,
        parseJoystickButtons: parseJoystickButtons,
        joystickButtonsString: joystickButtonsString,
        formatJoystick: formatJoystick,
        JOYSTICK_BUTTONS: JOYSTICK_BUTTONS
    };
}
