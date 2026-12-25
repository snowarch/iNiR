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
    property int fingerprintProbeAttempts: 0
    property int fingerprintFailures: 0
    property bool fingerprintUnavailable: false
    // The reader refused the finger too many times: the password is what is left for this lock.
    property bool fingerprintRefused: false
    property double fingerprintStarted: 0

    function startFingerprintSession() {
        fingerprintProbeTimer.stop();
        fingerprintRetryTimer.stop();
        fingerprintProbeAttempts = 0;
        fingerprintFailures = 0;
        fingerprintUnavailable = false;
        fingerprintRefused = false;
        fingerprintsConfigured = false;
        fingerprintCheckProc.running = true;
    }

    // Back from sleep, a reader that failed on the way is asked again.
    function resumeFingerprint() {
        if (GlobalStates.screenLocked && !root.fingerprintRefused && !root.fingerprintsConfigured)
            startFingerprintSession();
    }

    function disableFingerprint(reason) {
        fingerprintUnavailable = true;
        fingerprintsConfigured = false;
        stopFingerPam();
        console.warn("[LockContext] Fingerprint unavailable:", reason);
    }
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
        if (!GlobalStates.screenLocked) {
            fingerprintProbeTimer.stop();
            fingerprintCheckProc.running = false;
        }
        root.unlockInProgress = false;
        root.authenticationAccepted = false;
        root.alsoInhibitIdle = false;
        root.resetTargetAction();
        root.clearText();
        root.showFailure = false;
        GlobalStates.screenUnlockFailed = false;
        if (GlobalStates.screenLocked && root.fingerprintsConfigured)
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
        if (GlobalStates.screenLocked && root.fingerprintsConfigured)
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
        root.fingerprintStarted = Date.now();
        if (!fingerPam.start())
            root.disableFingerprint("PAM service inir-fprintd could not start; check /etc/pam.d/inir-fprintd");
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

    Timer {
        id: fingerprintProbeTimer
        interval: 1500
        onTriggered: {
            if (GlobalStates.screenLocked && !root.fingerprintUnavailable)
                fingerprintCheckProc.running = true;
        }
    }

    Process {
        id: fingerprintCheckProc
        running: false
        command: ["fprintd-list", SystemInfo.username]
        stdout: StdioCollector { id: fingerprintOutputCollector }
        onExited: (exitCode, exitStatus) => {
            if (!GlobalStates.screenLocked || root.fingerprintUnavailable)
                return;
            // Stable enrolled-print identifiers, independent of localized headings.
            root.fingerprintsConfigured = exitCode === 0
                && /(^|\n)\s*-\s+#\d+:/.test(fingerprintOutputCollector.text);
            if (root.fingerprintsConfigured)
                Qt.callLater(root.tryFingerUnlock);
            else if (exitCode !== 0 && ++root.fingerprintProbeAttempts < 4)
                fingerprintProbeTimer.restart();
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

        configDirectory: "/etc/pam.d"
        config: "inir-fprintd"

        onCompleted: result => {
            if (!GlobalStates.screenLocked || root.authenticationAccepted || root.unlockInProgress)
                return;
            if (result == PamResult.Success) {
                fingerprintRetryTimer.stop();
                passwordClearTimer.stop();
                root.authenticationAccepted = root.targetAction === LockContext.ActionEnum.Unlock;
                root.unlocked(root.targetAction);
                return;
            }
            // pam_fprintd gives up after 30 s with nobody at the reader, and PAM reports that as an error like any other.
            // An error at once is the reader's.
            const waited = result === PamResult.Error && Date.now() - root.fingerprintStarted > 5000;
            if (result === PamResult.MaxTries || (!waited && ++root.fingerprintFailures >= 3)) {
                root.fingerprintRefused = result !== PamResult.Error;
                root.disableFingerprint("PAM result " + result + "; use your password");
            } else if (root.fingerprintsConfigured) {
                fingerprintRetryTimer.restart();
            }
        }
    }
}
