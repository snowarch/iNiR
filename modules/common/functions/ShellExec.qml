pragma Singleton

import QtQml

import Quickshell
import Quickshell.Io

import qs.modules.common
import qs.services

Singleton {
    id: root

    readonly property string fishPath: "fish"
    readonly property string bashPath: "bash"
    readonly property string gtkLaunchPath: "gtk-launch"

    // -1 unknown, 0 no, 1 yes
    property int _fishAvailable: -1

    Process {
        id: fishCheckProc
        command: [Directories.inir, "__has-command", "fish"]
        onExited: (exitCode, exitStatus) => {
            root._fishAvailable = (exitCode === 0) ? 1 : 0
        }
    }

    Component.onCompleted: {
        fishCheckProc.running = true
    }

    function supportsFish(): bool {
        if (root._fishAvailable === -1) {
            // Trigger async check, but default to bash until we know.
            fishCheckProc.running = true
            return false
        }
        return root._fishAvailable === 1
    }

    // A standalone window (Settings, the welcome) is a process of its own holding some of the shell's services: its
    // calls must reach the shell, never that window's copy of a handler.
    readonly property bool _inShell: Quickshell.env("INIR_STANDALONE_WINDOW") !== "1"

    // `inir TARGET FUNCTION ARGS...`, the shell calling one of its own IpcHandlers. In the shell on qs-rs it runs in
    // process (Ipc.call): no process, no socket. Elsewhere the binary makes the call (`inir ipc`, which no command
    // name shadows).
    function ipc(target: string, fn: string, args = []): void {
        const words = Array.from(args ?? []).map(String)
        if (root._inShell && SystemInfo.runtimeHas(["ipc-call"]) && Ipc.call(target, fn, words))
            return
        Quickshell.execDetached([Directories.inir, "ipc", target, fn, ...words])
    }

    // `inir COMMAND ARGS...`, a command of the inir binary (settings-window, hub, service, kill-dialog...).
    function inir(args): void {
        Quickshell.execDetached([Directories.inir, ...Array.from(args ?? []).map(String)])
    }

    // Long-lived Process children belong to this shell, not to every process
    // with the same command line. The native parent-death signal and PID
    // check close the setup race.
    function parentBoundArgs(args): var {
        return [Directories.inir, "__parent-bound", String(Quickshell.processId), ...args]
    }

    function execDetachedArgs(args, description = "", workingDirectory = ""): void {
        const argv = Array.from(args ?? []).map(arg => String(arg ?? "")).filter(arg => arg.length > 0)
        if (argv.length === 0) return

        const desc = String(description ?? "").trim()
        const workDir = String(workingDirectory ?? "").trim()

        // The compositor (Niri or Umbriel) starts it, exactly as it starts a keybind's command: from the session's
        // own environment (never the shell's Qt scaling, allocator or GPU policy), in the compositor's transient
        // scope, with an activation token. The shell writes one line to the socket it already holds: no shell, no
        // environment rebuild and no systemd-run round trip before the app runs (~60 ms a launch before). For Path= entries,
        // the native CLI sets the working directory before exec.
        const command = workDir.length > 0
            ? [Directories.inir, "__exec-at", workDir, ...argv]
            : argv
        // Java (AWT) apps on xwayland-satellite draw blank windows without it. The compositor's environment carries it
        // on fresh installs (the launcher mirrors Niri's into the shell); an older config lacks it, so the launch adds it.
        const spawned = String(Quickshell.env("_JAVA_AWT_WM_NONREPARENTING") ?? "").length > 0
            ? command
            : ["env", "_JAVA_AWT_WM_NONREPARENTING=1", ...command]
        if (NiriService.spawn(spawned))
            return

        // No compositor socket is open (another compositor, or it is still connecting): start it from here.
        // A transient scope, never a service. Launchers like zeditor and
        // /usr/bin/code fork the real process and exit immediately; a service
        // treats that first exit as the unit finishing and kills the rest of
        // the cgroup, so the app dies the instant it starts. A scope lives as
        // long as any process in it. systemd-run is exec'd rather than tested
        // for success, because in scope mode it only returns once the app is
        // gone and a fallback there would relaunch it.
        Quickshell.execDetached([Directories.inir, "__launch-app", desc, workDir, ...argv])
    }

    function openDirectory(path: string, description: string): void {
        const target = String(path ?? "").trim()
        if (target.length === 0) return

        root.execDetachedArgs([Directories.inir, "__open-directory", target], description)
    }

    function execCmd(cmd: string, workingDirectory = ""): void {
        const c = String(cmd ?? "").trim()
        if (c.length === 0) return

        if (supportsFish()) {
            root.execDetachedArgs([root.fishPath, "-c", c], "", workingDirectory)
            return
        }

        root.execDetachedArgs([root.bashPath, "-lc", c], "", workingDirectory)
    }

    function execFishOrBashOneLiner(fishCmd: string, bashCmd: string): void {
        const f = String(fishCmd ?? "").trim()
        const b = String(bashCmd ?? "").trim()

        if (supportsFish()) {
            if (f.length === 0) return
            root.execDetachedArgs([root.fishPath, "-c", f])
            return
        }

        if (b.length === 0) return
        root.execDetachedArgs([root.bashPath, "-lc", b])
    }

    function launchDesktopEntry(desktopId: string, description = ""): bool {
        const id = String(desktopId ?? "").trim().replace(/\.desktop$/, "")
        if (id.length === 0) return false
        root.execDetachedArgs([root.gtkLaunchPath, id], description.length > 0 ? description : `Launch ${id}`)
        return true
    }

}
