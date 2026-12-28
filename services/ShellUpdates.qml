pragma Singleton

import qs
import qs.modules.common
import qs.modules.common.functions
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Notifications

/*
 * iNiR shell update checker service.
 * Periodically checks the git repo for new commits and exposes
 * update state to UI widgets. Separate from system Updates service.
 *
 * NOTE: The config directory (~/.config/quickshell/ii) is NOT a git repo.
 * Users clone the repo elsewhere, run ./setup install, which copies files.
 * The actual repo location is stored in version.json during installation.
 */
Singleton {
    /// Shell update checker. Monitors the git repo for new commits and shows an update overlay.
    IpcHandler {
        target: "shellUpdate"
        /// Open/close update overlay
        function toggle(): void { root.overlayOpen ? root.closeOverlay() : root.openOverlay() }
        /// Open update overlay
        function open(): void { root.openOverlay() }
        /// Close update overlay
        function close(): void { root.closeOverlay() }
        /// Check for updates now
        function check(): void { root.check() }
        /// Run the update
        function performUpdate(): void { root.performUpdate() }
        /// Dismiss update notification
        function dismiss(): void { root.dismiss() }
        /// Un-dismiss update notification
        function undismiss(): void { root.undismiss() }
        /// Dump update state as JSON
        function diagnose(): string { return root.getDiagnostics() }
        /// `on` fakes a pending update to see the bubble, card and notification, `off` clears it; git and config are
        /// untouched and Update only plays a pretend run in the terminal. For testing
        function simulate(state: string): string { return root.simulate(state) }
    }
    id: root

    // A fake pending update for checking every surface that shows one; git, config and setup stay untouched.
    property bool simulated: false
    function simulate(state: string): string {
        if (state === "off") {
            if (!root.simulated) return "off"
            root.simulated = false
            simulatedUpdate.stop()
            root.commitLog = ""
            root.newsRows = []
            root.hasUpdate = false
            root.commitsBehind = 0
            root.isUpdating = false
            root.check()
            return "off"
        }
        if (state !== "on" && state !== "") return "Use on or off"
        if (state === "on") {
            root.simulated = true
            root.isUpdating = false
            root.repoRelation = "behind"
            root.commitsBehind = 3
            root.remoteCommit = "simulated"
            root.remoteVersion = root.localVersion.length > 0 ? root.localVersion + "+1" : ""
            root.commitLog = ["a1b2c3d|feat(iris): a pending update to look at|1 hour ago|iNiR",
                "e4f5a6b|fix(bar): a fix that comes with it|2 hours ago|iNiR",
                "c7d8e9f|chore: one more commit|3 hours ago|iNiR"].join("\n")
            root.latestMessage = "a1b2c3d feat(iris): a pending update to look at"
            root.newsRows = root.rowsOf([{ name: "iNiR", version: root.remoteVersion, notes: [
                { kind: "new", area: "iRiS", text: "A pending update to look at" },
                { kind: "new", area: "Settings", text: "Every family shows what an update brings, in plain words and in its own look" },
                { kind: "new", area: "Settings", text: "A second line about the same place" },
                { kind: "faster", area: "Update", text: "Everything downloads at the same time" },
                { kind: "fixed", area: "Bar", text: "A fix that comes with it" },
                { kind: "fixed", area: "Media", text: "No cover from a file that is gone" }] },
                { name: "AIRISU", version: "1.0.4", notes: [{ kind: "", text: "Show the chance of rain next to the temperature" }] }])
            root.hasUpdate = true
        }
        return root.simulated ? "on: " + root.commitsBehind + " commits behind" : "off"
    }

    // Public state
    property bool hasUpdate: false
    property int commitsBehind: 0
    property int commitsAhead: 0
    property string repoRelation: "unknown" // current | behind | ahead | diverged | unknown
    readonly property bool repoDiverged: repoRelation === "diverged"
    property string latestMessage: ""
    property string localCommit: ""
    property string remoteCommit: ""
    property string currentBranch: "main"  // Current git branch
    property string _remoteBranch: "main"  // Resolved remote branch (may differ from currentBranch if not pushed)
    readonly property bool isNonMainBranch: currentBranch.length > 0 && currentBranch !== "main" && currentBranch !== "master"
    property bool isChecking: false
    property bool isUpdating: false
    property string lastError: ""
    property bool available: false  // git is available and repo exists

    // Update progress tracking (populated from status file markers)
    property int updateStep: 0           // Current step (1-based, 0 = not started / unknown)
    property int updateTotalSteps: 0     // Total steps reported by setup
    property string updateStepMessage: "" // What it does now, in the shell's language
    property string updateStage: ""       // That without its detail…
    property string updateDetail: ""      // …and the detail: what is being downloaded
    readonly property real updateProgress: root.updateTotalSteps > 0 ? Math.max(0, Math.min(1, root.updateStep / root.updateTotalSteps)) : 0

    // "progress:STEP:TOTAL:STAGE\tDETAIL", as the CLI (in hundredths) and an older setup (in steps) write it.
    // The stages `inir update` names, for the person's language.
    readonly property var stageNames: ({ "Downloading": Translation.tr("Downloading"), "Putting files in place": Translation.tr("Putting files in place"),
        "Checking your setup": Translation.tr("Checking your setup"), "Finishing": Translation.tr("Finishing"), "Dependencies": Translation.tr("Dependencies"),
        "YT Music": "YT Music", "Restarting the shell": Translation.tr("Restarting the shell") })
    function readProgress(status: string): void {
        const parts = status.split(":")
        if (parts.length < 4) return
        const said = parts.slice(3).join(":").split("\t")
        root.updateStep = parseInt(parts[1]) || 0
        root.updateTotalSteps = parseInt(parts[2]) || 0
        root.updateStage = root.stageNames[said[0]] ?? said[0]
        root.updateDetail = said[1] ?? ""
        root.updateStepMessage = [root.updateStage, root.updateDetail].filter(text => text.length > 0).join(" ")
    }

    // What an update brings (with none, what this version brought), in the words the terminal uses: `inir cli update-news`.
    // Flat, for a list: { row: "release" | "summary" | "kind" | "area" | "note", text, area, columns }
    property var newsRows: []
    function rowsOf(releases: var): var {
        const titles = { "new": Translation.tr("New"), "changed": Translation.tr("Changed"), "faster": Translation.tr("Faster"),
            "fixed": Translation.tr("Fixes"), "removed": Translation.tr("Removed") }
        const rows = []
        for (const release of releases) {
            const notes = Array.from(release.notes ?? [])
            // the first is the version the surface already names
            if (rows.length > 0 || release.name !== "iNiR")
                rows.push({ row: "release", text: `${release.name} ${release.version}`.trim() })
            if ((release.summary ?? "").length > 0) rows.push({ row: "summary", text: release.summary })
            // short areas stand beside their notes; the changelog's long ones head them
            const columns = notes.some(note => (note.area ?? "").length > 0) && notes.every(note => (note.area ?? "").length <= 14)
            for (const kind of notes.map(note => note.kind).filter((kind, at, all) => all.indexOf(kind) === at)) {
                const mine = notes.filter(note => note.kind === kind)
                if (titles[kind]) rows.push({ row: "kind", text: titles[kind] })
                for (const area of mine.map(note => note.area ?? "").filter((area, at, all) => all.indexOf(area) === at)) {
                    if (!columns && area.length > 0) rows.push({ row: "area", text: area })
                    mine.filter(note => (note.area ?? "") === area).forEach((note, at) =>
                        rows.push({ row: "note", text: note.text, area: columns && at === 0 ? area : "", columns: columns }))
                }
            }
        }
        return rows
    }

    // What every family's surface says, so each only draws it.
    readonly property bool canUpdate: root.hasUpdate && root.selfUpdateSupported && !root.isUpdating
    readonly property bool newVersion: root.hasUpdate && root.remoteVersion.length > 0 && root.remoteVersion !== root.localVersion
    readonly property string headline: "iNiR " + (root.newVersion ? root.remoteVersion : root.localVersion)
    readonly property string standing: [root.isUpdating ? Translation.tr("Updating…")
        : !root.hasUpdate ? (root.isChecking || !root.initialAvailabilityChecked ? Translation.tr("Checking…") : root.available ? Translation.tr("Up to date") : "")
        : root.newVersion ? Translation.tr("You have %1").arg(root.localVersion)
        : root.commitsBehind + " " + Translation.tr("commits behind"),
        root.available ? root.currentBranch : ""].filter(text => text.length > 0).join(" · ")
    readonly property string actionLabel: root.repoDiverged ? Translation.tr("Repair & Update") : Translation.tr("Update")
    readonly property string progressText: root.updateTotalSteps > 0 ? Math.round(root.updateProgress * 100) + "%" : ""
    readonly property string trouble: root.lastError || root.localModificationsError
    readonly property bool opensTerminal: Config.options?.shellUpdates?.openTerminalOnUpdate ?? true
    // The first of the news, for a place with room for a few lines.
    readonly property var highlights: root.newsRows.filter(row => row.row === "note" || row.row === "summary").slice(0, 4)
    // What to know before updating here: { title, text, bad }
    readonly property var notices: {
        const out = []
        if (!root.available && !root.simulated && !root.isChecking && root.initialAvailabilityChecked)
            out.push({ title: root.unavailableTitle, text: root.unavailableMessage + " " + root.unavailableHint, bad: !root.managedExternally })
        if (root.hasUpdate && root.repoDiverged)
            out.push({ title: Translation.tr("Repository history changed upstream"),
                text: Translation.tr("Your checkout has commits from the old remote history. Repair & Update preserves ambiguous/local work and automatically realigns only when Git proves this is a clean upstream force-push case."), bad: false })
        if (root.hasUpdate && root.localModifications.length > 0)
            out.push({ title: root.localModifications.length + " " + Translation.tr("file(s) differ from the installed version"),
                text: Translation.tr("A full snapshot of your current config will be saved before updating.") + " "
                    + Translation.tr("You can restore your modifications anytime with:") + " inir rollback", bad: false })
        return out
    }
    // This install, its changed files and its commits, for whoever asks: { name, text, end }
    function details(): var {
        const when = new Date(root.installedDate)
        return [{ name: Translation.tr("Version"), text: root.localVersion },
            { name: Translation.tr("Installed commit"), text: root.installedCommit || root.localCommit },
            { name: Translation.tr("Last updated"), text: isNaN(when.getTime()) ? "" : Translation.locale.toString(when, Locale.LongFormat) },
            { name: Translation.tr("Branch"), text: root.currentBranch },
            { name: Translation.tr("Repository"), text: root.repoPath },
            ...Array.from(root.localModifications).map((path, at) => ({ name: at === 0 ? Translation.tr("Local modifications detected") : "", text: String(path) })),
            ...(root.hasUpdate ? root.commitLog : root.recentLocalLog).split("\n").map(line => line.split("|"))
                .map(part => ({ name: part[0], text: part[1] ?? "", end: part[2] ?? "" }))]
            .filter(fact => fact.text.length > 0)
    }

    Process {
        id: newsProc
        command: ["nice", "-n", "19", Directories.inir, "cli", "update-news", root.repoPath, root.localVersion]
        stdout: StdioCollector { id: newsOutput }
        onExited: code => {
            if (root.simulated) return
            let news = null
            try {
                news = code === 0 ? JSON.parse(newsOutput.text) : null
            } catch (error) {}
            if (news && root.hasUpdate) root.remoteVersion = news.to
            // a command from before update-news: its commits, as they are
            root.newsRows = root.rowsOf(news ? (root.hasUpdate ? news.releases : news.recent ?? [])
                : [{ name: "iNiR", version: "", notes: (root.hasUpdate ? root.commitLog : root.recentLocalLog).split("\n")
                    .filter(line => line.length > 0).map(line => ({ kind: "", text: line.split("|")[1] ?? "" })) }])
        }
    }
    property string _lastWatchdogStatus: "" // Staleness detection for watchdog

    function clearUpdateProgressUi(): void {
        updateProgressPoller.running = false
        updateWatchdog.stop()
        root.isUpdating = false
        root.updateStep = 0
        root.updateTotalSteps = 0
        root.updateStepMessage = ""
        root.updateStage = ""
        root.updateDetail = ""
        root._lastWatchdogStatus = ""
    }

    function updateFailureMessage(status: string, previous: bool): string {
        const parts = status.split(":")
        const code = parts.length > 1 ? parts[1] : "unknown"
        const detail = parts.length > 2 ? parts.slice(2).join(":").trim() : ""
        const lead = previous ? "Last update failed" : "Update failed"
        return detail.length > 0
            ? detail + ". Check " + Directories.updateLogPath + " for details."
            : lead + " (exit " + code + "). Check " + Directories.updateLogPath + " for details."
    }

    function handleFailedUpdateStatus(status: string, previous: bool): void {
        const parts = status.split(":")
        const code = parts.length > 1 ? parts[1] : "unknown"
        root.clearUpdateProgressUi()
        root.lastError = root.updateFailureMessage(status, previous)
        clearStatusFileProc.running = true
        print("[ShellUpdates] Update FAILED with exit code " + code + (previous ? " (resume)" : ""))
    }

    // Notification tracking (prevent spam)
    property bool initialAvailabilityChecked: false
    property bool initialUpdateCheckDone: false
    property bool unavailableNotificationShown: false
    property int consecutiveFetchErrors: 0
    property bool fetchErrorNotificationShown: false

    // Overlay state
    property bool overlayOpen: false
    property bool isFetchingDetails: false
    property string commitLog: ""         // Full git log HEAD..origin/branch
    property string remoteChangelog: ""   // The remote CHANGELOG.md above the version that runs
    property string remoteVersion: ""     // VERSION from remote branch
    property string localVersion: ""      // Current local VERSION
    property var localModifications: []   // Files user modified vs manifest
    property string localModificationsError: ""

    // Current system info (always available after first check)
    property string installedCommit: ""   // Commit hash from manifest
    property string installedDate: ""     // Install/update date from manifest
    property string recentLocalLog: ""    // Recent local commit history
    property int _openOverlayDelayMs: 0

    // Derived
    readonly property bool enabled: Config.options?.shellUpdates?.enabled ?? true
    readonly property int checkIntervalMs: (Config.options?.shellUpdates?.checkIntervalMinutes ?? 360) * 60 * 1000
    readonly property string dismissedCommit: Config.options?.shellUpdates?.dismissedCommit ?? ""
    readonly property string lastNotifiedCommit: Config.options?.shellUpdates?.lastNotifiedCommit ?? ""
    readonly property int remindDays: Math.max(0, Number(Config.options?.shellUpdates?.remindDays ?? 3))
    readonly property real lastNotifiedAt: Number(Config.options?.shellUpdates?.lastNotifiedAt ?? 0)
    readonly property bool showUpdate: hasUpdate && !isDismissed && !isUpdating
    readonly property real dismissedAt: Number(Config.options?.shellUpdates?.dismissedAt ?? 0)
    // Not now hides that version until `remindDays` have passed, then it shows again; 0 keeps it hidden.
    property real _clock: Date.now()
    readonly property bool isDismissed: dismissedCommit.length > 0 && remoteCommit === dismissedCommit
        && !(root.remindDays > 0 && root.dismissedAt > 0 && root._clock - root.dismissedAt >= root.remindDays * 86400000)

    // Repo path - try to get from version.json, fallback to config dir
    readonly property string configDir: FileUtils.trimFileProtocol(Quickshell.shellPath("."))
    property string repoPath: configDir  // Will be updated after reading version.json
    property bool repoPathLoaded: false
    property bool nativeUpdateContext: false
    readonly property string manifestPath: configDir + "/.inir-manifest"
    property string installMode: "unknown"
    property string updateStrategy: "unknown"
    property string installSource: "unknown"
    readonly property bool managedExternally: updateStrategy === "package-manager"
    readonly property bool selfUpdateSupported: updateStrategy === "repo-setup"
    readonly property string unavailableTitle: managedExternally
        ? Translation.tr("Updates come from your package manager")
        : Translation.tr("Updates Unavailable")
    readonly property string unavailableMessage: managedExternally
        ? Translation.tr("This iNiR was installed as a package, so it is updated like any other.")
        : Translation.tr("The folder iNiR was installed from is missing, so it cannot look for new versions.")
    readonly property string unavailableHint: managedExternally
        ? Translation.tr("Themes and widgets from the Hub still update from here.")
        : Translation.tr("Run inir doctor in a terminal to see what is wrong.")

    // Handler: notify when availability changes to false (after initial check)
    onAvailableChanged: {
        if (initialAvailabilityChecked && !available && !unavailableNotificationShown && !managedExternally) {
            unavailableNotificationShown = true
            Notifications.send(root.unavailableTitle, root.unavailableHint, "normal", 10000)
            print("[ShellUpdates] Notification sent: Updates unavailable")
        }
        // Reset notification flag when available becomes true again
        if (available) {
            unavailableNotificationShown = false
        }
    }

    // Handler: notify when a new update is detected
    onHasUpdateChanged: root.maybeNotifyUpdate()

    // Raised once per upstream commit, then again every `remindDays` while it is still
    // pending, so an update that is never applied does not go quiet forever.
    function maybeNotifyUpdate(): void {
        if (!hasUpdate || !available || !initialUpdateCheckDone || isDismissed) return
        if (remoteCommit.length === 0) return
        if (root.simulated) {
            root.postUpdateNotice(Translation.tr("An iNiR update is ready") + " (simulated)", Translation.tr("Your settings and edits stay as they are. Update from “What changed”, or run `inir update`."))
            return
        }
        const now = Date.now()
        if (remoteCommit === lastNotifiedCommit) {
            if (root.remindDays <= 0 || root.lastNotifiedAt <= 0) return
            if (now - root.lastNotifiedAt < root.remindDays * 86400000) return
        }

        // Saved before the notice goes out: a shell that died right after it notified again at
        // every start (#329), the debounced write never landed.
        Config.setNestedValues({
            "shellUpdates.lastNotifiedCommit": remoteCommit,
            "shellUpdates.lastNotifiedAt": now
        })
        Config.flushWrites()
        const version = root.remoteVersion.length > 0 ? (" v" + root.remoteVersion) : ""
        root.postUpdateNotice(version.length > 0 ? Translation.tr("iNiR %1 is ready").arg(version.trim()) : Translation.tr("An iNiR update is ready"),
            root.repoDiverged
                ? Translation.tr("iNiR's history changed upstream. The update keeps your local changes and moves you over by itself: update from “What changed”, or run `inir update`.")
                : Translation.tr("Your settings and edits stay as they are. Update from “What changed”, or run `inir update`."))
        print("[ShellUpdates] Notification sent: Update available" + version)
    }

    function postUpdateNotice(summary: string, body: string): void {
        updateNotice.running = false
        // -w waits until the notice closes; a server that keeps it in its history never says so.
        updateNotice.command = ["timeout", "60", "notify-send", "-a", "iNiR", "-u", "normal", "-t", "15000", "-w",
            "-A", "open=" + Translation.tr("What changed"), "--", summary, body]
        updateNotice.running = true
    }

    Process {
        id: updateNotice
        stdout: StdioCollector {
            onStreamFinished: if ((text ?? "").trim() === "open") root.openOverlay()
        }
    }

    // A check that could not run for lack of internet; retried when the connection returns.
    property bool waitingForNetwork: false
    Connections {
        target: Network
        function onOnlineChanged() {
            if (Network.online && root.waitingForNetwork) root.check()
        }
    }

    function check(): void {
        if (!enabled || isChecking || hubCheck.running || isUpdating || simulated) return
        if (!repoPathLoaded) return
        root._clock = Date.now()
        root.waitingForNetwork = !Network.online
        if (root.waitingForNetwork) return
        root.hubPending = []
        // A package brings the base (Nix, a distro package): only the hub's items are this shell's to check
        if (managedExternally || !available) {
            hubCheck.running = true
            return
        }
        root.isChecking = true
        root.lastError = ""
        updateCheckProc.running = true
        hubCheck.running = true
    }

    // Families, themes and widgets carry their own versions in the hub: the base can be current while they are not.
    property var hubPending: []
    onIsCheckingChanged: if (!isChecking) root.maybeNotifyHub()
    readonly property string lastNotifiedHub: Config.options?.shellUpdates?.lastNotifiedHub ?? ""
    readonly property real lastNotifiedHubAt: Number(Config.options?.shellUpdates?.lastNotifiedHubAt ?? 0)

    function readyHubUpdates(items: var): var {
        return items.filter(item => Hub.canUpdate(item) && !Hub.reviewOf(item))
    }

    Process {
        id: hubCheck
        command: [Directories.inir, "hub", "status", "--json"]
        stdout: StdioCollector {
            onStreamFinished: {
                let items = []
                try {
                    items = JSON.parse(text).items ?? []
                } catch (e) {
                    return
                }
                root.hubPending = root.readyHubUpdates(items)
                root.maybeNotifyHub()
            }
        }
    }

    // A base update brings the hub's too, so its notice covers both.
    function maybeNotifyHub(): void {
        if (root.isChecking || root.hubPending.length === 0 || root.hasUpdate) return
        const key = root.hubPending.map(item => item.id + "@" + item.version).sort().join(" ")
        const now = Date.now()
        if (key === root.lastNotifiedHub
                && (root.remindDays <= 0 || now - root.lastNotifiedHubAt < root.remindDays * 86400000)) return
        const names = root.hubPending.map(item => item.name || item.id).join(", ")
        // One item says what it brings; several are named.
        const only = root.hubPending.length === 1 ? root.hubPending[0] : null
        const news = Array.from(only?.news?.[0]?.notes ?? [])
        const what = news.length > 0 ? `${names} ${only.version}: ${news.slice(0, 2).join("; ")}` : names
        Config.setNestedValues({
            "shellUpdates.lastNotifiedHub": key,
            "shellUpdates.lastNotifiedHubAt": now
        })
        Config.flushWrites()
        root.postUpdateNotice(Translation.tr("Hub updates ready"), Translation.tr("%1. Update them in Settings › Hub, or run `inir update`.").arg(what))
    }

    // Fetch detailed info for the overlay (commit log, changelog, local mods)
    function fetchDetails(): void {
        if (isFetchingDetails || managedExternally || !available) return
        if (root.simulated) return
        root.isFetchingDetails = true
        root.commitLog = ""
        root.remoteChangelog = ""
        root.remoteVersion = ""
        root.localModifications = []
        root.localModificationsError = ""
        commitLogProc.running = true
        newsProc.running = true
    }

    function openOverlay(): void {
        const panels = Config.options?.enabledPanels ?? []
        if (!panels.includes("iiShellUpdate")) {
            Config.setNestedValue("enabledPanels", [...panels, "iiShellUpdate"])
        }
        const panelWasOpen = GlobalStates.controlPanelOpen
        const settingsWasOpen = GlobalStates.settingsOverlayOpen ?? false
        GlobalStates.controlPanelOpen = false
        GlobalStates.settingsOverlayOpen = false
        // Always use a minimum delay to ensure other overlays fully close
        // and release keyboard focus before we open
        root._openOverlayDelayMs = (panelWasOpen || settingsWasOpen) ? 600 : 150
        openOverlayTimer.restart()
    }

    Timer {
        id: openOverlayTimer
        interval: root._openOverlayDelayMs
        repeat: false
        onTriggered: {
            root.overlayOpen = true
            root.fetchDetails()
        }
    }

    function closeOverlay(): void {
        root.overlayOpen = false
    }

    function performUpdate(): void {
        if (isUpdating || !hasUpdate || !available || managedExternally) return
        if (root.simulated) {
            root.overlayOpen = root.overlayOpen && !root.opensTerminal
            root.isUpdating = true
            root.updateStep = 0
            simulatedUpdate.restart()
            if (root.opensTerminal) {
                const slot = (AppLauncher && typeof AppLauncher.commandFor === "function") ? AppLauncher.commandFor("terminal") : ""
                const termBin = (slot.length > 0 ? slot : "kitty").trim().split(/\s+/)[0]
                ShellExec.execDetachedArgs([termBin, "-e", "/usr/bin/env", "INIR_SETUP_DIR=" + root.repoPath,
                    Directories.inir, "update", "--simulate", "-y", "-q"], "Update iNiR")
            }
            return
        }
        root.isUpdating = true
        root.lastError = ""
        root.updateStep = 0
        root.updateTotalSteps = 0
        root.updateStepMessage = ""
        root.updateStage = ""
        root.updateDetail = ""
        root._lastWatchdogStatus = ""
        // Without a terminal, the surface that asked for it is where it is followed.
        root.overlayOpen = root.overlayOpen && !root.opensTerminal
        Config.setNestedValue("shellUpdates.dismissedCommit", "")

        const logPath = Directories.updateLogPath
        const statusPath = Directories.updateStatusPath
        const repoDir = root.repoPath
        const updateCommand = ["/usr/bin/env", "INIR_SETUP_DIR=" + repoDir, Directories.inir, "update", "-y", "-q"]

        if (root.opensTerminal) {
            // First token of the configured terminal command (e.g. "kitty -1" -> "kitty").
            // Most supported terminals (foot, kitty, ghostty, alacritty, wezterm, konsole)
            // accept '-e' for "execute this command". WezTerm accepts it via its compat layer.
            const termSlot = (AppLauncher && typeof AppLauncher.commandFor === "function")
                ? AppLauncher.commandFor("terminal") : ""
            const termBin = (termSlot.length > 0 ? termSlot : "kitty").trim().split(/\s+/)[0]
            ShellExec.execDetachedArgs([termBin, "-e", ...updateCommand], "Update iNiR")
            print("[ShellUpdates] Update launched in terminal (" + termBin + ") from: " + repoDir)
        } else {
            // Start from the shell's session environment (not the compositor's spawn environment): the CLI
            // needs the same XDG state paths as the shell when it writes update.log and update-status.
            Quickshell.execDetached(updateCommand)
            print("[ShellUpdates] Update launched (detached) from: " + repoDir)
        }
        print("[ShellUpdates] Log: " + logPath + " | Status: " + statusPath)
        // Start watchdog — if shell hasn't restarted after timeout, check status file
        updateWatchdog.restart()
        // Start progress poller — reads status file every 2s for live progress
        updateProgressPoller.restart()
    }

    Timer {
        id: simulatedUpdate
        interval: 120
        repeat: true
        onTriggered: {
            const at = root.updateStep + 1
            root.readProgress("progress:" + at + ":100:" + (at < 50 ? "Downloading\tqs-rs, inir-accel" : at < 85 ? "Putting files in place" : "Restarting the shell"))
            if (at < 100) return
            simulatedUpdate.stop()
            root.clearUpdateProgressUi()
            root.simulate("off")
        }
    }

    function dismiss(): void {
        if (root.simulated) { root.simulate("off"); return }
        if (remoteCommit.length > 0) {
            Config.setNestedValues({ "shellUpdates.dismissedCommit": remoteCommit, "shellUpdates.dismissedAt": Date.now() })
        }
        root.overlayOpen = false
    }

    function undismiss(): void {
        Config.setNestedValue("shellUpdates.dismissedCommit", "")
    }

    function getDiagnostics(): string {
        const diag = {
            available: root.available,
            repoPath: root.repoPath,
            repoPathLoaded: root.repoPathLoaded,
            configDir: root.configDir,
            versionJsonPath: Directories.shellConfig + "/version.json",
            installMode: root.installMode,
            updateStrategy: root.updateStrategy,
            installSource: root.installSource,
            selfUpdateSupported: root.selfUpdateSupported,
            gitAvailable: root.available,
            lastError: root.lastError,
            consecutiveFetchErrors: root.consecutiveFetchErrors,
            hasUpdate: root.hasUpdate,
            isDismissed: root.isDismissed,
            showUpdate: root.showUpdate,
            commitsBehind: root.commitsBehind,
            commitsAhead: root.commitsAhead,
            repoRelation: root.repoRelation,
            localCommit: root.localCommit,
            remoteCommit: root.remoteCommit,
            currentBranch: root.currentBranch,
            localVersion: root.localVersion,
            remoteVersion: root.remoteVersion,
            overlayOpen: root.overlayOpen,
            isFetchingDetails: root.isFetchingDetails
        }
        return JSON.stringify(diag, null, 2)
    }

    // Initial check after startup delay
    Timer {
        id: startupDelay
        // After the desktop settles: a fetch at boot competed with the shell's own start.
        interval: 30000
        repeat: false
        running: root.enabled && Config.ready
        onTriggered: root.resolveUpdateContext()
    }

    function resolveUpdateContext(): void {
        if (!updateContextProc.running)
            updateContextProc.running = true
    }

    function updateContextFailed(message: string): void {
        root.repoPathLoaded = true
        root.initialAvailabilityChecked = true
        root.initialUpdateCheckDone = true
        root.available = false
        root.lastError = message
        console.warn("[ShellUpdates] " + message)
    }

    function applyUpdateContext(value: var): void {
        if (!value || typeof value.repoPath !== "string" || !value.repoPath.startsWith("/")
                || typeof value.repoFound !== "boolean" || typeof value.installMode !== "string"
                || typeof value.updateStrategy !== "string" || typeof value.installSource !== "string"
                || typeof value.localVersion !== "string") {
            root.updateContextFailed("Invalid native update context")
            return
        }
        root.nativeUpdateContext = true
        root.repoPath = value.repoPath
        root.installMode = value.installMode
        root.updateStrategy = value.updateStrategy
        root.installSource = value.installSource
        root.localVersion = value.localVersion
        root.repoPathLoaded = true
        if (root.managedExternally) {
            root.available = false
            root.initialAvailabilityChecked = true
            root.initialUpdateCheckDone = true
            root.check()
        } else if (value.repoFound && root.selfUpdateSupported) {
            availabilityProc.running = true
        } else {
            root.updateContextFailed("Repository not found")
        }
    }

    Process {
        id: updateContextProc
        command: [Directories.inir, "cli", "update-context", root.configDir]
        stdout: StdioCollector { id: updateContextOutput }
        stderr: StdioCollector { id: updateContextError }
        onExited: (exitCode, exitStatus) => {
            if (exitCode !== 0) {
                root.updateContextFailed(updateContextError.text.trim() || "Native update context failed")
                return
            }
            try {
                root.applyUpdateContext(JSON.parse(updateContextOutput.text))
            } catch (error) {
                root.updateContextFailed("Invalid native update context: " + error)
            }
        }
    }

    // ─────────────────────────────────────────────────────────────────────────
    // Resume update display after shell restart
    // ─────────────────────────────────────────────────────────────────────────
    // `setup update` triggers `systemctl --user restart inir.service` as its
    // last step, killing the shell mid-flow. The new shell instance must
    // detect the prior state from the status file and either clean up
    // (if the final step was reached) or resume polling so the bar indicator
    // and overlay don't go silent while the update keeps running underneath.
    Timer {
        id: resumeUpdateCheck
        interval: 1000  // 1s — get the indicator back up fast
        repeat: false
        running: true
        onTriggered: updateStatusMtime.running = true
    }

    Process {
        id: updateStatusMtime
        command: ["stat", "-c", "%Y", Directories.updateStatusPath]
        stdout: StdioCollector { id: updateStatusMtimeOut }
        stderr: StdioCollector {}
        onExited: code => {
            if (code === 0) updateBootUptime.running = true
        }
    }

    Process {
        id: updateBootUptime
        command: ["cat", "/proc/uptime"]
        stdout: StdioCollector { id: updateBootUptimeOut }
        onExited: code => {
            const mtime = Number(updateStatusMtimeOut.text.trim())
            const uptime = Number(updateBootUptimeOut.text.trim().split(/\s+/)[0])
            if (code === 0 && mtime < Math.floor(Date.now() / 1000) - Math.floor(uptime)) {
                clearStatusFileProc.running = true
            } else {
                updateResumeReader.running = true
            }
        }
    }

    Process {
        id: updateResumeReader
        command: ["cat", Directories.updateStatusPath]
        stdout: StdioCollector {
            onStreamFinished: {
                const status = (text ?? "").trim()
                if (status.length === 0) return

                if (status === "success") {
                    // Previous update finished cleanly — clear stale marker
                    clearStatusFileProc.running = true
                    return
                }

                if (status.startsWith("failed")) {
                    root.handleFailedUpdateStatus(status, true)
                    return
                }

                if (status.startsWith("progress:")) {
                    const parts = status.split(":")
                    const step = parts.length > 1 ? (parseInt(parts[1]) || 0) : 0
                    const total = parts.length > 2 ? (parseInt(parts[2]) || 0) : 0
                    const msg = parts.length > 3 ? parts.slice(3).join(":") : ""

                    // Final step reached — the restart we just survived was
                    // the last action. Mark complete and clear.
                    if (total > 0 && step >= total) {
                        print("[ShellUpdates] Resume detected final step (" + step + "/" + total + "), assuming complete: " + msg)
                        clearStatusFileProc.running = true
                        return
                    }

                    // Mid-flight update — restore visible state and keep polling
                    root.readProgress(status)
                    root._lastWatchdogStatus = status
                    root.isUpdating = true
                    updateProgressPoller.restart()
                    updateWatchdog.restart()
                    print("[ShellUpdates] Resuming in-flight update display: " + status)
                    return
                }

                if (status === "updating") {
                    // Initial marker, no granular progress yet
                    root.isUpdating = true
                    updateProgressPoller.restart()
                    updateWatchdog.restart()
                    print("[ShellUpdates] Resuming update display (no granular progress yet)")
                    return
                }

                print("[ShellUpdates] Unknown status file content on resume: '" + status + "'")
            }
        }
    }

    Process {
        id: clearStatusFileProc
        running: false
        command: ["rm", "-f", Directories.updateStatusPath]
    }

    // Periodic check
    Timer {
        id: periodicCheck
        interval: root.checkIntervalMs
        repeat: true
        running: root.enabled && (root.available || root.managedExternally) && Config.ready && !root.isUpdating && !root.simulated
        onTriggered: root.check()
    }

    // Also check when config becomes ready (session restore)
    Connections {
        target: Config
        function onReadyChanged() {
            if (Config.ready && root.enabled) {
                startupDelay.restart()
            }
        }
    }

    // Lightweight git command prefix — disables LFS filter and auto-gc to prevent
    // CPU spikes from global git-lfs config on repos with zero LFS objects. Background work,
    // so it yields to everything else (nice 19).
    readonly property var _gitCmd: [
        "nice", "-n", "19", "git",
        "-c", "filter.lfs.process=",
        "-c", "filter.lfs.required=false",
        "-c", "filter.lfs.smudge=",
        "-c", "filter.lfs.clean=",
        "-c", "gc.auto=0",
        "-C", root.repoPath
    ]

    // Step 1: Check if git is available
    Process {
        id: availabilityProc
        running: false
        command: [...root._gitCmd, "rev-parse", "--git-dir"]
        onExited: (exitCode, exitStatus) => {
            if (root.managedExternally) {
                root.available = false
                root.initialAvailabilityChecked = true
                root.initialUpdateCheckDone = true
                return
            }
            root.available = (exitCode === 0)
            root.initialAvailabilityChecked = true
            print("[ShellUpdates] Git available: " + root.available)
            if (root.available) {
                // Load system info (manifest + local log) before checking for updates
                manifestInfoProc.running = true
            }
        }
    }

    // Step 1b: Parse manifest for installed commit and date
    Process {
        id: manifestInfoProc
        running: false
        command: ["head", "-3", root.manifestPath]
        stdout: StdioCollector {
            onStreamFinished: {
                const lines = (text ?? "").trim().split("\n")
                for (const line of lines) {
                    if (line.startsWith("# generated: ")) {
                        root.installedDate = line.substring(13).trim()
                    } else if (line.startsWith("# commit: ")) {
                        root.installedCommit = line.substring(10).trim()
                    }
                }
                print("[ShellUpdates] Manifest: commit=" + root.installedCommit + " date=" + root.installedDate)
            }
        }
        onExited: (exitCode, exitStatus) => {
            recentLocalLogProc.running = true
        }
    }

    // git tells times in the system's language: they are said here in the shell's.
    function dated(log: string): string {
        return String(log ?? "").trim().replace(/\|(\d+)\|([^|\n]*)$/gm, (all, at, author) => "|" + NotificationUtils.getFriendlyNotifTimeString(Number(at) * 1000) + "|" + author)
    }

    // Step 1c: Get recent local commit history (last 15 commits)
    Process {
        id: recentLocalLogProc
        running: false
        command: [
            ...root._gitCmd, "log",
            "--pretty=format:%h|%s|%ct|%an",
            "-15"
        ]
        stdout: StdioCollector {
            onStreamFinished: {
                root.recentLocalLog = root.dated(text)
            }
        }
        onExited: (exitCode, exitStatus) => {
            root.check()
        }
    }

    Process {
        id: updateCheckProc
        command: ["nice", "-n", "19", Directories.inir, "cli", "update-check", root.repoPath]
        stdout: StdioCollector { id: updateCheckOutput }
        stderr: StdioCollector { id: updateCheckError }
        onExited: code => {
            let result
            try {
                result = JSON.parse(updateCheckOutput.text)
            } catch (error) {
                root.lastError = updateCheckError.text.trim() || "Invalid native update check"
                root.isChecking = false
                return
            }
            if (code !== 0) {
                if (result.fetchError) {
                    root.consecutiveFetchErrors++
                    print("[ShellUpdates] Fetch failed (attempt " + root.consecutiveFetchErrors + ")")
                    // A server down (5xx, 429) is named, so a GitHub outage is not read as iNiR broken (11-09)
                    const err = result.fetchError
                    const code = (err.match(/returned error: (5\d\d|429)\b/) ?? [])[1] ?? ""
                    const host = (err.match(/'[a-z+]+:\/\/(?:[^@\/']*@)?([^\/:']+)/) ?? [])[1] ?? ""
                    const who = /(^|\.)(github\.com|githubusercontent\.com|github\.io)$/.test(host) ? "GitHub" : host
                    const down = code.length > 0 && who.length > 0
                        ? Translation.tr("%1 is having trouble right now (error %2). That's %1, not iNiR or your connection: iNiR checks again by itself.").arg(who).arg(code)
                        : ""
                    root.lastError = down

                    // Notify after 3 consecutive failures (persistent problem)
                    if (root.consecutiveFetchErrors >= 3 && !root.fetchErrorNotificationShown) {
                        root.fetchErrorNotificationShown = true
                        const title = Translation.tr("Can't check for iNiR updates")
                        const body = down.length > 0 ? down
                            : Translation.tr("iNiR's server didn't answer three times in a row. Check your connection, or run `inir doctor`.")
                        Notifications.send(title, body, "low", 8000)
                        print("[ShellUpdates] Notification sent: Persistent fetch errors")
                    }
                } else {
                    root.consecutiveFetchErrors = 0
                    root.fetchErrorNotificationShown = false
                    root.lastError = updateCheckError.text.trim() || "Native update check failed"
                }
                root.isChecking = false
                return
            }
            root.consecutiveFetchErrors = 0
            root.fetchErrorNotificationShown = false
            root.currentBranch = result.currentBranch
            root._remoteBranch = result.remoteBranch
            root.localCommit = result.localCommit
            root.remoteCommit = result.remoteCommit
            root.commitsAhead = result.commitsAhead
            root.commitsBehind = result.commitsBehind
            root.repoRelation = result.repoRelation
            root.commitLog = result.commitLog
            root.latestMessage = result.latestMessage
            root.hasUpdate = root.commitsBehind > 0
            newsProc.running = true
            root.isChecking = false
            root.initialUpdateCheckDone = true
            root.maybeNotifyUpdate()
        }
    }

    // =========================================================================
    // Detail fetching (on-demand when overlay opens)
    // =========================================================================

    // Detail Step 1: Get commit log between local and remote
    Process {
        id: commitLogProc
        running: false
        command: [
            ...root._gitCmd, "log",
            "--pretty=format:%h|%s|%ct|%an",
            "HEAD..origin/" + root._remoteBranch
        ]
        stdout: StdioCollector {
            onStreamFinished: {
                root.commitLog = root.dated(text)
            }
        }
        onExited: (exitCode, exitStatus) => {
            remoteVersionProc.running = true
        }
    }

    // Detail Step 2: Get remote VERSION
    Process {
        id: remoteVersionProc
        running: false
        command: [
            ...root._gitCmd, "show",
            "origin/" + root._remoteBranch + ":VERSION"
        ]
        stdout: StdioCollector {
            onStreamFinished: {
                root.remoteVersion = (text ?? "").trim()
            }
        }
        onExited: (exitCode, exitStatus) => {
            remoteChangelogProc.running = true
        }
    }

    // The two newest releases above the version that runs, newest first. Maintenance versions have no entry
    // in the changelog, so versions are compared, never looked up.
    function newReleases(changelog: string): string {
        const here = root.localVersion.split(".").map(n => parseInt(n) || 0)
        return ("\n" + changelog).split("\n## [").slice(1).filter(section => {
            const version = section.split("]")[0]
            const there = version.split(".").map(n => parseInt(n) || 0)
            const i = there.findIndex((n, at) => n !== (here[at] ?? 0))
            return version === "Unreleased" || i >= 0 && there[i] > (here[i] ?? 0)
        }).slice(0, 2).map(section => "## [" + section.trim()).join("\n\n")
    }

    // Detail Step 4: Get what the remote CHANGELOG.md says is new
    Process {
        id: remoteChangelogProc
        running: false
        command: [...root._gitCmd, "show", "origin/" + root._remoteBranch + ":CHANGELOG.md"]
        stdout: StdioCollector {
            onStreamFinished: {
                root.remoteChangelog = root.newReleases(text ?? "")
            }
        }
        onExited: (exitCode, exitStatus) => {
            localModsNative.running = true
        }
    }

    // Detail Step 5: Detect local modifications via manifest checksums
    Process {
        id: localModsNative
        command: [Directories.inir, "cli", "runtime-maintenance", "modifications", root.configDir, root.repoPath]
        stdout: StdioCollector { id: localModsOutput }
        stderr: StdioCollector { id: localModsError }
        onExited: code => {
            try {
                if (code !== 0)
                    throw new Error(localModsError.text.trim() || "Native manifest comparison failed")
                const paths = JSON.parse(localModsOutput.text)
                if (!Array.isArray(paths) || !paths.every(path => typeof path === "string"))
                    throw new Error("Invalid native manifest comparison")
                root.localModifications = paths
            } catch (error) {
                // A native failure is not permission to run another scanner.
                root.localModificationsError = String(error)
            }
            root.isFetchingDetails = false
        }
    }

    // Note: Update runs via Quickshell.execDetached() in performUpdate()
    // so it survives the shell restart that ./setup update triggers.

    // Reads the status file twice a second while updating, without a process for each look.
    Timer {
        id: updateProgressPoller
        interval: 500
        repeat: true
        running: false
        onTriggered: {
            if (!root.isUpdating) {
                updateProgressPoller.running = false
                return
            }
            updateProgressReader.reload()
        }
    }

    FileView {
        id: updateProgressReader
        path: root.isUpdating && !root.simulated ? Directories.updateStatusPath : ""
        printErrors: false
        onLoaded: {
            if (!root.isUpdating) return
            const status = (updateProgressReader.text() ?? "").trim()
            if (status.startsWith("progress:")) {
                root.readProgress(status)
            } else if (status === "updating") {
                // Only started: nothing to say yet
                root.updateStep = 0
                root.updateStepMessage = ""
            } else if (status.startsWith("failed")) {
                // The setup process has already exited. Handle this immediately
                // instead of leaving the bar spinner alive until the 120s watchdog.
                root.handleFailedUpdateStatus(status, false)
            }
        }
    }

    // Watchdog: if the shell is still alive after 120s, the update likely failed.
    // On success, ./setup update restarts the shell — this timer never fires.
    Timer {
        id: updateWatchdog
        interval: 120000
        repeat: false
        onTriggered: {
            if (!root.isUpdating) return
            print("[ShellUpdates] Watchdog: shell still alive after update launch — reading status file")
            updateStatusReader.running = true
        }
    }

    // Read the status file to determine if the update failed
    Process {
        id: updateStatusReader
        running: false
        command: ["cat", Directories.updateStatusPath]
        stdout: StdioCollector {
            onStreamFinished: {
                const status = (text ?? "").trim()
                print("[ShellUpdates] Update status file: " + status)
                if (status.startsWith("failed")) {
                    root.handleFailedUpdateStatus(status, false)
                } else if (status.startsWith("progress:")) {
                    if (status === root._lastWatchdogStatus) {
                        // Same progress marker seen twice — update is stuck
                        root.clearUpdateProgressUi()
                        root.lastError = "Update stuck at: " + status.split(":").slice(3).join(":") + ". Check " + Directories.updateLogPath + " for details."
                        clearStatusFileProc.running = true
                        print("[ShellUpdates] Update stuck — same progress seen twice: " + status)
                    } else {
                        // Different progress marker — still moving, extend watchdog
                        root._lastWatchdogStatus = status
                        print("[ShellUpdates] Watchdog: update still progressing, extending timeout")
                        updateWatchdog.restart()
                    }
                } else if (status === "updating") {
                    // Still running after 120s — likely stuck
                    root.clearUpdateProgressUi()
                    root.lastError = "Update appears stuck. Check " + Directories.updateLogPath + " for details."
                    clearStatusFileProc.running = true
                    print("[ShellUpdates] Update appears stuck (still 'updating' after watchdog)")
                } else if (status === "success") {
                    // Update completed successfully but shell wasn't restarted
                    root.clearUpdateProgressUi()
                    clearStatusFileProc.running = true
                    print("[ShellUpdates] Update completed successfully (no restart)")
                } else {
                    // Empty or unexpected — assume failed
                    root.clearUpdateProgressUi()
                    root.lastError = "Update outcome unknown. Check " + Directories.updateLogPath + " for details."
                    clearStatusFileProc.running = true
                    print("[ShellUpdates] Update status unclear: '" + status + "'")
                }
            }
        }
        onExited: (exitCode, exitStatus) => {
            if (exitCode !== 0 && root.isUpdating) {
                // Status file doesn't exist — update process may not have started
                root.clearUpdateProgressUi()
                root.lastError = "Update may not have started. Check " + Directories.updateLogPath + " for details."
                print("[ShellUpdates] Status file not found (cat exited " + exitCode + ")")
            }
        }
    }
}
