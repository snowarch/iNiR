// Pure argv planner for native gpu-screen-recorder 6.2.3 capture.
// Loads in QML (import "directGsr.js" as DirectGsr) and in Bun via createRequire.

var GSR_BIN = "gpu-screen-recorder";

var ACTIONS = {
    record: "record",
    recordRegion: "recordRegion",
    recordWindow: "recordWindow",
    replay: "replay",
    stream: "stream",
    screenshot: "screenshot",
    screenshotRegion: "screenshotRegion",
    screenshotWindow: "screenshotWindow"
};

var CODECS = ["auto", "h264", "hevc", "hevc_10bit", "hevc_hdr", "av1", "av1_10bit", "av1_hdr", "vp8", "vp9", "h264_software"];
var AUDIO_CODECS = ["opus", "aac"];
var QUALITIES = ["custom", "medium", "high", "very_high", "ultra"];
var IMAGE_QUALITIES = ["medium", "high", "very_high", "ultra"];
var FRAMERATE_MODES = ["auto", "cfr", "vfr", "content"];
var COLOR_RANGES = ["limited", "full"];
var PIXEL_FORMATS = ["yuv420", "yuv444"];
var REPLAY_STORAGE = ["ram", "disk"];
var RECORD_CONTAINERS = ["mp4", "matroska", "mkv", "flv", "mov", "webm"];
var STREAM_CONTAINERS = ["mp4", "flv", "mpegts", "hls"];
var STREAM_SERVICES = ["twitch", "youtube", "rumble", "kick", "whip", "custom"];
var WEBCAM_FORMATS = ["auto", "yuyv", "mjpeg"];
var IMAGE_FORMATS = ["jpg", "jpeg", "png"];

function isObject(value) {
    return value !== null && typeof value === "object" && !Array.isArray(value);
}

function hasOwn(obj, key) {
    return Object.prototype.hasOwnProperty.call(obj, key);
}

function fail(message) {
    throw new Error(message);
}

function readPath(obj, path, fallback) {
    var value = obj;
    for (var i = 0; i < path.length; i++) {
        if (!isObject(value) || !hasOwn(value, path[i])) return fallback;
        value = value[path[i]];
    }
    return value === undefined || value === null ? fallback : value;
}

function enumValue(value, allowed, label) {
    if (typeof value !== "string" || allowed.indexOf(value) < 0)
        fail(label + " must be one of " + allowed.join(", ") + ", got '" + String(value) + "'");
    return value;
}

function intValue(value, label, min, max) {
    if (typeof value !== "number" || !isFinite(value) || Math.floor(value) !== value)
        fail(label + " must be an integer, got '" + String(value) + "'");
    if (min !== undefined && value < min)
        fail(label + " must be >= " + min + ", got " + value);
    if (max !== undefined && value > max)
        fail(label + " must be <= " + max + ", got " + value);
    return value;
}

function boolValue(value, label) {
    if (typeof value !== "boolean")
        fail(label + " must be a boolean, got '" + String(value) + "'");
    return value;
}

function stringValue(value, label) {
    if (typeof value !== "string")
        fail(label + " must be a string");
    return value;
}

function pad2(n) {
    return n < 10 ? "0" + n : String(n);
}

function timestampText(context) {
    var raw = context.timestamp;
    if (typeof raw === "string" && /^\d{4}-\d{2}-\d{2}_\d{2}-\d{2}-\d{2}$/.test(raw))
        return raw;
    var date;
    if (raw === undefined || raw === null || raw === "")
        date = new Date();
    else if (typeof raw === "number")
        date = new Date(raw);
    else if (typeof raw === "string" && /^\d+$/.test(raw))
        date = new Date(Number(raw));
    else if (typeof raw === "string")
        date = new Date(raw);
    else
        fail("context.timestamp must be epoch milliseconds or an ISO date string");
    if (isNaN(date.getTime()))
        fail("context.timestamp is not a valid date");
    return date.getFullYear() + "-" + pad2(date.getMonth() + 1) + "-" + pad2(date.getDate()) +
        "_" + pad2(date.getHours()) + "-" + pad2(date.getMinutes()) + "-" + pad2(date.getSeconds());
}

function expandHome(path, context) {
    if (path === "~" || path.indexOf("~/") === 0) {
        var home = "";
        if (isObject(context) && typeof context.home === "string" && context.home.length > 0)
            home = context.home;
        else if (typeof process !== "undefined" && process.env && process.env.HOME)
            home = process.env.HOME;
        if (!home)
            fail("cannot expand '~' without context.home");
        return home + path.slice(1);
    }
    return path;
}

