pragma Singleton

import QtQuick
import qs.modules.common
import qs.modules.common.functions
import Quickshell

/**
 * - Eases fuzzy searching for applications by name
 * - Guesses icon name for window class name
 */
Singleton {
    id: root
    property bool sloppySearch: Config.options?.search?.sloppy ?? false
    property real scoreThreshold: 0.65
    property var substitutions: ({
        // IDEs & Editors
        "code-url-handler": "visual-studio-code",
        "Code": "visual-studio-code",
        "code": "visual-studio-code",
        "code-oss": "visual-studio-code",
        "vscodium": "vscodium",
        "zed": "dev.zed.Zed",
        "Zed": "dev.zed.Zed",
        
        // Browsers
        "firefox-esr": "firefox",
        "firefox-developer-edition": "firefox-developer-edition",
        "firefoxdeveloperedition": "firefox-developer-edition",
        "chromium-browser": "chromium",
        "google-chrome-stable": "google-chrome",
        "brave-browser": "brave",
        "Microsoft-edge": "microsoft-edge",
        "microsoft-edge-stable": "microsoft-edge",
        
        // Terminals
        "footclient": "foot",
        "foot-server": "foot",
        "kitty": "kitty",
        "Alacritty": "Alacritty",
        "alacritty": "Alacritty",
        "org.wezfurlong.wezterm": "org.wezfurlong.wezterm",
        "wezterm-gui": "org.wezfurlong.wezterm",
        
        // Media
        "spotify": "spotify",
        "Spotify": "spotify",
        "spotify-launcher": "spotify",
        "vlc": "vlc",
        "mpv": "mpv",
        "io.mpv.Mpv": "mpv",
        
        // Communication
        "discord": "discord",
        "Discord": "discord",
        "WebCord": "webcord",
        "telegram-desktop": "telegram",
        "TelegramDesktop": "telegram",
        "org.telegram.desktop": "telegram",
        "Slack": "slack",
        "slack": "slack",
        "teams-for-linux": "teams",
        "zoom": "Zoom",
        
        // File managers
        "org.gnome.Nautilus": "org.gnome.Nautilus",
        "nautilus": "org.gnome.Nautilus",
        "dolphin": "system-file-manager",
        "org.kde.dolphin": "system-file-manager",
        "thunar": "org.xfce.thunar",
        "Thunar": "org.xfce.thunar",
        "pcmanfm": "system-file-manager",
        "nemo": "nemo",
        
        // System
        "gnome-tweaks": "org.gnome.tweaks",
        "pavucontrol-qt": "pavucontrol",
        "pavucontrol": "multimedia-volume-control",
        "gnome-control-center": "org.gnome.Settings",
        "systemsettings": "systemsettings",
        
        // Office
        "wps": "wps-office2019-kprometheus",
        "wpsoffice": "wps-office2019-kprometheus",
        "libreoffice-writer": "libreoffice-writer",
        "libreoffice-calc": "libreoffice-calc",
        "libreoffice-impress": "libreoffice-impress",
        "libreoffice-startcenter": "libreoffice-startcenter",
        
        // Gaming
        "steam": "steam",
        "Steam": "steam",
        "lutris": "lutris",
        "heroic": "com.heroicgameslauncher.hgl",
        
        // Development
        "jetbrains-idea": "intellij-idea",
        "jetbrains-idea-ce": "idea",
        "jetbrains-pycharm": "pycharm",
        "jetbrains-webstorm": "webstorm",
        "jetbrains-clion": "clion",
        "jetbrains-goland": "goland",
        "jetbrains-rider": "rider",
        "jetbrains-datagrip": "datagrip",
        
        // Electron apps - common patterns
        "obsidian": "obsidian",
        "Obsidian": "obsidian",
        "notion-app": "notion-app",
        "Notion": "notion-app",
        "figma-linux": "figma",
        "Figma": "figma",
        "postman": "postman",
        "Postman": "postman",
        "insomnia": "insomnia",
        "bitwarden": "bitwarden",
        "1password": "1password",
        
        // Others
        "org.gnome.Terminal": "utilities-terminal",
        "gnome-terminal": "utilities-terminal",
        "xdg-desktop-portal-gtk": "preferences-desktop",
        "org.freedesktop.impl.portal.desktop.gtk": "preferences-desktop",
        "polkit-gnome-authentication-agent-1": "dialog-password",
        
        // Quickshell (NoDisplay desktop entry, excluded from DesktopEntries.applications)
        "quickshell": "org.quickshell",

        // YouTube Music (pear launcher)
        "com.github.th_ch.youtube_music": "youtube-music",
        "youtube-music": "youtube-music",
    })
    property var regexSubstitutions: [
        // Steam games
        { "regex": /^steam_app_(\d+)$/, "replace": "steam_icon_$1" },
        { "regex": /^steam_proton/, "replace": "steam" },
        
        // Games
        { "regex": /Minecraft.*/, "replace": "minecraft" },
        { "regex": /^net\.lutris\..*/, "replace": "lutris" },
        
        // JetBrains IDEs
        { "regex": /^jetbrains-(.+)$/, "replace": "$1" },
        
        // Electron apps with random suffixes
        { "regex": /^(discord|slack|teams|zoom).*$/i, "replace": "$1" },
        
        // LibreOffice variants
        { "regex": /^soffice\..*/, "replace": "libreoffice-startcenter" },
        { "regex": /^libreoffice-.*writer.*/, "replace": "libreoffice-writer" },
        { "regex": /^libreoffice-.*calc.*/, "replace": "libreoffice-calc" },
        
        // Flatpak reverse domain
        { "regex": /^org\.mozilla\.firefox$/, "replace": "firefox" },
        { "regex": /^com\.google\.Chrome$/, "replace": "google-chrome" },
        { "regex": /^com\.microsoft\.Edge$/, "replace": "microsoft-edge" },
        { "regex": /^io\.github\.AquariusPower\..+/, "replace": "application-x-executable" },
        
        // Security dialogs
        { "regex": /.*polkit.*/, "replace": "system-lock-screen" },
        { "regex": /gcr.prompter/, "replace": "system-lock-screen" },
        { "regex": /.*authentication.*agent.*/i, "replace": "dialog-password" },
        
        // Portal/XDG dialogs
        { "regex": /xdg-desktop-portal.*/, "replace": "preferences-desktop" },
        { "regex": /org\.freedesktop\.impl\.portal.*/, "replace": "preferences-desktop" },
        
        // Wine/Proton apps
        { "regex": /^wine-.*/, "replace": "wine" },
        { "regex": /^proton-.*/, "replace": "steam" }
    ]

    // Cached - rebuilt with debounce to avoid UI freeze on DesktopEntries updates
    property var _cachedList: []
    property var _cachedPreppedNames: []
    property var _cachedPreppedIcons: []
    // Reverse-lookup maps for matching running windows to desktop entries
    // Key: lowercased startupClass/exec-basename/desktop-id-stem → DesktopEntry
    property var _startupClassMap: ({})
    property var _execBasenameMap: ({})
    property var _desktopIdStemMap: ({})

    // What the theme answered and what was guessed for each name: a miss walks the theme's folders on disk, and lists ask
    // for the same names on every row. Forgotten when the apps or the theme change, new objects so bindings ask again.
    property var _knownIcons: ({})
    property var _guessedIcons: ({})
    readonly property string _iconTheme: IconThemeService.currentTheme
    on_IconThemeChanged: root._forgetIcons()
    function _forgetIcons(): void { root._knownIcons = ({}); root._guessedIcons = ({}) }

    readonly property var list: _cachedList
    readonly property var preppedNames: _cachedPreppedNames
    readonly property var preppedIcons: _cachedPreppedIcons

    QtObject {
        id: internal
        property var rebuildTimer: Timer {
            interval: 500
            onTriggered: root._rebuildCache()
        }
    }

    Connections {
        target: DesktopEntries.applications
        function onValuesChanged() { internal.rebuildTimer.restart() }
    }

    Component.onCompleted: _rebuildCache()

    // How often each app was opened from the shell, by desktop id: what every launcher puts first. Kept on this computer.
    readonly property var uses: Persistent.states?.apps?.uses ?? ({})
    // Every app, the most used first and the rest by name.
    readonly property var byUse: root._used(root.list.map((entry, at) => ({ entry, at, score: 0 })), root.uses).map(item => item.entry)
    function _used(found: var, uses: var): var {
        return found.sort((a, b) => b.score - a.score || (uses[b.entry.id] ?? 0) - (uses[a.entry.id] ?? 0) || a.at - b.at)
    }
    // Counted once the launcher has left: its rows would change places while it closes.
    property var _opened: []
    function _count(id: string): void {
        if (id.length === 0) return
        root._opened.push(id)
        counting.restart()
    }
    Timer { id: counting; interval: 1000; onTriggered: root._writeUses() }
    function _writeUses(): void {
        if (!Persistent.ready) return
        const uses = Object.assign({}, root.uses)
        for (const id of root._opened) uses[id] = (uses[id] ?? 0) + 1
        root._opened = []
        // What was used long ago fades, so the order follows the person and the list stays short.
        if (Object.values(uses).reduce((sum, count) => sum + count, 0) > 400) {
            for (const key of Object.keys(uses)) {
                uses[key] = Math.floor(uses[key] * 0.9)
                if (uses[key] < 1) delete uses[key]
            }
        }
        Persistent.states.apps.uses = uses
    }
    // A family that counted on its own, in its settings, hands over what it had once.
    function adoptUses(path: string): void {
        const old = Config.getNestedValue(path, null) ?? {}
        if (!Persistent.ready || Object.keys(old).length === 0) return
        const uses = Object.assign({}, root.uses)
        for (const id of Object.keys(old)) uses[id] = (uses[id] ?? 0) + (Number(old[id]) || 0)
        Persistent.states.apps.uses = uses
        Config.setNestedValue(path, {})
    }

    function _rebuildCache(): void {
        const entries = Array.from(DesktopEntries.applications.values)
            .sort((a, b) => a.name.localeCompare(b.name))
        _cachedList = entries
        const names = []
        _cachedPreppedIcons = entries.map(a => ({ name: Fuzzy.prepare(`${a.icon} `), entry: a }))

        // Build reverse-lookup maps for matching toplevel appIds to desktop entries.
        // This is how we find icons for AppImages, Electron apps, and other apps whose
        // window appId doesn't match their desktop entry id.
        const scMap = {};
        const ebMap = {};
        const idMap = {};
        for (const entry of entries) {
            // Map by StartupWMClass (case-insensitive)
            const sc = (entry.startupClass ?? "").trim();
            if (sc.length > 0) {
                scMap[sc.toLowerCase()] = entry;
            }

            // Map by executable basename from the parsed command
            let executable = ""
            const cmd = entry.command;
            if (cmd && cmd.length > 0) {
                const execPath = cmd[0] ?? "";
                const basename = execPath.split("/").pop().toLowerCase();
                if (basename.length > 0 && !["bash", "sh", "env", "python", "python3", "java", "electron", "node"].includes(basename)) {
                    executable = basename
                    ebMap[basename] = entry;
                    // Also try without common extensions (.appimage, .AppImage, etc.)
                    const noExt = basename.replace(/\.(appimage|app|bin|exe)$/i, "");
                    if (noExt !== basename && noExt.length > 0) {
                        ebMap[noExt] = entry;
                    }
                }
            }

            // Map by desktop entry id stem (without .desktop suffix, and last segment of reverse-domain)
            const id = (entry.id ?? "").trim();
            const stem = id.replace(/\.desktop$/, "").toLowerCase()
            const fields = [entry.name, entry.unlocalizedName, executable, stem, stem.split(".").pop(),
                entry.genericName, ...Array.from(entry.keywords ?? [])].map(value => String(value ?? "").trim().toLowerCase())
            names.push({ entry, name: Fuzzy.prepare(`${entry.name} `), fields })
            if (id.length > 0) {
                idMap[stem] = entry;
                // Also index the last segment of reverse-domain IDs
                // e.g., "it.mijorus.gearlever" → "gearlever"
                const parts = stem.split(".");
                if (parts.length > 1) {
                    const lastPart = parts[parts.length - 1];
                    if (lastPart.length > 2 && !idMap[lastPart]) {
                        idMap[lastPart] = entry;
                    }
                }
            }
        }
        _cachedPreppedNames = names
        _startupClassMap = scMap;
        _execBasenameMap = ebMap;
        _desktopIdStemMap = idMap;
        root._forgetIcons()
    }

    // The best match first; among equal ones, the app used most.
    function fuzzyQuery(search: string): var { return root._find(search, root.uses) }
    function _find(search: string, uses: var): var {
        const query = search.trim().toLowerCase()
        if (!query || !preppedNames.length) return []

        // Match each app once. A literal match always beats an edit-distance guess,
        // even when the desktop translates the label or appends a description.
        const matches = []
        for (const item of preppedNames) {
            let best = 0
            for (let i = 0; i < item.fields.length; ++i) {
                const field = item.fields[i]
                const at = field.indexOf(query)
                if (at < 0) continue
                const tier = field === query ? 4 : at === 0 ? 3 : /[ ._-]/.test(field[at - 1]) ? 2 : 1
                best = Math.max(best, tier * 10 - Math.min(i, 6))
            }
            if (best) matches.push({ entry: item.entry, at: matches.length, score: best })
        }
        if (!matches.length && !root.sloppySearch) {
            return Fuzzy.go(query, preppedNames, { key: "name", threshold: -10000 })
                .map(result => root._decorateEntry(result.obj.entry))
        }
        if (!matches.length && query.length >= 3 && query.length <= 64) {
            const tolerance = Math.max(1, Math.floor(query.length / 4))
            for (const item of preppedNames) {
                let score = 0
                for (const field of new Set(item.fields.slice(0, 5))) {
                    if (field && Math.abs(field.length - query.length) <= tolerance)
                        score = Math.max(score, Levendist.computeScore(field, query))
                }
                if (score >= root.scoreThreshold) matches.push({ entry: item.entry, at: matches.length, score })
            }
        }
        return root._used(matches, uses).map(item => root._decorateEntry(item.entry))
    }

    function _decorateEntry(entry): var {
        if (!entry) return null
        return {
            id: entry.id ?? "",
            name: entry.name ?? "",
            icon: entry.icon ?? "",
            comment: entry.comment ?? "",
            genericName: entry.genericName ?? "",
            runInTerminal: entry.runInTerminal ?? false,
            command: Array.from(entry.command ?? []),
            originalEntry: entry,
            execute: () => {
                root.launchEntry(entry)
            }
        }
    }

    function launchEntry(entry): bool {
        if (!entry) return false

        const rawEntry = entry.originalEntry ?? entry
        const desktopId = String(entry.id ?? rawEntry?.id ?? "").trim()
        const displayName = String(entry.name ?? rawEntry?.name ?? desktopId).trim()
        root._count(desktopId)
        const workingDirectory = String(entry.workingDirectory ?? rawEntry?.workingDirectory ?? "").trim()

        // Prefer the parsed desktop command so every shell surface shares the
        // same launch environment, transient-scope lifetime and Path= handling.
        const command = Array.from(entry.command ?? rawEntry?.command ?? []).map(arg => String(arg ?? "")).filter(arg => arg.length > 0)
        if (command.length > 0) {
            if (entry.runInTerminal ?? rawEntry?.runInTerminal ?? false) {
                const terminal = String(Config.options?.apps?.terminal ?? "kitty").trim() || "kitty"
                const quotedCommand = command.map(arg => `'${StringUtils.shellSingleQuoteEscape(arg)}'`).join(" ")
                if (terminal === "wezterm") {
                    ShellExec.execCmd(`${terminal} start --always-new-process -- ${quotedCommand}`, workingDirectory)
                } else {
                    ShellExec.execCmd(`${terminal} -e ${quotedCommand}`, workingDirectory)
                }
                return true
            }

            const executable = command[0].split("/").pop().toLowerCase()
            const isVentoyGui = executable === "ventoygui" || executable.startsWith("ventoygui.")
            const hasVentoyFrontend = command.slice(1).some(arg => /^--(gtk[234]|qt[456])$/.test(arg.toLowerCase()))
            const graphicalCommand = isVentoyGui && !hasVentoyFrontend
                ? [command[0], "--qt5", ...command.slice(1)]
                : command
            const launchCommand = (executable === "gparted" || isVentoyGui)
                ? [Directories.inir, "__launch-privileged-gui", ...graphicalCommand]
                : graphicalCommand
            ShellExec.execDetachedArgs(launchCommand,
                displayName.length > 0 ? `Launch ${displayName}` : "",
                workingDirectory)
            return true
        }

        // Real desktop entries stay on ShellExec even when they have no usable
        // command. This avoids falling back to DesktopEntry.execute(), which
        // would inherit Quickshell's frozen/shell-private environment again.
        if (desktopId.length > 0) {
            return ShellExec.launchDesktopEntry(desktopId,
                displayName.length > 0 ? `Launch ${displayName}` : "")
        }

        // Non-desktop search providers can still expose their own callback.
        if (typeof entry.execute === "function") {
            entry.execute()
            return true
        }

        return false
    }

    function launchDesktopAction(entry, action): bool {
        if (!entry || !action) return false

        const command = Array.from(action.command ?? []).map(arg => String(arg ?? "")).filter(arg => arg.length > 0)
        if (command.length > 0) {
            const actionName = String(action.name ?? entry.name ?? "").trim()
            const workingDirectory = String(entry.workingDirectory ?? "").trim()
            ShellExec.execDetachedArgs(command,
                actionName.length > 0 ? `Launch ${actionName}` : "",
                workingDirectory)
            return true
        }

        return false
    }

    function iconExists(iconName) {
        if (!iconName || iconName.length == 0) return false;
        const known = root._knownIcons
        if (known[iconName] === undefined)
            known[iconName] = Quickshell.iconPath(iconName, true).length > 0 && !iconName.includes("image-missing");
        return known[iconName];
    }

    function getReverseDomainNameAppName(str) {
        return str.split('.').slice(-1)[0]
    }

    function getKebabNormalizedAppName(str) {
        return str.toLowerCase().replace(/\s+/g, "-");
    }

    function getUndescoreToKebabAppName(str) {
        return str.toLowerCase().replace(/_/g, "-");
    }

    // Enhanced desktop entry lookup: tries heuristicLookup first, then aggressive
    // normalization for Electron/AppImage apps whose window appId doesn't match
    // their .desktop file (e.g., "@trezor/suite-desktop" → "trezor-suite.desktop").
    function lookupDesktopEntry(appId) {
        if (!appId || appId.length === 0) return null;

        // 1. Quickshell's built-in heuristic (handles simple cases)
        const entry = DesktopEntries.heuristicLookup(appId);
        if (entry) {
            return entry;
        }

        // 2. Direct map lookups (case-insensitive, kebab-normalized)
        const lowered = appId.toLowerCase();
        const kebab = lowered.replace(/\s+/g, "-");
        const direct = _startupClassMap[lowered]
            ?? _execBasenameMap[lowered]
            ?? _desktopIdStemMap[lowered]
            ?? _execBasenameMap[kebab]
            ?? _desktopIdStemMap[kebab];
        if (direct) {
            return direct;
        }

        // 3. Aggressive normalization for scoped/prefixed appIds
        //    "@trezor/suite-desktop" → strip @ → split on / → join with - → strip -desktop suffix
        //    "com.example.app-desktop" → reverse-domain last segment → "app-desktop" → "app"
        const stripped = lowered.replace(/^@/, "");
        const segments = stripped.split("/").filter(s => s.length > 0);

        // Try joining all segments with hyphen: "trezor-suite-desktop"
        if (segments.length > 1) {
            const joined = segments.join("-");
            const joinedNoSuffix = joined.replace(/-(desktop|app|electron|bin)$/, "");
            const candidates = [joined, joinedNoSuffix];
            // Also try reversed segment order: "suite-desktop-trezor" → "suite-trezor"
            if (segments.length === 2) {
                const reversed = segments[1] + "-" + segments[0];
                const reversedNoSuffix = reversed.replace(/-(desktop|app|electron|bin)$/, "");
                candidates.push(reversed, reversedNoSuffix);
            }
            for (const c of candidates) {
                const found = _execBasenameMap[c] ?? _desktopIdStemMap[c] ?? _startupClassMap[c];
                if (found) {
                    return found;
                }
            }
            // Try each segment individually
            for (const seg of segments) {
                const segClean = seg.replace(/-(desktop|app|electron|bin)$/, "");
                const found = _execBasenameMap[seg] ?? _desktopIdStemMap[seg]
                    ?? _execBasenameMap[segClean] ?? _desktopIdStemMap[segClean]
                    ?? _startupClassMap[seg] ?? _startupClassMap[segClean];
                if (found) {
                    return found;
                }
            }
        }

        // 4. Strip common suffixes on the full appId and retry
        const noSuffix = kebab.replace(/-(desktop|app|electron|bin)$/, "");
        if (noSuffix !== kebab) {
            const found = _execBasenameMap[noSuffix] ?? _desktopIdStemMap[noSuffix] ?? _startupClassMap[noSuffix];
            if (found) {
                return found;
            }
        }

        // 5. Token overlap scoring as last resort — extract meaningful tokens from the appId
        //    and score against all desktop entries' names, ids, and exec basenames.
        //    Extension tokens (exe etc.) must not take part: "ZenlessZoneZero.exe" would otherwise
        //    match any entry whose name carries ".exe" and mislabel game streams.
        const tokens = stripped.replace(/[^a-z0-9]+/g, " ").trim().split(/\s+/).filter(t => t.length > 2 && !["exe", "bin", "so", "msi", "dll"].includes(t));
        if (tokens.length > 0) {
            let bestEntry = null;
            let bestScore = 0;
            for (const [key, mapEntry] of Object.entries(_desktopIdStemMap)) {
                const keyTokens = key.replace(/[^a-z0-9]+/g, " ").trim().split(/\s+/);
                let overlap = 0;
                for (const t of tokens) {
                    if (keyTokens.some(kt => kt === t)) overlap++;
                }
                const score = overlap / Math.max(tokens.length, keyTokens.length);
                if (score > bestScore && score >= 0.5) {
                    bestScore = score;
                    bestEntry = mapEntry;
                }
            }
            // Also check startupClassMap tokens
            for (const [key, mapEntry] of Object.entries(_startupClassMap)) {
                const keyTokens = key.replace(/[^a-z0-9]+/g, " ").trim().split(/\s+/);
                let overlap = 0;
                for (const t of tokens) {
                    if (keyTokens.some(kt => kt === t)) overlap++;
                }
                const score = overlap / Math.max(tokens.length, keyTokens.length);
                if (score > bestScore && score >= 0.5) {
                    bestScore = score;
                    bestEntry = mapEntry;
                }
            }
            if (bestEntry) {
                return bestEntry;
            }
        }

        return null;
    }

    // Optional per-window identity rules (Config.options.windows.appIdentityRules).
    // Apps whose windows all report the same app_id (e.g. browser PWA windows)
    // can be grouped and displayed under a different desktop entry. Each rule:
    //   { appIdRegex, titleRegex, desktopId }
    // Both regexes are optional but at least one is required; the first
    // matching rule wins; malformed rules are silently ignored. Empty rules
    // leave every window's identity untouched. The configured desktopId is
    // intentionally not resolved during parsing: desktop entries can load
    // after the first window event.
    // A pure parse bound to the config: nothing is written while a binding
    // evaluates resolveWindowIdentity().
    readonly property var _identityRules: root._parseIdentityRules(Config.options?.windows?.appIdentityRules ?? [])

    function _parseIdentityRules(rules): var {
        const parsed = []
        for (const rule of rules) {
            if (!rule || typeof rule !== "object") continue
            const desktopId = String(rule.desktopId ?? "").trim()
            if (desktopId.length === 0) continue
            const wantsAppIdRe = rule.appIdRegex !== undefined && rule.appIdRegex !== null
                && String(rule.appIdRegex).length > 0
            const wantsTitleRe = rule.titleRegex !== undefined && rule.titleRegex !== null
                && String(rule.titleRegex).length > 0
            if (!wantsAppIdRe && !wantsTitleRe) continue
            let appIdRe = null
            let titleRe = null
            let valid = true
            if (wantsAppIdRe) {
                try { appIdRe = new RegExp(String(rule.appIdRegex), "i") } catch (e) { valid = false }
            }
            if (wantsTitleRe) {
                try { titleRe = new RegExp(String(rule.titleRegex), "i") } catch (e) { valid = false }
            }
            if (!valid) continue
            parsed.push({ appIdRe: appIdRe, titleRe: titleRe, desktopId: desktopId })
        }
        return parsed
    }

    // Resolve the display identity of a running window. Accepts foreign-toplevel
    // handles (appId) and Niri window objects (app_id) alike. Returns the
    // window's reported app_id unless a configured rule remaps it.
    function resolveWindowIdentity(toplevel): string {
        const appId = String(toplevel?.appId ?? toplevel?.app_id ?? "")
        if (appId.length === 0) return appId
        const rules = root._identityRules
        if (rules.length === 0) return appId
        const title = String(toplevel?.title ?? "")
        for (const rule of rules) {
            if (rule.appIdRe && !rule.appIdRe.test(appId)) continue
            if (rule.titleRe && !rule.titleRe.test(title)) continue
            return rule.desktopId
        }
        return appId
    }

    function guessIcon(str) {
        if (!str || str.length == 0) return "image-missing";
        const guessed = root._guessedIcons
        if (guessed[str] === undefined) guessed[str] = root._guessIcon(str) ?? "";
        return guessed[str];
    }

    function _guessIcon(str) {

        // Quickshell's desktop entry lookup
        const entry = DesktopEntries.heuristicLookup(str);
        if (entry) return entry.icon;

        // Prefer the desktop entry's declared icon before any manual aliasing.
        // This keeps app-specific branding (Cursor, Windsurf, Vesktop, etc.)
        // when the window appId can still be matched back to a real desktop file.
        const mapMatch = lookupDesktopEntry(str);
        if (mapMatch?.icon) return mapMatch.icon;

        // Normal substitutions
        if (substitutions[str]) {
            return substitutions[str];
        }
        if (substitutions[str.toLowerCase()]) {
            return substitutions[str.toLowerCase()];
        }

        // Regex substitutions
        for (let i = 0; i < regexSubstitutions.length; i++) {
            const substitution = regexSubstitutions[i];
            const replacedName = str.replace(
                substitution.regex,
                substitution.replace,
            );
            if (replacedName != str) {
                return replacedName;
            }
        }

        // Icon exists -> return as is
        if (iconExists(str)) return str;

        // Simple guesses
        const lowercased = str.toLowerCase();
        if (iconExists(lowercased)) return lowercased;

        const reverseDomainNameAppName = getReverseDomainNameAppName(str);
        if (iconExists(reverseDomainNameAppName)) return reverseDomainNameAppName;

        const lowercasedDomainNameAppName = reverseDomainNameAppName.toLowerCase();
        if (iconExists(lowercasedDomainNameAppName)) return lowercasedDomainNameAppName;

        const kebabNormalizedGuess = getKebabNormalizedAppName(str);
        if (iconExists(kebabNormalizedGuess)) return kebabNormalizedGuess;

        const undescoreToKebabGuess = getUndescoreToKebabAppName(str);
        if (iconExists(undescoreToKebabGuess)) return undescoreToKebabGuess;

        // Reverse-domain icon guess: NoDisplay desktop entries (e.g., org.quickshell)
        // are excluded from DesktopEntries.applications, so lookupDesktopEntry can't
        // find them. But their icons exist in the theme under the full reverse-domain name.
        const reverseDomainPrefixes = ["org.", "com.", "io.", "dev."];
        for (let i = 0; i < reverseDomainPrefixes.length; i++) {
            const candidate = reverseDomainPrefixes[i] + lowercased;
            if (iconExists(candidate)) return candidate;
        }

        // Search in desktop entries
        if (_cachedPreppedIcons.length > 0) {
            const iconSearchResults = Fuzzy.go(str, preppedIcons, {
                all: true,
                key: "name"
            }).map(r => r.obj.entry);
            if (iconSearchResults.length > 0) {
                const guess = iconSearchResults[0].icon
                if (iconExists(guess)) {
                    return guess;
                }
            }
        }

        const nameSearchResults = root._find(str, {});
        if (nameSearchResults.length > 0) {
            const guess = nameSearchResults[0].icon
            if (iconExists(guess)) {
                return guess;
            }
        }


        // Give up: an unknown id is not an icon name, the provider would only warn and paint its checkerboard
        return "";
    }

    // Returns a ready-to-use icon source (handles both icon names and absolute paths)
    function getIconSource(str, fallback): string {
        return root.iconSource([guessIcon(str)], fallback);
    }

    // The source an app's icon draws from: the first candidate (an icon name or a path) the icon theme or the disk has,
    // then the fallback, then the generic app icon, else "" for the caller's own glyph. Never a name the theme lacks:
    // Quickshell hands those to Qt's provider, which paints its magenta and black checkerboard. A pin whose app was
    // gone did that, because callers passed the app's name as the "fallback icon".
    function iconSource(candidates, fallback): string {
        const list = (Array.isArray(candidates) ? candidates : [candidates]).concat([fallback, "application-x-executable"]);
        for (const raw of list) {
            const icon = String(raw ?? "");
            if (!icon.length || icon.includes("image-missing")) continue;
            if (icon.startsWith("/") || icon.startsWith("file://")) return root.resolveIcon(icon, "");
            if (root.iconExists(icon)) return Quickshell.iconPath(icon);
        }
        return "";
    }

    // The name people know an app by. AppImage launchers carry their version in Name ("limusic (1.2.0)"); the
    // version is not the app's name.
    function cleanAppName(name): string {
        return String(name ?? "").replace(/\s*[(\[]v?\d+(\.\d+)+[^)\]]*[)\]]\s*$/i, "").trim();
    }
    function appName(appId): string {
        const id = String(appId ?? "");
        return root.cleanAppName(root.lookupDesktopEntry(id)?.name) || id;
    }

    // Which app an id names, wherever the shell lists one it was handed (a pin, a notification, a sound stream): the
    // desktop entry the first hint matches, the name to show and an icon that draws. Without an entry the hint keeps
    // its own name and only an icon the theme has under that exact name, never a fuzzy look-alike from another app.
    function appIdentity(hints, fallbackIcon): var {
        const list = (Array.isArray(hints) ? hints : [hints]).map(hint => String(hint ?? "").trim()).filter(hint => hint.length > 0);
        let entry = null;
        for (const hint of list) {
            entry = root.lookupDesktopEntry(hint);
            if (entry) break;
        }
        const exact = [];
        for (const hint of list) exact.push(hint, hint.toLowerCase(), root.getReverseDomainNameAppName(hint).toLowerCase());
        return {
            entry: entry,
            installed: entry !== null,
            // "appimagekit_71b8…-limusic" reads limusic; "org.gnome.Nautilus" reads Nautilus.
            name: root.cleanAppName(entry?.name) || root.getReverseDomainNameAppName(String(list[0] ?? "").replace(/^appimagekit_[0-9a-f]+[-_]/i, "")),
            icon: root.iconSource([entry?.icon ?? ""].concat(exact), fallbackIcon)
        };
    }

    // Resolves an icon name/path directly (for when you already have the icon from a DesktopEntry)
    // Now handles broken absolute paths from Electron apps
    // A name the theme lacks goes the way of iconSource (the fallback, then the generic app icon, else ""): handed to
    // Quickshell as name?fallback it logged "Could not load icon" on every draw (Unity Hub's editor entry, 11-07).
    function resolveIcon(iconNameOrPath, fallback): string {
        fallback = fallback ?? "application-x-executable"
        if (!iconNameOrPath) return root.iconSource([], fallback);
        
        // Preserve absolute icon paths; only repair the duplicated Electron
        // resources segment that some apps expose.
        if (iconNameOrPath.startsWith("/") || iconNameOrPath.startsWith("file://")) {
            const path = iconNameOrPath.startsWith("file://") ? iconNameOrPath.substring(7) : iconNameOrPath;

            if (path.includes("/resources/app/resources/")) {
                return "file://" + path.replace("/resources/app/resources/", "/resources/");
            }

            return iconNameOrPath.startsWith("file://") ? iconNameOrPath : "file://" + path;
        }
        
        return root.iconExists(iconNameOrPath) ? Quickshell.iconPath(iconNameOrPath) : root.iconSource([], fallback);
    }
}
