// Pure parsers/choice builders for RecorderCapabilities.qml.
// Mirrors GSR-UI 2.0.3 runtime helpers in reference/ui-src/src/GsrInfo.cpp,
// SettingsPage.cpp, ScreenshotSettingsPage.cpp, VideoEncodingOptions.cpp,
// VideoEditorJobs.cpp and VideoEditorPage.cpp.

var VIDEO_CODEC_LABELS = [
    ["h264", "H264"],
    ["hevc", "HEVC"],
    ["hevc_10bit", "HEVC (10 bit, reduces banding)"],
    ["hevc_hdr", "HEVC (HDR)"],
    ["av1", "AV1"],
    ["av1_10bit", "AV1 (10 bit, reduces banding)"],
    ["av1_hdr", "AV1 (HDR)"],
    ["vp8", "VP8"],
    ["vp9", "VP9"],
    ["h264_software", "H264 Software Encoder (Slow, not recommended)"]
];

var RECORD_CONTAINERS = [
    { value: "mp4", label: "mp4" },
    { value: "matroska", label: "mkv" },
    { value: "flv", label: "flv" },
    { value: "mov", label: "mov" }
];

var STREAM_CONTAINERS = [
    { value: "mp4", label: "mp4" },
    { value: "flv", label: "flv" },
    { value: "mpegts", label: "ts" },
    { value: "hls", label: "m3u8" }
];

var EDITOR_CONTAINERS = [
    { value: "source", label: "Source" },
    { value: "mp4", label: "mp4" },
    { value: "mkv", label: "mkv" },
    { value: "webm", label: "webm" }
];

function hasOwn(obj, key) {
    return Object.prototype.hasOwnProperty.call(obj, key);
}

// C++ string_split_char(output, '\n') semantics.
function splitLines(text) {
    var lines = [];
    if (typeof text !== "string" || text.length === 0) return lines;
    var index = 0;
    while (index < text.length) {
        var nl = text.indexOf("\n", index);
        if (nl < 0) nl = text.length;
        lines.push(text.slice(index, nl));
        index = nl + 1;
    }
    return lines;
}

function parseKeyValue(line) {
    var index = line.indexOf("|");
    if (index < 0) return null;
    return { key: line.slice(0, index), value: line.slice(index + 1) };
}

function parseTwoInts(text) {
    var match = /^(\d+)x(\d+)/.exec(text);
    if (!match) return null;
    return { width: parseInt(match[1], 10), height: parseInt(match[2], 10) };
}

function parseCameraSetup(text) {
    var match = /^(\d+)x(\d+)@(\d+)hz/.exec(text);
    if (!match) return null;
    return { width: parseInt(match[1], 10), height: parseInt(match[2], 10), fps: parseInt(match[3], 10) };
}

function emptyInfo() {
    return {
        displayServer: "",
        supportsAppAudio: false,
        isSteamDeck: false,
        gsrVersion: "",
        vendor: "unknown",
        cardPath: "",
        videoCodecs: [],
        videoYuv444: [],
        videoCodecFlags: {
            h264: false,
            h264_software: false,
            hevc: false,
            hevc_hdr: false,
            hevc_10bit: false,
            av1: false,
            av1_hdr: false,
            av1_10bit: false,
            vp8: false,
            vp9: false,
            h264_vulkan: false,
            hevc_vulkan: false,
            hevc_hdr_vulkan: false,
            hevc_10bit_vulkan: false,
            av1_vulkan: false,
            av1_hdr_vulkan: false,
            av1_10bit_vulkan: false
        },
        imageFormats: [],
        imageFormatFlags: { jpeg: false, png: false },
        containers: [],
        supportedContainers: { whip: false }
    };
}