function resolveDir(path, context, label) {
    if (typeof path !== "string" || path.trim().length === 0)
        fail(label + " must be a non-empty directory path");
    var expanded = expandHome(path, context);
    if (expanded.charAt(0) !== "/")
        fail(label + " must be an absolute path, got '" + path + "'");
    return expanded;
}

function joinPath(dir, name) {
    if (dir === "/") return "/" + name;
    return dir.replace(/\/+$/, "") + "/" + name;
}

function containerExtension(container) {
    if (container === "matroska") return "mkv";
    if (container === "mkv") return "mkv";
    if (container === "mpegts") return "ts";
    if (container === "hls") return "m3u8";
    return container;
}

function formatRegion(region) {
    return region.width + "x" + region.height + "+" + region.x + "+" + region.y;
}

function selectionRegion(selection) {
    if (!isObject(selection)) return null;
    if (!hasOwn(selection, "x") || !hasOwn(selection, "y") ||
        !hasOwn(selection, "width") || !hasOwn(selection, "height")) return null;
    var x = intValue(selection.x, "selection.x");
    var y = intValue(selection.y, "selection.y");
    var width = intValue(selection.width, "selection.width", 1);
    var height = intValue(selection.height, "selection.height", 1);
    return { x: x, y: y, width: width, height: height };
}

function selectionObject(context) {
    return isObject(context.selection) ? context.selection : null;
}

function hasWindowSelection(selection) {
    if (!isObject(selection) || !hasOwn(selection, "windowId")) return false;
    var id = selection.windowId;
    if (typeof id === "string") return id.trim().length > 0;
    return typeof id === "number" && isFinite(id) && Math.floor(id) === id && id >= 0;
}

function windowTarget(selection) {
    return String(selection.windowId).trim();
}

function hasPortalSelection(selection) {
    return isObject(selection) && (selection.portal === true || selection.type === "portal");
}

function resolveCapture(action, sourceOption, context, isScreenshot) {
    var selection = selectionObject(context);
    var forcedRegion = action === "recordRegion" || action === "screenshotRegion";
    var forcedWindow = action === "recordWindow" || action === "screenshotWindow";
    var region = selectionRegion(selection);

    if (forcedRegion) {
        if (!region)
            fail(action + " requires context.selection with integer x, y, width, height");
        return { target: "region", region: formatRegion(region), option: "region" };
    }

    if (forcedWindow) {
        if (hasWindowSelection(selection))
            return { target: windowTarget(selection), region: null, option: "window" };
        if (hasPortalSelection(selection) || sourceOption === "portal")
            return { target: "portal", region: null, option: "portal" };
        if (isScreenshot) {
            if (context.displayServer === "x11")
                return { target: "focused", region: null, option: "focused" };
            return { target: "portal", region: null, option: "portal" };
        }
        fail("window capture requires a selected window or the portal source");
    }

    var option = sourceOption;
    if (hasPortalSelection(selection)) option = "portal";
    if (typeof option !== "string" || option.trim().length === 0)
        fail("capture source option must be a non-empty string");
    option = option.trim();

    if (option === "region") {
        if (!region)
            fail("region capture requires context.selection with integer x, y, width, height");
        return { target: "region", region: formatRegion(region), option: "region" };
    }
    if (option === "window") {
        if (!hasWindowSelection(selection))
            fail("window capture requires a selected window or the portal source");
        return { target: windowTarget(selection), region: null, option: "window" };
    }
    if (option === "portal")
        return { target: "portal", region: null, option: "portal" };
    if (option === "focused") {
        if (isScreenshot)
            fail("screenshot capture source 'focused' is not supported by gpu-screen-recorder-ui");
        return { target: "focused", region: null, option: "focused" };
    }
    if (option === "focused_monitor") {
        var monitor = isScreenshot ? context.screenshotMonitor : context.monitor;
        if (typeof monitor !== "string" || monitor.trim().length === 0)
            fail(option + " capture requires context." + (isScreenshot ? "screenshotMonitor" : "monitor"));
        return { target: monitor.trim(), region: null, option: "focused_monitor" };
    }
    if (option === "screen")
        return { target: "screen", region: null, option: "screen" };
    return { target: option, region: null, option: option };
}

function cameraAlignment(pos, size) {
    var posOverflow = { x: 100 - (pos.x + size.x), y: 100 - (pos.y + size.y) };
    if (posOverflow.x < 0) pos.x += posOverflow.x;
    if (posOverflow.y < 0) pos.y += posOverflow.y;
    if (pos.x < 0) pos.x = 0;
    if (pos.y < 0) pos.y = 0;
    var center = { x: pos.x + Math.floor(size.x / 2), y: pos.y + Math.floor(size.y / 2) };
    var result = { halign: "start", valign: "start", x: 0, y: 0 };
    if (center.x < 50) {
        result.halign = "start";
        result.x = pos.x;
    } else {
        result.halign = "end";
        result.x = -(100 - (pos.x + size.x));
    }
    if (center.y < 50) {
        result.valign = "start";
        result.y = pos.y;
    } else {
        result.valign = "end";
        result.y = -(100 - (pos.y + size.y));
    }
    return result;
}

