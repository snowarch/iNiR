pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import qs.modules.common.functions
import Quickshell
import Quickshell.Io
import qs.modules.common
import qs.services

/**
 * AppCatalog — Curated software catalog with multi-distro install support.
 *
 * Loads a JSON catalog of curated apps, detects the system's package manager,
 * checks installed status, and can install/remove apps via terminal.
 *
 * Usage:
 *   AppCatalog.filteredCatalog  // current filtered list
 *   AppCatalog.installApp("firefox")
 *   AppCatalog.removeApp("firefox")
 */
Singleton {
    id: root

    // ─── Public state ──────────────────────────────────────────────

    property list<var> catalog: []
    property var installedPackages: ({})
    property string selectedCategory: "all"
    property string searchQuery: ""
    property bool loading: true
    property bool checkingInstalled: false
    property list<string> categories: []

    readonly property string packageManager: _detectedPm
    readonly property bool hasFlatpak: _flatpakAvailable
    readonly property bool hasAurHelper: _aurHelperAvailable
    readonly property string aurHelper: _detectedAurHelper

    readonly property var filteredCatalog: {
        // Depend on reactive properties
        const _cat = root.selectedCategory
        const _q = root.searchQuery.toLowerCase().trim()
        const _installed = root.installedPackages

        let result = root.catalog
        if (_cat !== "all") {
            result = result.filter(app => app.category === _cat)
        }
        if (_q.length > 0) {
            result = result.filter(app => {
                return app.name.toLowerCase().includes(_q)
                    || app.description.toLowerCase().includes(_q)
                    || (app.tags ?? []).some(t => t.toLowerCase().includes(_q))
            })
        }
        return result
    }

    // ─── Private state ─────────────────────────────────────────────

    property string _detectedPm: "unknown"
    property bool _flatpakAvailable: false
    property bool _aurHelperAvailable: false
    property string _detectedAurHelper: ""
    property string _installedRaw: ""
    property string _detectPmRaw: ""

    // ─── Catalog loading ───────────────────────────────────────────

    FileView {
        id: catalogFile
        path: Qt.resolvedUrl("../defaults/app-catalog.json")
        onLoadedChanged: {
            if (!catalogFile.loaded) return
            try {
                const content = catalogFile.text()
                const parsed = JSON.parse(content)
                root.catalog = parsed
                // Extract unique categories
                const cats = new Set()
                for (const app of parsed) {
                    if (app.category) cats.add(app.category)
                }
                root.categories = [...cats].sort()
                root.loading = false
                // Now detect PM and check installed
                _detectPmProc.running = true
            } catch (e) {
                console.warn("[AppCatalog] Failed to parse catalog:", e)
                root.loading = false
            }
        }
    }

    // ─── Package manager detection ─────────────────────────────────

    Process {
        id: _detectPmProc
        command: [Directories.inir, "__package-catalog", "detect"]
        stdout: SplitParser {
            splitMarker: ""
            onRead: data => { root._detectPmRaw += data }
        }
        onExited: {
            const lines = root._detectPmRaw.trim().split("\n")
            if (lines.length >= 1) root._detectedPm = lines[0].trim()
            if (lines.length >= 2) root._flatpakAvailable = lines[1].trim() === "flatpak"
            if (lines.length >= 3) {
                const aurLine = lines[2].trim()
                root._aurHelperAvailable = (aurLine === "yay" || aurLine === "paru")
                root._detectedAurHelper = root._aurHelperAvailable ? aurLine : ""
            }
            root._refreshInstalled()
        }
    }

    // ─── Installed status check ────────────────────────────────────

    function _refreshInstalled(): void {
        if (root.catalog.length === 0) return
        root.checkingInstalled = true
        root._installedRaw = ""

        if (root._detectedPm === "unknown") {
            root.checkingInstalled = false
            return
        }
        _installedProc.command = [Directories.inir, "__package-catalog", "installed", root._detectedPm,
            root._flatpakAvailable ? "flatpak" : "noflatpak"]
        _installedProc.running = true
    }

    Process {
        id: _installedProc
        stdout: SplitParser {
            splitMarker: ""
            onRead: data => { root._installedRaw += data }
        }
        onExited: {
            root.checkingInstalled = false
            const raw = root._installedRaw
            const installedSet = new Set()

            // Split native and flatpak sections
            const parts = raw.split("---FLATPAK---")
            const nativeLines = (parts[0] ?? "").split("\n")
            const flatpakLines = (parts[1] ?? "").split("\n")

            for (const line of nativeLines) {
                const pkg = line.trim()
                if (pkg.length > 0) installedSet.add(pkg)
            }
            for (const line of flatpakLines) {
                const pkg = line.trim()
                if (pkg.length > 0) installedSet.add(pkg)
            }

            // Build installed map from catalog entries
            const result = {}
            for (const app of root.catalog) {
                const targets = app.targets ?? {}
                let found = false

                // Check native package
                if (targets.pacman && installedSet.has(targets.pacman)) found = true
                if (targets.aur && installedSet.has(targets.aur)) found = true
                if (targets.xbps && installedSet.has(targets.xbps)) found = true
                if (targets.apt && installedSet.has(targets.apt)) found = true
                if (targets.dnf && installedSet.has(targets.dnf)) found = true
                if (targets.moss && installedSet.has(targets.moss)) found = true
                if (targets.flatpak && installedSet.has(targets.flatpak)) found = true

                result[app.id] = found
            }
            root.installedPackages = result
        }
    }

    // ─── Install / Remove ──────────────────────────────────────────

    function _safeTerminal(): string {
        const configured = (Config.options?.apps?.terminal ?? "kitty").trim()
        if (configured.length === 0) return "kitty"
        if (!/^[A-Za-z0-9._+-]+$/.test(configured)) return "kitty"
        return configured
    }

    function _runTerminalAction(action: string, manager: string, pkg: string): void {
        const command = [Directories.inir, "__package-terminal", action, manager, pkg]
        const terminal = root._safeTerminal()
        if (terminal === "wezterm") {
            ShellExec.execDetachedArgs([terminal, "start", "--always-new-process", "--", ...command], "Run catalog action")
            return
        }
        ShellExec.execDetachedArgs([terminal, "-e", ...command], "Run catalog action")
    }

    function _getInstallTarget(app: var): var {
        const targets = app.targets ?? {}
        const pm = root._detectedPm

        // Try native package manager first
        if (pm === "pacman" && targets.pacman) return { pm: "pacman", pkg: targets.pacman }
        if (pm === "pacman" && targets.aur && root._aurHelperAvailable) return { pm: root._detectedAurHelper, pkg: targets.aur }
        if (pm === "xbps" && targets.xbps) return { pm: "xbps", pkg: targets.xbps }
        if (pm === "apt" && targets.apt) return { pm: "apt", pkg: targets.apt }
        if (pm === "dnf" && targets.dnf) return { pm: "dnf", pkg: targets.dnf }
        if (pm === "moss" && targets.moss) return { pm: "moss", pkg: targets.moss }

        // Flatpak fallback
        if (root._flatpakAvailable && targets.flatpak) return { pm: "flatpak", pkg: targets.flatpak }

        // AUR fallback if on pacman but package is AUR-only
        if (pm === "pacman" && targets.aur && !root._aurHelperAvailable) return { pm: "aur-missing", pkg: targets.aur }

        return null
    }

    function installApp(appId: string): bool {
        const app = root.catalog.find(a => a.id === appId)
        if (!app) return false

        const target = root._getInstallTarget(app)
        if (!target) {
            Quickshell.execDetached(["notify-send",
                Translation.tr("Software"),
                Translation.tr("No package available for your system"),
                "-a", "iNiR"])
            return false
        }

        if (target.pm === "aur-missing") {
            Quickshell.execDetached(["notify-send", Translation.tr("Software"),
                Translation.tr("This package requires an AUR helper (yay or paru)"), "-a", "iNiR"])
            return false
        }
        root._runTerminalAction("install", target.pm, target.pkg)

        // Schedule a re-check after user likely finishes
        _refreshTimer.restart()
        return true
    }

    function removeApp(appId: string): bool {
        const app = root.catalog.find(a => a.id === appId)
        if (!app) return false

        const targets = app.targets ?? {}
        const pm = root._detectedPm

        let manager = pm
        let pkg = pm === "pacman" ? (targets.pacman ?? targets.aur ?? "") : (targets[pm] ?? "")
        if (pkg.length === 0 && root._flatpakAvailable && targets.flatpak) {
            manager = "flatpak"
            pkg = targets.flatpak
        }
        if (pkg.length === 0) return false
        root._runTerminalAction("remove", manager, pkg)
        _refreshTimer.restart()
        return true
    }

    function isInstalled(appId: string): bool {
        return root.installedPackages[appId] ?? false
    }

    function getInstallTarget(app: var): var {
        return root._getInstallTarget(app)
    }

    function getInstallMethod(app: var): string {
        const target = root._getInstallTarget(app)
        if (!target) return ""
        const pm = target.pm ?? ""
        switch (pm) {
            case "pacman": return "pacman"
            case "xbps": return "xbps"
            case "yay": return "aur"
            case "paru": return "aur"
            case "apt": return "apt"
            case "dnf": return "dnf"
            case "flatpak": return "flatpak"
            case "aur-missing": return "aur"
            default: return pm
        }
    }

    function isAvailable(app: var): bool {
        return root._getInstallTarget(app) !== null
    }

    function refresh(): void {
        if (root._detectedPm === "unknown") {
            root._detectPmRaw = ""
            _detectPmProc.running = true
            return
        }
        root._refreshInstalled()
    }

    // Re-check installed status after install/remove (give user time to finish)
    Timer {
        id: _refreshTimer
        interval: 5000
        onTriggered: root._refreshInstalled()
    }

    // ─── IPC ───────────────────────────────────────────────────────

    /// App catalog service. Browse, search, and install curated applications.
    IpcHandler {
        target: "appCatalog"

        /// Refresh the installed-state cache
        function refresh(): string {
            root.refresh()
            return "refreshing installed status"
        }

        /// Filter catalog entries by query
        function search(query: string): string {
            root.searchQuery = query
            return "filter set to: " + query
        }

        /// Install app by catalog ID
        function install(id: string): string {
            const ok = root.installApp(id)
            return ok ? "installing " + id : "failed to install " + id
        }

        /// List catalog apps with install status and descriptions
        function list(): string {
            return root.catalog.map(a => {
                const installed = root.isInstalled(a.id) ? " [installed]" : ""
                return `${a.id}${installed}\t${a.name} — ${a.description}`
            }).join("\n")
        }
    }
}