function parseInfo(text) {
    var info = emptyInfo();
    var section = "unknown";
    var lines = splitLines(text);
    for (var i = 0; i < lines.length; ++i) {
        var line = lines[i];
        if (line.indexOf("section=") === 0) {
            var name = line.slice(8);
            if (name === "system_info" || name === "gpu_info" || name === "video_codecs"
                    || name === "video_yuv444" || name === "image_formats"
                    || name === "containers" || name === "capture_options") {
                section = name;
            } else {
                section = "unknown";
            }
            continue;
        }
        if (section === "system_info") {
            var system = parseKeyValue(line);
            if (!system) continue;
            if (system.key === "display_server") info.displayServer = system.value;
            else if (system.key === "supports_app_audio") info.supportsAppAudio = system.value === "yes";
            else if (system.key === "is_steam_deck") info.isSteamDeck = system.value === "yes";
            else if (system.key === "gsr_version") info.gsrVersion = system.value;
        } else if (section === "gpu_info") {
            var gpu = parseKeyValue(line);
            if (!gpu) continue;
            if (gpu.key === "vendor") info.vendor = gpu.value;
            else if (gpu.key === "card_path") info.cardPath = gpu.value;
        } else if (section === "video_codecs") {
            if (!hasOwn(info.videoCodecFlags, line)) continue;
            info.videoCodecFlags[line] = true;
            info.videoCodecs.push(line);
        } else if (section === "video_yuv444") {
            info.videoYuv444.push(line);
        } else if (section === "image_formats") {
            if (!hasOwn(info.imageFormatFlags, line)) continue;
            info.imageFormatFlags[line] = true;
            info.imageFormats.push(line);
        } else if (section === "containers") {
            info.containers.push(line);
            if (line === "whip") info.supportedContainers.whip = true;
        }
    }
    return info;
}

function emptyCapture() {
    return { window: false, focused: false, region: false, portal: false, monitors: [], cameras: [] };
}

function parseCaptureOptions(text) {
    var capture = emptyCapture();
    var lines = splitLines(text);
    for (var i = 0; i < lines.length; ++i) {
        var line = lines[i];
        if (line === "window") capture.window = true;
        else if (line === "focused") capture.focused = true;
        else if (line === "region") capture.region = true;
        else if (line === "portal") capture.portal = true;
        else if (line.length > 0 && line.charAt(0) === "/") {
            var parts = line.split("|");
            if (parts.length !== 3) continue;
            var setup = parseCameraSetup(parts[1]);
            if (!setup) continue;
            if (parts[2] !== "yuyv" && parts[2] !== "mjpeg") continue;
            var camera = null;
            for (var c = 0; c < capture.cameras.length; ++c) {
                if (capture.cameras[c].path === parts[0]) {
                    camera = capture.cameras[c];
                    break;
                }
            }
            if (!camera) {
                camera = { path: parts[0], yuyvSetups: [], mjpegSetups: [] };
                capture.cameras.push(camera);
            }
            if (parts[2] === "yuyv") camera.yuyvSetups.push(setup);
            else camera.mjpegSetups.push(setup);
        } else {
            var monitor = parseKeyValue(line);
            if (!monitor) continue;
            var size = parseTwoInts(monitor.value);
            if (!size) size = { width: 0, height: 0 };
            capture.monitors.push({ name: monitor.key, width: size.width, height: size.height });
        }
    }
    return capture;
}

function parseAudioDevices(text) {
    var devices = [];
    var lines = splitLines(text);
    for (var i = 0; i < lines.length; ++i) {
        var device = parseKeyValue(lines[i]);
        if (device) devices.push({ name: device.key, description: device.value });
    }
    return devices;
}

function classifyAudioDevices(devices) {
    var outputs = [];
    var inputs = [];
    for (var i = 0; i < devices.length; ++i) {
        var device = devices[i];
        var isOutput = device.name === "default_output"
            || (device.name.length >= 8 && device.name.slice(-8) === ".monitor");
        if (isOutput) outputs.push(device);
        else inputs.push(device);
    }
    return { outputs: outputs, inputs: inputs };
}

function parseApplicationAudio(text) {
    return splitLines(text);
}

function parseEditorGpus(text) {
    var gpus = [];
    var lines = splitLines(text);
    for (var i = 0; i < lines.length; ++i) {
        var gpu = parseKeyValue(lines[i]);
        if (gpu) gpus.push({ id: gpu.key, name: gpu.value });
    }
    return gpus;
}

function webcamLabel(path, sysfsNames) {
    if (typeof path !== "string" || path.indexOf("/dev/video") !== 0) return path;
    var names = sysfsNames || {};
    var raw = hasOwn(names, path) ? names[path] : null;
    if (typeof raw !== "string") return path;
    var name = raw;
    if (name.length > 0 && name.charAt(name.length - 1) === "\n")
        name = name.slice(0, -1);
    return name + " (" + path + ")";
}