function composeCaptureTarget(baseTarget, ro, label) {
    var source = hasOwn(ro, "webcam_source") && ro.webcam_source !== undefined ? ro.webcam_source : "";
    stringValue(source, label + ".webcam_source");
    if (source.trim().length === 0) return baseTarget;
    if (source.indexOf("|") >= 0 || source.indexOf(";") >= 0)
        fail(label + ".webcam_source contains an invalid separator");

    var x = intValue(hasOwn(ro, "webcam_x") && ro.webcam_x !== undefined ? ro.webcam_x : 0, label + ".webcam_x", 0, 100);
    var y = intValue(hasOwn(ro, "webcam_y") && ro.webcam_y !== undefined ? ro.webcam_y : 0, label + ".webcam_y", 0, 100);
    var width = intValue(hasOwn(ro, "webcam_width") && ro.webcam_width !== undefined ? ro.webcam_width : 30, label + ".webcam_width", 1, 100);
    var height = intValue(hasOwn(ro, "webcam_height") && ro.webcam_height !== undefined ? ro.webcam_height : 30, label + ".webcam_height", 1, 100);
    var format = hasOwn(ro, "webcam_video_format") && ro.webcam_video_format !== undefined ? ro.webcam_video_format : "auto";
    enumValue(format, WEBCAM_FORMATS, label + ".webcam_video_format");
    var flip = hasOwn(ro, "webcam_flip_horizontally") && ro.webcam_flip_horizontally !== undefined ? ro.webcam_flip_horizontally : false;
    boolValue(flip, label + ".webcam_flip_horizontally");
    var cameraWidth = intValue(hasOwn(ro, "webcam_camera_width") && ro.webcam_camera_width !== undefined ? ro.webcam_camera_width : 0, label + ".webcam_camera_width", 0);
    var cameraHeight = intValue(hasOwn(ro, "webcam_camera_height") && ro.webcam_camera_height !== undefined ? ro.webcam_camera_height : 0, label + ".webcam_camera_height", 0);
    var cameraFps = intValue(hasOwn(ro, "webcam_camera_fps") && ro.webcam_camera_fps !== undefined ? ro.webcam_camera_fps : 0, label + ".webcam_camera_fps", 0);
    var alignment = cameraAlignment({ x: x, y: y }, { x: width, y: height });

    var arg = baseTarget + "|" + source.trim();
    arg += ";halign=" + alignment.halign;
    arg += ";valign=" + alignment.valign;
    arg += ";x=" + alignment.x + "%";
    arg += ";y=" + alignment.y + "%";
    arg += ";width=" + width + "%";
    arg += ";height=" + height + "%";
    arg += ";pixfmt=" + format;
    arg += ";camera_width=" + cameraWidth;
    arg += ";camera_height=" + cameraHeight;
    arg += ";camera_fps=" + cameraFps;
    if (flip) arg += ";hflip=true";
    return arg;
}

function resolveCodec(ro, label, service) {
    var codec = hasOwn(ro, "codec") && ro.codec !== undefined ? ro.codec : "auto";
    enumValue(codec, CODECS, label + ".codec");
    var forcedH264 = service === "rumble" || service === "kick" || service === "whip";
    if (forcedH264) {
        if (codec !== "auto" && codec !== "h264" && codec !== "h264_software")
            fail(label + ".codec '" + codec + "' is not supported for " + service + " streaming; h264 is required");
        if (codec === "auto") codec = "h264";
    }
    var software = codec === "h264_software";
    return { codec: software ? "h264" : codec, encoder: software ? "cpu" : "gpu" };
}

function checkCodecContainer(codec, container, label) {
    if (codec === "vp8" || codec === "vp9") {
        if (container !== "webm" && container !== "matroska" && container !== "mkv")
            fail(label + " container '" + container + "' is not compatible with codec '" + codec + "'");
    } else if (container === "webm") {
        if (codec === "h264" || codec === "h264_software" || codec === "hevc" || codec === "hevc_10bit" || codec === "hevc_hdr")
            fail(label + " container 'webm' is not compatible with codec '" + codec + "'");
    }
}

