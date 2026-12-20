function isPlainObject(value) {
  return value !== null && typeof value === "object" && !Array.isArray(value);
}

function isFiniteInteger(value) {
  return (
    typeof value === "number" &&
    Number.isFinite(value) &&
    Math.floor(value) === value
  );
}

function hasOwn(obj, key) {
  return Object.prototype.hasOwnProperty.call(obj, key);
}

function parseConfig(rawText) {
  if (typeof rawText !== "string") return null;
  var parsed;
  try {
    parsed = JSON.parse(rawText);
  } catch (err) {
    return null;
  }
  return isPlainObject(parsed) ? parsed : null;
}

function clone(value) {
  if (Array.isArray(value)) {
    var arr = new Array(value.length);
    for (var i = 0; i < value.length; i++) {
      arr[i] = clone(value[i]);
    }
    return arr;
  }
  if (isPlainObject(value)) {
    var out = {};
    var keys = Object.keys(value);
    for (var j = 0; j < keys.length; j++) {
      out[keys[j]] = clone(value[keys[j]]);
    }
    return out;
  }
  return value;
}

function getPath(obj, path, fallback) {
  if (
    obj === null ||
    typeof obj !== "object" ||
    typeof path !== "string" ||
    path.length === 0
  ) {
    return fallback;
  }
  var parts = path.split(".");
  var current = obj;
  for (var i = 0; i < parts.length; i++) {
    var part = parts[i];
    if (
      current === null ||
      typeof current !== "object" ||
      !hasOwn(current, part)
    ) {
      return fallback;
    }
    current = current[part];
  }
  return current === undefined ? fallback : current;
}

function setPath(obj, path, value) {
  var root = clone(obj);
  if (!isPlainObject(root)) root = {};
  if (typeof path !== "string" || path.length === 0) return root;

  var parts = path.split(".");
  var current = root;
  for (var i = 0; i < parts.length - 1; i++) {
    var part = parts[i];
    if (!isPlainObject(current[part])) {
      current[part] = {};
    }
    current = current[part];
  }
  current[parts[parts.length - 1]] = clone(value);
  return root;
}

function serializeConfig(obj) {
  var text = JSON.stringify(obj, null, 2);
  if (text === undefined) text = "null";
  return text + "\n";
}

function rangeError(entry, value) {
  if (
    typeof entry.min === "number" &&
    Number.isFinite(entry.min) &&
    value < entry.min
  ) {
    return "value is below minimum " + entry.min;
  }
  if (
    typeof entry.max === "number" &&
    Number.isFinite(entry.max) &&
    value > entry.max
  ) {
    return "value is above maximum " + entry.max;
  }
  return null;
}

function validateHotkey(value) {
  if (!isPlainObject(value)) {
    return { ok: false, error: "expected a hotkey object" };
  }
  var key = value.key;
  var modifiers = value.modifiers;
  if (!isFiniteInteger(key) || key < 0) {
    return { ok: false, error: "hotkey key must be a non-negative integer" };
  }
  if (!isFiniteInteger(modifiers) || modifiers < 0) {
    return {
      ok: false,
      error: "hotkey modifiers must be a non-negative integer",
    };
  }

  var keycode;
  if (value.keycode === undefined) {
    keycode = -1;
  } else if (!isFiniteInteger(value.keycode) || value.keycode < -1) {
    return {
      ok: false,
      error: "hotkey keycode must be -1 or a non-negative integer",
    };
  } else {
    keycode = value.keycode;
  }

  if (key === 0 && modifiers === 0) {
    return {
      ok: true,
      value: { key: 0, modifiers: 0, keycode: keycode },
    };
  }
  if (key === 0) {
    if (keycode <= 0) {
      return {
        ok: false,
        error: "hotkey with key 0 and modifiers requires a positive keycode",
      };
    }
    return {
      ok: true,
      value: { key: key, modifiers: modifiers, keycode: keycode },
    };
  }
  if (modifiers > 0 && keycode === 0) {
    return {
      ok: false,
      error: "hotkey keycode 0 is not allowed with modifiers",
    };
  }
  return {
    ok: true,
    value: { key: key, modifiers: modifiers, keycode: keycode },
  };
}

