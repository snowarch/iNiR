// Pure view helpers for RecorderHome / RecorderSettings and their controls.
// Loads in QML (`import "recorderView.js" as View`) and in Bun via createRequire.

function hasOwn(obj, key) {
    return Object.prototype.hasOwnProperty.call(obj, key);
}

function asArray(value) {
    return value !== null && value !== undefined && typeof value === "object"
        && typeof value.length === "number" ? value : [];
}

function trimSlash(path) {
    return String(path || "").replace(/\/+$/, "");
}

function resolveDir(raw, fallbackName, home) {
    var s = typeof raw === "string" ? raw.trim() : "";
    if (!s) s = "~/" + (fallbackName || "Videos");
    var h = trimSlash(home);
    if (s === "~") return h || "/";
    if (s.indexOf("~/") === 0) return (h || "") + s.slice(1);
    if (s.charAt(0) === "/") return s;
    return (h ? h + "/" : "") + s;
}

// Which capture mode owns the folder shown on the home page.
function activeMode(state) {
    var s = state || {};
    if (s.record) return "record";
    if (s.replay) return "replay";
    return "record";
}

function recordingsDirectory(config, state, home) {
    var mode = activeMode(state);
    var raw = config && config[mode] ? config[mode].save_directory : "";
    if (raw === undefined || raw === null || String(raw).trim() === "") {
        raw = config && config.record ? config.record.save_directory : "";
    }
    return resolveDir(raw, "Videos", home);
}

function screenshotsDirectory(config, home) {
    var raw = config && config.screenshot ? config.screenshot.save_directory : "";
    return resolveDir(raw, "Pictures", home);
}

// Short native audio token for capture tiles: System, Mic, Both, Apps or Audio.
function audioSummary(config, state) {
    var mode = activeMode(state);
    var tracks = config && config[mode] && config[mode].record_options
        ? config[mode].record_options.audio_track_item
        : null;
    if (typeof tracks !== "object" || tracks === null || typeof tracks.length !== "number" || tracks.length === 0)
        return "No audio";
    var hasSystem = false, hasMic = false, hasApps = false, hasDevice = false, count = 0;
    for (var i = 0; i < tracks.length; i++) {
        var inputs = tracks[i] ? asArray(tracks[i].audio_inputs) : [];
        for (var j = 0; j < inputs.length; j++) {
            var token = String(inputs[j] || "");
            if (!token) continue;
            count++;
            if (token.indexOf("app:") === 0) {
                hasApps = true;
                continue;
            }
            var id = token.indexOf("device:") === 0 ? token.slice(7) : token;
            var lower = id.toLowerCase();
            if (lower === "default_output" || lower.indexOf("monitor") >= 0 || lower.indexOf("output") >= 0
                    || lower.indexOf("sink") >= 0 || lower.indexOf("speaker") >= 0 || lower.indexOf("hdmi") >= 0) {
                hasSystem = true;
            } else if (lower.indexOf("mic") >= 0 || lower.indexOf("input") >= 0 || lower.indexOf("aec") >= 0) {
                hasMic = true;
            } else {
                hasDevice = true;
            }
        }
    }
    if (count === 0) return "No audio";
    if (hasSystem && hasMic) return "Both";
    if (hasSystem && !hasApps && !hasDevice) return "System";
    if (hasMic && !hasApps && !hasDevice) return "Mic";
    if (hasApps && !hasSystem && !hasMic && !hasDevice) return "Applications";
    if (hasSystem && !hasMic && !hasDevice) return "System";
    if (hasMic && !hasSystem && !hasDevice) return "Mic";
    return "Audio";
}

function choiceKey(value) {
    return typeof value + ":" + String(value);
}

// Runtime-enumerated choices (capabilities) are authoritative when supplied; static schema
// choices + live monitors are only the fallback when no probe answered. A saved value that is not
// in the list stays visible as a disabled option so it round-trips without becoming a new candidate.
function normalizeRuntimeOptions(runtimeChoices) {
    var src = asArray(runtimeChoices);
    var out = [];
    for (var i = 0; i < src.length; i++) {
        var item = src[i];
        if (item === null || item === undefined) continue;
        if (typeof item === "object") {
            if (!hasOwn(item, "value")) continue;
            out.push({
                value: item.value,
                label: item.label !== undefined && item.label !== null ? String(item.label) : String(item.value),
                unavailable: item.unavailable === true
            });
        } else {
            out.push({ value: item, label: String(item), unavailable: false });
        }
    }
    return out;
}

function fallbackChoicesFor(entry, monitorNames) {
    var out = [];
    var base = entry ? asArray(entry.choices) : [];
    for (var i = 0; i < base.length; i++) {
        var c = base[i];
        if (c === null || typeof c !== "object") continue;
        out.push({ value: c.value, label: String(c.label !== undefined ? c.label : c.value), unavailable: false });
    }
    if (entry && entry.dynamic && typeof entry.path === "string"
            && /(?:^|\.)record_area_option$/.test(entry.path)) {
        var monitors = asArray(monitorNames);
        for (var m = 0; m < monitors.length; m++) {
            var name = String(monitors[m] || "").trim();
            if (!name) continue;
            var exists = false;
            for (var k = 0; k < out.length; k++) {
                if (out[k].value === name) { exists = true; break; }
            }
            if (!exists) out.push({ value: name, label: name, unavailable: false });
        }
    }
    return out;
}