function resolveAudioCodec(ro, label, service) {
    var audioCodec = hasOwn(ro, "audio_codec") && ro.audio_codec !== undefined ? ro.audio_codec : "opus";
    enumValue(audioCodec, AUDIO_CODECS, label + ".audio_codec");
    if (service === "whip" && audioCodec !== "opus")
        fail(label + ".audio_codec '" + audioCodec + "' is not supported for whip streaming; opus is required");
    return audioCodec;
}

function qualityArgs(ro, label, defaultQuality) {
    var quality = hasOwn(ro, "video_quality") && ro.video_quality !== undefined ? ro.video_quality : defaultQuality;
    enumValue(quality, QUALITIES, label + ".video_quality");
    if (quality === "custom") {
        var bitrate = intValue(hasOwn(ro, "video_bitrate") && ro.video_bitrate !== undefined ? ro.video_bitrate : 0, label + ".video_bitrate", 0);
        return ["-bm", "cbr", "-q", String(bitrate)];
    }
    return ["-q", quality];
}

function framerateMode(ro, label) {
    var mode = hasOwn(ro, "framerate_mode") && ro.framerate_mode !== undefined ? ro.framerate_mode : "auto";
    enumValue(mode, FRAMERATE_MODES, label + ".framerate_mode");
    return mode === "auto" ? "vfr" : mode;
}

function fpsValue(ro, label) {
    var fps = hasOwn(ro, "fps") && ro.fps !== undefined ? ro.fps : 60;
    return intValue(fps, label + ".fps", 1, 1000);
}

function audioTrackArgs(ro, label, streaming) {
    var tracks = hasOwn(ro, "audio_track_item") && ro.audio_track_item !== undefined
        ? ro.audio_track_item
        : [{ name: "", audio_inputs: ["default_output"], application_audio_invert: false }];
    if (!Array.isArray(tracks))
        fail(label + ".audio_track_item must be an array");
    var args = [];
    for (var i = 0; i < tracks.length; i++) {
        var track = tracks[i];
        if (!isObject(track))
            fail(label + ".audio_track_item[" + i + "] must be an object");
        var name = hasOwn(track, "name") && track.name !== undefined ? track.name : "";
        stringValue(name, label + ".audio_track_item[" + i + "].name");
        var inputs = hasOwn(track, "audio_inputs") && track.audio_inputs !== undefined ? track.audio_inputs : ["default_output"];
        if (!Array.isArray(inputs))
            fail(label + ".audio_track_item[" + i + "].audio_inputs must be an array");
        var invert = hasOwn(track, "application_audio_invert") && track.application_audio_invert !== undefined ? track.application_audio_invert : false;
        boolValue(invert, label + ".audio_track_item[" + i + "].application_audio_invert");

        var merged = "";
        if (name.length > 0) merged = "name:" + name;
        var numApp = 0;
        var hasAudio = false;
        for (var j = 0; j < inputs.length; j++) {
            var input = inputs[j];
            if (typeof input !== "string" || input.trim().length === 0)
                fail(label + ".audio_track_item[" + i + "].audio_inputs[" + j + "] must be a non-empty string");
            input = input.trim();
            var outName = input;
            var isApp = outName.indexOf("app:") === 0;
            if (isApp && invert) outName = "app-inverse:" + outName.slice(4);
            if (isApp) numApp++;
            if (merged.length > 0) merged += "|";
            merged += outName;
            hasAudio = true;
        }
        if (numApp === 0 && invert) {
            if (merged.length > 0) merged += "|";
            merged += "app-inverse:";
            hasAudio = true;
        }
        if (hasAudio) args.push(merged);
    }
    if (streaming && args.length > 1)
        fail(label + ".audio_track_item: streaming supports only one audio track");
    var result = [];
    for (var k = 0; k < args.length; k++) {
        result.push("-a");
        result.push(args[k]);
    }
    return result;
}

function audioBitrateArgs(ro, label) {
    if (!hasOwn(ro, "audio_bitrate") || ro.audio_bitrate === undefined) return [];
    var bitrate = intValue(ro.audio_bitrate, label + ".audio_bitrate", 0, 50000);
    return ["-ab", String(bitrate)];
}

