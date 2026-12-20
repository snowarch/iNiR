// Pure helpers for RecorderHotkeys on niri.
// Loads in QML (import "recorderHotkeys.js" as RecorderHotkeys) and in Bun/Node.
// No shell strings: every niri bind is a direct `inir ipc recorder action` spawn.

var MOD_LSHIFT = 1;
var MOD_RSHIFT = 2;
var MOD_LCTRL = 4;
var MOD_RCTRL = 8;
var MOD_LALT = 16;
var MOD_RALT = 32;
var MOD_LSUPER = 64;
var MOD_RSUPER = 128;

var MGL_NAMED_KEYS = {
    37: "Escape", 47: "[", 48: "]", 49: ";", 50: ",", 51: ".", 52: "'",
    53: "/", 54: "\\", 55: "~", 56: "=", 57: "-", 58: "Space", 59: "Enter",
    60: "Backspace", 61: "Tab", 62: "PageUp", 63: "PageDown", 64: "End",
    65: "Home", 66: "Insert", 67: "Delete", 68: "Add", 69: "Subtract",
    70: "Multiply", 71: "Divide", 72: "Left", 73: "Right", 74: "Up", 75: "Down",
    101: "Pause", 102: "PrintScreen", 103: "Numpad enter",
    104: "Audio Lower", 105: "Audio Raise", 106: "Audio Play",
    107: "Audio Stop", 108: "Audio Pause", 109: "Audio Mute",
    110: "Audio Prev", 111: "Audio Next", 112: "Audio Rewind",
    113: "Audio Forward", 116: "F16", 117: "F17", 118: "F18", 119: "F19",
    120: "F20", 121: "F21", 122: "F22", 123: "F23", 124: "F24"
};

function mglKeyName(key) {
    if (typeof key !== "number" || !isFinite(key) || Math.floor(key) !== key || key <= 0) return null;
    if (key >= 1 && key <= 26) return String.fromCharCode(64 + key);
    if (key >= 27 && key <= 36) return String(key - 27);
    if (key >= 76 && key <= 85) return "Numpad" + (key - 76);
    if (key >= 86 && key <= 100) return "F" + (key - 85);
    return hasOwn(MGL_NAMED_KEYS, key) ? MGL_NAMED_KEYS[key] : null;
}

var CATALOG = [
    { path: "replay.start_stop_hotkey", id: "replay", label: "Turn replay on/off", defaultHotkey: { key: 95, modifiers: 17, keycode: -1 } },
    { path: "replay.save_hotkey", id: "replaySave", label: "Save replay", defaultHotkey: { key: 95, modifiers: 16, keycode: -1 } },
    { path: "replay.save_1_min_hotkey", id: "replaySave1Min", label: "Save 1 minute replay", defaultHotkey: { key: 96, modifiers: 16, keycode: -1 } },
    { path: "replay.save_10_min_hotkey", id: "replaySave10Min", label: "Save 10 minute replay", defaultHotkey: { key: 97, modifiers: 16, keycode: -1 } },
    { path: "record.start_stop_hotkey", id: "record", label: "Start/stop recording", defaultHotkey: { key: 94, modifiers: 16, keycode: -1 } },
    { path: "record.pause_unpause_hotkey", id: "pause", label: "Pause/unpause recording", defaultHotkey: { key: 92, modifiers: 16, keycode: -1 } },
    { path: "record.start_stop_region_hotkey", id: "recordRegion", label: "Start/stop recording a region", defaultHotkey: { key: 94, modifiers: 4, keycode: -1 } },
    { path: "record.start_stop_window_hotkey", id: "recordWindow", label: "Start/stop recording a window", defaultHotkey: { key: 94, modifiers: 1, keycode: -1 } },
    { path: "streaming.start_stop_hotkey", id: "stream", label: "Start/stop streaming", defaultHotkey: { key: 93, modifiers: 16, keycode: -1 } },
    { path: "screenshot.take_screenshot_hotkey", id: "screenshot", label: "Take a screenshot", defaultHotkey: { key: 102, modifiers: 0, keycode: -1 } },
    { path: "screenshot.take_screenshot_region_hotkey", id: "screenshotRegion", label: "Take a screenshot of a region", defaultHotkey: { key: 102, modifiers: 4, keycode: -1 } },
    { path: "screenshot.take_screenshot_window_hotkey", id: "screenshotWindow", label: "Take a screenshot of a window", defaultHotkey: { key: 102, modifiers: 1, keycode: -1 } }
];

