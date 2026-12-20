// Pure action labels/source phrases for RecorderEngine. No gsr-ui RPC or launch.
// Loads in QML (import "gsr.js" as Gsr) and in Bun via createRequire.

var ACTIONS = {
    record: true,
    recordRegion: true,
    recordWindow: true,
    pause: true,
    stream: true,
    replay: true,
    replaySave: true,
    replaySave1Min: true,
    replaySave10Min: true,
    screenshot: true,
    screenshotRegion: true,
    screenshotWindow: true,
    reloadConfig: true
};

var ACTION_LABELS = {
    recordRegion: "Record region",
    recordWindow: "Record window",
    pause: "Pause recording",
    stream: "Livestream",
    replay: "Instant replay",
    replaySave: "Save replay",
    replaySave1Min: "Save replay (1 min)",
    replaySave10Min: "Save replay (10 min)",
    screenshotRegion: "Screenshot region",
    screenshotWindow: "Screenshot window",
    reloadConfig: "Reload GSR config"
};

var SOURCE_PHRASES = {
    window: "window",
    focused: "focused window",
    region: "region",
    focused_monitor: "focused monitor",
    portal: "desktop portal",
    screen: "screen"
};

var RECORD_SOURCE_PATH = ["record", "record_options", "record_area_option"];
var SCREENSHOT_SOURCE_PATH = ["screenshot", "record_area_option"];
var DEFAULT_RECORD_SOURCE = "focused_monitor";
var DEFAULT_SCREENSHOT_SOURCE = "screen";

function hasOwn(obj, key) {
    return Object.prototype.hasOwnProperty.call(obj, key);
}

function isObject(value) {
    return value !== null && typeof value === "object" && !Array.isArray(value);
}

function toStringSafe(value) {
    return value === null || value === undefined ? "" : String(value);
}

function readStringPath(obj, path, fallback) {
    var value = obj;
    for (var i = 0; i < path.length; i++) {
        if (!isObject(value)) return fallback;
        value = value[path[i]];
    }
    if (typeof value !== "string") return fallback;
    var trimmed = value.trim();
    return trimmed || fallback;
}

function recordSource(config) {
    return readStringPath(config, RECORD_SOURCE_PATH, DEFAULT_RECORD_SOURCE);
}

function screenshotSource(config) {
    return readStringPath(config, SCREENSHOT_SOURCE_PATH, DEFAULT_SCREENSHOT_SOURCE);
}

function sourceLabel(option) {
    var raw = toStringSafe(option).trim();
    if (!raw) return "";
    return hasOwn(SOURCE_PHRASES, raw) ? SOURCE_PHRASES[raw] : raw;
}

function actionLabel(action, config) {
    if (!hasOwn(ACTIONS, action)) return null;
    if (action === "record") return "Record " + sourceLabel(recordSource(config));
    if (action === "screenshot") return "Screenshot " + sourceLabel(screenshotSource(config));
    return hasOwn(ACTION_LABELS, action) ? ACTION_LABELS[action] : null;
}

if (typeof module !== "undefined" && module.exports) {
    module.exports = {
        ACTIONS: ACTIONS,
        ACTION_LABELS: ACTION_LABELS,
        recordSource: recordSource,
        screenshotSource: screenshotSource,
        sourceLabel: sourceLabel,
        actionLabel: actionLabel
    };
}