function choicesFor(entry, current, runtimeChoices, monitorNames) {
    var out = [];
    var seen = {};
    var hasRuntime = runtimeChoices !== undefined && runtimeChoices !== null;
    var source = hasRuntime ? normalizeRuntimeOptions(runtimeChoices) : fallbackChoicesFor(entry, monitorNames);
    for (var i = 0; i < source.length; i++) {
        var opt = source[i];
        var key = choiceKey(opt.value);
        if (hasOwn(seen, key)) continue;
        seen[key] = true;
        var isCurrent = current !== undefined && current !== null && opt.value === current;
        if (opt.unavailable && !isCurrent) continue;
        out.push({
            value: opt.value,
            label: opt.label + (opt.unavailable ? " (unavailable)" : ""),
            disabled: opt.unavailable === true
        });
    }
    if (current !== undefined && current !== null && !hasOwn(seen, choiceKey(current))) {
        out.unshift({
            value: current,
            label: (String(current) === "" ? "(not set)" : String(current)) + " (current)",
            disabled: true
        });
    }
    return out;
}

function sectionsForGroup(schema, group) {
    var entries = schema ? asArray(schema.entries) : [];
    var out = [];
    var byTitle = {};
    for (var i = 0; i < entries.length; i++) {
        var entry = entries[i];
        if (!entry || entry.group !== group) continue;
        var title = String(entry.section || "General");
        var key = "section:" + title;
        if (!hasOwn(byTitle, key)) {
            byTitle[key] = { title: title, entries: [] };
            out.push(byTitle[key]);
        }
        byTitle[key].entries.push(entry);
    }
    return out;
}

var WEBCAM_SETUP_PATH = "@webcam_setup";

function schemaEntryForPath(schema, path) {
    var entries = schema ? asArray(schema.entries) : [];
    for (var i = 0; i < entries.length; i++) {
        if (entries[i] && entries[i].path === path) return entries[i];
    }
    return null;
}

function configValueAt(config, path) {
    if (config === null || config === undefined || typeof config !== "object"
            || typeof path !== "string" || path.length === 0)
        return undefined;
    var parts = path.split(".");
    var current = config;
    for (var i = 0; i < parts.length; i++) {
        if (current === null || current === undefined || typeof current !== "object"
                || !hasOwn(current, parts[i]))
            return undefined;
        current = current[parts[i]];
    }
    return current === undefined ? undefined : current;
}

function effectiveValue(schema, config, path, fallback) {
    var raw = configValueAt(config, path);
    if (raw !== undefined && raw !== null) return raw;
    var entry = schemaEntryForPath(schema, path);
    if (entry) {
        var def = defaultFor(schema, entry);
        if (def !== undefined && def !== null) return def;
        if (entry.type === "bool") return false;
    }
    return fallback;
}

function streamingService(schema, config) {
    var raw = configValueAt(config, "streaming.service");
    if (raw === undefined || raw === null || String(raw).length === 0)
        raw = configValueAt(config, "streaming.streaming_service");
    if (raw !== undefined && raw !== null && String(raw).length > 0) return String(raw);
    var entry = schemaEntryForPath(schema, "streaming.service");
    var def = entry ? defaultFor(schema, entry) : undefined;
    if (def !== undefined && def !== null && String(def).length > 0) return String(def);
    return "twitch";
}

function modeForRecordOptionsPath(path, group) {
    var index = path.indexOf(".record_options.");
    if (index >= 0) return path.slice(0, index);
    var g = String(group || "");
    if (g === "stream") return "streaming";
    return g;
}

function recordOptionsPrefix(path, group) {
    var index = path.indexOf(".record_options.");
    if (index >= 0) return path.slice(0, index) + ".record_options";
    var mode = modeForRecordOptionsPath(path, group);
    return mode.length > 0 ? mode + ".record_options" : "";
}

function advancedViewEnabled(schema, config, group) {
    var g = String(group || "");
    var mode = g === "stream" ? "streaming" : g;
    if (mode.length === 0) return false;
    return effectiveValue(schema, config, mode + ".record_options.advanced_view", false) === true;
}

function webcamSetupValue(schema, config, group) {
    var prefix = String(group || "") + ".record_options.";
    var width = Number(effectiveValue(schema, config, prefix + "webcam_camera_width", 0));
    var height = Number(effectiveValue(schema, config, prefix + "webcam_camera_height", 0));
    var fps = Number(effectiveValue(schema, config, prefix + "webcam_camera_fps", 0));
    if (!isFinite(width)) width = 0;
    if (!isFinite(height)) height = 0;
    if (!isFinite(fps)) fps = 0;
    return Math.round(width) + "x" + Math.round(height) + "@" + Math.round(fps) + "hz";
}

function parseWebcamSetupValue(value) {
    var match = /^(\d+)x(\d+)@(\d+)hz$/.exec(String(value === null || value === undefined ? "" : value));
    if (!match) return null;
    return {
        width: parseInt(match[1], 10),
        height: parseInt(match[2], 10),
        fps: parseInt(match[3], 10)
    };
}

