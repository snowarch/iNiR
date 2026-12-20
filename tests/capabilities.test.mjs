import { test, expect } from "bun:test";
import { createRequire } from "module";

const require = createRequire(import.meta.url);
const cap = require("../modules/shared/overlay/recorder/capabilities.js");

const INFO = [
    "section=system_info",
    "display_server|wayland",
    "supports_app_audio|yes",
    "is_steam_deck|no",
    "gsr_version|6.2.3",
    "section=gpu_info",
    "vendor|nvidia",
    "card_path|/dev/dri/card1",
    "section=video_codecs",
    "h264",
    "h264_software",
    "hevc",
    "hevc_hdr",
    "av1",
    "section=video_yuv444",
    "h264",
    "h264_software",
    "hevc",
    "section=image_formats",
    "jpeg",
    "png",
    "section=containers",
    "mp4",
    "mkv",
    "whip",
    "section=capture_options",
    "window"
].join("\n");

const CAPTURE = [
    "eDP-1|1920x1080",
    "region",
    "portal",
    "/dev/video0|1280x720@30hz|yuyv",
    "/dev/video0|640x480@30hz|yuyv",
    "/dev/video1|1920x1080@30hz|mjpeg",
    "/dev/video1|1280x720@30hz|mjpeg",
    "/dev/video1|1280x720@60hz|mjpeg",
    "/dev/video1|1280x720@30hz|yuyv"
].join("\n");

const AUDIO = [
    "default_output|Default output",
    "default_input|Default input",
    "alsa_output.pci.analog-stereo.monitor|Speakers monitor",
    "alsa_input.pci.analog-stereo|Internal mic"
].join("\n");

const GPU = "0000:05:00.0|AMD Radeon 780M\n0000:01:00.0|NVIDIA RTX 4050\n";

function catalog(overrides = {}) {
    return cap.buildCatalog({
        info: { ok: true, text: INFO, error: null },
        capture: { ok: true, text: CAPTURE, error: null },
        audio: { ok: true, text: AUDIO, error: null },
        applicationAudio: { ok: true, text: "Firefox\nmpv\n", error: null },
        editor: { ok: true, text: GPU, error: null },
        editorProgram: "/usr/lib/gsr-ui/gsr-video-editor",
        sysfsNames: {
            "/dev/video0": "NectarLink Webcam\n",
            "/dev/video1": "Integrated Camera\n"
        },
        ...overrides
    });
}

test("parseInfo reads system, gpu, codecs, image formats and containers", () => {
    const info = cap.parseInfo(INFO);
    expect(info.displayServer).toBe("wayland");
    expect(info.supportsAppAudio).toBe(true);
    expect(info.vendor).toBe("nvidia");
    expect(info.cardPath).toBe("/dev/dri/card1");
    expect(info.videoCodecs).toEqual(["h264", "h264_software", "hevc", "hevc_hdr", "av1"]);
    expect(info.videoCodecFlags.hevc_10bit).toBe(false);
    expect(info.videoYuv444).toEqual(["h264", "h264_software", "hevc"]);
    expect(info.imageFormats).toEqual(["jpeg", "png"]);
    expect(info.supportedContainers.whip).toBe(true);
    expect(info.containers).toEqual(["mp4", "mkv", "whip"]);
});

test("parseCaptureOptions keeps unsupported Wayland options absent and groups camera setups", () => {
    const capture = cap.parseCaptureOptions(CAPTURE);
    expect(capture.window).toBe(false);
    expect(capture.focused).toBe(false);
    expect(capture.region).toBe(true);
    expect(capture.portal).toBe(true);
    expect(capture.monitors).toEqual([{ name: "eDP-1", width: 1920, height: 1080 }]);
    expect(capture.cameras.map(c => c.path)).toEqual(["/dev/video0", "/dev/video1"]);
    expect(capture.cameras[0].yuyvSetups.length).toBe(2);
    expect(capture.cameras[1].mjpegSetups.length).toBe(3);
    expect(capture.cameras[1].yuyvSetups).toEqual([{ width: 1280, height: 720, fps: 30 }]);
});