function sizeArg(ro, label, source, isScreenshot) {
    if (isScreenshot) {
        var changeImage = hasOwn(ro, "change_image_resolution") && ro.change_image_resolution !== undefined ? ro.change_image_resolution : false;
        boolValue(changeImage, label + ".change_image_resolution");
        if (!changeImage) return null;
        var iw = intValue(hasOwn(ro, "image_width") && ro.image_width !== undefined ? ro.image_width : 0, label + ".image_width", 1);
        var ih = intValue(hasOwn(ro, "image_height") && ro.image_height !== undefined ? ro.image_height : 0, label + ".image_height", 1);
        return iw + "x" + ih;
    }
    if (source.option === "focused") {
        var fw = intValue(hasOwn(ro, "record_area_width") && ro.record_area_width !== undefined ? ro.record_area_width : 0, label + ".record_area_width", 1);
        var fh = intValue(hasOwn(ro, "record_area_height") && ro.record_area_height !== undefined ? ro.record_area_height : 0, label + ".record_area_height", 1);
        return fw + "x" + fh;
    }
    var change = hasOwn(ro, "change_video_resolution") && ro.change_video_resolution !== undefined ? ro.change_video_resolution : false;
    boolValue(change, label + ".change_video_resolution");
    if (!change) return null;
    var w = intValue(hasOwn(ro, "video_width") && ro.video_width !== undefined ? ro.video_width : 0, label + ".video_width", 1);
    var h = intValue(hasOwn(ro, "video_height") && ro.video_height !== undefined ? ro.video_height : 0, label + ".video_height", 1);
    return w + "x" + h;
}

function requireIpc(context) {
    var ipcPath = context.ipcPath;
    if (typeof ipcPath !== "string" || ipcPath.trim().length === 0)
        fail("context.ipcPath must be a non-empty socket path");
    return ipcPath;
}

function recordOptions(config, section) {
    var value = readPath(config, [section, "record_options"], {});
    if (!isObject(value)) fail(section + ".record_options must be an object");
    return value;
}

function sourceOption(ro, label, fallback) {
    var value = hasOwn(ro, "record_area_option") && ro.record_area_option !== undefined ? ro.record_area_option : fallback;
    if (typeof value !== "string" || value.trim().length === 0)
        fail(label + ".record_area_option must be a non-empty string");
    return value.trim();
}

function buildRecordArgv(config, context, forcedAction) {
    var label = "record.record_options";
    var ro = recordOptions(config, "record");
    var rawSource = sourceOption(ro, label, "focused_monitor");
    var action = forcedAction || "record";
    var source = resolveCapture(action, rawSource, context, false);
    var target = composeCaptureTarget(source.target, ro, label);
    var ts = timestampText(context);
    var container = hasOwn(config, "record") && isObject(config.record) && hasOwn(config.record, "container") && config.record.container !== undefined
        ? config.record.container
        : "mp4";
    enumValue(container, RECORD_CONTAINERS, "record.container");
    var codec = resolveCodec(ro, label, null);
    checkCodecContainer(codec.codec, container, label);
    var audioCodec = resolveAudioCodec(ro, label, null);
    var fm = framerateMode(ro, label);
    var cr = enumValue(hasOwn(ro, "color_range") && ro.color_range !== undefined ? ro.color_range : "limited", COLOR_RANGES, label + ".color_range");
    var pixfmt = enumValue(hasOwn(ro, "pixel_format") && ro.pixel_format !== undefined ? ro.pixel_format : "yuv420", PIXEL_FORMATS, label + ".pixel_format");
    var fps = fpsValue(ro, label);
    var saveDir = resolveDir(readPath(config, ["record", "save_directory"], "~/Videos"), context, "record.save_directory");
    var outputPath = joinPath(saveDir, "Video_" + ts + "." + containerExtension(container));
    var ipcPath = requireIpc(context);

    var lowPower = boolValue(hasOwn(ro, "low_power_mode") && ro.low_power_mode !== undefined ? ro.low_power_mode : false, label + ".low_power_mode");
    var excludeMetadata = boolValue(readPath(config, ["main", "exclude_metadata"], false), "main.exclude_metadata");

    var argv = [
        GSR_BIN, "-w", target,
        "-c", container,
        "-ac", audioCodec,
        "-cursor", (hasOwn(ro, "record_cursor") && ro.record_cursor !== undefined ? boolValue(ro.record_cursor, label + ".record_cursor") : true) ? "yes" : "no",
        "-cr", cr,
        "-pixfmt", pixfmt,
        "-fm", fm,
        "-k", codec.codec,
        "-encoder", codec.encoder,
        "-f", String(fps),
        "-v", "no",
        "-fallback-cpu-encoding", "yes",
        "-o", outputPath,
        "-ipc", ipcPath
    ];
    argv = argv.concat(qualityArgs(ro, label, "very_high"));
    argv = argv.concat(audioBitrateArgs(ro, label));
    var size = sizeArg(ro, label, source, false);
    if (size) argv.push("-s", size);
    argv = argv.concat(audioTrackArgs(ro, label, false));
    if (action !== "recordWindow") argv.push("-restore-portal-session", "yes");
    if (lowPower) argv.push("-low-power", "yes");
    if (excludeMetadata) argv.push("-exclude-metadata", "yes");
    if (source.region) argv.push("-region", source.region);

    return { argv: argv, kind: "record", outputPath: outputPath, replaySeconds: 0, environment: {} };
}