function webcamSetupEdits(schema, group, value) {
    var parsed = parseWebcamSetupValue(value);
    if (!parsed) return [];
    var prefix = String(group || "") + ".record_options.";
    var fields = [
        ["webcam_camera_width", parsed.width],
        ["webcam_camera_height", parsed.height],
        ["webcam_camera_fps", parsed.fps]
    ];
    var out = [];
    for (var i = 0; i < fields.length; i++) {
        var entry = schemaEntryForPath(schema, prefix + fields[i][0]);
        if (!entry) return [];
        out.push({ entry: entry, value: fields[i][1] });
    }
    return out;
}

function webcamSetupChoices(schema, config, group, catalog) {
    var prefix = String(group || "") + ".record_options.";
    var camera = effectiveValue(schema, config, prefix + "webcam_source", "");
    camera = camera === undefined || camera === null ? "" : String(camera);
    var format = effectiveValue(schema, config, prefix + "webcam_video_format", "auto");
    format = format === undefined || format === null || String(format).length === 0 ? "auto" : String(format);
    var current = webcamSetupValue(schema, config, group);
    var base = [];
    var setupsByCamera = catalog && catalog.choices ? catalog.choices.webcamSetupsByCamera : null;
    var authoritative = setupsByCamera !== null && setupsByCamera !== undefined
        && typeof setupsByCamera === "object";
    if (authoritative && hasOwn(setupsByCamera, camera)) {
        var byFormat = setupsByCamera[camera];
        if (byFormat && typeof byFormat === "object" && hasOwn(byFormat, format))
            base = asArray(byFormat[format]);
    }
    var out = [];
    var seen = {};
    function pushChoice(value, label, unavailable) {
        var key = choiceKey(value);
        if (hasOwn(seen, key)) return;
        seen[key] = true;
        var item = { value: value, label: label };
        if (unavailable) {
            item.unavailable = true;
            item.disabled = true;
        }
        out.push(item);
    }
    if (current === "0x0@0hz") {
        pushChoice(current, "Camera default (0x0@0hz)", false);
    } else if (current.length > 0 && current !== "0x0@0hz") {
        var currentPresent = false;
        for (var i = 0; i < base.length; i++) {
            if (base[i] && base[i].value === current) { currentPresent = true; break; }
        }
        if (!currentPresent) pushChoice(current, String(current), authoritative);
    }
    for (var j = 0; j < base.length; j++) {
        var opt = base[j];
        if (!opt || !hasOwn(opt, "value")) continue;
        pushChoice(opt.value, opt.label !== undefined && opt.label !== null ? String(opt.label) : String(opt.value),
            opt.unavailable === true);
    }
    return out;
}

function webcamSetupValues(list) {
    var src = asArray(list);
    var seen = {};
    var out = [];
    for (var i = 0; i < src.length; i++) {
        var item = src[i];
        if (item === null || item === undefined) continue;
        if (typeof item === "object") {
            if (item.unavailable === true) continue;
            var rawValue = item.value;
            if (rawValue === undefined || rawValue === null) continue;
            item = rawValue;
        }
        var value = String(item);
        if (value.length === 0 || hasOwn(seen, value)) continue;
        seen[value] = true;
        out.push(value);
    }
    out.sort(function(a, b) {
        var pa = parseWebcamSetupValue(a);
        var pb = parseWebcamSetupValue(b);
        var areaA = pa ? pa.width * pa.height : -1;
        var areaB = pb ? pb.width * pb.height : -1;
        if (areaA !== areaB) return areaB - areaA;
        var fpsA = pa ? pa.fps : -1;
        var fpsB = pb ? pb.fps : -1;
        return fpsB - fpsA;
    });
    return out;
}

function webcamCatalogFormats(byFormat) {
    var out = [{ value: "auto", label: "Auto (recommended)" }];
    if (webcamSetupValues(byFormat && byFormat.yuyv).length > 0)
        out.push({ value: "yuyv", label: "YUYV (Fastest)" });
    if (webcamSetupValues(byFormat && byFormat.mjpeg).length > 0)
        out.push({ value: "mjpeg", label: "Motion-JPEG (Slower)" });
    return out;
}

function webcamCatalogCamera(catalog, camera) {
    if (typeof camera !== "string" || camera.length === 0) return null;
    var setups = catalog && catalog.choices ? catalog.choices.webcamSetupsByCamera : null;
    if (!setups || typeof setups !== "object" || !hasOwn(setups, camera)) return null;
    var byFormat = setups[camera];
    return byFormat && typeof byFormat === "object" ? byFormat : null;
}

function webcamSetupList(byFormat, format) {
    if (!byFormat || typeof byFormat !== "object") return [];
    var raw;
    if (format === "auto") {
        raw = asArray(byFormat.yuyv).concat(asArray(byFormat.mjpeg));
        if (raw.length === 0) raw = asArray(byFormat.auto);
    } else if (hasOwn(byFormat, format)) {
        raw = asArray(byFormat[format]);
    } else {
        return [];
    }
    return webcamSetupValues(raw);
}

function webcamTransitionEdit(entry, value, runtimeChoices) {
    var edit = { entry: entry, value: value };
    if (runtimeChoices !== undefined && runtimeChoices !== null)
        edit.runtimeChoices = runtimeChoices;
    return edit;
}

function appendWebcamSetupFallback(edits, schema, config, group, byFormat, format) {
    var choices = webcamSetupList(byFormat, format);
    if (choices.length === 0) return;
    var current = webcamSetupValue(schema, config, group);
    if (choices.indexOf(current) >= 0) return;
    var setupEdits = webcamSetupEdits(schema, group, choices[0]);
    for (var i = 0; i < setupEdits.length; i++) edits.push(setupEdits[i]);
}