test("audio classification and application audio preserve GSR-UI source tokens", () => {
    const devices = cap.parseAudioDevices(AUDIO);
    const classified = cap.classifyAudioDevices(devices);
    expect(classified.outputs.map(d => d.name)).toEqual(["default_output", "alsa_output.pci.analog-stereo.monitor"]);
    expect(classified.inputs.map(d => d.name)).toEqual(["default_input", "alsa_input.pci.analog-stereo"]);
    expect(cap.parseApplicationAudio("Firefox\nmpv")).toEqual(["Firefox", "mpv"]);
    expect(cap.parseApplicationAudio("")).toEqual([]);
});

test("buildCatalog labels match GSR-UI and raw values match stored config", () => {
    const c = catalog();
    expect(c.choices.recordArea.map(x => x.value)).toEqual(["region", "focused_monitor", "eDP-1", "portal"]);
    expect(c.choices.recordArea.find(x => x.value === "eDP-1").label).toBe("Monitor eDP-1 (1920x1080)");
    expect(c.choices.screenshotArea.map(x => x.value)).toEqual(["region", "focused_monitor", "eDP-1", "portal"]);
    expect(c.choices.videoCodec.map(x => x.value)).toEqual(["auto", "h264", "hevc", "hevc_hdr", "av1", "h264_software"]);
    expect(c.choices.videoCodec[0].label).toBe("Auto (Recommended)");
    expect(c.choices.editorVideoCodec).toEqual([
        { value: "source", label: "Source" },
        { value: "h264", label: "H264" },
        { value: "hevc", label: "HEVC" },
        { value: "av1", label: "AV1" },
        { value: "vp8", label: "VP8 (software)" },
        { value: "vp9", label: "VP9 (software)" }
    ]);
    expect(c.choices.imageFormat).toEqual([{ value: "jpg", label: "jpg" }, { value: "png", label: "png" }]);
    expect(c.choices.streamingService.map(x => x.value)).toEqual(["twitch", "youtube", "rumble", "kick", "whip", "custom"]);
    expect(c.choices.recordContainer).toEqual([
        { value: "mp4", label: "mp4" },
        { value: "matroska", label: "mkv" },
        { value: "flv", label: "flv" },
        { value: "mov", label: "mov" }
    ]);
    expect(c.choices.streamContainer.map(x => x.value)).toEqual(["mp4", "flv", "mpegts", "hls"]);
    expect(c.choices.editorDevice).toEqual([
        { value: "auto", label: "Auto" },
        { value: "cpu", label: "CPU" },
        { value: "0000:05:00.0", label: "AMD Radeon 780M (0000:05:00.0)" },
        { value: "0000:01:00.0", label: "NVIDIA RTX 4050 (0000:01:00.0)" }
    ]);
    expect(c.choices.audioOutputs[1]).toEqual({
        value: "device:alsa_output.pci.analog-stereo.monitor",
        label: "Speakers monitor"
    });
    expect(c.choices.applicationAudio).toEqual([
        { value: "app:Firefox", label: "Firefox" },
        { value: "app:mpv", label: "mpv" }
    ]);
    expect(c.audio.supportsAppAudio).toBe(true);
});