function recordAreaChoices(capture) {
    var out = [];
    if (!capture) return out;
    if (capture.window) out.push({ value: "window", label: "Window" });
    if (capture.focused) out.push({ value: "focused", label: "Follow focused window" });
    if (capture.region) out.push({ value: "region", label: "Region" });
    if (capture.monitors.length > 0) out.push({ value: "focused_monitor", label: "Focused monitor" });
    for (var i = 0; i < capture.monitors.length; ++i) {
        var monitor = capture.monitors[i];
        out.push({
            value: monitor.name,
            label: "Monitor " + monitor.name + " (" + monitor.width + "x" + monitor.height + ")"
        });
    }
    if (capture.portal) out.push({ value: "portal", label: "Desktop portal" });
    return out;
}

function screenshotAreaChoices(capture) {
    var out = [];
    if (!capture) return out;
    if (capture.window) out.push({ value: "window", label: "Window" });
    if (capture.region) out.push({ value: "region", label: "Region" });
    if (capture.monitors.length > 0) out.push({ value: "focused_monitor", label: "Focused monitor" });
    for (var i = 0; i < capture.monitors.length; ++i) {
        var monitor = capture.monitors[i];
        out.push({
            value: monitor.name,
            label: "Monitor " + monitor.name + " (" + monitor.width + "x" + monitor.height + ")"
        });
    }
    if (capture.portal) out.push({ value: "portal", label: "Desktop portal" });
    return out;
}

function videoCodecChoices(info) {
    var out = [{ value: "auto", label: "Auto (Recommended)" }];
    var flags = info && info.videoCodecFlags ? info.videoCodecFlags : {};
    for (var i = 0; i < VIDEO_CODEC_LABELS.length; ++i) {
        var value = VIDEO_CODEC_LABELS[i][0];
        if (flags[value] === true) out.push({ value: value, label: VIDEO_CODEC_LABELS[i][1] });
    }
    return out;
}

function editorVideoCodecChoices(info) {
    var flags = info && info.videoCodecFlags ? info.videoCodecFlags : {};
    var names = [["h264", "H264"], ["hevc", "HEVC"], ["av1", "AV1"], ["vp8", "VP8"], ["vp9", "VP9"]];
    var out = [{ value: "source", label: "Source" }];
    for (var i = 0; i < names.length; ++i) {
        var supported = flags[names[i][0]] === true;
        out.push({
            value: names[i][0],
            label: names[i][1] + (supported ? "" : " (software)")
        });
    }
    return out;
}

function imageFormatChoices(info) {
    var out = [];
    var flags = info && info.imageFormatFlags ? info.imageFormatFlags : {};
    if (flags.jpeg === true) out.push({ value: "jpg", label: "jpg" });
    if (flags.png === true) out.push({ value: "png", label: "png" });
    return out;
}

function streamingServiceChoices(info) {
    var out = [
        { value: "twitch", label: "Twitch" },
        { value: "youtube", label: "YouTube" },
        { value: "rumble", label: "Rumble" },
        { value: "kick", label: "Kick" }
    ];
    if (info && info.supportedContainers && info.supportedContainers.whip === true)
        out.push({ value: "whip", label: "WHIP" });
    out.push({ value: "custom", label: "Custom" });
    return out;
}

function webcamSourceChoices(capture, sysfsNames) {
    var out = [{ value: "", label: "None" }];
    if (!capture) return out;
    for (var i = 0; i < capture.cameras.length; ++i) {
        var path = capture.cameras[i].path;
        out.push({ value: path, label: webcamLabel(path, sysfsNames) });
    }
    return out;
}

function findCamera(capture, path) {
    if (!capture || typeof path !== "string" || path.length === 0) return null;
    for (var i = 0; i < capture.cameras.length; ++i) {
        if (capture.cameras[i].path === path) return capture.cameras[i];
    }
    return null;
}

function webcamFormatChoices(camera) {
    var out = [];
    if (!camera) return out;
    out.push({ value: "auto", label: "Auto (recommended)" });
    if (camera.yuyvSetups.length > 0) out.push({ value: "yuyv", label: "YUYV (Fastest)" });
    if (camera.mjpegSetups.length > 0) out.push({ value: "mjpeg", label: "Motion-JPEG (Slower)" });
    return out;
}

