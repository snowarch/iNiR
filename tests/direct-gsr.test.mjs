import { test, expect, describe } from "bun:test";
import { createRequire } from "module";

const require = createRequire(import.meta.url);
const DirectGsr = require("../modules/shared/overlay/recorder/directGsr.js");

function baseConfig() {
    return {
        main: { exclude_metadata: false },
        record: {
            save_directory: "/home/u/Videos",
            container: "mp4",
            record_options: {
                record_area_option: "focused_monitor",
                video_quality: "very_high",
                video_bitrate: 40000,
                codec: "h264",
                audio_codec: "opus",
                fps: 60,
                framerate_mode: "auto",
                color_range: "limited",
                pixel_format: "yuv420",
                record_cursor: true,
                low_power_mode: false,
                change_video_resolution: false,
                webcam_source: ""
            }
        },
        replay: {
            save_directory: "/home/u/Replays",
            container: "matroska",
            time: 90,
            replay_storage: "ram",
            restart_replay_on_save: false,
            record_options: {
                record_area_option: "focused_monitor",
                video_quality: "custom",
                video_bitrate: 40000,
                codec: "hevc",
                audio_codec: "opus",
                fps: 60,
                framerate_mode: "auto",
                color_range: "limited",
                pixel_format: "yuv420",
                record_cursor: true
            }
        },
        streaming: {
            service: "twitch",
            twitch: { key: "tw-key" },
            youtube: { key: "yt-key" },
            rumble: { key: "ru-key" },
            kick: { url: "rtmp://kick.example/live", key: "ki-key" },
            whip: { url: "https://whip.example/end", bearer_token: "secret-token" },
            custom: { url: "live.example/app", key: "ck", container: "flv" },
            record_options: {
                record_area_option: "focused_monitor",
                video_quality: "custom",
                video_bitrate: 8000,
                codec: "h264",
                audio_codec: "opus",
                fps: 60,
                framerate_mode: "auto",
                color_range: "limited",
                pixel_format: "yuv420",
                record_cursor: true
            }
        },
        screenshot: {
            record_area_option: "focused_monitor",
            save_directory: "/home/u/Pictures",
            image_format: "jpg",
            image_quality: "very_high",
            record_cursor: true,
            change_image_resolution: false
        }
    };
}

function ctx(overrides = {}) {
    return {
        timestamp: "2026-01-02_03-04-05",
        ipcPath: "/run/user/1000/inir-gsr.sock",
        home: "/home/u",
        selection: null,
        monitor: "eDP-1",
        screenshotMonitor: "HDMI-A-1",
        ...overrides
    };
}

function pairs(argv) {
    return argv.slice(1);
}

function argValue(argv, flag) {
    const i = argv.indexOf(flag);
    return i >= 0 ? argv[i + 1] : undefined;
}

