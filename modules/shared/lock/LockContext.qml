import qs
import qs.modules.common
import qs.services
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Pam

Scope {
    id: root

    enum ActionEnum { Unlock, Poweroff, Reboot }

    signal shouldReFocus()
    signal unlocked(targetAction: var)
    signal failed()

    // These properties are in the context and not individual lock surfaces
    // so all surfaces can share the same state.
    property string currentText: ""
    property bool unlockInProgress: false
    property bool authenticationAccepted: false
    property bool showFailure: false
    property bool fingerprintsConfigured: false
    property var targetAction: LockContext.ActionEnum.Unlock
    property bool alsoInhibitIdle: false

    function resetTargetAction() {
        root.targetAction = LockContext.ActionEnum.Unlock;
    }

    function clearText() {
        root.currentText = "";
    }

    function resetClearTimer() {
        if (!root.unlockInProgress && !root.authenticationAccepted && root.currentText.length > 0)
            passwordClearTimer.restart();
    }

    function reset() {
        pamTimeoutTimer.stop();
        passwordClearTimer.stop();
        if (pam.active)
            pam.abort();
        stopFingerPam();
        root.unlockInProgress = false;
        root.authenticationAccepted = false;
        root.alsoInhibitIdle = false;
        root.resetTargetAction();
        root.clearText();
        root.showFailure = false;
        GlobalStates.screenUnlockFailed = false;
        if (GlobalStates.screenLocked)
            fingerprintRetryTimer.restart();
    }

    Timer {
        id: passwordClearTimer
        interval: 10000
        onTriggered: {
            root.reset();
        }
    }

    onCurrentTextChanged: {
        if (currentText.length > 0) {
            showFailure = false;
            GlobalStates.screenUnlockFailed = false;
        }
        GlobalStates.screenLockContainsCharacters = currentText.length > 0;
        if (currentText.length > 0)
            root.resetClearTimer();
        else
            passwordClearTimer.stop();
    }

    function tryUnlock(alsoInhibitIdle = false) {
        if (!GlobalStates.screenLocked || root.authenticationAccepted || root.unlockInProgress || pam.active || !root.currentText.length)
            return;
        // Password and fingerprint conversations must not compete for the lock.
        stopFingerPam();
        passwordClearTimer.stop();
        root.alsoInhibitIdle = alsoInhibitIdle;
        root.unlockInProgress = true;
        pamTimeoutTimer.restart();
        if (!pam.start() && root.unlockInProgress) {
            console.warn("[LockContext] PAM could not start");
            root.failUnlock();
        }
    }

    function failUnlock() {
        pamTimeoutTimer.stop();
        if (pam.active)
            pam.abort();
        root.unlockInProgress = false;
        root.alsoInhibitIdle = false;
        root.clearText();
        root.showFailure = true;
        GlobalStates.screenUnlockFailed = true;
        root.shouldReFocus();
        if (GlobalStates.screenLocked)
            fingerprintRetryTimer.restart();
    }

    // Cancel the actual conversation, not just the progress indicator. A
    // suspended or stalled PAM helper cannot be reused by the next attempt.
    Timer {
        id: pamTimeoutTimer
        interval: 10000
        onTriggered: {
            if (root.unlockInProgress) {
                console.warn("[LockContext] PAM timeout - aborting conversation");
                root.failUnlock();
            }
        }
    }

    function tryFingerUnlock() {
        if (!GlobalStates.screenLocked || root.authenticationAccepted || root.unlockInProgress || pam.active || !root.fingerprintsConfigured || fingerPam.active)
            return;
        fingerprintRetryTimer.stop();
        if (!fingerPam.start())
            fingerprintRetryTimer.restart();
    }

    function stopFingerPam() {
        fingerprintRetryTimer.stop();
        if (fingerPam.active)
            fingerPam.abort();
    }

    Timer {
        id: fingerprintRetryTimer
        interval: 750
        repeat: false
        onTriggered: root.tryFingerUnlock()
    }

    Process {
        running: true
        command: [Directories.inir, "__has-command", "fprintd-list"]
        onExited: code => { if (code === 0) fingerprintCheckProc.running = true }
    }

    Process {
        id: fingerprintCheckProc
        running: false
        command: ["fprintd-list", SystemInfo.username]
        stdout: StdioCollector {
            id: fingerprintOutputCollector
            onStreamFinished: {
                // fprintd's enrolled-print rows are stable machine-readable finger
                // identifiers; do not depend on the localized heading text.
                root.fingerprintsConfigured = /(^|\n)\s*-\s+#\d+:/.test(fingerprintOutputCollector.text);
                if (root.fingerprintsConfigured && GlobalStates.screenLocked)
                    Qt.callLater(root.tryFingerUnlock);
            }
        }
        onExited: (exitCode, exitStatus) => {
            if (exitCode !== 0) {
                // fprintd not installed or no fingerprints configured
                root.fingerprintsConfigured = false;
            }
        }
    }
    
    PamContext {
        id: pam

        // pam_unix will ask for a response for the password prompt
        onPamMessage: {
            if (this.responseRequired) {
                this.respond(root.currentText);
            }
        }

        // pam_unix won't send any important messages so all we need is the completion status.
        onCompleted: result => {
            if (!root.unlockInProgress || !GlobalStates.screenLocked)
                return;
            pamTimeoutTimer.stop();
            if (result == PamResult.Success) {
                stopFingerPam();
                root.authenticationAccepted = root.targetAction === LockContext.ActionEnum.Unlock;
                root.unlockInProgress = false;
                root.unlocked(root.targetAction);
            } else {
                console.warn("[LockContext] PAM authentication completed with result", result);
                root.failUnlock();
                Audio.playEvent("error");
            }
        }
    }

    PamContext {
        id: fingerPam

        configDirectory: "pam"
        config: "fprintd.conf"

        onCompleted: result => {
            if (!GlobalStates.screenLocked || root.authenticationAccepted || root.unlockInProgress)
                return;
            if (result == PamResult.Success) {
                fingerprintRetryTimer.stop();
                passwordClearTimer.stop();
                root.authenticationAccepted = root.targetAction === LockContext.ActionEnum.Unlock;
                root.unlocked(root.targetAction);
            } else if (GlobalStates.screenLocked && root.fingerprintsConfigured) {
                // Failed scans, PAM errors and max-tries completions are all
                // recoverable while the lock remains active. Retry through a
                // timer so a broken device/PAM stack cannot create a tight loop.
                fingerprintRetryTimer.restart();
            }
        }
    }
}