function sortCameraSetups(setups) {
    var result = [];
    for (var i = 0; i < setups.length; ++i) result.push(setups[i]);
    result.sort(function(a, b) {
        var areaA = a.width * a.height;
        var areaB = b.width * b.height;
        if (areaA !== areaB) return areaB - areaA;
        return b.fps - a.fps;
    });
    return result;
}

function setupChoices(setups) {
    var sorted = sortCameraSetups(setups);
    var out = [];
    for (var i = 0; i < sorted.length; ++i) {
        var setup = sorted[i];
        var value = setup.width + "x" + setup.height + "@" + setup.fps + "hz";
        out.push({ value: value, label: value });
    }
    return out;
}

function webcamSetupChoices(camera, format) {
    if (!camera) return [];
    if (format === "yuyv") return setupChoices(camera.yuyvSetups);
    if (format === "mjpeg") return setupChoices(camera.mjpegSetups);
    if (format === "auto") {
        var all = [];
        var yuyv = sortCameraSetups(camera.yuyvSetups);
        var mjpeg = sortCameraSetups(camera.mjpegSetups);
        var i;
        for (i = 0; i < yuyv.length; ++i) all.push(yuyv[i]);
        for (i = 0; i < mjpeg.length; ++i) all.push(mjpeg[i]);
        all = sortCameraSetups(all);
        var out = [];
        var last = null;
        for (i = 0; i < all.length; ++i) {
            var setup = all[i];
            if (last && last.width === setup.width && last.height === setup.height && last.fps === setup.fps)
                continue;
            last = setup;
            var value = setup.width + "x" + setup.height + "@" + setup.fps + "hz";
            out.push({ value: value, label: value });
        }
        return out;
    }
    return [];
}

function editorDeviceChoices(gpus) {
    var out = [
        { value: "auto", label: "Auto" },
        { value: "cpu", label: "CPU" }
    ];
    for (var i = 0; i < gpus.length; ++i) {
        out.push({ value: gpus[i].id, label: gpus[i].name + " (" + gpus[i].id + ")" });
    }
    return out;
}

function audioDeviceChoices(devices, prefix) {
    var out = [];
    for (var i = 0; i < devices.length; i++) {
        var label = String(devices[i].description ?? "");
        if (label.indexOf("Monitor of ") === 0) label = label.slice("Monitor of ".length);
        out.push({ value: prefix + devices[i].name, label: label });
    }
    return out;
}

function applicationAudioChoices(applications) {
    var out = [];
    for (var i = 0; i < applications.length; ++i) {
        out.push({ value: "app:" + applications[i], label: applications[i] });
    }
    return out;
}

function errorText(result) {
    if (!result) return "probe result missing";
    if (result.error) return String(result.error);
    if (!result.ok) return "probe failed";
    return null;
}