describe("record capturePlan", () => {
    test("builds direct record argv with defaults, output path and ipc", () => {
        const plan = DirectGsr.capturePlan("record", baseConfig(), ctx());
        expect(plan.error).toBeUndefined();
        expect(plan.kind).toBe("record");
        expect(plan.outputPath).toBe("/home/u/Videos/Video_2026-01-02_03-04-05.mp4");
        expect(plan.replaySeconds).toBe(0);
        expect(plan.environment).toEqual({});
        expect(plan.argv[0]).toBe("gpu-screen-recorder");
        expect(argValue(plan.argv, "-w")).toBe("eDP-1");
        expect(argValue(plan.argv, "-o")).toBe(plan.outputPath);
        expect(argValue(plan.argv, "-c")).toBe("mp4");
        expect(argValue(plan.argv, "-k")).toBe("h264");
        expect(argValue(plan.argv, "-encoder")).toBe("gpu");
        expect(argValue(plan.argv, "-q")).toBe("very_high");
        expect(argValue(plan.argv, "-f")).toBe("60");
        expect(argValue(plan.argv, "-fm")).toBe("vfr");
        expect(argValue(plan.argv, "-ipc")).toBe(ctx().ipcPath);
        expect(argValue(plan.argv, "-a")).toBe("default_output");
        expect(plan.argv).toContain("-fallback-cpu-encoding");
        expect(plan.argv).toContain("-restore-portal-session");
        expect(plan.argv).not.toContain("-r");
    });

    test("maps custom CBR bitrate, software codec, container extension and timestamp epoch", () => {
        const config = baseConfig();
        config.record.container = "matroska";
        config.record.record_options.video_quality = "custom";
        config.record.record_options.video_bitrate = 25000;
        config.record.record_options.codec = "h264_software";
        const plan = DirectGsr.capturePlan("record", config, ctx({
            timestamp: new Date("2026-01-02T03:04:05").getTime()
        }));
        expect(plan.error).toBeUndefined();
        expect(plan.outputPath).toBe("/home/u/Videos/Video_2026-01-02_03-04-05.mkv");
        expect(argValue(plan.argv, "-c")).toBe("matroska");
        expect(argValue(plan.argv, "-bm")).toBe("cbr");
        expect(argValue(plan.argv, "-q")).toBe("25000");
        expect(argValue(plan.argv, "-k")).toBe("h264");
        expect(argValue(plan.argv, "-encoder")).toBe("cpu");
    });

    test("expands home-relative save directories using context.home", () => {
        const config = baseConfig();
        config.record.save_directory = "~/Videos";
        const plan = DirectGsr.capturePlan("record", config, ctx({ home: "/home/u" }));
        expect(plan.error).toBeUndefined();
        expect(plan.outputPath).toBe("/home/u/Videos/Video_2026-01-02_03-04-05.mp4");
    });

    test("groups audio tracks exactly like gsr-ui", () => {
        const config = baseConfig();
        config.record.record_options.audio_track_item = [
            { name: "", audio_inputs: ["default_output", "default_input"], application_audio_invert: false },
            { name: "Game", audio_inputs: ["app:firefox"], application_audio_invert: true }
        ];
        const plan = DirectGsr.capturePlan("record", config, ctx());
        expect(plan.error).toBeUndefined();
        const audio = [];
        for (let i = 0; i < plan.argv.length; i++) {
            if (plan.argv[i] === "-a") audio.push(plan.argv[i + 1]);
        }
        expect(audio).toEqual(["default_output|default_input", "name:Game|app-inverse:firefox"]);
    });

    test("composes webcam overlay geometry and flip suffix", () => {
        const config = baseConfig();
        Object.assign(config.record.record_options, {
            webcam_source: "/dev/video0",
            webcam_x: 70,
            webcam_y: 65,
            webcam_width: 30,
            webcam_height: 30,
            webcam_video_format: "mjpeg",
            webcam_camera_width: 1280,
            webcam_camera_height: 720,
            webcam_camera_fps: 30,
            webcam_flip_horizontally: true
        });
        const plan = DirectGsr.capturePlan("record", config, ctx());
        expect(plan.error).toBeUndefined();
        expect(argValue(plan.argv, "-w")).toBe(
            "eDP-1|/dev/video0;halign=end;valign=end;x=0%;y=-5%;width=30%;height=30%;pixfmt=mjpeg;camera_width=1280;camera_height=720;camera_fps=30;hflip=true"
        );
    });

    test("recordRegion emits explicit region geometry and recordWindow uses windowId", () => {
        const region = DirectGsr.capturePlan("recordRegion", baseConfig(), ctx({
            selection: { x: 10, y: 20, width: 640, height: 360 }
        }));
        expect(region.error).toBeUndefined();
        expect(argValue(region.argv, "-w")).toBe("region");
        expect(argValue(region.argv, "-region")).toBe("640x360+10+20");

        const window = DirectGsr.capturePlan("recordWindow", baseConfig(), ctx({
            selection: { windowId: 12345 }
        }));
        expect(window.error).toBeUndefined();
        expect(argValue(window.argv, "-w")).toBe("12345");
        expect(window.argv).not.toContain("-restore-portal-session");

        const portal = DirectGsr.capturePlan("recordWindow", baseConfig(), ctx({
            selection: { portal: true }
        }));
        expect(portal.error).toBeUndefined();
        expect(argValue(portal.argv, "-w")).toBe("portal");

        const noSelection = DirectGsr.capturePlan("recordWindow", baseConfig(), ctx());
        expect(noSelection.error).toMatch(/selected window or the portal source/);
        expect(noSelection.argv).toBeUndefined();
    });

    test("rejects missing or partial region and window selections", () => {
        expect(DirectGsr.capturePlan("recordRegion", baseConfig(), ctx()).error).toMatch(/selection/);
        expect(DirectGsr.capturePlan("recordRegion", baseConfig(), ctx({
            selection: { x: 1, y: 2, width: 0, height: 3 }
        })).error).toMatch(/selection\.width/);
        expect(DirectGsr.capturePlan("record", baseConfig(), ctx({
            selection: { windowId: "42" }
        })).error).toBeUndefined();
        const config = baseConfig();
        config.record.record_options.record_area_option = "window";
        expect(DirectGsr.capturePlan("record", config, ctx()).error).toMatch(/window capture requires/);
    });

    test("requires monitor for focused_monitor and applies resolution limits for focused", () => {
        expect(DirectGsr.capturePlan("record", baseConfig(), ctx({ monitor: undefined })).error).toMatch(/monitor/);
        const config = baseConfig();
        config.record.record_options.record_area_option = "focused";
        config.record.record_options.record_area_width = 800;
        config.record.record_options.record_area_height = 600;
        const plan = DirectGsr.capturePlan("record", config, ctx());
        expect(plan.error).toBeUndefined();
        expect(argValue(plan.argv, "-w")).toBe("focused");
        expect(argValue(plan.argv, "-s")).toBe("800x600");
    });

    test("never silently substitutes unsupported codec/container combinations", () => {
        const config = baseConfig();
        config.record.record_options.codec = "vp9";
        config.record.container = "mp4";
        expect(DirectGsr.capturePlan("record", config, ctx()).error).toMatch(/not compatible/);
        const config2 = baseConfig();
        config2.record.record_options.codec = "h265";
        expect(DirectGsr.capturePlan("record", config2, ctx()).error).toMatch(/codec/);
        const config3 = baseConfig();
        config3.record.record_options.audio_codec = "flac";
        expect(DirectGsr.capturePlan("record", config3, ctx()).error).toMatch(/audio_codec/);
    });
});

