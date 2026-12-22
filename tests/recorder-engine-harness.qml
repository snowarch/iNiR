import QtQuick
import Quickshell
import qs.modules.shared.overlay.recorder

ShellRoot {
    id: root

    property string scenario: Quickshell.env("RE_SCENARIO") || ""
    property var outcomes: []
    property var pending: null
    property var checks: []
    property var extra: ({})
    property var config: root.makeConfig(120)
    property string home: Quickshell.env("RE_HOME") || ""
    property string timestamp: "2026-01-02_03-04-05"

    Timer {
        id: timeout
        interval: 15000
        running: true
        repeat: false
        onTriggered: root.finish({ timeout: true })
    }

    function makeConfig(replayTime) {
        return {
            main: { exclude_metadata: false },
            record: {
                save_directory: root.home + "/Videos",
                container: "mp4",
                record_options: {
                    record_area_option: "focused_monitor",
                    video_quality: "custom",
                    video_bitrate: 4000,
                    codec: "h264",
                    audio_codec: "opus",
                    fps: 30,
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
                save_directory: root.home + "/Replays",
                container: "matroska",
                time: replayTime,
                replay_storage: "ram",
                restart_replay_on_save: false,
                record_options: {
                    record_area_option: "focused_monitor",
                    video_quality: "custom",
                    video_bitrate: 4000,
                    codec: "hevc",
                    audio_codec: "opus",
                    fps: 30,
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
                record_options: {
                    record_area_option: "focused_monitor",
                    video_quality: "custom",
                    video_bitrate: 4000,
                    codec: "h264",
                    audio_codec: "opus",
                    fps: 30,
                    framerate_mode: "auto",
                    color_range: "limited",
                    pixel_format: "yuv420",
                    record_cursor: true
                }
            },
            screenshot: {
                record_area_option: "focused_monitor",
                save_directory: root.home + "/Pictures",
                image_format: "png",
                image_quality: "high",
                record_cursor: true,
                change_image_resolution: false
            }
        }
    }

    function finish(obj) {
        timeout.stop();
        obj = obj || {};
        obj.scenario = root.scenario;
        obj.outcomes = root.outcomes;
        obj.checks = root.checks;
        obj.extra = root.extra;
        obj.finalState = RecorderEngine.state;
        obj.finalBusy = RecorderEngine.busy;
        obj.lastError = RecorderEngine.lastError;
        obj.lastOutputPath = RecorderEngine.lastOutputPath;
        console.log("RERESULT " + JSON.stringify(obj));
        Qt.exit(0);
    }

    function check(name, ok, detail) {
        root.checks.push({ name: name, ok: !!ok, detail: detail === undefined ? "" : detail });
        if (!ok) root.finish({ failed: name, detail: detail });
    }

    function ctx(overrides) {
        return {
            monitor: "eDP-1",
            screenshotMonitor: "eDP-1",
            timestamp: root.timestamp,
            selection: overrides && overrides.selection !== undefined ? overrides.selection : null
        };
    }

    function expect(action, outcome, cb) {
        root.pending = { action: action, outcome: outcome, cb: cb };
    }

    Connections {
        target: RecorderEngine
        function onActionOutcome(action, outcome, state) {
            var rec = {
                action: action,
                outcome: outcome,
                state: state,
                lastError: RecorderEngine.lastError,
                lastOutputPath: RecorderEngine.lastOutputPath,
                busy: RecorderEngine.busy
            };
            root.outcomes.push(rec);
            if (!root.pending) {
                root.finish({ failed: "unexpected outcome", got: rec });
                return;
            }
            var p = root.pending;
            if (p.action !== action || p.outcome !== outcome) {
                root.finish({ failed: "expected " + p.action + "/" + p.outcome, got: rec });
                return;
            }
            var cb = p.cb;
            root.pending = null;
            cb(rec);
        }
    }

    Timer {
        id: startTimer
        interval: 60
        repeat: false
        onTriggered: root.run()
    }

    Component.onCompleted: startTimer.start()

    function run() {
        if (root.scenario === "record_toggle") {
            root.expect("record", "started", function(rec) {
                root.check("record active", rec.state.record === true, rec.state);
                root.check("not idle", rec.state.idle === false, rec.state);
                root.check("busy false after start", rec.busy === false, rec.busy);
                root.expect("replay", "skipped", function(skip) {
                    root.check("other capture rejected", RecorderEngine.state.record === true, skip);
                    root.expect("record", "stopped", function(done) {
                        root.check("record idle after stop", done.state.idle === true, done.state);
                        root.check("stop returned output", String(done.lastOutputPath).indexOf("Video_" + root.timestamp) >= 0, done.lastOutputPath);
                        root.check("busy false after stop", done.busy === false, done.busy);
                        root.finish({});
                    });
                    RecorderEngine.dispatch("record", root.config, root.ctx());
                });
                root.check("replay dispatch rejected synchronously", RecorderEngine.dispatch("replay", root.config, root.ctx()) === false);
            });
            root.check("record dispatch accepted", RecorderEngine.dispatch("record", root.config, root.ctx()) === true);
            root.check("busy true before ready", RecorderEngine.busy === true);
            return;
        }

        if (root.scenario === "stream_toggle") {
            root.expect("stream", "started", function(rec) {
                root.check("stream active", rec.state.stream === true, rec.state);
                root.expect("record", "skipped", function() {
                    root.expect("stream", "stopped", function(done) {
                        root.check("stream idle after stop", done.state.idle === true, done.state);
                        root.finish({});
                    });
                    RecorderEngine.dispatch("stream", root.config, root.ctx());
                });
                root.check("record rejected while stream active", RecorderEngine.dispatch("record", root.config, root.ctx()) === false);
            });
            root.check("stream dispatch accepted", RecorderEngine.dispatch("stream", root.config, root.ctx()) === true);
            return;
        }

        if (root.scenario === "replay_record") {
            root.expect("replay", "started", function() {
                root.expect("record", "started", function(rec) {
                    root.check("record in replay active", rec.state.record === true && rec.state.replay === true, rec.state);
                    root.expect("pause", "skipped", function(paused) {
                        root.check("pause unsupported during replay", paused.busy === false, paused);
                        root.expect("record", "stopped", function(stopped) {
                            root.check("replay retained after record stop", stopped.state.replay === true && stopped.state.record === false, stopped.state);
                            root.check("record stop output", String(stopped.lastOutputPath).indexOf("Video_") >= 0, stopped.lastOutputPath);
                            root.expect("replay", "stopped", function(done) {
                                root.check("replay idle after final stop", done.state.idle === true, done.state);
                                root.finish({});
                            });
                            RecorderEngine.dispatch("replay", root.config, root.ctx());
                        });
                        root.check("record stop accepted", RecorderEngine.dispatch("record", root.config, root.ctx()) === true);
                    });
                    root.check("pause skipped sync", RecorderEngine.dispatch("pause", root.config, root.ctx()) === false);
                });
                root.check("record in replay accepted", RecorderEngine.dispatch("record", root.config, root.ctx()) === true);
            });
            root.check("replay accepted", RecorderEngine.dispatch("replay", root.config, root.ctx()) === true);
            return;
        }

        if (root.scenario === "record_stop_reject_once") {
            root.expect("record", "started", function() {
                root.expect("record", "failed", function(failed) {
                    root.check("stop failure keeps record active", failed.state.record === true, failed.state);
                    root.check("stop failure busy false", failed.busy === false, failed.busy);
                    root.check("stop failure has error", String(failed.lastError).indexOf("stop refused") >= 0, failed.lastError);
                    root.expect("record", "stopped", function(done) {
                        root.check("second stop succeeds", done.state.idle === true, done.state);
                        root.finish({});
                    });
                    RecorderEngine.dispatch("record", root.config, root.ctx());
                });
                RecorderEngine.dispatch("record", root.config, root.ctx());
            });
            RecorderEngine.dispatch("record", root.config, root.ctx());
            return;
        }

        if (root.scenario === "replay_time_30") {
            root.config = root.makeConfig(30);
            root.expect("replay", "started", function(rec) {
                root.check("replay active", rec.state.replay === true, rec.state);
                root.expect("replaySave1Min", "skipped", function(one) {
                    root.check("1min guard error", String(one.lastError).indexOf("1 minute") >= 0, one.lastError);
                    root.expect("replaySave10Min", "skipped", function(ten) {
                        root.check("10min guard error", String(ten.lastError).indexOf("10 minutes") >= 0, ten.lastError);
                        root.expect("replaySave", "saved", function(saved) {
                            root.check("full save path", String(saved.lastOutputPath).indexOf("Replay") >= 0, saved.lastOutputPath);
                            root.check("replay remains active after save", saved.state.replay === true, saved.state);
                            root.expect("replay", "stopped", function(done) {
                                root.check("replay idle after stop", done.state.idle === true, done.state);
                                root.finish({});
                            });
                            RecorderEngine.dispatch("replay", root.config, root.ctx());
                        });
                        root.check("full save accepted", RecorderEngine.dispatch("replaySave", root.config, root.ctx()) === true);
                    });
                    root.check("10min guard rejected sync", RecorderEngine.dispatch("replaySave10Min", root.config, root.ctx()) === false);
                });
                root.check("1min guard rejected sync", RecorderEngine.dispatch("replaySave1Min", root.config, root.ctx()) === false);
            });
            root.check("replay dispatch accepted", RecorderEngine.dispatch("replay", root.config, root.ctx()) === true);
            return;
        }

        if (root.scenario === "replay_time_600") {
            root.config = root.makeConfig(600);
            root.expect("replay", "started", function() {
                root.expect("replaySave10Min", "saved", function(ten) {
                    root.check("10min saved", ten.outcome === "saved", ten);
                    root.expect("replaySave1Min", "saved", function(one) {
                        root.check("1min saved", one.outcome === "saved", one);
                        root.expect("replaySave", "saved", function(full) {
                            root.check("full saved", full.outcome === "saved", full);
                            root.expect("replay", "stopped", function(done) {
                                root.check("replay idle", done.state.idle === true, done.state);
                                root.finish({});
                            });
                            RecorderEngine.dispatch("replay", root.config, root.ctx());
                        });
                        root.check("full accepted", RecorderEngine.dispatch("replaySave", root.config, root.ctx()) === true);
                    });
                    root.check("1min accepted", RecorderEngine.dispatch("replaySave1Min", root.config, root.ctx()) === true);
                });
                root.check("10min accepted", RecorderEngine.dispatch("replaySave10Min", root.config, root.ctx()) === true);
            });
            RecorderEngine.dispatch("replay", root.config, root.ctx());
            return;
        }

        if (root.scenario === "screenshot") {
            root.config.screenshot.record_area_option = "region";
            root.expect("screenshotRegion", "saved", function(saved) {
                root.check("screenshot path", String(saved.lastOutputPath).indexOf("Screenshot_" + root.timestamp + ".png") >= 0, saved.lastOutputPath);
                root.check("screenshot idle", saved.state.idle === true, saved.state);
                root.check("screenshot busy false", saved.busy === false, saved.busy);
                root.finish({});
            });
            var context = root.ctx({ selection: { x: 10, y: 20, width: 640, height: 360 } });
            root.check("screenshot accepted", RecorderEngine.dispatch("screenshotRegion", root.config, context) === true);
            return;
        }

        if (root.scenario === "uncertain_save") {
            root.expect("replay", "started", function() {
                root.expect("replaySave", "uncertain", function(u) {
                    root.check("uncertain busy false", u.busy === false, u.busy);
                    root.check("uncertain error", String(u.lastError).length > 0, u.lastError);
                    settleTimer.start();
                });
                root.check("save accepted before drop", RecorderEngine.dispatch("replaySave", root.config, root.ctx()) === true);
            });
            RecorderEngine.dispatch("replay", root.config, root.ctx());
            return;
        }

        if (root.scenario === "disk_config") {
            root.extra.pickerRecord = RecorderEngine.pickerFor("record", null);
            root.extra.pickerScreenshot = RecorderEngine.pickerFor("screenshot", null);
            root.check("disk picker record region", root.extra.pickerRecord === "region", root.extra.pickerRecord);
            root.check("disk picker screenshot window", root.extra.pickerScreenshot === "window", root.extra.pickerScreenshot);
            root.expect("recordRegion", "started", function(rec) {
                root.check("disk config record active", rec.state.record === true, rec.state);
                root.extra.pickerWhileActive = RecorderEngine.pickerFor("record", null);
                root.extra.toggleWhileActive = RecorderEngine.willToggleOff("record");
                root.check("picker empty while active", root.extra.pickerWhileActive === "", root.extra.pickerWhileActive);
                root.check("willToggleOff true while active", root.extra.toggleWhileActive === true);
                root.expect("recordRegion", "stopped", function(done) {
                    root.check("disk record stopped", done.state.idle === true, done.state);
                    root.finish({});
                });
                RecorderEngine.dispatch("recordRegion", null, root.ctx());
            });
            var accepted = RecorderEngine.dispatch("recordRegion", null, root.ctx({ selection: { x: 0, y: 0, width: 320, height: 180 } }));
            root.check("disk recordRegion accepted", accepted === true);
            return;
        }

        if (root.scenario === "startup_fail") {
            root.expect("record", "failed", function(failed) {
                root.check("startup fail idle", failed.state.idle === true, failed.state);
                root.check("startup fail busy false", failed.busy === false, failed.busy);
                root.check("startup fail error", String(failed.lastError).length > 0, failed.lastError);
                root.finish({});
            });
            RecorderEngine.dispatch("record", root.config, root.ctx());
            return;
        }

        root.finish({ failed: "unknown scenario " + root.scenario });
    }

    Timer {
        id: settleTimer
        interval: 300
        repeat: false
        onTriggered: root.finish({})
    }
}