function buildReplayArgv(config, context) {
    var label = "replay.record_options";
    var ro = recordOptions(config, "replay");
    var rawSource = sourceOption(ro, label, "focused_monitor");
    var source = resolveCapture("replay", rawSource, context, false);
    var target = composeCaptureTarget(source.target, ro, label);
    var container = hasOwn(config, "replay") && isObject(config.replay) && hasOwn(config.replay, "container") && config.replay.container !== undefined
        ? config.replay.container
        : "mp4";
    enumValue(container, RECORD_CONTAINERS, "replay.container");
    var codec = resolveCodec(ro, label, null);
    checkCodecContainer(codec.codec, container, label);
    var audioCodec = resolveAudioCodec(ro, label, null);
    var fm = framerateMode(ro, label);
    var cr = enumValue(hasOwn(ro, "color_range") && ro.color_range !== undefined ? ro.color_range : "limited", COLOR_RANGES, label + ".color_range");
    var pixfmt = enumValue(hasOwn(ro, "pixel_format") && ro.pixel_format !== undefined ? ro.pixel_format : "yuv420", PIXEL_FORMATS, label + ".pixel_format");
    var fps = fpsValue(ro, label);
    var replaySeconds = intValue(readPath(config, ["replay", "time"], 60), "replay.time", 2, 86400);
    var storage = enumValue(readPath(config, ["replay", "replay_storage"], "ram"), REPLAY_STORAGE, "replay.replay_storage");
    var restart = boolValue(readPath(config, ["replay", "restart_replay_on_save"], false), "replay.restart_replay_on_save");

    var replaySaveDirRaw = readPath(config, ["replay", "save_directory"], null);
    if (replaySaveDirRaw === null || replaySaveDirRaw === undefined || replaySaveDirRaw === "")
        replaySaveDirRaw = readPath(config, ["record", "save_directory"], "~/Videos");
    var replayDir = resolveDir(replaySaveDirRaw, context, "replay.save_directory");
    var recordSaveDirRaw = readPath(config, ["record", "save_directory"], null);
    if (recordSaveDirRaw === null || recordSaveDirRaw === undefined || recordSaveDirRaw === "")
        recordSaveDirRaw = replaySaveDirRaw;
    var recordDir = resolveDir(recordSaveDirRaw, context, "record.save_directory");
    var ipcPath = requireIpc(context);

    var lowPower = boolValue(hasOwn(ro, "low_power_mode") && ro.low_power_mode !== undefined ? ro.low_power_mode : false, label + ".low_power_mode");
    var excludeMetadata = boolValue(readPath(config, ["main", "exclude_metadata"], false), "main.exclude_metadata");

    var argv = [
        GSR_BIN, "-w", target,
        "-c", container,
        "-ac", audioCodec,
        "-cursor", (hasOwn(ro, "record_cursor") && ro.record_cursor !== undefined ? boolValue(ro.record_cursor, label + ".record_cursor") : true) ? "yes" : "no",
        "-cr", cr,
        "-pixfmt", pixfmt,
        "-fm", fm,
        "-k", codec.codec,
        "-encoder", codec.encoder,
        "-f", String(fps),
        "-r", String(replaySeconds),
        "-v", "no",
        "-fallback-cpu-encoding", "yes",
        "-o", replayDir,
        "-ipc", ipcPath
    ];
    if (restart) argv.push("-restart-replay-on-save", "yes");
    argv.push("-replay-storage", storage);
    argv = argv.concat(qualityArgs(ro, label, "custom"));
    argv = argv.concat(audioBitrateArgs(ro, label));
    var size = sizeArg(ro, label, source, false);
    if (size) argv.push("-s", size);
    argv = argv.concat(audioTrackArgs(ro, label, false));
    argv.push("-restore-portal-session", "yes");
    if (lowPower) argv.push("-low-power", "yes");
    if (excludeMetadata) argv.push("-exclude-metadata", "yes");
    if (source.region) argv.push("-region", source.region);
    argv.push("-ro", recordDir);

    return { argv: argv, kind: "replay", outputPath: replayDir, replaySeconds: replaySeconds, environment: {} };
}

function isLocalUrlHost(hostPort) {
    var lower = String(hostPort).toLowerCase();
    if (lower.indexOf("localhost") === 0) {
        var rest = lower.slice("localhost".length);
        return rest.length === 0 || rest.charAt(0) === ":" || rest.charAt(0) === "/";
    }
    if (lower.indexOf("127.") === 0) return true;
    if (lower.charAt(0) === "[") return lower.indexOf("[::1]") === 0;
    return false;
}