var ACTION_IDS = CATALOG.map(function(entry) { return entry.id; });

function hasOwn(obj, key) {
    return obj && typeof obj === "object" && Object.prototype.hasOwnProperty.call(obj, key);
}

function catalogEntry(path) {
    for (var i = 0; i < CATALOG.length; i++) {
        if (CATALOG[i].path === path) return CATALOG[i];
    }
    return null;
}

function actionIdForPath(path) {
    var entry = catalogEntry(path);
    return entry ? entry.id : null;
}

function actionCommand(id) {
    if (ACTION_IDS.indexOf(id) < 0) return null;
    return 'spawn "inir" "ipc" "recorder" "action" "' + id + '"';
}

function ownedActionId(actionRaw) {
    var action = String(actionRaw ?? "").trim();
    if (action.endsWith(";")) action = action.slice(0, -1).trim();
    var match = /^spawn\s+"inir"\s+"ipc"\s+"recorder"\s+"action"\s+"([A-Za-z0-9]+)"$/.exec(action);
    if (!match) return null;
    return ACTION_IDS.indexOf(match[1]) >= 0 ? match[1] : null;
}

// ------------------------------------------------------------------ niri names

// GSR/mgl key names -> XKB keysyms used by niri.
var GSR_NAME_TO_XKB = {
    "Escape": "Escape",
    "Space": "Space",
    "Enter": "Return",
    "Backspace": "Backspace",
    "Tab": "Tab",
    "PageUp": "Page_Up",
    "PageDown": "Page_Down",
    "End": "End",
    "Home": "Home",
    "Insert": "Insert",
    "Delete": "Delete",
    "Left": "Left",
    "Right": "Right",
    "Up": "Up",
    "Down": "Down",
    "Add": "KP_Add",
    "Subtract": "KP_Subtract",
    "Multiply": "KP_Multiply",
    "Divide": "KP_Divide",
    "Pause": "Pause",
    "PrintScreen": "Print",
    "Numpad enter": "KP_Enter",
    "Numpad /": "KP_Divide",
    "Numpad *": "KP_Multiply",
    "Numpad -": "KP_Subtract",
    "Numpad +": "KP_Add",
    "Numpad .": "KP_Decimal",
    "[": "BracketLeft",
    "]": "BracketRight",
    ";": "Semicolon",
    ",": "Comma",
    ".": "Period",
    "'": "Apostrophe",
    "/": "Slash",
    "\\": "Backslash",
    "~": "Grave",
    "=": "Equal",
    "-": "Minus",
    "Caps Lock": "Caps_Lock",
    "Scroll Lock": "Scroll_Lock",
    "Menu": "Menu",
    "Audio Lower": "XF86AudioLowerVolume",
    "Audio Raise": "XF86AudioRaiseVolume",
    "Audio Play": "XF86AudioPlay",
    "Audio Stop": "XF86AudioStop",
    "Audio Pause": "XF86AudioPause",
    "Audio Mute": "XF86AudioMute",
    "Audio Prev": "XF86AudioPrev",
    "Audio Next": "XF86AudioNext",
    "Audio Rewind": "XF86AudioRewind",
    "Audio Forward": "XF86AudioForward"
};

var XKB_TO_GSR = {};
var GSR_NAME_TO_INDEX = {};
(function() {
    for (var key = 1; key <= 124; key++) {
        var name = mglKeyName(key);
        if (name) GSR_NAME_TO_INDEX[name] = key;
    }
    for (var gsr in GSR_NAME_TO_XKB) {
        if (!hasOwn(GSR_NAME_TO_XKB, gsr)) continue;
        XKB_TO_GSR[GSR_NAME_TO_XKB[gsr]] = gsr;
    }
})();

function gsrNameToXkb(name) {
    var raw = String(name ?? "");
    if (/^[A-Z]$/.test(raw) || /^[0-9]$/.test(raw)) return raw;
    if (/^F([1-9]|1[0-9]|2[0-4])$/.test(raw)) return raw;
    if (/^Numpad[0-9]$/.test(raw)) return "KP_" + raw.slice(6);
    if (hasOwn(GSR_NAME_TO_XKB, raw)) return GSR_NAME_TO_XKB[raw];
    return null;
}

