pragma Singleton
pragma ComponentBehavior: Bound

import qs.services
import qs.modules.common

import Quickshell
import Quickshell.Io
import QtQuick

/**
 * Simple Pomodoro time manager.
 */
Singleton {
    id: root

    // Pomodoro config - use explicit properties to ensure reactivity
    property int focusTime: 1500
    property int breakTime: 300
    property int longBreakTime: 900
    property int cyclesBeforeLongBreak: 4

    // Helper to sync all pomodoro values from Config
    function _syncPomodoroConfig() {
        root.focusTime = Config.options?.time?.pomodoro?.focus ?? 1500
        root.breakTime = Config.options?.time?.pomodoro?.breakTime ?? 300
        root.longBreakTime = Config.options?.time?.pomodoro?.longBreak ?? 900
        root.cyclesBeforeLongBreak = Config.options?.time?.pomodoro?.cyclesBeforeLongBreak ?? 4
    }

    // Sync pomodoro config on ANY config change (reliable - survives object recreation after file reload)
    Connections {
        target: Config
        function onConfigChanged() { root._syncPomodoroConfig() }
        function onReadyChanged() {
            if (Config.ready) root._syncPomodoroConfig()
        }
    }

    Component.onCompleted: {
        if (Config.ready) root._syncPomodoroConfig()
        if (Persistent.ready) root.restore()
    }

    property bool pomodoroRunning: Persistent.states?.timer?.pomodoro?.running ?? false
    property bool pomodoroPaused: Persistent.states?.timer?.pomodoro?.paused ?? false
    property bool pomodoroBreak: Persistent.states?.timer?.pomodoro?.isBreak ?? false
    property bool pomodoroLongBreak: pomodoroBreak && (pomodoroCycle + 1 == cyclesBeforeLongBreak)
    property int pomodoroLapDuration: pomodoroLongBreak ? longBreakTime : pomodoroBreak ? breakTime : focusTime
    property int pomodoroSecondsLeft: pomodoroLapDuration
    property int pomodoroCycle: Persistent.states?.timer?.pomodoro?.cycle ?? 0

    // When focusTime changes and timer is not running, reset pomodoroSecondsLeft
    onFocusTimeChanged: {
        if (!pomodoroRunning && !pomodoroBreak) {
            pomodoroSecondsLeft = focusTime
        }
    }
    onBreakTimeChanged: {
        if (!pomodoroRunning && pomodoroBreak && !pomodoroLongBreak) {
            pomodoroSecondsLeft = breakTime
        }
    }
    onLongBreakTimeChanged: {
        if (!pomodoroRunning && pomodoroLongBreak) {
            pomodoroSecondsLeft = longBreakTime
        }
    }

    property bool stopwatchRunning: Persistent.states?.timer?.stopwatch?.running ?? false
    property bool stopwatchPaused: Persistent.states?.timer?.stopwatch?.paused ?? false
    property int stopwatchTime: 0
    property int stopwatchStart: Persistent.states?.timer?.stopwatch?.start ?? 0
    property var stopwatchLaps: Persistent.states?.timer?.stopwatch?.laps ?? []

    // Countdown Timer
    property bool countdownRunning: Persistent.states?.timer?.countdown?.running ?? false
    property bool countdownPaused: Persistent.states?.timer?.countdown?.paused ?? false
    property int countdownDuration: Persistent.states?.timer?.countdown?.duration ?? 300
    property int countdownSecondsLeft: countdownDuration

    // What the saved state cannot say by itself: a timer at rest starts full, and a paused one keeps what it had
    // left across restarts (it counted up to the moment it paused).
    function restore(): void {
        if (!root.stopwatchRunning) root.stopwatchTime = 0
        if (!root.countdownRunning) root.countdownSecondsLeft = root.countdownDuration
        const timer = Persistent.states.timer
        if (root.pomodoroRunning && root.pomodoroPaused && timer.pomodoro.pausedAt >= timer.pomodoro.start)
            root.pomodoroSecondsLeft = Math.max(0, root.pomodoroLapDuration - (timer.pomodoro.pausedAt - timer.pomodoro.start))
        if (root.countdownRunning && root.countdownPaused && timer.countdown.pausedAt >= timer.countdown.start)
            root.countdownSecondsLeft = Math.max(0, root.countdownDuration - (timer.countdown.pausedAt - timer.countdown.start))
        if (root.stopwatchRunning && root.stopwatchPaused && timer.stopwatch.pausedAt !== 0)
            root.stopwatchTime = timer.stopwatch.pausedAt - timer.stopwatch.start
    }
    Connections {
        target: Persistent
        function onReadyChanged() { if (Persistent.ready) root.restore() }
    }

    function getCurrentTimeInSeconds() {  // Pomodoro uses Seconds
        return Math.floor(Date.now() / 1000);
    }

    function getCurrentTimeIn10ms() {  // Stopwatch uses 10ms
        return Math.floor(Date.now() / 10);
    }

    // Pomodoro
    function refreshPomodoro() {
        // Work <-> break ?
        if (getCurrentTimeInSeconds() >= Persistent.states.timer.pomodoro.start + pomodoroLapDuration) {
            // Reset counts
            Persistent.states.timer.pomodoro.isBreak = !Persistent.states.timer.pomodoro.isBreak;
            Persistent.states.timer.pomodoro.start = getCurrentTimeInSeconds();

            // Send notification
            let notificationMessage;
            if (Persistent.states.timer.pomodoro.isBreak && (pomodoroCycle + 1 == cyclesBeforeLongBreak)) {
                notificationMessage = Translation.tr(`🌿 Long break: %1 minutes`).arg(Math.floor(longBreakTime / 60));
            } else if (Persistent.states.timer.pomodoro.isBreak) {
                notificationMessage = Translation.tr(`☕ Break: %1 minutes`).arg(Math.floor(breakTime / 60));
            } else {
                notificationMessage = Translation.tr(`🔴 Focus: %1 minutes`).arg(Math.floor(focusTime / 60));
            }

            Quickshell.execDetached(["notify-send", "Pomodoro", notificationMessage, "-a", "Shell"]);
            if (Config.options?.sounds?.pomodoro ?? false) {
                Audio.playEvent("pomodoroDone")
            }

            if (!pomodoroBreak) {
                Persistent.states.timer.pomodoro.cycle = (Persistent.states.timer.pomodoro.cycle + 1) % root.cyclesBeforeLongBreak;
            }
        }

        pomodoroSecondsLeft = pomodoroLapDuration - (getCurrentTimeInSeconds() - Persistent.states.timer.pomodoro.start);
    }

    function refreshSecondTimers(): void {
        if (!Persistent.ready) return;
        if (root.pomodoroRunning && !root.pomodoroPaused) root.refreshPomodoro();
        if (root.countdownRunning && !root.countdownPaused) root.refreshCountdown();
    }

    SystemClock {
        precision: SystemClock.Seconds
        enabled: Persistent.ready && ((root.pomodoroRunning && !root.pomodoroPaused)
            || (root.countdownRunning && !root.countdownPaused))
        // Let start/resume finish writing its timestamp before the first refresh.
        onDateChanged: Qt.callLater(root.refreshSecondTimers)
    }

    function togglePomodoro() {
        if (pomodoroRunning) {
            if (!pomodoroPaused) Persistent.states.timer.pomodoro.pausedAt = getCurrentTimeInSeconds();
            Persistent.states.timer.pomodoro.paused = !pomodoroPaused;
            if (!pomodoroPaused) {
                // Resuming - adjust start time
                Persistent.states.timer.pomodoro.start = getCurrentTimeInSeconds() + pomodoroSecondsLeft - pomodoroLapDuration;
            }
        } else {
            Persistent.states.timer.pomodoro.running = true;
            Persistent.states.timer.pomodoro.paused = false;
            Persistent.states.timer.pomodoro.start = getCurrentTimeInSeconds() + pomodoroSecondsLeft - pomodoroLapDuration;
        }
    }

    function stopPomodoro() {
        resetPomodoro();
    }

    // Pauses or resumes one timer (pomodoro, countdown or stopwatch).
    function toggleTimer(kind: string): void {
        if (kind === "pomodoro") root.togglePomodoro();
        else if (kind === "countdown") root.toggleCountdown();
        else if (kind === "stopwatch") root.toggleStopwatch();
    }

    // The last timer a quick stop took away, kept so the stop can be taken back.
    property var lastStopped: null

    // Stops one timer (pomodoro, countdown or stopwatch) the way a quick gesture does: undoStop() brings it back.
    function stopTimer(kind: string): void {
        const state = Persistent.states?.timer?.[kind];
        if (!state?.running) return;
        root.lastStopped = {
            kind: kind, paused: state.paused, start: state.start, isBreak: state.isBreak ?? false, cycle: state.cycle ?? 0,
            laps: (state.laps ?? []).slice(0),
            left: kind === "pomodoro" ? root.pomodoroSecondsLeft : kind === "countdown" ? root.countdownSecondsLeft : root.stopwatchTime
        };
        if (kind === "pomodoro") root.stopPomodoro();
        else if (kind === "countdown") root.stopCountdown();
        else if (kind === "stopwatch") root.stopStopwatch();
    }

    // A running timer keeps its start, so it comes back as if it had never stopped; a paused one keeps what it had left.
    function undoStop(): bool {
        const saved = root.lastStopped;
        root.lastStopped = null;
        const state = saved ? Persistent.states?.timer?.[saved.kind] : null;
        if (!state || state.running) return false;
        if (saved.kind === "pomodoro") {
            state.isBreak = saved.isBreak;
            state.cycle = saved.cycle;
            root.pomodoroSecondsLeft = saved.left;
        } else if (saved.kind === "countdown") {
            root.countdownSecondsLeft = saved.left;
        } else {
            state.laps = saved.laps;
            root.stopwatchTime = saved.left;
        }
        state.start = saved.start;
        state.paused = saved.paused;
        state.running = true;
        root.refreshSecondTimers();
        return true;
    }

    function resetPomodoro() {
        Persistent.states.timer.pomodoro.running = false;
        Persistent.states.timer.pomodoro.paused = false;
        Persistent.states.timer.pomodoro.isBreak = false;
        Persistent.states.timer.pomodoro.start = getCurrentTimeInSeconds();
        Persistent.states.timer.pomodoro.cycle = 0;
        refreshPomodoro();
    }

    function adjustPomodoroLap(deltaSeconds: int): void {
        if (root.pomodoroRunning || deltaSeconds === 0)
            return;
        const key = root.pomodoroLongBreak ? "longBreak" : root.pomodoroBreak ? "breakTime" : "focus";
        const most = root.pomodoroLongBreak ? 3600 : root.pomodoroBreak ? 1800 : 7200;
        const next = Math.max(60, Math.min(most, root.pomodoroLapDuration + deltaSeconds));
        if (next !== root.pomodoroLapDuration)
            Config.setNestedValue("time.pomodoro." + key, next);
    }

    // Stopwatch
    function refreshStopwatch() {  // Stopwatch stores time in 10ms
        stopwatchTime = getCurrentTimeIn10ms() - stopwatchStart;
    }

    Timer {
        id: stopwatchTimer
        interval: 33
        running: root.stopwatchRunning && !root.stopwatchPaused
        repeat: true
        onTriggered: refreshStopwatch()
    }

    function toggleStopwatch() {
        if (root.stopwatchRunning) {
            if (!stopwatchPaused) Persistent.states.timer.stopwatch.pausedAt = getCurrentTimeIn10ms();
            Persistent.states.timer.stopwatch.paused = !stopwatchPaused;
            if (!stopwatchPaused) {
                // Resuming - adjust start time
                Persistent.states.timer.stopwatch.start = getCurrentTimeIn10ms() - stopwatchTime;
            }
        } else {
            if (stopwatchTime === 0) Persistent.states.timer.stopwatch.laps = [];
            Persistent.states.timer.stopwatch.running = true;
            Persistent.states.timer.stopwatch.paused = false;
            Persistent.states.timer.stopwatch.start = getCurrentTimeIn10ms() - stopwatchTime;
        }
    }

    function stopStopwatch() {
        stopwatchReset();
    }

    function stopwatchPause() {
        if (!stopwatchPaused) Persistent.states.timer.stopwatch.pausedAt = getCurrentTimeIn10ms();
        Persistent.states.timer.stopwatch.paused = true;
    }

    function stopwatchResume() {
        if (stopwatchTime === 0) Persistent.states.timer.stopwatch.laps = [];
        Persistent.states.timer.stopwatch.paused = false;
        Persistent.states.timer.stopwatch.start = getCurrentTimeIn10ms() - stopwatchTime;
        if (!stopwatchRunning) Persistent.states.timer.stopwatch.running = true;
    }

    function stopwatchReset() {
        stopwatchTime = 0;
        Persistent.states.timer.stopwatch.laps = [];
        Persistent.states.timer.stopwatch.running = false;
        Persistent.states.timer.stopwatch.paused = false;
    }

    function stopwatchRecordLap() {
        const laps = (Persistent.states?.timer?.stopwatch?.laps ?? []).slice(0)
        laps.push(stopwatchTime)
        Persistent.states.timer.stopwatch.laps = laps
    }

    // Countdown Timer
    function refreshCountdown() {
        const elapsed = getCurrentTimeInSeconds() - Persistent.states.timer.countdown.start;
        countdownSecondsLeft = Math.max(0, countdownDuration - elapsed);
        
        if (countdownSecondsLeft <= 0 && countdownRunning) {
            Persistent.states.timer.countdown.running = false;
            Persistent.states.timer.countdown.paused = false;
            Quickshell.execDetached(["notify-send", "Timer", Translation.tr("Time's up!"), "-a", "Shell", "-i", "alarm-symbolic"]);
            if (Config.options?.sounds?.timer ?? false) {
                Audio.playEvent("timerDone");
            }
        }
    }

    function toggleCountdown(): void {
        if (countdownRunning) {
            if (!countdownPaused) Persistent.states.timer.countdown.pausedAt = getCurrentTimeInSeconds();
            Persistent.states.timer.countdown.paused = !countdownPaused;
            if (!countdownPaused) {
                // Resuming - adjust start time
                Persistent.states.timer.countdown.start = getCurrentTimeInSeconds() - (countdownDuration - countdownSecondsLeft);
            }
        } else {
            Persistent.states.timer.countdown.running = true;
            Persistent.states.timer.countdown.paused = false;
            Persistent.states.timer.countdown.start = getCurrentTimeInSeconds() - (countdownDuration - countdownSecondsLeft);
        }
    }

    function stopCountdown(): void {
        resetCountdown();
    }

    function resetCountdown(): void {
        Persistent.states.timer.countdown.running = false;
        Persistent.states.timer.countdown.paused = false;
        countdownSecondsLeft = countdownDuration;
        Persistent.states.timer.countdown.start = getCurrentTimeInSeconds();
    }

    function setCountdownDuration(seconds: int): void {
        Persistent.states.timer.countdown.duration = seconds;
        countdownDuration = seconds;
        if (!countdownRunning) {
            countdownSecondsLeft = seconds;
        }
    }

    function adjustCountdownDuration(deltaSeconds: int): void {
        if (!Persistent.ready || deltaSeconds === 0)
            return;

        const previousDuration = root.countdownDuration;
        const nextDuration = Math.max(60, Math.min(24 * 60 * 60,
            previousDuration + deltaSeconds));
        const appliedDelta = nextDuration - previousDuration;
        if (appliedDelta === 0)
            return;

        Persistent.states.timer.countdown.duration = nextDuration;
        root.countdownDuration = nextDuration;

        if (!root.countdownRunning) {
            // Editing an idle/expired countdown establishes a fresh duration.
            root.countdownSecondsLeft = nextDuration;
            Persistent.states.timer.countdown.start = root.getCurrentTimeInSeconds();
            return;
        }

        root.countdownSecondsLeft = Math.max(0, Math.min(nextDuration,
            root.countdownSecondsLeft + appliedDelta));
        if (!root.countdownPaused) {
            // Preserve elapsed time while extending/shortening a live timer.
            Persistent.states.timer.countdown.start = root.getCurrentTimeInSeconds()
                - (nextDuration - root.countdownSecondsLeft);
        }
    }

    /// The pomodoro, countdown and stopwatch every family shows (iRiS draws them as Live Activities in the Island).
    IpcHandler {
        id: timerIpc
        target: "timer"
        /// Print each timer's state and what is left, as JSON
        function status(): string {
            return JSON.stringify({ pomodoro: root.pomodoroRunning ? (root.pomodoroPaused ? "paused" : "running") : "off",
                pomodoroLeft: root.pomodoroSecondsLeft, countdown: root.countdownRunning ? (root.countdownPaused ? "paused" : "running") : "off",
                countdownLeft: root.countdownSecondsLeft, stopwatch: root.stopwatchRunning ? (root.stopwatchPaused ? "paused" : "running") : "off" })
        }
        // A number of seconds sets the duration first; then it starts, or pauses/resumes one that runs.
        /// Set the countdown to that many seconds and start it; on a running one, pause or resume
        function countdown(seconds: string): string {
            const value = parseInt(seconds)
            if (!isNaN(value) && value > 0 && !root.countdownRunning) root.setCountdownDuration(value)
            root.toggleCountdown()
            return timerIpc.status()
        }
        /// Start the pomodoro, or pause/resume it
        function pomodoro(): string { root.togglePomodoro(); return timerIpc.status() }
        /// Start the stopwatch, or pause/resume it
        function stopwatch(): string { root.toggleStopwatch(); return timerIpc.status() }
        /// Stop every running timer
        function stop(): string {
            if (root.pomodoroRunning) root.stopPomodoro()
            if (root.countdownRunning) root.stopCountdown()
            if (root.stopwatchRunning) root.stopStopwatch()
            return timerIpc.status()
        }
    }
}
