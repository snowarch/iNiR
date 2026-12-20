import { test, expect, describe } from "bun:test";
import { createRequire } from "module";
import { readFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";

const require = createRequire(import.meta.url);
const View = require("../modules/shared/overlay/recorder/recorderView.js");
const root = join(dirname(fileURLToPath(import.meta.url)), "..");
const schema = JSON.parse(
    readFileSync(join(root, "modules/shared/overlay/recorder/schema.json"), "utf8")
);

function catalog(overrides = {}) {
    return {
        info: { vendor: "nvidia", ...(overrides.info || {}) },
        choices: {
            webcamSetupsByCamera: {
                "/dev/video1": {
                    auto: [
                        { value: "1920x1080@30hz", label: "1920x1080@30hz" },
                        { value: "1280x720@60hz", label: "1280x720@60hz" },
                        { value: "1280x720@30hz", label: "1280x720@30hz" }
                    ],
                    yuyv: [{ value: "1280x720@30hz", label: "1280x720@30hz" }],
                    mjpeg: [
                        { value: "1920x1080@30hz", label: "1920x1080@30hz" },
                        { value: "1280x720@60hz", label: "1280x720@60hz" }
                    ]
                }
            }
        }
    };
}

function visiblePaths(group, config, cat = catalog()) {
    const sections = View.visibleSections(schema, group, config, cat);
    const out = [];
    for (const section of sections) {
        for (const entry of section.entries) out.push(entry.path);
    }
    return out;
}

function sectionPaths(group, config, cat = catalog()) {
    const sections = View.visibleSections(schema, group, config, cat);
    const out = {};
    for (const section of sections) out[section.title] = section.entries.map(e => e.path);
    return out;
}

function entry(path) {
    return schema.entries.find(e => e.path === path);
}

describe("recorder settings visibility", () => {
    test("webcam body and synthetic video setup only follow a selected camera", () => {
        const hidden = sectionPaths("record", {});
        expect(hidden.Webcam).toEqual(["record.record_options.webcam_source"]);
        expect(visiblePaths("record", {})).not.toContain("@webcam_setup");

        const section = sectionPaths("record", {
            record: { record_options: { webcam_source: "/dev/video1" } }
        });
        expect(section.Webcam).toEqual([
            "record.record_options.webcam_source",
            "record.record_options.webcam_flip_horizontally",
            "record.record_options.webcam_video_format",
            "@webcam_setup",
            "record.record_options.webcam_x",
            "record.record_options.webcam_y",
            "record.record_options.webcam_width",
            "record.record_options.webcam_height"
        ]);
        for (const raw of ["webcam_camera_width", "webcam_camera_height", "webcam_camera_fps"]) {
            expect(visiblePaths("record", {
                record: { record_options: { webcam_source: "/dev/video1" } }
            })).not.toContain("record.record_options." + raw);
        }
        const source = schema.entries.find(e => e.path === "record.record_options.webcam_source");
        expect(source.type).toBe("enum");
        expect(source.dynamic).toBe(true);
        expect(source.choices).toEqual([{ value: "", label: "None" }]);
        expect(View.isEntryVisible({
            type: "webcam_setup",
            path: "@webcam_setup",
            group: "record"
        }, "record", { record: { record_options: { webcam_source: "" } } }, catalog())).toBe(false);
        expect(View.isEntryVisible({
            type: "webcam_setup",
            path: "@webcam_setup",
            group: "replay"
        }, "replay", { replay: { record_options: { webcam_source: "/dev/video1" } } }, catalog())).toBe(true);
    });

    test("capture area and bitrate rules follow focused and quality values", () => {
        const focused = visiblePaths("record", {
            record: { record_options: {
                record_area_option: "focused",
                change_video_resolution: true,
                video_quality: "very_high"
            } }
        });
        expect(focused).toContain("record.record_options.record_area_width");
        expect(focused).toContain("record.record_options.record_area_height");
        expect(focused).not.toContain("record.record_options.change_video_resolution");
        expect(focused).not.toContain("record.record_options.video_width");
        expect(focused).not.toContain("record.record_options.video_height");
        expect(focused).not.toContain("record.record_options.video_bitrate");

        const resized = visiblePaths("record", {
            record: { record_options: {
                record_area_option: "focused_monitor",
                change_video_resolution: true,
                video_quality: "custom"
            } }
        });
        expect(resized).not.toContain("record.record_options.record_area_width");
        expect(resized).not.toContain("record.record_options.record_area_height");
        expect(resized).toContain("record.record_options.change_video_resolution");
        expect(resized).toContain("record.record_options.video_width");
        expect(resized).toContain("record.record_options.video_height");
        expect(resized).toContain("record.record_options.video_bitrate");

        const unchanged = visiblePaths("record", {
            record: { record_options: { record_area_option: "window", video_quality: "very_high" } }
        });
        expect(unchanged).toContain("record.record_options.change_video_resolution");
        expect(unchanged).not.toContain("record.record_options.video_width");
        expect(unchanged).not.toContain("record.record_options.video_height");
        expect(unchanged).not.toContain("record.record_options.video_bitrate");
        expect(View.isEntryVisible(entry("record.record_options.video_width"), "record",
            { record: { record_options: {} } }, catalog())).toBe(false);
    });

    test("advanced view hides advanced fields and General section in simple mode", () => {
        const simple = visiblePaths("record", {});
        for (const field of ["audio_codec", "color_range", "pixel_format", "codec", "framerate_mode"]) {
            expect(simple).not.toContain("record.record_options." + field);
        }
        for (const path of [
            "record.organize_into_folders",
            "record.name_after_captured_application",
            "record.save_video_to_clipboard",
            "record.custom_script",
            "record.record_options.low_power_mode"
        ]) {
            expect(simple).not.toContain(path);
        }
        expect(simple).toContain("record.record_options.advanced_view");
        expect(simple).toContain("record.record_options.record_cursor");
        expect(simple).not.toContain("record.record_options.show_notifications");

        const streamSimple = sectionPaths("stream", {}, catalog());
        expect(streamSimple.General).toBeUndefined();

        const advancedNvidia = visiblePaths("record", {
            record: { record_options: { advanced_view: true } }
        });
        for (const field of ["audio_codec", "color_range", "pixel_format", "codec", "framerate_mode"]) {
            expect(advancedNvidia).toContain("record.record_options." + field);
        }
        expect(advancedNvidia).not.toContain("record.organize_into_folders");
        expect(advancedNvidia).not.toContain("record.record_options.low_power_mode");
        expect(advancedNvidia).not.toContain("record.record_options.enable_vulkan_video_encoding");
        expect(advancedNvidia).not.toContain("record.record_options.overclock");

        const advancedAmd = visiblePaths("record", {
            record: { record_options: { advanced_view: true } }
        }, catalog({ info: { vendor: "amd" } }));
        expect(advancedAmd).toContain("record.record_options.low_power_mode");

        const simpleAmd = visiblePaths("record", {}, catalog({ info: { vendor: "amd" } }));
        expect(simpleAmd).not.toContain("record.record_options.low_power_mode");

        const replaySimple = visiblePaths("replay", {});
        expect(replaySimple).not.toContain("replay.replay_storage");
        expect(replaySimple).not.toContain("replay.turn_on_replay_automatically_mode");
        expect(replaySimple).not.toContain("replay.only_start_replay_if_power_supply_connected");

        const replayAdvanced = visiblePaths("replay", {
            replay: { record_options: { advanced_view: true } }
        });
        expect(replayAdvanced).toContain("replay.replay_storage");
        expect(replayAdvanced).toContain("replay.restart_replay_on_save");
        expect(replayAdvanced).not.toContain("replay.organize_into_folders");
    });

    test("streaming shows only the selected service fields", () => {
        const expected = {
            twitch: ["streaming.twitch.key"],
            youtube: ["streaming.youtube.key"],
            rumble: ["streaming.rumble.key"],
            kick: ["streaming.kick.url", "streaming.kick.key"],
            whip: ["streaming.whip.url", "streaming.whip.bearer_token"],
            custom: ["streaming.custom.url", "streaming.custom.key", "streaming.custom.container"]
        };
        for (const [service, fields] of Object.entries(expected)) {
            const paths = visiblePaths("stream", { streaming: { service } });
            const servicePaths = paths.filter(p => p.indexOf("streaming.") === 0 && p.indexOf("streaming.record_options.") !== 0);
            expect(servicePaths).toEqual(["streaming.service", ...fields]);
        }
        const defaultPaths = visiblePaths("stream", {});
        expect(defaultPaths).toContain("streaming.twitch.key");
        expect(defaultPaths).not.toContain("streaming.youtube.key");

        const aliasPaths = visiblePaths("stream", { streaming: { streaming_service: "youtube" } });
        expect(aliasPaths).toContain("streaming.youtube.key");
        expect(aliasPaths).not.toContain("streaming.twitch.key");
    });

    test("screenshot image size and portal selection visibility", () => {
        const simple = visiblePaths("screenshot", {});
        expect(simple).not.toContain("screenshot.image_width");
        expect(simple).not.toContain("screenshot.image_height");
        expect(simple).toContain("screenshot.change_image_resolution");
        expect(simple).toContain("screenshot.image_quality");
        expect(simple).toContain("screenshot.record_area_option");

        const resized = visiblePaths("screenshot", {
            screenshot: { change_image_resolution: true }
        });
        expect(resized).toContain("screenshot.image_width");
        expect(resized).toContain("screenshot.image_height");

        const reset = { type: "bool", path: "screenshot.reset_portal_selection", group: "screenshot", section: "Capture" };
        expect(View.isEntryVisible(reset, "screenshot", {
            screenshot: { record_area_option: "portal" }
        }, catalog())).toBe(true);
        expect(View.isEntryVisible(reset, "screenshot", {
            screenshot: { record_area_option: "window" }
        }, catalog())).toBe(false);
        expect(View.isEntryVisible(reset, "screenshot", {}, catalog())).toBe(false);
    });

    test("unsupported GSR-UI settings are gated while real direct capture settings stay", () => {
        const config = {
            main: {
                exclude_metadata: true,
                tint_color: "#123456",
                rounded_corners: true,
                language: "de",
                show_tray_icon: true,
                joystick_save_replay_hotkey: { buttons: "guide+dpad_down", hold: false }
            },
            record: {
                record_options: {
                    advanced_view: true,
                    show_notifications: false,
                    use_led_indicator: true
                },
                save_video_to_clipboard: true,
                organize_into_folders: "yes",
                custom_script: "/bin/true",
                save_directory: "~/Videos"
            },
            replay: {
                record_options: { advanced_view: true },
                save_video_to_clipboard: true,
                restart_replay_on_save: true,
                replay_storage: "disk"
            },
            screenshot: {
                save_screenshot_to_disk: true,
                save_screenshot_to_clipboard: true,
                custom_script: "eog",
                show_notifications: true
            }
        };
        const snapshot = JSON.stringify(config);

        for (const [group, path] of [
            ["general", "main.tint_color"],
            ["general", "main.rounded_corners"],
            ["general", "main.notification_speed"],
            ["general", "main.language"],
            ["general", "main.show_tray_icon"],
            ["record", "record.organize_into_folders"],
            ["record", "record.name_after_captured_application"],
            ["record", "record.save_video_to_clipboard"],
            ["record", "record.custom_script"],
            ["record", "record.record_options.show_notifications"],
            ["record", "record.record_options.use_led_indicator"],
            ["replay", "replay.suspend_replay_while_recording"],
            ["replay", "replay.turn_on_replay_automatically_mode"],
            ["replay", "replay.only_start_replay_if_power_supply_connected"],
            ["replay", "replay.custom_script"],
            ["stream", "streaming.record_options.show_notifications"],
            ["stream", "streaming.record_options.use_led_indicator"],
            ["screenshot", "screenshot.save_screenshot_to_disk"],
            ["screenshot", "screenshot.save_screenshot_to_clipboard"],
            ["screenshot", "screenshot.custom_script"],
            ["screenshot", "screenshot.show_notifications"],
            ["hotkeys", "main.joystick_hotkeys_enable_option"],
            ["hotkeys", "main.joystick_button_icons"],
            ["hotkeys", "main.joystick_save_replay_hotkey"],
            ["hotkeys", "main.joystick_toggle_record_hotkey"]
        ]) {
            expect(View.isEntryVisible(entry(path), group, config, catalog())).toBe(false);
            expect(View.unsupportedSettingReason(entry(path), group).length).toBeGreaterThan(0);
        }
        expect(visiblePaths("editor", {}, catalog())).toEqual([]);
        expect(View.visibleGroups(schema, schema.groups, config, catalog()).map(g => g.id))
            .toEqual(["record", "replay", "stream", "screenshot", "general", "hotkeys"]);

        const general = visiblePaths("general", config);
        expect(general).toEqual(["main.exclude_metadata"]);
        const record = visiblePaths("record", config);
        expect(record).toContain("record.save_directory");
        expect(record).toContain("record.container");
        expect(record).toContain("record.record_options.video_quality");
        expect(record).toContain("record.record_options.audio_track_item");
        const replay = visiblePaths("replay", config);
        expect(replay).toContain("replay.replay_storage");
        expect(replay).toContain("replay.restart_replay_on_save");
        expect(replay).toContain("replay.time");
        const screenshot = visiblePaths("screenshot", config);
        expect(screenshot).toContain("screenshot.image_format");
        expect(screenshot).toContain("screenshot.save_directory");
        const hotkeys = visiblePaths("hotkeys", config);
        expect(hotkeys).toContain("main.hotkeys_enable_option");
        expect(hotkeys).toContain("record.start_stop_hotkey");
        expect(hotkeys.some(path => path.indexOf("main.joystick_") === 0)).toBe(false);

        // Gating never mutates or rewrites stored values.
        expect(JSON.stringify(config)).toBe(snapshot);
    });

    test("empty or partial configs and schemas do not crash", () => {
        expect(View.visibleSections(schema, "record", null, null).length).toBeGreaterThan(0);
        expect(View.visibleSections(schema, "stream", undefined, undefined).length).toBeGreaterThan(0);
        expect(View.visibleSections(null, "record", {}, null)).toEqual([]);
        expect(View.isEntryVisible(null, "record", {}, null)).toBe(false);
    });
});

describe("webcam setup field helpers", () => {
    test("effective setup value and edits target the three schema entries", () => {
        expect(View.webcamSetupValue(schema, {}, "record")).toBe("0x0@0hz");
        expect(View.webcamSetupValue(schema, {
            record: { record_options: {
                webcam_camera_width: 1280,
                webcam_camera_height: 720,
                webcam_camera_fps: 60
            } }
        }, "record")).toBe("1280x720@60hz");

        const edits = View.webcamSetupEdits(schema, "replay", "1920x1080@30hz");
        expect(edits.map(e => [e.entry.path, e.value])).toEqual([
            ["replay.record_options.webcam_camera_width", 1920],
            ["replay.record_options.webcam_camera_height", 1080],
            ["replay.record_options.webcam_camera_fps", 30]
        ]);
        for (const edit of edits) expect(edit.entry.type).toBe("int");
        expect(View.webcamSetupEdits(schema, "record", "bad")).toEqual([]);
        expect(View.parseWebcamSetupValue("640x480@30hz")).toEqual({ width: 640, height: 480, fps: 30 });
    });

    test("choices show camera default label for 0x0@0hz and selected camera setups", () => {
        const cat = catalog();
        const defaultChoices = View.webcamSetupChoices(schema, {}, "record", cat);
        expect(defaultChoices[0]).toEqual({ value: "0x0@0hz", label: "Camera default (0x0@0hz)" });

        const choices = View.webcamSetupChoices(schema, {
            record: { record_options: {
                webcam_source: "/dev/video1",
                webcam_video_format: "mjpeg",
                webcam_camera_width: 1280,
                webcam_camera_height: 720,
                webcam_camera_fps: 60
            } }
        }, "record", cat);
        expect(choices).toEqual([
            { value: "1920x1080@30hz", label: "1920x1080@30hz" },
            { value: "1280x720@60hz", label: "1280x720@60hz" }
        ]);
    });

    test("stored setup stays neutral before catalog, unavailable when loaded catalog lacks it", () => {
        const config = {
            record: { record_options: {
                webcam_source: "/dev/video1",
                webcam_video_format: "mjpeg",
                webcam_camera_width: 1920,
                webcam_camera_height: 1080,
                webcam_camera_fps: 5
            } }
        };
        expect(View.webcamSetupChoices(schema, config, "record", {})).toEqual([
            { value: "1920x1080@5hz", label: "1920x1080@5hz" }
        ]);
        expect(View.webcamSetupChoices(schema, config, "record", { choices: {} })).toEqual([
            { value: "1920x1080@5hz", label: "1920x1080@5hz" }
        ]);

        const loaded = catalog();
        const missingSetup = View.webcamSetupChoices(schema, config, "record", loaded);
        expect(missingSetup[0]).toEqual({
            value: "1920x1080@5hz",
            label: "1920x1080@5hz",
            unavailable: true,
            disabled: true
        });

        const missingCamera = catalog();
        missingCamera.choices.webcamSetupsByCamera = {};
        expect(View.webcamSetupChoices(schema, config, "record", missingCamera)[0].unavailable).toBe(true);

        const missingFormat = catalog();
        delete missingFormat.choices.webcamSetupsByCamera["/dev/video1"].mjpeg;
        expect(View.webcamSetupChoices(schema, config, "record", missingFormat)[0].unavailable).toBe(true);
    });
});

describe("webcam source and format transitions", () => {
    function transitionCatalog() {
        const base = catalog();
        base.choices.webcamSetupsByCamera["/dev/video2"] = {
            auto: [{ value: "1280x720@30hz", label: "1280x720@30hz" }],
            yuyv: [{ value: "1280x720@30hz", label: "1280x720@30hz" }],
            mjpeg: []
        };
        return base;
    }

    function edits(entry, value, config, runtimeChoices, cat = transitionCatalog()) {
        return View.webcamTransitionEdits(schema, config, cat, entry, value, runtimeChoices);
    }

    function pairs(plan) {
        return plan.map(e => [e.entry.path, e.value]);
    }

    function stored(overrides = {}) {
        return {
            record: { record_options: {
                webcam_source: "/dev/video1",
                webcam_video_format: "mjpeg",
                webcam_camera_width: 1920,
                webcam_camera_height: 1080,
                webcam_camera_fps: 30,
                ...overrides
            } }
        };
    }

    const sourceEntry = schema.entries.find(e => e.path === "record.record_options.webcam_source");
    const formatEntry = schema.entries.find(e => e.path === "record.record_options.webcam_video_format");
    const sourceChoices = [
        { value: "", label: "None" },
        { value: "/dev/video1", label: "Dual" },
        { value: "/dev/video2", label: "YUYV only" }
    ];

    test("source switch to YUYV-only falls back unsupported mjpeg format and setup atomically", () => {
        const plan = edits(sourceEntry, "/dev/video2", stored(), sourceChoices);
        expect(pairs(plan)).toEqual([
            ["record.record_options.webcam_source", "/dev/video2"],
            ["record.record_options.webcam_video_format", "auto"],
            ["record.record_options.webcam_camera_width", 1280],
            ["record.record_options.webcam_camera_height", 720],
            ["record.record_options.webcam_camera_fps", 30]
        ]);
        expect(plan[0].runtimeChoices).toEqual(sourceChoices);
        expect(plan[1].runtimeChoices.map(o => o.value)).toEqual(["auto", "yuyv"]);
    });

    test("source switch keeps compatible retained format and setup", () => {
        const config = stored({
            webcam_source: "/dev/video2",
            webcam_video_format: "yuyv",
            webcam_camera_width: 1280,
            webcam_camera_height: 720,
            webcam_camera_fps: 30
        });
        const plan = edits(sourceEntry, "/dev/video1", config, sourceChoices);
        expect(pairs(plan)).toEqual([
            ["record.record_options.webcam_source", "/dev/video1"]
        ]);
        expect(plan[0].runtimeChoices).toEqual(sourceChoices);
    });

    test("format change between setup sets falls back to first compatible setup", () => {
        const plan = edits(formatEntry, "yuyv", stored(), [{ value: "auto" }, { value: "yuyv" }]);
        expect(pairs(plan)).toEqual([
            ["record.record_options.webcam_video_format", "yuyv"],
            ["record.record_options.webcam_camera_width", 1280],
            ["record.record_options.webcam_camera_height", 720],
            ["record.record_options.webcam_camera_fps", 30]
        ]);
    });

    test("format change keeps a setup present in the new setup set", () => {
        const config = stored({ webcam_video_format: "mjpeg" });
        let plan = edits(formatEntry, "yuyv", stored({
            webcam_video_format: "mjpeg",
            webcam_camera_width: 1280,
            webcam_camera_height: 720,
            webcam_camera_fps: 30
        }), undefined);
        expect(pairs(plan)).toEqual([
            ["record.record_options.webcam_video_format", "yuyv"]
        ]);

        plan = edits(formatEntry, "auto", stored({
            webcam_video_format: "mjpeg",
            webcam_camera_width: 1280,
            webcam_camera_height: 720,
            webcam_camera_fps: 60
        }), undefined);
        expect(pairs(plan)).toEqual([
            ["record.record_options.webcam_video_format", "auto"]
        ]);
        expect(config.record.record_options.webcam_video_format).toBe("mjpeg");
    });

    test("None and disconnected cameras preserve stored format and setup", () => {
        let plan = edits(sourceEntry, "", stored(), sourceChoices);
        expect(pairs(plan)).toEqual([["record.record_options.webcam_source", ""]]);

        plan = edits(sourceEntry, "/dev/video9", stored(), sourceChoices);
        expect(pairs(plan)).toEqual([["record.record_options.webcam_source", "/dev/video9"]]);

        plan = edits(formatEntry, "yuyv", stored({ webcam_source: "/dev/video9" }), undefined);
        expect(pairs(plan)).toEqual([["record.record_options.webcam_video_format", "yuyv"]]);

        plan = edits(formatEntry, "yuyv", stored({ webcam_source: "" }), undefined);
        expect(pairs(plan)).toEqual([["record.record_options.webcam_video_format", "yuyv"]]);
    });

    test("non-webcam entries do not produce a webcam transition", () => {
        const entry = schema.entries.find(e => e.path === "record.record_options.record_cursor");
        expect(View.webcamTransitionEdits(schema, stored(), transitionCatalog(), entry, true, undefined)).toBeNull();
    });
});

describe("audio catalog groups", () => {
    test("application group can be hidden in simple view", () => {
        const audio = {
            supportsAppAudio: true,
            devices: [],
            outputs: [{ name: "default_output", description: "Default output" }],
            inputs: [],
            applications: ["Firefox"]
        };
        expect(View.audioCatalogGroups(audio).map(g => g.title)).toEqual(["Output devices", "Applications"]);
        expect(View.audioCatalogGroups(audio, false).map(g => g.title)).toEqual(["Output devices"]);
    });
});