function xkbKeyToGsr(key) {
    var raw = String(key ?? "");
    var match;
    if (/^[A-Z]$/.test(raw)) return { key: raw.charCodeAt(0) - 64, name: raw };
    if (/^[0-9]$/.test(raw)) return { key: 27 + Number(raw), name: raw };
    if ((match = /^F([1-9]|1[0-9]|2[0-4])$/.exec(raw))) {
        var n = Number(match[1]);
        return { key: n <= 15 ? 85 + n : 100 + n, name: raw };
    }
    if ((match = /^KP_([0-9])$/.exec(raw))) {
        return { key: 76 + Number(match[1]), name: "Numpad" + match[1] };
    }
    if (hasOwn(XKB_TO_GSR, raw)) {
        var name = XKB_TO_GSR[raw];
        var index = GSR_NAME_TO_INDEX[name];
        return index > 0 ? { key: index, name: name } : null;
    }
    return null;
}

// ------------------------------------------------------------------ chords

var KEY_ALIASES = {
    "PRINTSCREEN": "Print", "PRINT": "Print",
    "PAGEUP": "Page_Up", "PAGE_UP": "Page_Up",
    "PAGEDOWN": "Page_Down", "PAGE_DOWN": "Page_Down",
    "ENTER": "Return", "RETURN": "Return",
    "ESC": "Escape", "ESCAPE": "Escape",
    "SPACE": "Space", "TAB": "Tab", "BACKSPACE": "Backspace",
    "CAPSLOCK": "Caps_Lock", "CAPS_LOCK": "Caps_Lock",
    "SCROLLLOCK": "Scroll_Lock", "SCROLL_LOCK": "Scroll_Lock",
    "MINUS": "Minus", "EQUAL": "Equal", "COMMA": "Comma", "SLASH": "Slash",
    "PERIOD": "Period", "BRACKETLEFT": "BracketLeft", "BRACKETRIGHT": "BracketRight",
    "BACKSLASH": "Backslash", "GRAVE": "Grave", "SEMICOLON": "Semicolon",
    "APOSTROPHE": "Apostrophe", "MENU": "Menu",
    "LEFT": "Left", "RIGHT": "Right", "UP": "Up", "DOWN": "Down",
    "HOME": "Home", "END": "End", "INSERT": "Insert", "DELETE": "Delete",
    "PAUSE": "Pause", "ADD": "KP_Add", "SUBTRACT": "KP_Subtract",
    "MULTIPLY": "KP_Multiply", "DIVIDE": "KP_Divide"
};

var KNOWN_CANONICAL_KEYS = {};
(function() {
    var add = function(token) {
        if (typeof token === "string" && token.length > 0) KNOWN_CANONICAL_KEYS[token.toUpperCase()] = token;
    };
    for (var alias in KEY_ALIASES) {
        if (hasOwn(KEY_ALIASES, alias)) add(KEY_ALIASES[alias]);
    }
    for (var gsr in GSR_NAME_TO_XKB) {
        if (!hasOwn(GSR_NAME_TO_XKB, gsr)) continue;
        var xkb = GSR_NAME_TO_XKB[gsr];
        if (/^[A-Za-z0-9_]+$/.test(xkb)) add(xkb);
    }
    ["WheelScrollUp", "WheelScrollDown", "WheelScrollLeft", "WheelScrollRight"].forEach(add);
})();

function canonicalKeyToken(token) {
    var raw = String(token ?? "").trim();
    if (!raw) return null;
    if (!/^[A-Za-z0-9_]+$/.test(raw)) return null;
    var upper = raw.toUpperCase();
    if (hasOwn(KEY_ALIASES, upper)) return KEY_ALIASES[upper];
    if (/^F([1-9]|1[0-9]|2[0-4])$/.test(upper)) return upper;
    if (/^KP_[0-9]$/.test(upper)) return "KP_" + upper.slice(3);
    if (/^[A-Z0-9]$/.test(upper)) return upper;
    if (/^XF86[A-Z0-9_]+$/.test(upper)) return raw;
    if (hasOwn(KNOWN_CANONICAL_KEYS, upper)) return KNOWN_CANONICAL_KEYS[upper];
    return null;
}

function canonicalModifier(token, modKey) {
    var raw = String(token ?? "").trim().toLowerCase();
    if (raw === "mod") return modKey || "Super";
    if (raw === "super" || raw === "meta" || raw === "win") return "Super";
    if (raw === "ctrl" || raw === "control") return "Ctrl";
    if (raw === "alt") return "Alt";
    if (raw === "shift") return "Shift";
    return null;
}

var CANONICAL_MOD_ORDER = ["Ctrl", "Alt", "Shift", "Super"];