test("webcam source labels use sysfs names and setup lists sort/dedupe like GSR-UI", () => {
    const c = catalog();
    expect(c.choices.webcamSource).toEqual([
        { value: "", label: "None" },
        { value: "/dev/video0", label: "NectarLink Webcam (/dev/video0)" },
        { value: "/dev/video1", label: "Integrated Camera (/dev/video1)" }
    ]);
    const formats = cap.choicesFor(c, { path: "record.record_options.webcam_video_format" }, "auto", "/dev/video1");
    expect(formats.map(x => x.value)).toEqual(["auto", "yuyv", "mjpeg"]);
    expect(formats.map(x => x.label)).toEqual(["Auto (recommended)", "YUYV (Fastest)", "Motion-JPEG (Slower)"]);
    expect(c.videoYuv444).toEqual(["h264", "h264_software", "hevc"]);
    const setups = cap.webcamSetupsFor(c, "/dev/video1", "auto", "1280x720@30hz");
    expect(setups.map(x => x.value)).toEqual([
        "1920x1080@30hz",
        "1280x720@60hz",
        "1280x720@30hz"
    ]);
    expect(cap.webcamSetupsFor(c, "/dev/video1", "yuyv", "").map(x => x.value)).toEqual(["1280x720@30hz"]);
    expect(cap.webcamLabel("/dev/video9", {})).toBe("/dev/video9");
    expect(cap.webcamLabel("weird", {})).toBe("weird");
});

test("choicesFor keeps configured missing devices visible but disabled", () => {
    const c = catalog();
    const area = cap.choicesFor(c, { path: "record.record_options.record_area_option" }, "HDMI-A-1");
    expect(area[area.length - 1]).toEqual({
        value: "HDMI-A-1",
        label: "HDMI-A-1 (unavailable)",
        unavailable: true,
        disabled: true
    });
    const fmt = cap.choicesFor(c, { path: "record.record_options.webcam_video_format" }, "mjpeg", "/dev/video9");
    expect(fmt).toEqual([{
        value: "mjpeg",
        label: "mjpeg (unavailable)",
        unavailable: true,
        disabled: true
    }]);
    expect(cap.webcamSetupsFor(c, "/dev/video0", "auto", "0x0@0hz").map(x => x.value)).toEqual([
        "1280x720@30hz",
        "640x480@30hz"
    ]);
});

test("audio output labels strip the upstream Monitor of prefix", () => {
    const c = cap.buildCatalog({
        audio: {
            ok: true,
            text: "default_output|Default output\nalsa_output.hdmi.monitor|Monitor of Ryzen HD Audio Controller Analog Stereo\n",
            error: null
        }
    });
    expect(c.choices.audioOutputs).toEqual([
        { value: "device:default_output", label: "Default output" },
        { value: "device:alsa_output.hdmi.monitor", label: "Ryzen HD Audio Controller Analog Stereo" }
    ]);
});

test("failed probes become limits with commands and do not fabricate choices", () => {
    const c = cap.buildCatalog({
        info: { ok: false, text: "ignored", error: "gpu-screen-recorder --info timed out after 3000ms" },
        capture: { ok: false, text: "", error: "gpu-screen-recorder --list-capture-options exited with code 1" },
        audio: { ok: false, text: "", error: "gpu-screen-recorder --list-audio-devices exited with code 127" },
        applicationAudio: { ok: false, text: "", error: "gpu-screen-recorder --list-application-audio exited with code 127" },
        editor: { ok: false, text: "", error: "gsr-video-editor not found" }
    });
    expect(c.limits.map(l => l.probe)).toEqual(["info", "captureOptions", "audioDevices", "applicationAudio", "editor"]);
    expect(c.limits[0].command).toBe("gpu-screen-recorder --info");
    expect(c.info.videoCodecs).toEqual([]);
    expect(c.choices.recordArea).toEqual([]);
    expect(c.choices.videoCodec).toEqual([{ value: "auto", label: "Auto (Recommended)" }]);
    expect(c.choices.editorDevice).toEqual([
        { value: "auto", label: "Auto" },
        { value: "cpu", label: "CPU" }
    ]);
    const editor = cap.choicesFor(c, { path: "video_editor.device" }, "0000:01:00.0");
    expect(editor).toEqual([
        { value: "auto", label: "Auto" },
        { value: "cpu", label: "CPU" },
        {
            value: "0000:01:00.0",
            label: "0000:01:00.0 (unavailable)",
            unavailable: true,
            disabled: true
        }
    ]);
    expect(c.choices.audioOutputs).toEqual([]);
    expect(c.choices.applicationAudio).toEqual([]);
});