function streamingUrl(config, service) {
    var streaming = isObject(config.streaming) ? config.streaming : {};
    if (service === "twitch") {
        var twitchKey = readPath(streaming, ["twitch", "key"], "");
        stringValue(twitchKey, "streaming.twitch.key");
        if (twitchKey.length === 0) fail("streaming.twitch.key is empty");
        return "rtmp://live.twitch.tv/app/" + twitchKey;
    }
    if (service === "youtube") {
        var youtubeKey = readPath(streaming, ["youtube", "key"], "");
        stringValue(youtubeKey, "streaming.youtube.key");
        if (youtubeKey.length === 0) fail("streaming.youtube.key is empty");
        return "rtmp://a.rtmp.youtube.com/live2/" + youtubeKey;
    }
    if (service === "rumble") {
        var rumbleKey = readPath(streaming, ["rumble", "key"], "");
        stringValue(rumbleKey, "streaming.rumble.key");
        if (rumbleKey.length === 0) fail("streaming.rumble.key is empty");
        return "rtmp://rtmp.rumble.com/live/" + rumbleKey;
    }
    if (service === "kick") {
        var kickUrl = readPath(streaming, ["kick", "url"], "");
        var kickKey = readPath(streaming, ["kick", "key"], "");
        stringValue(kickUrl, "streaming.kick.url");
        stringValue(kickKey, "streaming.kick.key");
        if (kickUrl.length === 0) fail("streaming.kick.url is empty");
        if (kickKey.length === 0) fail("streaming.kick.key is empty");
        var base = kickUrl;
        if (base.charAt(base.length - 1) !== "/") base += "/";
        return base + "app/" + kickKey;
    }
    if (service === "whip") {
        var whipUrl = readPath(streaming, ["whip", "url"], "");
        stringValue(whipUrl, "streaming.whip.url");
        if (whipUrl.length === 0) fail("streaming.whip.url is empty");
        if (whipUrl.indexOf("http://") === 0 || whipUrl.indexOf("https://") === 0) return whipUrl;
        if (isLocalUrlHost(whipUrl)) return "http://" + whipUrl;
        fail("streaming.whip.url must start with http:// or https://");
    }
    // custom
    var customUrl = readPath(streaming, ["custom", "url"], "");
    var customKey = readPath(streaming, ["custom", "key"], "");
    stringValue(customUrl, "streaming.custom.url");
    stringValue(customKey, "streaming.custom.key");
    if (customUrl.length === 0) fail("streaming.custom.url is empty");
    var url = customUrl;
    var schemes = ["rtmp://", "rtmps://", "rtsp://", "srt://", "http://", "https://", "tcp://", "udp://"];
    var hasScheme = false;
    for (var i = 0; i < schemes.length; i++) {
        if (url.indexOf(schemes[i]) === 0) { hasScheme = true; break; }
    }
    if (!hasScheme) url = "rtmp://" + url;
    if (url.length > 0 && url.charAt(url.length - 1) !== "/" && url.charAt(url.length - 1) !== "=" && customKey.length > 0)
        url += "/";
    url += customKey;
    return url;
}