function buildCatalog(input) {
    input = input || {};
    var infoResult = input.info || { ok: false, error: "gpu-screen-recorder --info was not run" };
    var captureResult = input.capture || { ok: false, error: "gpu-screen-recorder --list-capture-options was not run" };
    var audioResult = input.audio || { ok: false, error: "gpu-screen-recorder --list-audio-devices was not run" };
    var appResult = input.applicationAudio || { ok: false, error: "gpu-screen-recorder --list-application-audio was not run" };
    var editorResult = input.editor || null;

    var info = infoResult.ok ? parseInfo(String(infoResult.text || "")) : emptyInfo();
    var capture = captureResult.ok ? parseCaptureOptions(String(captureResult.text || "")) : emptyCapture();
    var devices = audioResult.ok ? parseAudioDevices(String(audioResult.text || "")) : [];
    var classified = classifyAudioDevices(devices);
    var applications = appResult.ok ? parseApplicationAudio(String(appResult.text || "")) : [];
    var gpus = editorResult && editorResult.ok ? parseEditorGpus(String(editorResult.text || "")) : [];
    var sysfsNames = input.sysfsNames || {};

    var errors = {
        info: errorText(infoResult),
        captureOptions: errorText(captureResult),
        audioDevices: errorText(audioResult),
        applicationAudio: errorText(appResult),
        editor: editorResult ? errorText(editorResult) : null
    };
    var limits = [];
    if (errors.info) limits.push({ probe: "info", command: "gpu-screen-recorder --info", message: errors.info });
    if (errors.captureOptions) limits.push({ probe: "captureOptions", command: "gpu-screen-recorder --list-capture-options", message: errors.captureOptions });
    if (errors.audioDevices) limits.push({ probe: "audioDevices", command: "gpu-screen-recorder --list-audio-devices", message: errors.audioDevices });
    if (errors.applicationAudio) limits.push({ probe: "applicationAudio", command: "gpu-screen-recorder --list-application-audio", message: errors.applicationAudio });
    if (errors.editor) limits.push({ probe: "editor", command: "gsr-video-editor --list-gpus", message: errors.editor });

    var recordArea = recordAreaChoices(capture);
    var screenshotArea = screenshotAreaChoices(capture);
    var videoCodec = videoCodecChoices(info);
    var editorVideoCodec = editorVideoCodecChoices(info);
    var imageFormat = imageFormatChoices(info);
    var streamingService = streamingServiceChoices(info);
    var webcamSource = webcamSourceChoices(capture, sysfsNames);
    var formatsByCamera = {};
    var setupsByCamera = {};
    for (var c = 0; c < capture.cameras.length; ++c) {
        var camera = capture.cameras[c];
        formatsByCamera[camera.path] = webcamFormatChoices(camera);
        setupsByCamera[camera.path] = {
            auto: webcamSetupChoices(camera, "auto"),
            yuyv: webcamSetupChoices(camera, "yuyv"),
            mjpeg: webcamSetupChoices(camera, "mjpeg")
        };
    }
    var editorDevice = editorDeviceChoices(gpus);
    var audioOutputs = audioDeviceChoices(classified.outputs, "device:");
    var audioInputs = audioDeviceChoices(classified.inputs, "device:");
    var applicationAudio = applicationAudioChoices(applications);

    var byPath = {
        "record.record_options.record_area_option": recordArea,
        "replay.record_options.record_area_option": recordArea,
        "streaming.record_options.record_area_option": recordArea,
        "screenshot.record_area_option": screenshotArea,
        "record.record_options.codec": videoCodec,
        "replay.record_options.codec": videoCodec,
        "streaming.record_options.codec": videoCodec,
        "record.record_options.webcam_source": webcamSource,
        "replay.record_options.webcam_source": webcamSource,
        "streaming.record_options.webcam_source": webcamSource,
        "streaming.service": streamingService,
        "screenshot.image_format": imageFormat,
        "video_editor.encoding.video_codec": editorVideoCodec,
        "video_editor.device": editorDevice,
        "video_editor.encoding.container": EDITOR_CONTAINERS,
        "record.container": RECORD_CONTAINERS,
        "replay.container": RECORD_CONTAINERS,
        "streaming.custom.container": STREAM_CONTAINERS
    };

    return {
        info: info,
        videoYuv444: info.videoYuv444,
        capture: capture,
        audio: {
            supportsAppAudio: info.supportsAppAudio,
            devices: devices,
            outputs: classified.outputs,
            inputs: classified.inputs,
            applications: applications
        },
        editor: {
            program: input.editorProgram || "",
            gpus: gpus,
            devices: editorDevice
        },
        choices: {
            byPath: byPath,
            recordArea: recordArea,
            screenshotArea: screenshotArea,
            videoCodec: videoCodec,
            editorVideoCodec: editorVideoCodec,
            imageFormat: imageFormat,
            streamingService: streamingService,
            webcamSource: webcamSource,
            webcamFormatsByCamera: formatsByCamera,
            webcamSetupsByCamera: setupsByCamera,
            editorDevice: editorDevice,
            recordContainer: RECORD_CONTAINERS,
            streamContainer: STREAM_CONTAINERS,
            editorContainer: EDITOR_CONTAINERS,
            audioOutputs: audioOutputs,
            audioInputs: audioInputs,
            applicationAudio: applicationAudio
        },
        sysfsNames: sysfsNames,
        errors: errors,
        limits: limits
    };
}