function validateValue(entry, value) {
  if (!isPlainObject(entry) || typeof entry.type !== "string") {
    return { ok: false, error: "invalid schema entry" };
  }
  var type = entry.type;

  if (type === "bool") {
    if (typeof value !== "boolean") {
      return { ok: false, error: "expected a boolean" };
    }
    return { ok: true, value: value };
  }

  if (type === "int") {
    if (!isFiniteInteger(value)) {
      return { ok: false, error: "expected an integer" };
    }
    var intRange = rangeError(entry, value);
    if (intRange) return { ok: false, error: intRange };
    return { ok: true, value: value };
  }

  if (type === "double") {
    if (typeof value !== "number" || !Number.isFinite(value)) {
      return { ok: false, error: "expected a finite number" };
    }
    var doubleRange = rangeError(entry, value);
    if (doubleRange) return { ok: false, error: doubleRange };
    return { ok: true, value: value };
  }

  if (type === "string") {
    if (typeof value !== "string") {
      return { ok: false, error: "expected a string" };
    }
    return { ok: true, value: value };
  }

  if (type === "dir") {
    if (typeof value !== "string" || value.trim().length === 0) {
      return { ok: false, error: "expected a non-empty directory path" };
    }
    return { ok: true, value: value };
  }

  if (type === "enum") {
    if (!Array.isArray(entry.choices)) {
      return { ok: false, error: "enum entry has no choices" };
    }
    for (var i = 0; i < entry.choices.length; i++) {
      var choice = entry.choices[i];
      if (
        choice !== null &&
        typeof choice === "object" &&
        choice.value === value
      ) {
        return { ok: true, value: value };
      }
    }
    return { ok: false, error: "value is not one of the allowed choices" };
  }

  if (type === "hotkey") {
    return validateHotkey(value);
  }

  if (type === "joystick") {
    if (!isPlainObject(value)) {
      return { ok: false, error: "expected a joystick hotkey object" };
    }
    if (typeof value.buttons !== "string") {
      return { ok: false, error: "joystick buttons must be a string" };
    }
    if (typeof value.hold !== "boolean") {
      return { ok: false, error: "joystick hold must be a boolean" };
    }
    if (value.buttons.length > 0) {
      if (
        !/^[a-z0-9_]+(?:\+[a-z0-9_]+)*$/.test(value.buttons)
      ) {
        return {
          ok: false,
          error: "joystick buttons contain an invalid token",
        };
      }
      if (Array.isArray(entry.buttonChoices)) {
        var tokens = value.buttons.split("+");
        for (var t = 0; t < tokens.length; t++) {
          if (entry.buttonChoices.indexOf(tokens[t]) === -1) {
            return {
              ok: false,
              error: "joystick button is not allowed: " + tokens[t],
            };
          }
        }
      }
    }
    return {
      ok: true,
      value: { buttons: value.buttons, hold: value.hold },
    };
  }

  if (type === "audio_tracks") {
    if (!Array.isArray(value)) {
      return { ok: false, error: "expected an array of audio tracks" };
    }
    var tracks = [];
    for (var a = 0; a < value.length; a++) {
      var item = value[a];
      if (!isPlainObject(item)) {
        return {
          ok: false,
          error: "audio track " + a + " must be an object",
        };
      }
      if (typeof item.name !== "string") {
        return {
          ok: false,
          error: "audio track " + a + " name must be a string",
        };
      }
      if (!Array.isArray(item.audio_inputs)) {
        return {
          ok: false,
          error: "audio track " + a + " audio_inputs must be an array",
        };
      }
      var inputs = [];
      for (var b = 0; b < item.audio_inputs.length; b++) {
        if (typeof item.audio_inputs[b] !== "string") {
          return {
            ok: false,
            error:
              "audio track " + a + " audio_inputs must contain strings",
          };
        }
        inputs.push(item.audio_inputs[b]);
      }
      if (typeof item.application_audio_invert !== "boolean") {
        return {
          ok: false,
          error:
            "audio track " +
            a +
            " application_audio_invert must be a boolean",
        };
      }
      tracks.push({
        name: item.name,
        audio_inputs: inputs,
        application_audio_invert: item.application_audio_invert,
      });
    }
    return { ok: true, value: tracks };
  }

  if (type === "array_strings") {
    if (!Array.isArray(value)) {
      return { ok: false, error: "expected an array of strings" };
    }
    var strings = [];
    for (var s = 0; s < value.length; s++) {
      if (typeof value[s] !== "string") {
        return {
          ok: false,
          error: "array item " + s + " must be a string",
        };
      }
      strings.push(value[s]);
    }
    return { ok: true, value: strings };
  }

  return { ok: false, error: "unknown schema type: " + type };
}