describe("replay capturePlan", () => {
    test("builds replay argv with buffer time, storage, restart and directories", () => {
        const config = baseConfig();
        config.replay.restart_replay_on_save = true;
        config.replay.replay_storage = "disk";
        const plan = DirectGsr.capturePlan("replay", config, ctx());
        expect(plan.error).toBeUndefined();
        expect(plan.kind).toBe("replay");
        expect(plan.replaySeconds).toBe(90);
        expect(plan.outputPath).toBe("/home/u/Replays");
        expect(argValue(plan.argv, "-r")).toBe("90");
        expect(argValue(plan.argv, "-o")).toBe("/home/u/Replays");
        expect(argValue(plan.argv, "-ro")).toBe("/home/u/Videos");
        expect(argValue(plan.argv, "-replay-storage")).toBe("disk");
        expect(argValue(plan.argv, "-restart-replay-on-save")).toBe("yes");
        expect(argValue(plan.argv, "-c")).toBe("matroska");
        expect(argValue(plan.argv, "-bm")).toBe("cbr");
        expect(argValue(plan.argv, "-q")).toBe("40000");
        expect(argValue(plan.argv, "-ipc")).toBe(ctx().ipcPath);
    });

    test("falls back to record save_directory and omits restart flag when false", () => {
        const config = baseConfig();
        delete config.replay.save_directory;
        const plan = DirectGsr.capturePlan("replay", config, ctx());
        expect(plan.error).toBeUndefined();
        expect(argValue(plan.argv, "-o")).toBe("/home/u/Videos");
        expect(argValue(plan.argv, "-ro")).toBe("/home/u/Videos");
        expect(plan.argv).not.toContain("-restart-replay-on-save");
    });

    test("validates replay time and storage", () => {
        const config = baseConfig();
        config.replay.time = 1;
        expect(DirectGsr.capturePlan("replay", config, ctx()).error).toMatch(/replay\.time/);
        const config2 = baseConfig();
        config2.replay.replay_storage = "nvme";
        expect(DirectGsr.capturePlan("replay", config2, ctx()).error).toMatch(/replay_storage/);
    });
});