// Mirrors GSR-UI: a source switch keeps the stored format when the camera offers it
// (otherwise falls back to auto), then reselects a compatible retained setup or the
// first sorted option. Format switches do the same for setups. None/unknown cameras
// store only the source/format edit and leave the remaining stored preferences intact.
// Returns null for non-webcam entries.
function webcamTransitionEdits(schema, config, catalog, entry, value, runtimeChoices) {
    if (!entry || typeof entry.path !== "string") return null;
    var path = entry.path;
    var isSource = /(?:^|\.)record_options\.webcam_source$/.test(path);
    var isFormat = /(?:^|\.)record_options\.webcam_video_format$/.test(path);
    if (!isSource && !isFormat) return null;

    var prefix = recordOptionsPrefix(path, entry.group);
    var group = prefix.slice(0, -".record_options".length);
    var formatPath = prefix + ".webcam_video_format";
    var formatEntry = schemaEntryForPath(schema, formatPath);
    var edits = [];

    if (isSource) {
        var source = value === undefined || value === null ? "" : String(value);
        var sourceEntry = schemaEntryForPath(schema, path) || entry;
        edits.push(webcamTransitionEdit(sourceEntry, source, runtimeChoices));
        if (source.length === 0) return edits;
        var sourceCamera = webcamCatalogCamera(catalog, source);
        if (!sourceCamera) return edits;

        var currentFormatRaw = effectiveValue(schema, config, formatPath, "auto");
        var currentFormat = currentFormatRaw === undefined || currentFormatRaw === null
            || String(currentFormatRaw).length === 0 ? "auto" : String(currentFormatRaw);
        var formats = webcamCatalogFormats(sourceCamera);
        var formatSupported = false;
        for (var i = 0; i < formats.length; i++) {
            if (formats[i].value === currentFormat) { formatSupported = true; break; }
        }
        var nextFormat = formatSupported ? currentFormat : "auto";
        if (nextFormat !== currentFormat && formatEntry)
            edits.push(webcamTransitionEdit(formatEntry, nextFormat, formats));
        appendWebcamSetupFallback(edits, schema, config, group, sourceCamera, nextFormat);
        return edits;
    }

    var format = value === undefined || value === null ? "" : String(value);
    var entryForFormat = schemaEntryForPath(schema, path) || entry;
    edits.push(webcamTransitionEdit(entryForFormat, format, runtimeChoices));
    var sourceRaw = effectiveValue(schema, config, prefix + ".webcam_source", "");
    var camera = sourceRaw === undefined || sourceRaw === null ? "" : String(sourceRaw);
    if (camera.length === 0) return edits;
    var cameraSetups = webcamCatalogCamera(catalog, camera);
    if (!cameraSetups) return edits;
    appendWebcamSetupFallback(edits, schema, config, group, cameraSetups, format);
    return edits;
}

var WEBCAM_BODY_SUFFIXES = [
    "webcam_flip_horizontally",
    "webcam_video_format",
    "webcam_camera_width",
    "webcam_camera_height",
    "webcam_camera_fps",
    "webcam_x",
    "webcam_y",
    "webcam_width",
    "webcam_height"
];

function isWebcamBodyPath(path) {
    var index = path.lastIndexOf(".record_options.");
    if (index < 0) return false;
    var tail = path.slice(index + ".record_options.".length);
    for (var i = 0; i < WEBCAM_BODY_SUFFIXES.length; i++) {
        if (tail === WEBCAM_BODY_SUFFIXES[i]) return true;
    }
    return false;
}

function streamingFieldAllowed(service, path) {
    var map = {
        twitch: ["streaming.twitch.key"],
        youtube: ["streaming.youtube.key"],
        rumble: ["streaming.rumble.key"],
        kick: ["streaming.kick.url", "streaming.kick.key"],
        whip: ["streaming.whip.url", "streaming.whip.bearer_token"],
        custom: ["streaming.custom.url", "streaming.custom.key", "streaming.custom.container"]
    };
    if (!hasOwn(map, service)) return false;
    var allowed = map[service];
    for (var i = 0; i < allowed.length; i++) {
        if (path === allowed[i]) return true;
    }
    return false;
}

// GSR-UI settings with no native direct-capture equivalent. Their stored config
// values are left untouched; only the editing controls are gated out.
var UNSUPPORTED_SETTING_PATHS = {
    "main.tint_color": "ui-only",
    "main.rounded_corners": "ui-only",
    "main.notification_speed": "notifications",
    "main.language": "ui-only",
    "main.show_tray_icon": "tray",
    "record.organize_into_folders": "post-capture",
    "record.name_after_captured_application": "post-capture",
    "record.save_video_to_clipboard": "clipboard",
    "record.custom_script": "script",
    "replay.organize_into_folders": "post-capture",
    "replay.name_after_captured_application": "post-capture",
    "replay.suspend_replay_while_recording": "replay-startup",
    "replay.save_video_to_clipboard": "clipboard",
    "replay.custom_script": "script",
    "replay.turn_on_replay_automatically_mode": "replay-startup",
    "replay.only_start_replay_if_power_supply_connected": "replay-startup",
    "screenshot.organize_into_folders": "post-capture",
    "screenshot.name_after_captured_application": "post-capture",
    "screenshot.save_screenshot_to_disk": "screenshot-sink",
    "screenshot.save_screenshot_to_clipboard": "clipboard",
    "screenshot.custom_script": "script",
    "screenshot.show_notifications": "notifications",
    "screenshot.use_led_indicator": "indicator"
};