function buildStreamArgv(config, context) {
    var label = "streaming.record_options";
    var ro = recordOptions(config, "streaming");
    var service = enumValue(readPath(config, ["streaming", "service"], "twitch"), STREAM_SERVICES, "streaming.service");
    var rawSource = sourceOption(ro, label, "focused_monitor");
    var source = resolveCapture("stream", rawSource, context, false);
    var target = composeCaptureTarget(source.target, ro, label);
    var url = streamingUrl(config, service);
    var container;
    if (service === "whip") container = "whip";
    else if (service === "custom") {
        container = readPath(config, ["streaming", "custom", "container"], "flv");
        enumValue(container, STREAM_CONTAINERS, "streaming.custom.container");
    } else container = "flv";

    var codec = resolveCodec(ro, label, service);
    checkCodecContainer(codec.codec, container, label);
    var audioCodec = resolveAudioCodec(ro, label, service);
    var fm = framerateMode(ro, label);
    var cr = enumValue(hasOwn(ro, "color_range") && ro.color_range !== undefined ? ro.color_range : "limited", COLOR_RANGES, label + ".color_range");
    var pixfmt = enumValue(hasOwn(ro, "pixel_format") && ro.pixel_format !== undefined ? ro.pixel_format : "yuv420", PIXEL_FORMATS, label + ".pixel_format");
    var fps = fpsValue(ro, label);
    var ipcPath = requireIpc(context);
    var lowPower = boolValue(hasOwn(ro, "low_power_mode") && ro.low_power_mode !== undefined ? ro.low_power_mode : false, label + ".low_power_mode");
    var excludeMetadata = boolValue(readPath(config, ["main", "exclude_metadata"], false), "main.exclude_metadata");

    var recordDir = resolveDir(readPath(config, ["record", "save_directory"], "~/Videos"), context, "record.save_directory");

    var argv = [
        GSR_BIN, "-w", target,
        "-c", container,
        "-ac", audioCodec,
        "-cursor", (hasOwn(ro, "record_cursor") && ro.record_cursor !== undefined ? boolValue(ro.record_cursor, label + ".record_cursor") : true) ? "yes" : "no",
        "-cr", cr,
        "-pixfmt", pixfmt,
        "-fm", fm,
        "-k", codec.codec,
        "-encoder", codec.encoder,
        "-f", String(fps),
        "-v", "no",
        "-fallback-cpu-encoding", "yes",
        "-o", url,
        "-ipc", ipcPath
    ];
    var environment = {};
    if (service === "whip") {
        var bearer = readPath(config, ["streaming", "whip", "bearer_token"], "");
        stringValue(bearer, "streaming.whip.bearer_token");
        if (bearer.length > 0) environment.GSR_AUTH = bearer;
    }
    argv = argv.concat(qualityArgs(ro, label, "custom"));
    argv = argv.concat(audioBitrateArgs(ro, label));
    var size = sizeArg(ro, label, source, false);
    if (size) argv.push("-s", size);
    argv = argv.concat(audioTrackArgs(ro, label, true));
    argv.push("-restore-portal-session", "yes");
    if (lowPower) argv.push("-low-power", "yes");
    if (excludeMetadata) argv.push("-exclude-metadata", "yes");
    if (source.region) argv.push("-region", source.region);
    argv.push("-ro", recordDir);

    return { argv: argv, kind: "stream", outputPath: url, replaySeconds: 0, environment: environment };
}

function buildScreenshotArgv(config, context, action) {
    var label = "screenshot";
    var shot = isObject(config.screenshot) ? config.screenshot : {};
    var rawSource = sourceOption(shot, label, "screen");
    var source = resolveCapture(action, rawSource, context, true);
    var ts = timestampText(context);
    var imageFormat = enumValue(hasOwn(shot, "image_format") && shot.image_format !== undefined ? shot.image_format : "jpg", IMAGE_FORMATS, "screenshot.image_format");
    var imageQuality = enumValue(hasOwn(shot, "image_quality") && shot.image_quality !== undefined ? shot.image_quality : "very_high", IMAGE_QUALITIES, "screenshot.image_quality");
    var saveDir = resolveDir(hasOwn(shot, "save_directory") && shot.save_directory !== undefined ? shot.save_directory : "~/Pictures", context, "screenshot.save_directory");
    var outputPath = joinPath(saveDir, "Screenshot_" + ts + "." + imageFormat);

    var cursor;
    if (action === "screenshotRegion" || action === "screenshotWindow") cursor = false;
    else cursor = hasOwn(shot, "record_cursor") && shot.record_cursor !== undefined ? boolValue(shot.record_cursor, "screenshot.record_cursor") : true;

    var argv = [
        GSR_BIN, "-w", source.target,
        "-cursor", cursor ? "yes" : "no",
        "-v", "no",
        "-q", imageQuality,
        "-o", outputPath
    ];
    var size = sizeArg(shot, label, source, true);
    if (size) argv.push("-s", size);
    if (action !== "screenshotWindow") argv.push("-restore-portal-session", "yes");
    if (source.region) argv.push("-region", source.region);
    return { argv: argv, kind: "screenshot", outputPath: outputPath, replaySeconds: 0, environment: {} };
}

function capturePlan(action, config, context) {
    try {
        if (typeof action !== "string" || !hasOwn(ACTIONS, action))
            fail("unsupported capture action '" + String(action) + "'");
        if (!isObject(config)) config = {};
        if (!isObject(context)) context = {};
        if (action === "record" || action === "recordRegion" || action === "recordWindow")
            return buildRecordArgv(config, context, action === "record" ? null : action);
        if (action === "replay")
            return buildReplayArgv(config, context);
        if (action === "stream")
            return buildStreamArgv(config, context);
        return buildScreenshotArgv(config, context, action);
    } catch (error) {
        return { error: error && error.message ? error.message : String(error) };
    }
}

if (typeof module !== "undefined" && module.exports) {
    module.exports = {
        GSR_BIN: GSR_BIN,
        ACTIONS: ACTIONS,
        capturePlan: capturePlan
    };
}