function setTyped(obj, entry, value) {
  if (
    !isPlainObject(entry) ||
    typeof entry.path !== "string" ||
    entry.path.length === 0
  ) {
    return { ok: false, config: obj, error: "invalid schema entry path" };
  }
  var validated = validateValue(entry, value);
  if (!validated.ok) {
    return { ok: false, config: obj, error: validated.error };
  }
  return {
    ok: true,
    config: setPath(obj, entry.path, validated.value),
    error: null,
  };
}

function deepEqual(a, b) {
  if (a === b) return true;
  if (
    typeof a === "number" &&
    typeof b === "number" &&
    isNaN(a) &&
    isNaN(b)
  ) {
    return true;
  }
  if (
    a === null ||
    b === null ||
    typeof a !== "object" ||
    typeof b !== "object"
  ) {
    return false;
  }
  var aIsArray = Array.isArray(a);
  var bIsArray = Array.isArray(b);
  if (aIsArray || bIsArray) {
    if (!aIsArray || !bIsArray || a.length !== b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (!deepEqual(a[i], b[i])) return false;
    }
    return true;
  }
  var keysA = Object.keys(a);
  var keysB = Object.keys(b);
  if (keysA.length !== keysB.length) return false;
  for (var j = 0; j < keysA.length; j++) {
    var key = keysA[j];
    if (!hasOwn(b, key)) return false;
    if (!deepEqual(a[key], b[key])) return false;
  }
  return true;
}

function collectLeafPaths(value, prefix, out) {
  if (isPlainObject(value)) {
    var keys = Object.keys(value);
    if (keys.length === 0) {
      if (prefix) out.push(prefix);
      return;
    }
    for (var i = 0; i < keys.length; i++) {
      collectLeafPaths(
        value[keys[i]],
        prefix ? prefix + "." + keys[i] : keys[i],
        out
      );
    }
    return;
  }
  if (prefix) out.push(prefix);
}

function collectDiffPaths(before, after, prefix, out) {
  var beforeKeys = Object.keys(before);
  var i;
  for (i = 0; i < beforeKeys.length; i++) {
    var key = beforeKeys[i];
    var childPath = prefix ? prefix + "." + key : key;
    if (!hasOwn(after, key)) {
      collectLeafPaths(before[key], childPath, out);
    } else if (
      isPlainObject(before[key]) &&
      isPlainObject(after[key])
    ) {
      collectDiffPaths(before[key], after[key], childPath, out);
    } else if (!deepEqual(before[key], after[key])) {
      out.push(childPath);
    }
  }
  var afterKeys = Object.keys(after);
  for (i = 0; i < afterKeys.length; i++) {
    var afterKey = afterKeys[i];
    if (!hasOwn(before, afterKey)) {
      collectLeafPaths(
        after[afterKey],
        prefix ? prefix + "." + afterKey : afterKey,
        out
      );
    }
  }
}

function diffPaths(before, after) {
  var out = [];
  if (isPlainObject(before) && isPlainObject(after)) {
    collectDiffPaths(before, after, "", out);
  } else if (!deepEqual(before, after)) {
    if (isPlainObject(before)) collectLeafPaths(before, "", out);
    if (isPlainObject(after)) collectLeafPaths(after, "", out);
  }
  out.sort();
  return out;
}

function collectValidation(entries, config) {
  var problems = [];
  if (!Array.isArray(entries)) return problems;
  for (var i = 0; i < entries.length; i++) {
    var entry = entries[i];
    if (
      !isPlainObject(entry) ||
      typeof entry.path !== "string" ||
      entry.path.length === 0
    ) {
      continue;
    }
    var value = getPath(config, entry.path, undefined);
    if (value === undefined) continue;
    var result = validateValue(entry, value);
    if (!result.ok) {
      problems.push({ path: entry.path, error: result.error });
    }
  }
  return problems;
}

if (typeof module !== "undefined" && module.exports) {
  module.exports = {
    parseConfig: parseConfig,
    clone: clone,
    getPath: getPath,
    setPath: setPath,
    validateValue: validateValue,
    setTyped: setTyped,
    serializeConfig: serializeConfig,
    diffPaths: diffPaths,
    collectValidation: collectValidation,
  };
}