function unsupportedSettingReason(entry, group) {
    if (!entry) return "";
    var path = typeof entry.path === "string" ? entry.path : "";
    var entryGroup = String(entry.group || group || "");
    if (entryGroup === "editor" || /^video_editor\./.test(path)) return "editor";
    if (hasOwn(UNSUPPORTED_SETTING_PATHS, path)) return UNSUPPORTED_SETTING_PATHS[path];
    if (/(?:^|\.)record_options\.(?:show_notifications|use_led_indicator)$/.test(path))
        return /\.show_notifications$/.test(path) ? "notifications" : "indicator";
    if (/^main\.joystick_/.test(path)) return "joystick";
    return "";
}

function isEntrySupported(entry, group) {
    return unsupportedSettingReason(entry, group).length === 0;
}

function isEntryVisible(entry, group, config, catalog, schema) {
    if (!entry) return false;
    var path = typeof entry.path === "string" ? entry.path : "";
    if (!isEntrySupported(entry, group)) return false;
    if (path.length === 0) return true;
    var entryGroup = String(entry.group || group || "");

    if (path === WEBCAM_SETUP_PATH) {
        var setupPrefix = String(entry.group || group || "") + ".record_options.";
        var setupCamera = effectiveValue(schema, config, setupPrefix + "webcam_source", "");
        return setupCamera !== undefined && setupCamera !== null && String(setupCamera).length > 0;
    }

    if (/(?:^|\.)record_options\.(?:enable_vulkan_video_encoding|overclock)$/.test(path))
        return false;

    if (/(?:^|\.)record_options\.webcam_source$/.test(path)) return true;

    if (isWebcamBodyPath(path)) {
        var webcamPrefix = recordOptionsPrefix(path, entryGroup) + ".";
        var camera = effectiveValue(schema, config, webcamPrefix + "webcam_source", "");
        return camera !== undefined && camera !== null && String(camera).length > 0;
    }

    if (/^screenshot\./.test(path)) {
        var screenshotArea = effectiveValue(schema, config, "screenshot.record_area_option", "screen");
        if (/^screenshot\.image_(?:width|height)$/.test(path)) {
            return effectiveValue(schema, config, "screenshot.change_image_resolution", false) === true;
        }
        if (/(?:^|\.)reset_portal_selection$/.test(path)) {
            return String(screenshotArea) === "portal";
        }
    }

    if (/(?:^|\.)record_options\.reset_portal_selection$/.test(path)) {
        var resetPrefix = recordOptionsPrefix(path, entryGroup) + ".";
        var resetArea = effectiveValue(schema, config, resetPrefix + "record_area_option", "focused_monitor");
        return String(resetArea) === "portal";
    }

    if (/^streaming\./.test(path) && !/^streaming\.record_options\./.test(path)) {
        if (path === "streaming.service" || path === "streaming.streaming_service") return true;
        return streamingFieldAllowed(streamingService(schema, config), path);
    }

    if (/(?:^|\.)record_options\.(?:record_area_width|record_area_height)$/.test(path)) {
        var widthPrefix = recordOptionsPrefix(path, entryGroup) + ".";
        var areaWidth = effectiveValue(schema, config, widthPrefix + "record_area_option", "focused_monitor");
        return String(areaWidth) === "focused";
    }
    if (/(?:^|\.)record_options\.change_video_resolution$/.test(path)) {
        var changePrefix = recordOptionsPrefix(path, entryGroup) + ".";
        var changeArea = effectiveValue(schema, config, changePrefix + "record_area_option", "focused_monitor");
        return String(changeArea) !== "focused";
    }
    if (/(?:^|\.)record_options\.(?:video_width|video_height)$/.test(path)) {
        var videoPrefix = recordOptionsPrefix(path, entryGroup) + ".";
        var videoArea = effectiveValue(schema, config, videoPrefix + "record_area_option", "focused_monitor");
        if (String(videoArea) === "focused") return false;
        return effectiveValue(schema, config, videoPrefix + "change_video_resolution", false) === true;
    }
    if (/(?:^|\.)record_options\.video_bitrate$/.test(path)) {
        var bitratePrefix = recordOptionsPrefix(path, entryGroup) + ".";
        var quality = effectiveValue(schema, config, bitratePrefix + "video_quality", "very_high");
        return String(quality) === "custom";
    }

    var isMediaGroup = entryGroup === "record" || entryGroup === "replay" || entryGroup === "stream"
        || /^(?:record|replay|streaming)\.record_options\./.test(path);
    if (isMediaGroup) {
        var mediaPrefix = recordOptionsPrefix(path, entryGroup) + ".";
        var advanced = effectiveValue(schema, config, mediaPrefix + "advanced_view", false) === true;

        if (/(?:^|\.)record_options\.low_power_mode$/.test(path)) {
            if (!advanced) return false;
            var vendor = catalog && catalog.info && catalog.info.vendor
                ? String(catalog.info.vendor).toLowerCase() : "";
            return vendor === "amd";
        }

        if (/(?:^|\.)record_options\.(?:audio_codec|color_range|pixel_format|codec|framerate_mode)$/.test(path)) {
            if (!advanced) return false;
        }

        if (String(entry.section || "General") === "General" && !advanced)
            return false;
    }

    if (/^video_editor\./.test(path) || entryGroup === "editor") {
        if (path === "video_editor.save_directory") {
            return effectiveValue(schema, config, "video_editor.save_in_same_directory_as_video", true) !== true;
        }
        if (path.indexOf("video_editor.encoding.") === 0 && path !== "video_editor.encoding.enabled") {
            if (effectiveValue(schema, config, "video_editor.encoding.enabled", false) !== true)
                return false;
            if (path === "video_editor.encoding.file_size.target_mib") {
                return effectiveValue(schema, config, "video_editor.encoding.file_size.enabled", false) === true;
            }
            if (path === "video_editor.encoding.resolution.width"
                    || path === "video_editor.encoding.resolution.height") {
                return effectiveValue(schema, config, "video_editor.encoding.resolution.enabled", false) === true;
            }
        }
    }

    return true;
}