function withCurrent(choices, current) {
    var out = [];
    var present = false;
    var currentValue = current;
    for (var i = 0; i < choices.length; ++i) {
        var item = { value: choices[i].value, label: choices[i].label };
        if (hasOwn(choices[i], "disabled")) item.disabled = choices[i].disabled;
        if (item.value === currentValue) present = true;
        out.push(item);
    }
    if (!present && currentValue !== undefined && currentValue !== null && currentValue !== "") {
        out.push({ value: currentValue, label: String(currentValue) + " (unavailable)", unavailable: true, disabled: true });
    }
    return out;
}

function catalogFor(catalog) {
    return catalog && typeof catalog === "object" ? catalog : null;
}

function choicesByPath(catalog, path) {
    catalog = catalogFor(catalog);
    if (!catalog || !catalog.choices || !catalog.choices.byPath) return [];
    var byPath = catalog.choices.byPath;
    return hasOwn(byPath, path) ? byPath[path] : [];
}

function webcamFormatsFor(catalog, cameraPath, current) {
    catalog = catalogFor(catalog);
    var base = [];
    if (catalog && catalog.choices && catalog.choices.webcamFormatsByCamera
            && hasOwn(catalog.choices.webcamFormatsByCamera, cameraPath)) {
        base = catalog.choices.webcamFormatsByCamera[cameraPath];
    }
    return withCurrent(base, current);
}

function webcamSetupsFor(catalog, cameraPath, format, current) {
    catalog = catalogFor(catalog);
    var base = [];
    if (catalog && catalog.choices && catalog.choices.webcamSetupsByCamera
            && hasOwn(catalog.choices.webcamSetupsByCamera, cameraPath)) {
        var byFormat = catalog.choices.webcamSetupsByCamera[cameraPath];
        if (hasOwn(byFormat, format)) base = byFormat[format];
    }
    var merged = withCurrent(base, current === "0x0@0hz" ? "" : current);
    return merged;
}

function cameraPathForEntry(path, cameraPath, config) {
    if (typeof cameraPath === "string" && cameraPath.length > 0) return cameraPath;
    if (!config || typeof config !== "object") return "";
    var mode = "";
    if (path.indexOf("record.") === 0) mode = "record";
    else if (path.indexOf("replay.") === 0) mode = "replay";
    else if (path.indexOf("streaming.") === 0) mode = "streaming";
    var options = mode && config[mode] ? config[mode].record_options : null;
    return options && typeof options.webcam_source === "string" ? options.webcam_source : "";
}

function choicesFor(catalog, entry, current, cameraPath, config) {
    catalog = catalogFor(catalog);
    var path = "";
    if (typeof entry === "string") path = entry;
    else if (entry && typeof entry === "object" && typeof entry.path === "string") path = entry.path;
    if (!catalog || !catalog.choices || path.length === 0) return withCurrent([], current);

    if (/(?:^|\.)webcam_video_format$/.test(path)) {
        var camera = cameraPathForEntry(path, cameraPath, config);
        return webcamFormatsFor(catalog, camera, current);
    }
    return withCurrent(choicesByPath(catalog, path), current);
}

if (typeof module !== "undefined" && module.exports) {
    module.exports = {
        splitLines: splitLines,
        parseKeyValue: parseKeyValue,
        parseInfo: parseInfo,
        parseCaptureOptions: parseCaptureOptions,
        parseAudioDevices: parseAudioDevices,
        classifyAudioDevices: classifyAudioDevices,
        parseApplicationAudio: parseApplicationAudio,
        parseEditorGpus: parseEditorGpus,
        webcamLabel: webcamLabel,
        recordAreaChoices: recordAreaChoices,
        screenshotAreaChoices: screenshotAreaChoices,
        videoCodecChoices: videoCodecChoices,
        editorVideoCodecChoices: editorVideoCodecChoices,
        imageFormatChoices: imageFormatChoices,
        streamingServiceChoices: streamingServiceChoices,
        webcamSourceChoices: webcamSourceChoices,
        webcamFormatChoices: webcamFormatChoices,
        webcamSetupChoices: webcamSetupChoices,
        editorDeviceChoices: editorDeviceChoices,
        buildCatalog: buildCatalog,
        choicesFor: choicesFor,
        webcamFormatsFor: webcamFormatsFor,
        webcamSetupsFor: webcamSetupsFor
    };
}