describe("stream capturePlan", () => {
    test("maps streaming services to URLs", () => {
        const cases = [
            ["twitch", "rtmp://live.twitch.tv/app/tw-key"],
            ["youtube", "rtmp://a.rtmp.youtube.com/live2/yt-key"],
            ["rumble", "rtmp://rtmp.rumble.com/live/ru-key"],
            ["kick", "rtmp://kick.example/live/app/ki-key"],
            ["custom", "rtmp://live.example/app/ck"]
        ];
        for (const [service, url] of cases) {
            const config = baseConfig();
            config.streaming.service = service;
            const plan = DirectGsr.capturePlan("stream", config, ctx());
            expect(plan.error).toBeUndefined();
            expect(plan.kind).toBe("stream");
            expect(plan.outputPath).toBe(url);
            expect(argValue(plan.argv, "-o")).toBe(url);
            expect(argValue(plan.argv, "-c")).toBe("flv");
            expect(argValue(plan.argv, "-ipc")).toBe(ctx().ipcPath);
            expect(argValue(plan.argv, "-ro")).toBe("/home/u/Videos");
        }
    });

    test("maps WHIP to h264/opus/whip container with auth token", () => {
        const config = baseConfig();
        config.streaming.service = "whip";
        config.streaming.record_options.codec = "auto";
        const plan = DirectGsr.capturePlan("stream", config, ctx());
        expect(plan.error).toBeUndefined();
        expect(plan.outputPath).toBe("https://whip.example/end");
        expect(argValue(plan.argv, "-c")).toBe("whip");
        expect(argValue(plan.argv, "-k")).toBe("h264");
        expect(argValue(plan.argv, "-ac")).toBe("opus");
        expect(plan.environment).toEqual({ GSR_AUTH: "secret-token" });
        expect(plan.argv).not.toContain("-auth");
        expect(plan.argv).not.toContain("secret-token");
    });

    test("rejects incompatible stream codec/audio/container and multiple audio tracks", () => {
        const config = baseConfig();
        config.streaming.service = "rumble";
        config.streaming.record_options.codec = "hevc";
        expect(DirectGsr.capturePlan("stream", config, ctx()).error).toMatch(/h264 is required/);
        const config2 = baseConfig();
        config2.streaming.service = "whip";
        config2.streaming.record_options.audio_codec = "aac";
        expect(DirectGsr.capturePlan("stream", config2, ctx()).error).toMatch(/opus is required/);
        const config3 = baseConfig();
        config3.streaming.record_options.audio_track_item = [
            { name: "", audio_inputs: ["default_output"] },
            { name: "", audio_inputs: ["default_input"] }
        ];
        expect(DirectGsr.capturePlan("stream", config3, ctx()).error).toMatch(/only one audio track/);
        const config4 = baseConfig();
        config4.streaming.custom.container = "webm";
        config4.streaming.service = "custom";
        expect(DirectGsr.capturePlan("stream", config4, ctx()).error).toMatch(/container/);
    });

    test("validates WHIP URL scheme and empty credentials", () => {
        const config = baseConfig();
        config.streaming.service = "whip";
        config.streaming.whip.url = "whip.example/end";
        expect(DirectGsr.capturePlan("stream", config, ctx()).error).toMatch(/http/);
        const config2 = baseConfig();
        config2.streaming.whip.url = "localhost:8443/end";
        config2.streaming.service = "whip";
        const local = DirectGsr.capturePlan("stream", config2, ctx());
        expect(local.error).toBeUndefined();
        expect(local.outputPath).toBe("http://localhost:8443/end");
        const config3 = baseConfig();
        config3.streaming.twitch.key = "";
        expect(DirectGsr.capturePlan("stream", config3, ctx()).error).toMatch(/twitch\.key/);
    });
});