// modKey is "Super" unless the niri config changed mod-key.
function parseChord(chord, modKey) {
    var raw = String(chord ?? "").trim();
    if (!raw) return { ok: false, error: "Shortcut is empty" };
    if (/["{}\\\n\r]/.test(raw)) return { ok: false, error: "Shortcut contains unsupported characters" };
    var parts = raw.split("+");
    var mods = [];
    var key = null;
    for (var i = 0; i < parts.length; i++) {
        var part = parts[i].trim();
        if (!part) return { ok: false, error: "Shortcut contains an empty key" };
        var mod = canonicalModifier(part, modKey);
        if (mod !== null) {
            if (mods.indexOf(mod) < 0) mods.push(mod);
            continue;
        }
        if (key !== null) return { ok: false, error: "Shortcut contains more than one key" };
        var canonicalKey = canonicalKeyToken(part);
        if (!canonicalKey) return { ok: false, error: "Unsupported key in shortcut: " + part };
        key = canonicalKey;
    }
    if (key === null) return { ok: false, error: "Shortcut has no key" };
    mods.sort(function(a, b) { return CANONICAL_MOD_ORDER.indexOf(a) - CANONICAL_MOD_ORDER.indexOf(b); });
    var display = mods.concat([key]).join("+");
    return {
        ok: true,
        display: display,
        matchKey: mods.concat([key]).join("+").toUpperCase(),
        modifiers: mods,
        key: key
    };
}

function normalizeModKey(value) {
    var raw = String(value ?? "").trim().toLowerCase();
    if (raw === "super" || raw === "meta" || raw === "win") return { ok: true, value: "Super" };
    if (raw === "alt") return { ok: true, value: "Alt" };
    if (raw === "ctrl" || raw === "control") return { ok: true, value: "Ctrl" };
    if (raw === "shift") return { ok: true, value: "Shift" };
    return { ok: false, error: "Unsupported niri mod-key: " + value };
}

function modifierFlagBits(modifiers) {
    // Left-side bits used by the native recorder's stored hotkey values.
    var bits = 0;
    for (var i = 0; i < modifiers.length; i++) {
        if (modifiers[i] === "Shift") bits |= MOD_LSHIFT;
        else if (modifiers[i] === "Ctrl") bits |= MOD_LCTRL;
        else if (modifiers[i] === "Alt") bits |= MOD_LALT;
        else if (modifiers[i] === "Super") bits |= MOD_LSUPER;
    }
    return bits;
}

function chordFromHotkey(value) {
    if (!value || typeof value !== "object" || Array.isArray(value)) {
        return { ok: false, error: "Shortcut value is invalid" };
    }
    var key = Number(value.key) || 0;
    var keycode = value.keycode === undefined || value.keycode === null ? -1 : Number(value.keycode);
    if (!isFinite(keycode)) keycode = -1;
    var gsrName = null;
    if (key > 0) gsrName = mglKeyName(key);
    if (!gsrName && keycode > 0) return { ok: false, error: "Shortcut has a physical keycode only; capture it again or choose a key name" };
    var xkbKey = gsrNameToXkb(gsrName);
    if (!xkbKey) return { ok: false, error: "This key is not supported by niri shortcuts" };
    var flags = Number(value.modifiers) || 0;
    var mods = [];
    if (flags & (MOD_LSHIFT | MOD_RSHIFT)) mods.push("Shift");
    if (flags & (MOD_LCTRL | MOD_RCTRL)) mods.push("Ctrl");
    if (flags & (MOD_LALT | MOD_RALT)) mods.push("Alt");
    if (flags & (MOD_LSUPER | MOD_RSUPER)) mods.push("Super");
    if (mods.length === 0 && /^[A-Z0-9]$/.test(xkbKey))
        return { ok: false, error: "Alpha-numerical keys need Ctrl, Shift, Alt, or Super" };
    mods.sort(function(a, b) { return CANONICAL_MOD_ORDER.indexOf(a) - CANONICAL_MOD_ORDER.indexOf(b); });
    var display = mods.concat([xkbKey]).join("+");
    var parsed = parseChord(display, "Super");
    if (!parsed.ok) return parsed;
    return { ok: true, chord: parsed.display, matchKey: parsed.matchKey, hotkey: { key: key, modifiers: modifierFlagBits(parsed.modifiers), keycode: -1 } };
}

function hotkeyFromChord(chord, modKey) {
    var parsed = parseChord(chord, modKey);
    if (!parsed.ok) return null;
    var gsr = xkbKeyToGsr(parsed.key);
    if (!gsr) return null;
    return { key: gsr.key, modifiers: modifierFlagBits(parsed.modifiers), keycode: -1 };
}

// ------------------------------------------------------------------ KDL reader
// Deliberately narrow: enough of KDL for niri includes, mod-key and binds blocks.
// Any construct outside that subset fails closed instead of guessing a collision.

function lexKdl(text, file) {
    var tokens = [];
    var i = 0;
    var line = 1;
    var n = text.length;
    function fail(message) { return { ok: false, error: file + ":" + line + ": " + message }; }
    function push(token) { token.line = line; tokens.push(token); }
    while (i < n) {
        var c = text[i];
        if (c === " " || c === "\t" || c === "\r") { i++; continue; }
        if (c === "\n") { push({ type: "newline" }); i++; line++; continue; }
        if (c === "\\") {
            // KDL line continuation.
            i++;
            if (text[i] === "\r") i++;
            if (text[i] !== "\n") return fail("Unsupported backslash outside a string");
            i++; line++;
            while (text[i] === " " || text[i] === "\t") i++;
            continue;
        }
        if (c === "/" && text[i + 1] === "/") {
            i += 2;
            while (i < n && text[i] !== "\n") i++;
            continue;
        }
        if (c === "/" && text[i + 1] === "*") {
            var depth = 1;
            i += 2;
            while (i < n && depth > 0) {
                if (text[i] === "\n") { line++; i++; continue; }
                if (text[i] === "/" && text[i + 1] === "*") { depth++; i += 2; continue; }
                if (text[i] === "*" && text[i + 1] === "/") { depth--; i += 2; continue; }
                i++;
            }
            if (depth !== 0) return fail("Unterminated block comment");
            continue;
        }
        if (c === "{") { push({ type: "lbrace" }); i++; continue; }
        if (c === "}") { push({ type: "rbrace" }); i++; continue; }
        if (c === ";") { push({ type: "semi" }); i++; continue; }
        if (c === "(" || c === ")" || c === "[" || c === "]") return fail("Unsupported KDL syntax '" + c + "'");
        if (c === "=" || c === ":") { push({ type: "word", value: c }); i++; continue; }
        if (c === '"') {
            var parsedString = readQuoted(text, i, line, file);
            if (!parsedString.ok) return parsedString;
            line = parsedString.line;
            i = parsedString.next;
            tokens.push({ type: "string", value: parsedString.value, line: parsedString.startLine });
            continue;
        }
        if (c === "#" || (c === "r" && (text[i + 1] === '"' || text[i + 1] === "#"))) {
            var rawString = readRawString(text, i, line, file);
            if (!rawString.ok) return rawString;
            line = rawString.line;
            i = rawString.next;
            tokens.push({ type: "string", value: rawString.value, line: rawString.startLine });
            continue;
        }
        if (c === "/" && text[i + 1] === "-") return fail("Unsupported slashdash syntax");
        // Bare word / number / node name.
        var start = i;
        while (i < n) {
            var ch = text[i];
            if (ch === " " || ch === "\t" || ch === "\r" || ch === "\n" || ch === "{" || ch === "}" || ch === ";" || ch === '"' || ch === "\\" || ch === "(" || ch === ")" || ch === "[" || ch === "]" || ch === "=" || ch === "#") break;
            if (ch === "/" && (text[i + 1] === "/" || text[i + 1] === "*" || text[i + 1] === "-")) break;
            i++;
        }
        if (i === start) return fail("Unsupported KDL token");
        var word = text.slice(start, i);
        push({ type: "word", value: word });
    }
    return { ok: true, tokens: tokens };
}

function readRawString(text, start, line, file) {
    var i = start;
    var startLine = line;
    if (text[i] === "r") i++;
    var hashes = 0;
    while (text[i] === "#") { hashes++; i++; }
    if (text[i] !== '"') return { ok: false, error: file + ":" + line + ": unsupported raw string" };
    i++;
    var close = '"' + new Array(hashes + 1).join("#");
    var end = text.indexOf(close, i);
    if (end < 0) return { ok: false, error: file + ":" + startLine + ": unterminated raw string" };
    var value = text.slice(i, end);
    for (var j = 0; j < value.length; j++) if (value[j] === "\n") line++;
    return { ok: true, value: value, next: end + close.length, line: line, startLine: startLine };
}

function readQuoted(text, start, line, file) {
    var i = start + 1;
    var value = "";
    var startLine = line;
    while (i < text.length) {
        var c = text[i];
        if (c === '"') return { ok: true, value: value, next: i + 1, line: line, startLine: startLine };
        if (c === "\n") return { ok: false, error: file + ":" + startLine + ": newline in string" };
        if (c === "\\") {
            i++;
            var esc = text[i];
            if (esc === "n") value += "\n";
            else if (esc === "r") value += "\r";
            else if (esc === "t") value += "\t";
            else if (esc === '"') value += '"';
            else if (esc === "\\") value += "\\";
            else if (esc === "/") value += "/";
            else if (esc !== undefined) value += esc;
            else return { ok: false, error: file + ":" + startLine + ": unterminated escape" };
            i++;
            continue;
        }
        value += c;
        i++;
    }
    return { ok: false, error: file + ":" + startLine + ": unterminated string" };
}

function scanKdl(text, filePath) {
    var lexed = lexKdl(String(text ?? ""), filePath);
    if (!lexed.ok) return lexed;
    var tokens = lexed.tokens;
    var binds = [];
    var includes = [];
    var modKey = null;
    var stack = []; // { kind: "binds" | "bindBody" | "other" }
    var pending = [];

    function fail(line, message) { return { ok: false, error: filePath + ":" + line + ": " + message }; }
    function firstWord() { return pending.length > 0 && pending[0].type === "word" ? pending[0].value : null; }
    function processLeaf() {
        if (pending.length === 0) return { ok: true };
        var top = stack.length > 0 ? stack[stack.length - 1].kind : null;
        if (top === "bindBody") { pending = []; return { ok: true }; }
        if (top === "binds") {
            return fail(pending[0].line, "Unsupported key binding without a body");
        }
        var first = firstWord();
        if (first === "include") {
            if (pending.length !== 2 || pending[1].type !== "string")
                return fail(pending[0].line, "Unsupported include syntax");
            includes.push({ path: pending[1].value, line: pending[0].line });
        } else if (first === "mod-key") {
            if (pending.length !== 2 || pending[1].type !== "string")
                return fail(pending[0].line, "Unsupported mod-key syntax");
            var normalized = normalizeModKey(pending[1].value);
            if (!normalized.ok) return fail(pending[0].line, normalized.error);
            if (modKey !== null && modKey !== normalized.value)
                return fail(pending[0].line, "Conflicting niri mod-key values");
            modKey = normalized.value;
        }
        pending = [];
        return { ok: true };
    }

    for (var i = 0; i < tokens.length; i++) {
        var tok = tokens[i];
        if (tok.type === "newline" || tok.type === "semi") {
            var leaf = processLeaf();
            if (!leaf.ok) return leaf;
            continue;
        }
        if (tok.type === "lbrace") {
            var header = pending;
            pending = [];
            var parent = stack.length > 0 ? stack[stack.length - 1].kind : null;
            var isBinds = header.length > 0 && header[0].type === "word" && header[0].value === "binds";
            if (isBinds) {
                if (parent === "binds" || parent === "bindBody")
                    return fail(header[0].line, "Unsupported nested binds block");
                stack.push({ kind: "binds", line: header[0].line });
                continue;
            }
            if (parent === "binds") {
                if (header.length === 0 || header[0].type !== "word")
                    return fail(tok.line, "Unsupported key binding name");
                var chord = parseChord(header[0].value, modKey || "Super");
                if (!chord.ok) return fail(header[0].line, chord.error + " in binding '" + header[0].value + "'");
                binds.push({
                    chord: chord.display,
                    matchKey: chord.matchKey,
                    key: chord.key,
                    modifiers: chord.modifiers,
                    file: filePath,
                    line: header[0].line
                });
                stack.push({ kind: "bindBody", line: header[0].line });
                continue;
            }
            stack.push({ kind: "other", line: tok.line });
            continue;
        }
        if (tok.type === "rbrace") {
            var closing = processLeaf();
            if (!closing.ok) return closing;
            if (stack.length === 0) return fail(tok.line, "Unmatched closing brace");
            stack.pop();
            continue;
        }
        pending.push(tok);
    }
    var tail = processLeaf();
    if (!tail.ok) return tail;
    if (stack.length !== 0) return fail(tokens.length > 0 ? tokens[tokens.length - 1].line : 1, "Unclosed KDL block");
    return { ok: true, binds: binds, includes: includes, modKey: modKey };
}

function normalizeReadResult(result, path) {
    if (typeof result === "string") return { ok: true, text: result };
    if (result && typeof result === "object") {
        if (result.ok === false) return { ok: false, error: result.error || ("Could not read " + path) };
        if (typeof result.text === "string") return { ok: true, text: result.text };
    }
    return { ok: false, error: "Could not read " + path };
}

function readConfigTree(io, home, configHome) {
    if (!io || typeof io.readFile !== "function") return { ok: false, error: "No file reader is available" };
    var homePath = String(home || "").replace(/\/+$/, "");
    var configRoot = String(configHome || (homePath + "/.config")).replace(/\/+$/, "");
    var niriDir = configRoot + "/niri";
    var rootPath = niriDir + "/config.kdl";
    var binds = [];
    var modKey = null;
    var files = [];
    var visited = {};

    function dirName(path) {
        var at = path.lastIndexOf("/");
        return at > 0 ? path.slice(0, at) : "/";
    }
    function canonicalPath(path) {
        var parts = path.split("/");
        var out = [];
        for (var i = 0; i < parts.length; i++) {
            var part = parts[i];
            if (!part || part === ".") continue;
            if (part === "..") {
                if (out.length > 0) out.pop();
            } else {
                out.push(part);
            }
        }
        return "/" + out.join("/");
    }
    function resolveInclude(fromFile, includePath) {
        var raw = String(includePath);
        if (!raw) return { ok: false, error: "Empty include path in " + fromFile };
        if (/[*?]/.test(raw)) return { ok: false, error: "Wildcard include is not supported: " + raw };
        if (raw === "~" || raw.startsWith("~/")) return { ok: true, path: canonicalPath(homePath + raw.slice(1)) };
        if (raw.startsWith("/")) return { ok: true, path: canonicalPath(raw) };
        return { ok: true, path: canonicalPath(dirName(fromFile) + "/" + raw) };
    }
    function visit(path) {
        var canonical = canonicalPath(path);
        if (visited[canonical]) return { ok: false, error: "Include cycle at " + canonical };
        visited[canonical] = true;
        var read = normalizeReadResult(io.readFile(canonical), canonical);
        if (!read.ok) return { ok: false, error: read.error };
        files.push(canonical);
        var scanned = scanKdl(read.text, canonical);
        if (!scanned.ok) return scanned;
        if (scanned.modKey !== null) {
            if (modKey !== null && modKey !== scanned.modKey)
                return { ok: false, error: "Conflicting niri mod-key in " + canonical };
            modKey = scanned.modKey;
        }
        for (var i = 0; i < scanned.binds.length; i++) binds.push(scanned.binds[i]);
        for (var j = 0; j < scanned.includes.length; j++) {
            var resolved = resolveInclude(canonical, scanned.includes[j].path);
            if (!resolved.ok) return resolved;
            var nested = visit(resolved.path);
            if (!nested.ok) return nested;
        }
        return { ok: true };
    }
    var root = visit(rootPath);
    if (!root.ok) return root;
    return { ok: true, binds: binds, modKey: modKey || "Super", files: files };
}

function findChordCollision(tree, parsedChord, ignore) {
    if (!tree || !tree.ok || !parsedChord || !parsedChord.ok) return null;
    var key = parsedChord.matchKey;
    for (var i = 0; i < tree.binds.length; i++) {
        var bind = tree.binds[i];
        if (bind.matchKey !== key) continue;
        if (ignore && ignore.file === bind.file && ignore.line === bind.line) continue;
        return bind;
    }
    return null;
}

// ------------------------------------------------------------------ validation helpers

function valueIsSet(value) {
    if (!value || typeof value !== "object" || Array.isArray(value)) return false;
    return (Number(value.key) || 0) > 0 || (Number(value.keycode) || 0) > 0;
}

function sameHotkey(a, b) {
    if (!valueIsSet(a) && !valueIsSet(b)) return true;
    if (!valueIsSet(a) || !valueIsSet(b)) return false;
    return (Number(a.key) || 0) === (Number(b.key) || 0)
        && (Number(a.modifiers) || 0) === (Number(b.modifiers) || 0)
        && (Number(a.keycode ?? -1)) === (Number(b.keycode ?? -1));
}

// Build the UI-facing map from recorder config values + live niri reads.
// niriBinds: entries from get-binds (or tree binds); tree: full include collision scan.
function mapBindings(config, getBinds, tree, modKey) {
    var result = {};
    var live = [];
    var rawBinds = getBinds && Array.isArray(getBinds.binds) ? getBinds.binds : [];
    for (var i = 0; i < rawBinds.length; i++) {
        var item = rawBinds[i] || {};
        if (item.commented === true) continue;
        var parsed = parseChord(item.key_combo ?? item.chord ?? "", modKey || "Super");
        if (!parsed.ok) continue;
        live.push({
            chord: parsed.display,
            matchKey: parsed.matchKey,
            actionId: ownedActionId(item.action_raw ?? item.action ?? ""),
            key: parsed.key,
            modifiers: parsed.modifiers,
            hotkey: hotkeyFromChord(parsed.display, modKey || "Super")
        });
    }
    for (var c = 0; c < CATALOG.length; c++) {
        var entry = CATALOG[c];
        var cfgValue = config && typeof config === "object"
            ? valueAtPath(config, entry.path) : undefined;
        var value = cfgValue !== undefined ? cfgValue : entry.defaultHotkey;
        var ownBind = null;
        for (var j = 0; j < live.length; j++) {
            if (live[j].actionId === entry.id) { ownBind = live[j]; break; }
        }
        var chord = ownBind ? ownBind.chord : null;
        var parsedValue = valueIsSet(value) ? chordFromHotkey(value) : null;
        var proposed = parsedValue && parsedValue.ok ? parsedValue.chord : null;
        var conflict = null;
        var targetMatch = ownBind
            ? ownBind.matchKey
            : (parsedValue && parsedValue.ok ? parsedValue.matchKey : null);
        if (tree.ok && targetMatch) {
            var hits = tree.binds.filter(function(bind) { return bind.matchKey === targetMatch; });
            if (ownBind) {
                // The managed bind itself is expected in the tree; a second bind on the chord is not.
                if (hits.length > 1) conflict = { chord: hits[0].chord, file: hits[0].file, line: hits[0].line };
            } else if (hits.length > 0) {
                conflict = { chord: hits[0].chord, file: hits[0].file, line: hits[0].line };
            }
        }
        result[entry.path] = {
            path: entry.path,
            id: entry.id,
            label: entry.label,
            value: ownBind && ownBind.hotkey ? ownBind.hotkey : value,
            defaultHotkey: entry.defaultHotkey,
            chord: chord || proposed || "",
            activeChord: chord || "",
            owned: !!ownBind,
            actionId: ownBind ? ownBind.actionId : null,
            conflict: conflict,
            supported: !!(ownBind || (parsedValue && parsedValue.ok))
        };
    }
    return result;
}

function valueAtPath(obj, path) {
    var parts = String(path).split(".");
    var cur = obj;
    for (var i = 0; i < parts.length; i++) {
        if (!cur || typeof cur !== "object" || !hasOwn(cur, parts[i])) return undefined;
        cur = cur[parts[i]];
    }
    return cur;
}

function liveBindsFromGetBinds(getBinds, modKey) {
    var result = {};
    var rawBinds = getBinds && Array.isArray(getBinds.binds) ? getBinds.binds : [];
    for (var i = 0; i < rawBinds.length; i++) {
        var item = rawBinds[i] || {};
        if (item.commented === true) continue;
        var id = ownedActionId(item.action_raw ?? item.action ?? "");
        if (!id) continue;
        var parsed = parseChord(item.key_combo ?? "", modKey || "Super");
        if (!parsed.ok) continue;
        result[id] = {
            chord: parsed.display,
            rawChord: String(item.key_combo ?? parsed.display),
            matchKey: parsed.matchKey,
            hotkey: hotkeyFromChord(parsed.display, modKey || "Super")
        };
    }
    return result;
}

function exportHelpers() {
    return {
        CATALOG: CATALOG,
        ACTION_IDS: ACTION_IDS,
        catalogEntry: catalogEntry,
        actionIdForPath: actionIdForPath,
        actionCommand: actionCommand,
        ownedActionId: ownedActionId,
        gsrNameToXkb: gsrNameToXkb,
        parseChord: parseChord,
        normalizeModKey: normalizeModKey,
        chordFromHotkey: chordFromHotkey,
        hotkeyFromChord: hotkeyFromChord,
        scanKdl: scanKdl,
        readConfigTree: readConfigTree,
        findChordCollision: findChordCollision,
        valueIsSet: valueIsSet,
        sameHotkey: sameHotkey,
        mapBindings: mapBindings,
        liveBindsFromGetBinds: liveBindsFromGetBinds,
        valueAtPath: valueAtPath
    };
}

var exported = exportHelpers();

if (typeof module !== "undefined" && module.exports) {
    module.exports = exported;
}