function visibleSections(schema, group, config, catalog) {
    var entries = schema ? asArray(schema.entries) : [];
    var out = [];
    var byTitle = {};
    function addEntry(title, entry) {
        var key = "section:" + title;
        if (!hasOwn(byTitle, key)) {
            byTitle[key] = { title: title, entries: [] };
            out.push(byTitle[key]);
        }
        byTitle[key].entries.push(entry);
    }
    for (var i = 0; i < entries.length; i++) {
        var entry = entries[i];
        if (!entry || entry.group !== group) continue;
        var path = typeof entry.path === "string" ? entry.path : "";
        if (/(?:^|\.)record_options\.webcam_camera_(?:width|height|fps)$/.test(path)) continue;
        if (!isEntryVisible(entry, group, config, catalog, schema)) continue;
        var title = String(entry.section || "General");
        addEntry(title, entry);
        if (/(?:^|\.)record_options\.webcam_video_format$/.test(path)) {
            var synthetic = {
                type: "webcam_setup",
                label: "Video setup",
                path: WEBCAM_SETUP_PATH,
                group: group,
                section: "Webcam",
                dynamic: true
            };
            if (isEntryVisible(synthetic, group, config, catalog, schema))
                addEntry(title, synthetic);
        }
    }
    return out;
}

function countForGroup(schema, group) {
    var entries = schema ? asArray(schema.entries) : [];
    var count = 0;
    for (var i = 0; i < entries.length; i++) {
        if (entries[i] && entries[i].group === group && isEntrySupported(entries[i], group)) count++;
    }
    return count;
}

function groupHasVisibleEntries(schema, group, config, catalog) {
    if (!schema || typeof group !== "string" || group.length === 0) return false;
    return visibleSections(schema, group, config, catalog).length > 0;
}

function visibleGroups(schema, groups, config, catalog) {
    var source = asArray(groups);
    var out = [];
    for (var i = 0; i < source.length; i++) {
        var group = source[i];
        if (!group || !group.id) continue;
        if (groupHasVisibleEntries(schema, String(group.id), config, catalog)) out.push(group);
    }
    return out;
}

function groupLabel(schema, group) {
    var groups = schema ? asArray(schema.groups) : [];
    for (var i = 0; i < groups.length; i++) {
        if (groups[i] && groups[i].id === group) return String(groups[i].label || group);
    }
    return String(group || "");
}

function defaultFor(schema, entry) {
    if (!entry) return undefined;
    if (entry.type === "hotkey" && schema && schema.hotkey_defaults
            && hasOwn(schema.hotkey_defaults, entry.path)) {
        return schema.hotkey_defaults[entry.path];
    }
    if (entry.type === "joystick" && schema && schema.joystick_defaults
            && hasOwn(schema.joystick_defaults, entry.path)) {
        return schema.joystick_defaults[entry.path];
    }
    return entry.default;
}

function hotkeyIsSet(value) {
    if (!value || typeof value !== "object") return false;
    return (Number(value.key) || 0) > 0 || (Number(value.keycode) || 0) > 0;
}

function hotkeyEquals(a, b) {
    var aKey = a && typeof a === "object" ? Number(a.key) || 0 : 0;
    var bKey = b && typeof b === "object" ? Number(b.key) || 0 : 0;
    var aMod = a && typeof a === "object" ? Number(a.modifiers) || 0 : 0;
    var bMod = b && typeof b === "object" ? Number(b.modifiers) || 0 : 0;
    var aCode = a && typeof a === "object" && a.keycode !== undefined ? Number(a.keycode) : -1;
    var bCode = b && typeof b === "object" && b.keycode !== undefined ? Number(b.keycode) : -1;
    if (!isFinite(aCode)) aCode = -1;
    if (!isFinite(bCode)) bCode = -1;
    return aKey === bKey && aMod === bMod && aCode === bCode;
}

function joystickTokens(value) {
    var raw = "";
    if (typeof value === "string") raw = value;
    else if (value && typeof value === "object" && typeof value.buttons === "string") raw = value.buttons;
    if (!raw.trim()) return [];
    var parts = raw.split("+");
    var out = [];
    for (var i = 0; i < parts.length; i++) {
        var token = parts[i].trim();
        if (token) out.push(token);
    }
    return out;
}