describe("screenshot capturePlan", () => {
    test("builds screenshot argv without ipc using screenshotMonitor", () => {
        const plan = DirectGsr.capturePlan("screenshot", baseConfig(), ctx());
        expect(plan.error).toBeUndefined();
        expect(plan.kind).toBe("screenshot");
        expect(plan.outputPath).toBe("/home/u/Pictures/Screenshot_2026-01-02_03-04-05.jpg");
        expect(argValue(plan.argv, "-w")).toBe("HDMI-A-1");
        expect(argValue(plan.argv, "-q")).toBe("very_high");
        expect(argValue(plan.argv, "-cursor")).toBe("yes");
        expect(argValue(plan.argv, "-o")).toBe(plan.outputPath);
        expect(plan.argv).not.toContain("-ipc");
        expect(plan.argv).not.toContain("-a");
        expect(plan.argv).toContain("-restore-portal-session");
    });

    test("screenshotRegion forces region, no cursor, explicit image resolution", () => {
        const config = baseConfig();
        config.screenshot.image_format = "png";
        config.screenshot.change_image_resolution = true;
        config.screenshot.image_width = 1280;
        config.screenshot.image_height = 720;
        const plan = DirectGsr.capturePlan("screenshotRegion", config, ctx({
            selection: { x: 5, y: 6, width: 300, height: 200 }
        }));
        expect(plan.error).toBeUndefined();
        expect(plan.outputPath.endsWith(".png")).toBe(true);
        expect(argValue(plan.argv, "-w")).toBe("region");
        expect(argValue(plan.argv, "-region")).toBe("300x200+5+6");
        expect(argValue(plan.argv, "-cursor")).toBe("no");
        expect(argValue(plan.argv, "-s")).toBe("1280x720");
        expect(argValue(plan.argv, "-q")).toBe("very_high");
    });

    test("screenshotWindow uses windowId, portal, and omits restore on forced window", () => {
        const withId = DirectGsr.capturePlan("screenshotWindow", baseConfig(), ctx({
            selection: { windowId: "0x123" }
        }));
        expect(withId.error).toBeUndefined();
        expect(argValue(withId.argv, "-w")).toBe("0x123");
        expect(withId.argv).not.toContain("-restore-portal-session");
        expect(argValue(withId.argv, "-cursor")).toBe("no");

        const portal = DirectGsr.capturePlan("screenshotWindow", baseConfig(), ctx({
            selection: { type: "portal" }
        }));
        expect(portal.error).toBeUndefined();
        expect(argValue(portal.argv, "-w")).toBe("portal");

        const x11 = DirectGsr.capturePlan("screenshotWindow", baseConfig(), ctx({
            displayServer: "x11"
        }));
        expect(x11.error).toBeUndefined();
        expect(argValue(x11.argv, "-w")).toBe("focused");
    });

    test("rejects unsupported image format and quality instead of substituting", () => {
        const config = baseConfig();
        config.screenshot.image_format = "webp";
        expect(DirectGsr.capturePlan("screenshot", config, ctx()).error).toMatch(/image_format/);
        const config2 = baseConfig();
        config2.screenshot.image_quality = "custom";
        expect(DirectGsr.capturePlan("screenshot", config2, ctx()).error).toMatch(/image_quality/);
    });

    test("screenshot region/window still validate config image fields", () => {
        const config = baseConfig();
        config.screenshot.save_directory = "relative/path";
        expect(DirectGsr.capturePlan("screenshotRegion", config, ctx({
            selection: { x: 0, y: 0, width: 10, height: 10 }
        })).error).toMatch(/absolute/);
    });
});

describe("capturePlan validation", () => {
    test("rejects unknown actions and missing ipcPath for native recording", () => {
        expect(DirectGsr.capturePlan("togglePause", baseConfig(), ctx()).error).toMatch(/unsupported capture action/);
        const config = baseConfig();
        expect(DirectGsr.capturePlan("record", config, ctx({ ipcPath: "" })).error).toMatch(/ipcPath/);
        expect(DirectGsr.capturePlan("replay", config, ctx({ ipcPath: undefined })).error).toMatch(/ipcPath/);
        expect(DirectGsr.capturePlan("stream", config, ctx({ ipcPath: null })).error).toMatch(/ipcPath/);
    });

    test("ignores frontend-only settings and does not emit their flags", () => {
        const config = baseConfig();
        config.record.record_options.show_notifications = false;
        config.record.record_options.use_led_indicator = true;
        config.record.save_video_to_clipboard = true;
        config.record.organize_into_folders = "no";
        config.record.custom_script = "/bin/true";
        const plan = DirectGsr.capturePlan("record", config, ctx());
        expect(plan.error).toBeUndefined();
        expect(plan.argv).not.toContain("-sc");
        expect(plan.argv.join(" ")).not.toMatch(/notification|led|clipboard/i);
    });

    test("validates malformed sections and bad option types", () => {
        expect(DirectGsr.capturePlan("record", { record: { record_options: [] } }, ctx()).error).toMatch(/record_options/);
        const config = baseConfig();
        config.record.record_options.fps = 0;
        expect(DirectGsr.capturePlan("record", config, ctx()).error).toMatch(/fps/);
        const config2 = baseConfig();
        config2.record.record_options.video_quality = "ultra";
        const plan = DirectGsr.capturePlan("record", config2, ctx());
        expect(plan.error).toBeUndefined();
        expect(argValue(plan.argv, "-q")).toBe("ultra");
        expect(plan.argv).not.toContain("-bm");
    });
});