function joystickLabel(value) {
    var tokens = joystickTokens(value);
    return tokens.length ? tokens.join(" + ") : "";
}

function joystickIsSet(value) {
    return joystickTokens(value).length > 0;
}

function joystickEquals(a, b) {
    var aButtons = a && typeof a === "object" && typeof a.buttons === "string" ? a.buttons : "";
    var bButtons = b && typeof b === "object" && typeof b.buttons === "string" ? b.buttons : "";
    var aHold = !!(a && typeof a === "object" && a.hold === true);
    var bHold = !!(b && typeof b === "object" && b.hold === true);
    return aButtons === bButtons && aHold === bHold;
}

function joystickTokenLabel(token) {
    var labels = {
        guide: "Guide", menu: "Menu", view: "View", share: "Share",
        a: "A", b: "B", x: "X", y: "Y",
        left_bumper: "LB", right_bumper: "RB",
        left_trigger: "LT", right_trigger: "RT",
        left_stick: "L3", right_stick: "R3",
        dpad_up: "D-pad up", dpad_down: "D-pad down",
        dpad_left: "D-pad left", dpad_right: "D-pad right"
    };
    return hasOwn(labels, token) ? labels[token] : String(token || "");
}

function audioInputLabel(token) {
    var s = String(token === null || token === undefined ? "" : token);
    if (s === "default_output") return "Default output";
    if (s.indexOf("device:") === 0) {
        var device = s.slice(7);
        if (device === "default_output") return "Default output";
        return "Device · " + device;
    }
    if (s.indexOf("app:") === 0) return "App · " + s.slice(4);
    return s.length ? s : "Empty";
}

var JOYSTICK_ALONE = { guide: true, view: true, share: true };

function isValidJoystickCombo(tokens) {
    if (!tokens || typeof tokens.length !== "number") return false;
    if (tokens.length === 0) return true;
    if (tokens.length === 1) return hasOwn(JOYSTICK_ALONE, tokens[0]);
    return tokens.length === 2;
}

function isValidAudioInput(raw) {
    var s = String(raw === null || raw === undefined ? "" : raw).trim();
    if (!s) return false;
    if (s === "default_output") return true;
    if (s.indexOf("device:") === 0) {
        var device = s.slice(7);
        return device.length > 0 && !/\s/.test(device) && device.indexOf("|") < 0;
    }
    if (s.indexOf("app:") === 0) {
        var app = s.slice(4);
        return app.length > 0 && app.indexOf("|") < 0;
    }
    return false;
}

// capabilities.catalog.audio -> normalized groups of { value, label, unavailable }.
// Token values stay literal ("device:<id>", "app:<name>", "default_output"); lists that only carry
// ids get the group's prefix so a picker can emit a valid GSR audio input directly.
function audioTokenKey(value) {
    var s = String(value === null || value === undefined ? "" : value).trim();
    if (s === "default_output" || s === "device:default_output") return "default_output";
    return s;
}

function catalogAudio(catalog) {
    var c = catalog && typeof catalog === "object" ? catalog : {};
    function norm(list, kind) {
        var src = asArray(list);
        var seen = {};
        var out = [];
        for (var i = 0; i < src.length; i++) {
            var item = src[i];
            if (item === null || item === undefined) continue;
            var raw, rawLabel, unavailable = false;
            if (typeof item === "object") {
                raw = item.value !== undefined ? item.value : (item.id !== undefined ? item.id : item.name);
                rawLabel = item.label !== undefined ? item.label : (item.name !== undefined ? item.name : raw);
                unavailable = item.unavailable === true;
            } else {
                raw = item;
                rawLabel = undefined;
            }
            if (raw === undefined || raw === null) continue;
            var value = String(raw).trim();
            if (!value) continue;
            if (kind === "device") {
                if (value !== "default_output" && value.indexOf("device:") !== 0 && value.indexOf("app:") !== 0)
                    value = "device:" + value;
            } else if (kind === "app") {
                if (value.indexOf("app:") !== 0 && value.indexOf("device:") !== 0)
                    value = "app:" + value;
            }
            if (hasOwn(seen, value)) continue;
            seen[value] = true;
            out.push({
                value: value,
                label: rawLabel !== undefined && rawLabel !== null ? String(rawLabel) : audioInputLabel(value),
                unavailable: unavailable
            });
        }
        return out;
    }
    var applications = c.supportsAppAudio === false ? [] : norm(c.applications, "app");
    return {
        supportsAppAudio: c.supportsAppAudio !== false,
        devices: norm(c.devices, "device"),
        outputs: norm(c.outputs, "device"),
        inputs: norm(c.inputs, "device"),
        applications: applications
    };
}

function audioCatalogHasChoices(catalog) {
    var groups = catalogAudio(catalog);
    return groups.outputs.length > 0 || groups.inputs.length > 0
        || groups.applications.length > 0 || groups.devices.length > 0;
}

function audioCatalogOption(catalog, token) {
    var groups = catalogAudio(catalog);
    var lists = [groups.outputs, groups.inputs, groups.applications, groups.devices];
    for (var l = 0; l < lists.length; l++) {
        for (var i = 0; i < lists[l].length; i++) {
            if (lists[l][i].value === token) return lists[l][i];
        }
    }
    return null;
}

function audioCatalogGroups(catalog, includeApplications) {
    var g = catalogAudio(catalog);
    var seen = {};
    var out = [];
    function push(title, list) {
        var opts = [];
        for (var i = 0; i < list.length; i++) {
            var opt = list[i];
            if (opt.unavailable) continue;
            if (hasOwn(seen, opt.value)) continue;
            seen[opt.value] = true;
            opts.push({ value: opt.value, label: opt.label });
        }
        if (opts.length) out.push({ title: title, options: opts });
    }
    push("Output devices", g.outputs);
    push("Input devices", g.inputs);
    if (g.outputs.length === 0 && g.inputs.length === 0) push("Devices", g.devices);
    if (includeApplications !== false) push("Applications", g.applications);
    return out;
}

function cloneValue(value) {
    if (value === undefined) return undefined;
    return JSON.parse(JSON.stringify(value));
}

function parseDiskFree(raw) {
    var lines = String(raw === null || raw === undefined ? "" : raw).split("\n");
    for (var i = lines.length - 1; i >= 0; i--) {
        var line = lines[i].trim();
        if (/^\d+(?:\.\d+)?\s*[A-Za-z]*$/.test(line) && /\d/.test(line)) return line;
    }
    return "";
}

// Configured replay buffer duration in seconds; 0 when the config does not carry one.
function replayDuration(config) {
    var raw = config && config.replay ? config.replay.time : undefined;
    if (typeof raw === "string" && raw.trim().length === 0) return 0;
    var n = Number(raw);
    if (!isFinite(n) || n <= 0) return 0;
    return Math.round(n);
}

function replayBufferText(config) {
    var seconds = replayDuration(config);
    return seconds > 0 ? seconds + " s buffer" : "";
}

function saveReplayLabel(config) {
    var seconds = replayDuration(config);
    return seconds > 0 ? "Save last " + seconds + " s" : "Save replay";
}

function decimalsForStep(step) {
    var n = Number(step);
    if (!isFinite(n) || n <= 0) return 0;
    var text = String(n);
    var dot = text.indexOf(".");
    if (dot < 0) return 0;
    return Math.min(4, text.length - dot - 1);
}

function formatNumber(value, isInt, step) {
    var n = Number(value);
    if (value === null || value === undefined || value === "" || !isFinite(n)) return "";
    if (isInt) return String(Math.round(n));
    var decimals = decimalsForStep(step);
    return String(parseFloat(n.toFixed(decimals)));
}

function fileUrlToPath(url) {
    var s = String(url === null || url === undefined ? "" : url);
    if (s.indexOf("file://") === 0) s = s.slice(7);
    try {
        return decodeURIComponent(s);
    } catch (e) {
        return s;
    }
}

if (typeof module !== "undefined" && module.exports) {
    module.exports = {
        asArray: asArray,
        resolveDir: resolveDir,
        activeMode: activeMode,
        recordingsDirectory: recordingsDirectory,
        screenshotsDirectory: screenshotsDirectory,
        audioSummary: audioSummary,
        normalizeRuntimeOptions: normalizeRuntimeOptions,
        fallbackChoicesFor: fallbackChoicesFor,
        choicesFor: choicesFor,
        sectionsForGroup: sectionsForGroup,
        visibleSections: visibleSections,
        visibleGroups: visibleGroups,
        groupHasVisibleEntries: groupHasVisibleEntries,
        unsupportedSettingReason: unsupportedSettingReason,
        isEntrySupported: isEntrySupported,
        isEntryVisible: isEntryVisible,
        UNSUPPORTED_SETTING_PATHS: UNSUPPORTED_SETTING_PATHS,
        effectiveValue: effectiveValue,
        streamingService: streamingService,
        advancedViewEnabled: advancedViewEnabled,
        webcamSetupValue: webcamSetupValue,
        parseWebcamSetupValue: parseWebcamSetupValue,
        webcamSetupEdits: webcamSetupEdits,
        webcamSetupChoices: webcamSetupChoices,
        webcamTransitionEdits: webcamTransitionEdits,
        WEBCAM_SETUP_PATH: WEBCAM_SETUP_PATH,
        countForGroup: countForGroup,
        groupLabel: groupLabel,
        defaultFor: defaultFor,
        hotkeyIsSet: hotkeyIsSet,
        hotkeyEquals: hotkeyEquals,
        joystickTokens: joystickTokens,
        joystickLabel: joystickLabel,
        joystickIsSet: joystickIsSet,
        joystickEquals: joystickEquals,
        joystickTokenLabel: joystickTokenLabel,
        audioInputLabel: audioInputLabel,
        catalogAudio: catalogAudio,
        audioCatalogHasChoices: audioCatalogHasChoices,
        audioCatalogOption: audioCatalogOption,
        audioTokenKey: audioTokenKey,
        audioCatalogGroups: audioCatalogGroups,
        JOYSTICK_ALONE: JOYSTICK_ALONE,
        isValidJoystickCombo: isValidJoystickCombo,
        isValidAudioInput: isValidAudioInput,
        cloneValue: cloneValue,
        parseDiskFree: parseDiskFree,
        replayDuration: replayDuration,
        replayBufferText: replayBufferText,
        saveReplayLabel: saveReplayLabel,
        decimalsForStep: decimalsForStep,
        formatNumber: formatNumber,
        fileUrlToPath: fileUrlToPath
    };
}
