pragma Singleton
pragma ComponentBehavior: Bound

import qs
import qs.modules.common
import qs.modules.common.functions
import qs.services
import qs.services.deferred
import QtQuick
import Qt.labs.folderlistmodel
import Quickshell
import Quickshell.Io

/**
 * GlobalActions — Modular action registry for keyboard-driven workflows.
 *
 * Provides a unified, categorized catalog of shell actions that can be:
 * - Searched via the overview launcher (action prefix)
 * - Invoked via IPC: `inir globalActions run <actionId> [args]`
 * - Extended by users via scripts in ~/.config/illogical-impulse/actions/
 *
 * Architecture:
 *   Built-in providers (system, appearance, tools, settings) are defined as
 *   JS arrays inside this singleton. User scripts are loaded from disk.
 *   `allActions` is the merged, sorted list consumed by LauncherSearch and SearchWidget.
 *
 * Each action object: { id, name, description, icon, category, keywords[], execute(args) }
 */
Singleton {
    id: root

    // ── Public API ──────────────────────────────────────────────────────
    readonly property var allActions: _rebuildActions()
    // One switch per installed family, worded by its plugin.json `switch`.
    readonly property var _familySwitches: Plugins.families.filter(id => Plugins.manifests[id]?.switch).map(id => {
        const offer = Plugins.manifests[id].switch
        return {
            id: "switch-family-" + id,
            name: Translation.tr(String(offer.name)),
            description: Translation.tr(String(offer.description ?? "")),
            icon: String(offer.icon ?? "dashboard"),
            category: "settings",
            keywords: Array.from(offer.keywords ?? []),
            execute: () => root.runLauncher(["panelFamily", "set", id])
        }
    })

    // `inir TARGET FUNCTION ARGS...` on this shell (ShellExec.ipc).
    function runLauncher(args): void {
        const words = Array.from(args ?? []).map(String)
        if (words.length >= 2) ShellExec.ipc(words[0], words[1], words.slice(2))
    }

    function applyGlobalStyle(styleId: string): void {
        ThemeService.setGlobalStyle(styleId)
    }

    function fuzzyQuery(query: string): list<var> {
        if (!query || query.trim() === "") return allActions
        const q = query.toLowerCase().trim()
        const scored = allActions.map(action => {
            let score = 0
            const name = (action.name ?? "").toLowerCase()
            const desc = (action.description ?? "").toLowerCase()
            const id = (action.id ?? "").toLowerCase()
            const kw = (action.keywords ?? []).join(" ").toLowerCase()
            // Exact id match
            if (id === q) score += 100
            // Starts with
            if (name.startsWith(q)) score += 60
            if (id.startsWith(q)) score += 50
            // Contains
            if (name.includes(q)) score += 30
            if (desc.includes(q)) score += 15
            if (id.includes(q)) score += 20
            if (kw.includes(q)) score += 10
            // Per-word matching for multi-word queries
            const words = q.split(/\s+/)
            if (words.length > 1) {
                const combined = `${name} ${desc} ${id} ${kw}`
                const matchCount = words.filter(w => combined.includes(w)).length
                score += matchCount * 8
            }
            return { action, score }
        }).filter(item => item.score > 0)
        scored.sort((a, b) => b.score - a.score)
        return scored.map(item => item.action)
    }

    function runById(actionId: string, args: string): bool {
        const action = allActions.find(a => a.id === actionId)
        if (action) {
            action.execute(args ?? "")
            return true
        }
        return false
    }

    function listByCategory(category: string): list<var> {
        if (!category || category === "all") return allActions
        return allActions.filter(a => a.category === category)
    }

    readonly property list<string> categories: [
        "system", "appearance", "tools", "settings", "media", "setup", "custom"
    ]

    // ── IPC ─────────────────────────────────────────────────────────────
    /// Command palette / action registry. Search and execute shell actions from scripts or keybinds.
    ///
    /// Categories: `system`, `appearance`, `tools`, `media`, `settings`, `custom`.
    ///
    /// ```kdl
    /// Super+Slash { spawn "inir" "globalActions" "open"; }
    /// Super+M { spawn "inir" "globalActions" "run" "toggle-mute"; }
    /// ```
    IpcHandler {
        target: "globalActions"

        /// Execute action by ID (e.g. `toggle-mute`, `install-package vim`)
        function run(actionId: string): string {
            if (root.runById(actionId, ""))
                return "ok"
            return "error: action not found: " + actionId
        }

        /// Execute an action by ID with its arguments as one string (e.g. `install-package` with `vim`)
        function runWithArgs(actionId: string, args: string): string {
            if (root.runById(actionId, args ?? ""))
                return "ok"
            return "error: action not found: " + actionId
        }

        /// List all actions, optionally filtered by category
        function list(category: string): string {
            const actions = root.listByCategory(category ?? "all")
            return actions.map(a => `${a.id}\t${a.category}\t${a.name}`).join("\n")
        }

        /// Fuzzy search actions by name/description/keywords
        function search(query: string): string {
            const results = root.fuzzyQuery(query ?? "")
            return results.map(a => `${a.id}\t${a.category}\t${a.name}`).join("\n")
        }

        /// Open the overview in action mode
        function open(): void {
            root.runLauncher(["overview", "actionOpen"])
        }
    }

    function record(how: var): void {
        Quickshell.execDetached(Directories.recordCommand.concat(how))
        RecorderStatus.scheduleQuickCheck()
    }
    /// Record the screen without choosing anything first: one key starts it and the same key stops it.
    ///
    /// The video goes to the folder, and has the quality and the sound, chosen in Settings. To record only a part of
    /// the screen use `inir region recordWithSound`.
    ///
    /// ```kdl
    /// Mod+Alt+R { spawn "inir" "record" "toggle"; }
    /// ```
    IpcHandler {
        target: "record"

        /// Record the whole screen with sound, or stop the recording that is running
        function toggle(): string { return RecorderStatus.isRecording ? stop() : start() }
        /// Record the whole screen with sound
        function start(): string {
            if (RecorderStatus.isRecording) return "already recording"
            root.record(["--fullscreen", "--sound"])
            return "recording"
        }
        /// Record the whole screen without sound
        function silent(): string {
            if (RecorderStatus.isRecording) return "already recording"
            root.record(["--fullscreen"])
            return "recording"
        }
        /// Stop the recording and save it
        function stop(): string {
            if (!RecorderStatus.isRecording) return "not recording"
            root.record(["--stop"])
            return "saved"
        }
        /// Say whether the screen is being recorded, and for how many seconds
        function status(): string { return RecorderStatus.isRecording ? "recording " + RecorderStatus.elapsedSeconds : "idle" }
    }

    // ── Built-in Providers ──────────────────────────────────────────────

    // SYSTEM: WiFi, Bluetooth, Night Light, Game Mode, DND, Lock, Session
    readonly property var _systemActions: [
        {
            id: "toggle-wifi",
            name: Translation.tr("Toggle WiFi"),
            description: Translation.tr("Enable or disable WiFi"),
            icon: "wifi",
            category: "system",
            keywords: ["network", "wireless", "internet", "wifi"],
            execute: () => { Network.toggleWifi() }
        },
        {
            id: "toggle-bluetooth",
            name: Translation.tr("Toggle Bluetooth"),
            description: Translation.tr("Open Bluetooth manager"),
            icon: "bluetooth",
            category: "system",
            keywords: ["bt", "wireless", "devices"],
            execute: () => {
                AppLauncher.launch("bluetooth")
            }
        },
        {
            id: "toggle-nightlight",
            name: Translation.tr("Toggle Night Light"),
            description: Translation.tr("Toggle blue light filter"),
            icon: "nightlight",
            category: "system",
            keywords: ["night", "light", "blue", "filter", "hyprsunset", "redshift"],
            execute: () => { Hyprsunset.toggle() }
        },
        {
            id: "toggle-gamemode",
            name: Translation.tr("Toggle Game Mode"),
            description: Translation.tr("Enable or disable game mode"),
            icon: "sports_esports",
            category: "system",
            keywords: ["game", "performance", "fps"],
            execute: () => { GameMode.toggle() }
        },
        {
            id: "toggle-dnd",
            name: Translation.tr("Toggle Do Not Disturb"),
            description: Translation.tr("Silence notifications"),
            icon: "do_not_disturb_on",
            category: "system",
            keywords: ["dnd", "silent", "notifications", "quiet", "mute"],
            execute: () => { Notifications.toggleSilent() }
        },
        {
            id: "lock-screen",
            name: Translation.tr("Lock Screen"),
            description: Translation.tr("Lock the screen"),
            icon: "lock",
            category: "system",
            keywords: ["lock", "security", "screen"],
            execute: () => {
                root.runLauncher(["lock", "activate"])
            }
        },
        {
            id: "open-session",
            name: Translation.tr("Session Menu"),
            description: Translation.tr("Power off, reboot, logout, suspend"),
            icon: "power_settings_new",
            category: "system",
            keywords: ["power", "shutdown", "reboot", "logout", "suspend", "session"],
            execute: () => {
                root.runLauncher(["session", "open"])
            }
        },
        {
            id: "open-settings",
            name: Translation.tr("Open Settings"),
            description: Translation.tr("Open the shell settings panel"),
            icon: "settings",
            category: "system",
            keywords: ["settings", "config", "preferences", "configure"],
            execute: () => { GlobalStates.openSettings() }
        },
        {
            id: "toggle-dashboard",
            name: Translation.tr("Dashboard"),
            description: Translation.tr("Open the welcome hub: clock, notifications, media, agenda and more"),
            icon: "space_dashboard",
            category: "system",
            keywords: ["dashboard", "hub", "home", "welcome", "widgets", "overview"],
            execute: () => { GlobalStates.dashboardOpen = !GlobalStates.dashboardOpen }
        },
        {
            id: "open-network-settings",
            name: Translation.tr("Network Settings"),
            description: Translation.tr("Open network connection manager"),
            icon: "lan",
            category: "system",
            keywords: ["network", "wifi", "ethernet", "connection", "nm"],
            execute: () => {
                AppLauncher.launchNetworkSettings(Network.ethernet)
            }
        },
        {
            id: "open-volume-mixer",
            name: Translation.tr("Volume Mixer"),
            description: Translation.tr("Open the system volume mixer"),
            icon: "tune",
            category: "system",
            keywords: ["audio", "sound", "volume", "mixer", "pavucontrol"],
            execute: () => {
                AppLauncher.launch("volumeMixer")
            }
        },
        {
            id: "open-task-manager",
            name: Translation.tr("Task Manager"),
            description: Translation.tr("Open system monitor"),
            icon: "monitoring",
            category: "system",
            keywords: ["task", "process", "monitor", "cpu", "ram", "htop"],
            execute: () => {
                AppLauncher.launch("taskManager")
            }
        },
    ]

    // APPEARANCE: Theme, Dark/Light, Wallpaper, Accent Color, Style
    readonly property var _appearanceActions: [
        {
            id: "dark-mode",
            name: Translation.tr("Switch to Dark Mode"),
            description: Translation.tr("Apply dark color scheme"),
            icon: "dark_mode",
            category: "appearance",
            keywords: ["dark", "theme", "night", "mode"],
            execute: () => MaterialThemeLoader.setDarkMode(true)
        },
        {
            id: "light-mode",
            name: Translation.tr("Switch to Light Mode"),
            description: Translation.tr("Apply light color scheme"),
            icon: "light_mode",
            category: "appearance",
            keywords: ["light", "theme", "day", "mode"],
            execute: () => MaterialThemeLoader.setDarkMode(false)
        },
        {
            id: "accent-color",
            name: Translation.tr("Change Accent Color"),
            description: Translation.tr("Set a custom accent color (pass hex code as argument)"),
            icon: "palette",
            category: "appearance",
            keywords: ["accent", "color", "tint", "hue"],
            execute: args => {
                Quickshell.execDetached([...Directories.wallpaperSwitchCommand, "--noswitch", "--color", ...(args !== '' ? [`${args}`] : [])])
            }
        },
        {
            id: "change-wallpaper",
            name: Translation.tr("Change Wallpaper (Grid)"),
            description: Translation.tr("Open the grid wallpaper selector"),
            icon: "wallpaper",
            category: "appearance",
            keywords: ["wallpaper", "background", "wall", "image", "grid"],
            execute: () => {
                root.runLauncher(["coverflowSelector", "close"])
                root.runLauncher(["wallpaperSelector", "open"])
            }
        },
        {
            id: "wallpaper-coverflow",
            name: Translation.tr("Change Wallpaper (Coverflow)"),
            description: Translation.tr("Open the coverflow wallpaper selector"),
            icon: "view_carousel",
            category: "appearance",
            keywords: ["wallpaper", "background", "wall", "coverflow", "carousel"],
            execute: () => {
                root.runLauncher(["wallpaperSelector", "close"])
                root.runLauncher(["coverflowSelector", "open"])
            }
        },
        {
            id: "random-wallpaper",
            name: Translation.tr("Random Wallpaper (Konachan)"),
            description: Translation.tr("Set a random wallpaper from Konachan"),
            icon: "casino",
            category: "appearance",
            keywords: ["wallpaper", "random", "konachan"],
            execute: () => {
                Quickshell.execDetached([Directories.inir, "wallpaper", "random", "konachan"])
            }
        },
        {
            id: "style-material",
            name: Translation.tr("Style: Material"),
            description: Translation.tr("Switch to Material style"),
            icon: "format_paint",
            category: "appearance",
            keywords: ["style", "material", "theme"],
            execute: () => { root.applyGlobalStyle("material") }
        },
        {
            id: "style-cards",
            name: Translation.tr("Style: Cards"),
            description: Translation.tr("Switch to Cards style"),
            icon: "dashboard",
            category: "appearance",
            keywords: ["style", "cards", "theme"],
            execute: () => { root.applyGlobalStyle("cards") }
        },
        {
            id: "style-aurora",
            name: Translation.tr("Style: Aurora"),
            description: Translation.tr("Switch to Aurora style"),
            icon: "auto_awesome",
            category: "appearance",
            keywords: ["style", "aurora", "theme", "blur"],
            execute: () => { root.applyGlobalStyle("aurora") }
        },
        {
            id: "style-liquid",
            name: Translation.tr("Style: Liquid"),
            description: Translation.tr("Switch to Liquid style"),
            icon: "diamond",
            category: "appearance",
            keywords: ["style", "liquid", "theme", "glass", "refraction", "lens"],
            execute: () => { root.applyGlobalStyle("liquid") }
        },
        {
            id: "style-inir",
            name: Translation.tr("Style: iNiR"),
            description: Translation.tr("Switch to iNiR style"),
            icon: "terminal",
            category: "appearance",
            keywords: ["style", "inir", "theme"],
            execute: () => { root.applyGlobalStyle("inir") }
        },
        {
            id: "style-angel",
            name: Translation.tr("Style: Angel"),
            description: Translation.tr("Switch to Angel style"),
            icon: "stars",
            category: "appearance",
            keywords: ["style", "angel", "theme", "glass"],
            execute: () => { root.applyGlobalStyle("angel") }
        },
        {
            id: "style-regalia",
            name: Translation.tr("Style: Regalia"),
            description: Translation.tr("Switch to Regalia style"),
            icon: "event_seat",
            category: "appearance",
            keywords: ["style", "regalia", "secretlab", "ti", "tiles", "ivory", "gold", "black", "theme"],
            execute: () => { root.applyGlobalStyle("regalia") }
        },
        {
            id: "style-zzz",
            name: Translation.tr("Style: ZZZ"),
            description: Translation.tr("Switch to ZZZ style"),
            icon: "bolt",
            category: "appearance",
            keywords: ["style", "zzz", "zenless", "theme", "yellow", "hazard"],
            execute: () => { root.applyGlobalStyle("zzz") }
        },
        {
            id: "style-editorial",
            name: Translation.tr("Style: Editorial"),
            description: Translation.tr("Paper surfaces, expressive typography and floral accents"),
            icon: "auto_stories",
            category: "appearance",
            keywords: ["style", "editorial", "paper", "serif", "flower", "poster"],
            execute: () => { root.applyGlobalStyle("editorial") }
        },
        {
            id: "style-cookie",
            name: Translation.tr("Style: Cookie Shapes"),
            description: Translation.tr("Switch to Cookie Shapes style"),
            icon: "cookie",
            category: "appearance",
            keywords: ["style", "cookie", "shapes", "theme", "expressive", "morph"],
            execute: () => { root.applyGlobalStyle("cookie") }
        },
    ]

    // TOOLS: Screenshot, Screen Record, Color Picker, Clipboard
    readonly property var _toolActions: [
        {
            id: "screenshot",
            name: Translation.tr("Take Screenshot"),
            description: Translation.tr("Capture a region of the screen"),
            icon: "screenshot_region",
            category: "tools",
            keywords: ["screenshot", "snip", "capture", "screen", "region"],
            execute: () => {
                root.runLauncher(["region", "screenshot"])
            }
        },
        {
            id: "color-picker",
            name: Translation.tr("Color Picker"),
            description: Translation.tr("Pick a color from the screen"),
            icon: "colorize",
            category: "tools",
            keywords: ["color", "picker", "eyedropper", "hex"],
            execute: () => {
                ShellExec.execDetachedArgs(["hyprpicker", "-a"], "Pick color")
            }
        },
        {
            id: "screen-record",
            name: Translation.tr("Record the screen"),
            description: Translation.tr("Start or stop fullscreen recording with the configured audio profile"),
            icon: "videocam",
            category: "tools",
            keywords: ["record", "screen", "video", "capture", "gpu-screen-recorder", "audio", "microphone", "mic"],
            execute: () => {
                root.record(RecorderStatus.isRecording ? ["--stop"] : ["--fullscreen", "--sound"])
            }
        },
        {
            id: "open-clipboard",
            name: Translation.tr("Clipboard History"),
            description: Translation.tr("Open clipboard history manager"),
            icon: "content_paste",
            category: "tools",
            keywords: ["clipboard", "paste", "history", "cliphist", "copy"],
            execute: () => {
                root.runLauncher(["clipboard", "open"])
            }
        },
        {
            id: "music-recognition",
            name: Translation.tr("Recognize Music"),
            description: Translation.tr("Identify the currently playing song"),
            icon: "music_note",
            category: "tools",
            keywords: ["shazam", "recognize", "music", "song", "identify", "songrec"],
            execute: () => { SongRec.toggleRunning() }
        },
        {
            id: "open-notepad",
            name: Translation.tr("Open Notepad"),
            description: Translation.tr("Open the quick notepad in the sidebar"),
            icon: "sticky_note_2",
            category: "tools",
            keywords: ["notepad", "notes", "write", "text", "memo"],
            execute: () => {
                const enabledWidgets = Config.family?.sidebar?.right?.enabledWidgets ?? ["calendar", "todo", "notepad", "calculator", "sysmon", "timer"]
                const notepadIndex = Math.max(0, enabledWidgets.indexOf("notepad"))
                GlobalStates.openSidebarRight("")
                if (Persistent?.states?.sidebar?.bottomGroup) {
                    Persistent.states.sidebar.bottomGroup.collapsed = false
                    Persistent.states.sidebar.bottomGroup.tab = notepadIndex
                }
            }
        },
        {
            id: "wipe-clipboard",
            name: Translation.tr("Wipe Clipboard"),
            description: Translation.tr("Clear all clipboard history"),
            icon: "delete_sweep",
            category: "tools",
            keywords: ["clipboard", "clear", "wipe", "history", "cliphist"],
            execute: () => { Cliphist.wipe() }
        },
        {
            id: "superpaste",
            name: Translation.tr("Superpaste"),
            description: Translation.tr("Paste multiple clipboard entries (args: NUM[i] — e.g. 4i for images)"),
            icon: "content_paste_go",
            category: "tools",
            keywords: ["paste", "clipboard", "multi", "superpaste"],
            execute: args => {
                if (!args || !/^(\d+)/.test(args.trim())) {
                    Quickshell.execDetached(["notify-send", Translation.tr("Superpaste"),
                        Translation.tr("Usage: superpaste NUM[i]\nExamples: superpaste 4i (last 4 images), superpaste 7 (last 7 entries)"),
                        "-a", "Shell"])
                    return
                }
                const match = /^(?:(\d+)(i)?)/.exec(args.trim())
                const count = match[1] ? parseInt(match[1]) : 1
                const isImage = !!match[2]
                Cliphist.superpaste(count, isImage)
            }
        },
        {
            id: "todo",
            name: Translation.tr("Add Todo"),
            description: Translation.tr("Add a task to the todo list (pass task text as argument)"),
            icon: "checklist",
            category: "tools",
            keywords: ["todo", "task", "add", "note", "reminder"],
            execute: args => {
                if (!args || args.trim() === "") {
                    Quickshell.execDetached(["notify-send", Translation.tr("Add Todo"),
                        Translation.tr("Usage: todo <task description>"), "-a", "Shell"])
                    return
                }
                Todo.addTask(args.trim())
                Quickshell.execDetached(["notify-send", Translation.tr("Todo Added"),
                    args.trim(), "-a", "Shell", "-i", "checkbox-checked-symbolic"])
            }
        },
        {
            id: "open-cheatsheet",
            name: Translation.tr("Keyboard Shortcuts"),
            description: Translation.tr("Show keyboard shortcut cheatsheet"),
            icon: "keyboard",
            category: "tools",
            keywords: ["keyboard", "shortcuts", "cheatsheet", "keybinds", "hotkeys"],
            execute: () => {
                root.runLauncher(["cheatsheet", "open"])
            }
        },
        {
            id: "toggle-crosshair",
            name: Translation.tr("Toggle Crosshair"),
            description: Translation.tr("Show or hide the screen crosshair overlay"),
            icon: "my_location",
            category: "tools",
            keywords: ["crosshair", "aim", "overlay"],
            execute: () => { GlobalStates.crosshairOpen = !GlobalStates.crosshairOpen }
        },
    ]

    // MEDIA: Volume, Mute, Brightness, Playback
    readonly property var _mediaActions: [
        {
            id: "media-play-pause",
            name: Translation.tr("Play / Pause"),
            description: Translation.tr("Toggle media playback"),
            icon: "play_pause",
            category: "media",
            keywords: ["play", "pause", "media", "music", "player", "mpris"],
            execute: () => {
                root.runLauncher(["mpris", "playPause"])
            }
        },
        {
            id: "media-next",
            name: Translation.tr("Next Track"),
            description: Translation.tr("Skip to the next track"),
            icon: "skip_next",
            category: "media",
            keywords: ["next", "skip", "track", "media", "forward"],
            execute: () => {
                root.runLauncher(["mpris", "next"])
            }
        },
        {
            id: "media-previous",
            name: Translation.tr("Previous Track"),
            description: Translation.tr("Go to the previous track"),
            icon: "skip_previous",
            category: "media",
            keywords: ["previous", "back", "track", "media", "rewind"],
            execute: () => {
                root.runLauncher(["mpris", "previous"])
            }
        },
        {
            id: "media-switch-player",
            name: Translation.tr("Switch Player"),
            description: Translation.tr("Switch to the next media player"),
            icon: "swap_horiz",
            category: "media",
            keywords: ["player", "switch", "source", "media", "music", "mpris"],
            execute: () => {
                MprisController.stepPlayer(1)
            }
        },
        {
            id: "toggle-mute",
            name: Translation.tr("Toggle Mute"),
            description: Translation.tr("Mute or unmute audio output"),
            icon: "volume_off",
            category: "media",
            keywords: ["mute", "audio", "sound", "volume", "speaker"],
            execute: () => { Audio.toggleMute() }
        },
        {
            id: "toggle-mic-mute",
            name: Translation.tr("Toggle Microphone Mute"),
            description: Translation.tr("Mute or unmute microphone"),
            icon: "mic_off",
            category: "media",
            keywords: ["mic", "microphone", "mute", "input"],
            execute: () => { Audio.toggleMicMute() }
        },
        {
            id: "volume-up",
            name: Translation.tr("Volume Up"),
            description: Translation.tr("Increase audio volume"),
            icon: "volume_up",
            category: "media",
            keywords: ["volume", "up", "increase", "louder", "audio"],
            execute: () => { Audio.incrementVolume() }
        },
        {
            id: "volume-down",
            name: Translation.tr("Volume Down"),
            description: Translation.tr("Decrease audio volume"),
            icon: "volume_down",
            category: "media",
            keywords: ["volume", "down", "decrease", "quieter", "audio"],
            execute: () => { Audio.decrementVolume() }
        },
        {
            id: "brightness-up",
            name: Translation.tr("Increase Brightness"),
            description: Translation.tr("Increase screen brightness"),
            icon: "brightness_high",
            category: "media",
            keywords: ["brightness", "screen", "display", "increase"],
            execute: () => { Brightness.increaseBrightness() }
        },
        {
            id: "brightness-down",
            name: Translation.tr("Decrease Brightness"),
            description: Translation.tr("Decrease screen brightness"),
            icon: "brightness_low",
            category: "media",
            keywords: ["brightness", "screen", "display", "decrease"],
            execute: () => { Brightness.decreaseBrightness() }
        },
        {
            id: "toggle-easyeffects",
            name: Translation.tr("Toggle EasyEffects"),
            description: Translation.tr("Enable or disable audio effects"),
            icon: "equalizer",
            category: "media",
            keywords: ["easyeffects", "equalizer", "audio", "effects", "eq"],
            execute: () => { EasyEffects.toggle() }
        },
    ]

    // SETTINGS: Quick config toggles
    readonly property var _settingsActions: [
        {
            id: "toggle-bar-autohide",
            name: Translation.tr("Toggle Bar Auto-hide"),
            description: Translation.tr("Toggle the top bar auto-hide behavior"),
            icon: "vertical_align_top",
            category: "settings",
            keywords: ["bar", "autohide", "hide", "panel"],
            // the active family says which of its keys hides its bar (plugin.json settings.barAutoHide)
            execute: () => Plugins.toggleSetting(Plugins.active, "barAutoHide", false)
        },
        {
            id: "toggle-dock",
            name: Translation.tr("Toggle Dock"),
            description: Translation.tr("Enable or disable the dock"),
            icon: "dock_to_bottom",
            category: "settings",
            keywords: ["dock", "taskbar", "bottom", "panel"],
            execute: () => Plugins.toggleSetting(Plugins.active, "dockEnabled", true)
        },
        {
            id: "toggle-animations",
            name: Translation.tr("Toggle Reduced Animations"),
            description: Translation.tr("Enable or disable reduced animations mode"),
            icon: "animation",
            category: "settings",
            keywords: ["animation", "reduce", "performance", "motion"],
            execute: () => {
                const current = Config.options?.performance?.reduceAnimations ?? false
                Config.setNestedValue("performance.reduceAnimations", !current)
            }
        },
        {
            id: "toggle-low-power",
            name: Translation.tr("Toggle Low Power Mode"),
            description: Translation.tr("Toggle low power mode for battery saving"),
            icon: "battery_saver",
            category: "settings",
            keywords: ["power", "battery", "low", "save", "efficiency"],
            execute: () => {
                const current = Config.options?.performance?.lowPower ?? false
                Config.setNestedValue("performance.lowPower", !current)
            }
        },
        {
            id: "toggle-overview",
            name: Translation.tr("Toggle Overview"),
            description: Translation.tr("Open or close the overview"),
            icon: "overview",
            category: "settings",
            keywords: ["overview", "windows", "workspace"],
            execute: () => {
                root.runLauncher(["overview", "toggle"])
            }
        },
        {
            id: "open-sidebar-left",
            name: Translation.tr("Open Left Sidebar"),
            description: Translation.tr("Open the left sidebar"),
            icon: "side_navigation",
            category: "settings",
            keywords: ["sidebar", "left", "panel"],
            execute: () => {
                root.runLauncher(["sidebarLeft", "open"])
            }
        },
        {
            id: "open-sidebar-right",
            name: Translation.tr("Open Right Sidebar"),
            description: Translation.tr("Open the right sidebar"),
            icon: "right_panel_open",
            category: "settings",
            keywords: ["sidebar", "right", "panel"],
            execute: () => {
                root.runLauncher(["sidebarRight", "open"])
            }
        },
        {
            id: "toggle-osk",
            name: Translation.tr("Toggle On-Screen Keyboard"),
            description: Translation.tr("Show or hide the on-screen keyboard"),
            icon: "keyboard",
            category: "settings",
            keywords: ["osk", "keyboard", "onscreen", "virtual"],
            execute: () => {
                root.runLauncher(["osk", "toggle"])
            }
        },
        {
            id: "zoom-in",
            name: Translation.tr("Zoom In"),
            description: Translation.tr("Increase screen zoom level"),
            icon: "zoom_in",
            category: "settings",
            keywords: ["zoom", "in", "magnify", "increase", "accessibility"],
            execute: () => { GlobalStates.screenZoom = Math.min(GlobalStates.screenZoom + 0.4, 3.0) }
        },
        {
            id: "zoom-out",
            name: Translation.tr("Zoom Out"),
            description: Translation.tr("Decrease screen zoom level"),
            icon: "zoom_out",
            category: "settings",
            keywords: ["zoom", "out", "reduce", "decrease", "accessibility"],
            execute: () => { GlobalStates.screenZoom = Math.max(GlobalStates.screenZoom - 0.4, 1.0) }
        },
        {
            id: "zoom-reset",
            name: Translation.tr("Reset Zoom"),
            description: Translation.tr("Reset screen zoom to 100%"),
            icon: "fit_screen",
            category: "settings",
            keywords: ["zoom", "reset", "100", "normal"],
            execute: () => { GlobalStates.screenZoom = 1.0 }
        },
        {
            id: "toggle-control-panel",
            name: Translation.tr("Toggle Quick Settings"),
            description: Translation.tr("Open or close the quick settings panel"),
            icon: "toggle_on",
            category: "system",
            keywords: ["control", "panel", "quick", "settings", "toggles", "wifi", "bluetooth"],
            execute: () => {
                root.runLauncher(["controlPanel", "toggle"])
            }
        },
        {
            id: "toggle-media-controls",
            name: Translation.tr("Toggle Media Controls"),
            description: Translation.tr("Open or close fullscreen media controls"),
            icon: "featured_play_list",
            category: "media",
            keywords: ["media", "controls", "fullscreen", "player", "music", "album"],
            execute: () => {
                root.runLauncher(["mediaControls", "toggle"])
            }
        },
        {
            id: "toggle-tiling",
            name: Translation.tr("Toggle Tiling Overlay"),
            description: Translation.tr("Open or close the tiling layout picker"),
            icon: "grid_on",
            category: "tools",
            keywords: ["tiling", "layout", "grid", "snap", "window", "arrange"],
            execute: () => {
                root.runLauncher(["tiling", "toggle"])
            }
        },
    ]

    // PACKAGES: Run package manager commands through PackageSearch.
    readonly property var _packageActions: [
        {
            id: "install-package",
            name: Translation.tr("Install Package"),
            description: Translation.tr("Install Package"),
            icon: "download",
            category: "system",
            keywords: ["install", "package", "yay", "paru", "pacman", "xbps", "moss", "aur", "setup"],
            execute: args => {
                if (!args || args.trim() === "") {
                    Quickshell.execDetached(["notify-send", Translation.tr("Install Package"),
                        Translation.tr("Usage: install-package <package-name>"),
                        "-a", "Shell"])
                    return
                }
                const pkg = args.trim()
                PackageSearch.installPackage(pkg, true)
            }
        },
        {
            id: "remove-package",
            name: Translation.tr("Remove Package"),
            description: Translation.tr("Remove Package"),
            icon: "delete",
            category: "system",
            keywords: ["remove", "uninstall", "package", "pacman", "xbps", "moss"],
            execute: args => {
                if (!args || args.trim() === "") {
                    Quickshell.execDetached(["notify-send", Translation.tr("Remove Package"),
                        Translation.tr("Usage: remove-package <package-name>"),
                        "-a", "Shell"])
                    return
                }
                const pkg = args.trim()
                PackageSearch.removePackage(pkg)
            }
        },
        {
            id: "update-system",
            name: Translation.tr("Update System"),
            description: Translation.tr("Run a full system update"),
            icon: "system_update_alt",
            category: "system",
            keywords: ["update", "upgrade", "system", "pacman", "yay", "paru", "xbps", "moss"],
            execute: () => { PackageSearch.updateSystem() }
        },
    ]

    // ── SETUP: One-shot recipes auto-discovered from scripts/setup/*.sh ─
    //
    // Maintainers add, edit or remove a script in scripts/setup/; the
    // launcher rebuilds itself reactively. No QML edits required.
    // See scripts/setup/README.md for the @meta header contract and the
    // _scan.sh JSON output format.
    property var _setupTargets: []

    FolderListModel {
        id: setupScriptsFolder
        folder: Qt.resolvedUrl(`file://${Directories.scriptsPath}/setup`)
        nameFilters: ["*.sh"]
        showDirs: false; showHidden: false; sortField: FolderListModel.Name
        onCountChanged: { setupScanner.running = false; setupScanner.running = true }
    }

    Process {
        id: setupScanner
        command: ["bash", `${Directories.scriptsPath}/setup/_scan.sh`]
        stdout: StdioCollector {
            onStreamFinished: {
                try { root._setupTargets = JSON.parse(this.text || "[]") }
                catch (e) { root._setupTargets = [] }
            }
        }
    }

    Component.onCompleted: { setupScanner.running = false; setupScanner.running = true }

    function _safeTerminal(): string {
        const t = (Config.options?.apps?.terminal ?? "kitty").trim()
        return /^[A-Za-z0-9._+-]+$/.test(t) ? t : "kitty"
    }

    function _runSetup(target): void {
        const path = `${Directories.scriptsPath}/setup/${target.slug}.sh`
        const term = root._safeTerminal()
        ShellExec.execDetachedArgs(term === "wezterm"
            ? [term, "start", "--always-new-process", "--", "bash", path]
            : [term, "-e", "bash", path], `Setup ${target.name}`)
        Quickshell.execDetached(["notify-send",
            "-a", "Setup", "-i", target.icon || "download",
            "-h", `string:x-canonical-private-synchronous:setup-${target.slug}`,
            "--", target.name, Translation.tr("Starting setup in terminal…")])
    }

    readonly property var _setupActions: _setupTargets.map(t => {
        const display = t.slug.charAt(0).toUpperCase() + t.slug.slice(1)
        const name = t.name || Translation.tr("Setup %1").arg(display)
        const target = { slug: t.slug, name: name, icon: t.icon || "download" }
        return {
            id: `setup-${t.slug}`,
            name: name,
            description: t.description || Translation.tr("Run the %1 setup recipe").arg(t.slug),
            icon: target.icon,
            category: "setup",
            keywords: ["setup", "install", t.slug].concat(t.keywords ? t.keywords.split(/\s+/) : []),
            execute: () => root._runSetup(target)
        }
    })

    // ── User Script Provider ────────────────────────────────────────────
    property var _userScriptActions: {
        const actions = []
        for (let i = 0; i < userActionsFolder.count; i++) {
            const fileName = userActionsFolder.get(i, "fileName")
            const filePath = userActionsFolder.get(i, "filePath")
            if (fileName && filePath) {
                const actionName = fileName.replace(/\.[^/.]+$/, "")
                const resolvedPath = FileUtils.trimFileProtocol(filePath.toString())
                actions.push({
                    id: `custom-${actionName}`,
                    name: actionName,
                    description: Translation.tr("User script: %1").arg(fileName),
                    icon: "code",
                    category: "custom",
                    keywords: ["custom", "script", "user", actionName],
                    execute: ((path, label) => (args) => {
                        ShellExec.execDetachedArgs([path, ...(args ? args.split(" ") : [])], `Run ${label}`)
                    })(resolvedPath, actionName)
                })
            }
        }
        return actions
    }

    FolderListModel {
        id: userActionsFolder
        folder: Qt.resolvedUrl(Directories.userActions)
        showDirs: false
        showHidden: false
        sortField: FolderListModel.Name
    }

    // What the shell does through its own command (`inir TARGET FUNCTION`), each under a name people look for.
    function _does(id: string, name: string, icon: string, category: string, command: var, keywords: var): var {
        return { id, name: Translation.tr(name), description: "", icon, category, command, keywords, execute: () => root.runLauncher(command) }
    }
    readonly property var _shellActions: [
        root._does("record-silent", "Record the screen without sound", "videocam_off", "tools", ["record", "silent"], ["record", "video", "mute"]),
        root._does("record-region", "Record a region with sound", "screen_record", "tools", ["region", "recordWithSound"], ["record", "video", "area", "part"]),
        root._does("record-region-silent", "Record a region", "screen_record", "tools", ["region", "record"], ["record", "video", "area", "gif"]),
        root._does("screenshot-screen", "Screenshot the screen", "screenshot_monitor", "tools", ["region", "screen"], ["screenshot", "capture", "fullscreen"]),
        root._does("screenshot-window", "Screenshot the window", "select_window", "tools", ["region", "window"], ["screenshot", "capture"]),
        root._does("capture-tools", "Region tools", "screenshot_region", "tools", ["region", "menu"], ["screenshot", "record", "text", "snip"]),
        root._does("copy-text", "Copy text from the screen", "text_fields", "tools", ["region", "ocr"], ["ocr", "read", "text", "image"]),
        root._does("search-region", "Search what is on the screen", "image_search", "tools", ["region", "search"], ["google", "lens", "image"]),
        root._does("pin-region", "Pin a piece of the screen", "push_pin", "tools", ["region", "pin"], ["float", "keep", "reference"]),
        root._does("open-overlay", "iNiR overlay", "widgets", "tools", ["overlay", "toggle"], ["overlay", "crosshair", "fps", "mixer"]),
        root._does("voice-search", "Voice Search", "mic", "tools", ["voiceSearch", "toggle"], ["speak", "dictate", "search"]),
        root._does("pomodoro", "Pomodoro", "timer", "tools", ["timer", "pomodoro"], ["focus", "timer", "work"]),
        root._does("stopwatch", "Stopwatch", "timer", "tools", ["timer", "stopwatch"], ["chronometer", "timer"]),
        root._does("open-launcher", "App launcher", "search", "system", ["search", "toggle"], ["apps", "start", "menu", "run"]),
        root._does("edit-desktop", "Edit the desktop", "edit", "appearance", ["background", "toggleEditMode"], ["widgets", "arrange", "customize"]),
        root._does("next-family", "Next panel style", "style", "appearance", ["panelFamily", "cycle"], ["panel", "design", "switch"]),
        root._does("dark-light", "Swap light and dark", "contrast", "appearance", ["colorMode", "set", "toggle"], ["theme", "night", "scheme"]),
        root._does("wallpaper-next", "Next wallpaper", "wallpaper", "appearance", ["wallpaperSelector", "next"], ["background", "change"]),
        root._does("wallpaper-random", "Random wallpaper", "shuffle", "appearance", ["wallpaperSelector", "random"], ["background", "surprise"]),
        root._does("wallpaper-favorites", "Favorite wallpapers", "favorite", "appearance", ["wallpaperSelector", "browse", "favorites", "-"], ["background", "hearts", "liked"]),
        root._does("wallpaper-online", "Online wallpapers", "travel_explore", "appearance", ["wallpaperSelector", "online", "wallhaven"], ["background", "wallhaven", "web", "download"]),
        root._does("keyboard-layout", "Next keyboard layout", "language", "system", ["keyboard", "switchLayout"], ["language", "input"]),
        root._does("clear-notifications", "Clear notifications", "clear_all", "system", ["notifications", "clearAll"], ["dismiss", "alerts"]),
        root._does("open-vpn", "Choose a VPN", "vpn_key", "system", ["vpn", "open"], ["vpn", "network", "private", "wireguard", "openvpn", "tailscale", "import"]),
        root._does("toggle-vpn", "VPN", "vpn_key", "system", ["vpn", "toggle"], ["network", "private"]),
        root._does("minimize-window", "Minimize", "minimize", "system", ["minimize", "minimize"], ["hide", "window"]),
        root._does("toggle-scratchpad", "Show the scratchpad", "sticky_note_2", "system", ["scratchpad", "toggle"], ["window", "float", "hide"]),
        root._does("undo-last", "Undo", "undo", "settings", ["undo", "undo"], ["revert", "back"])
    ]

    // ── Merge All Providers ─────────────────────────────────────────────
    function _rebuildActions(): list<var> {
        const cfg = Config.options?.search?.globalActions
        let result = []
        if (cfg?.enableSystem ?? true)     result = result.concat(_systemActions)
        if (cfg?.enableAppearance ?? true) result = result.concat(_appearanceActions)
        // The active family's own actions (verb `actions.list`), with its appearance ones.
        const familyActions = GlobalStates.familyVerb("actions", "list")
        if ((cfg?.enableAppearance ?? true) && familyActions) result = result.concat(familyActions() || [])
        if (cfg?.enableTools ?? true)      result = result.concat(_toolActions)
        if (cfg?.enableTools ?? true)      result = result.concat(_shellActions)
        if (cfg?.enableMedia ?? true)      result = result.concat(_mediaActions)
        if (cfg?.enableSettings ?? true)   result = result.concat(_settingsActions, _familySwitches)
        if (cfg?.enablePackages ?? true)   result = result.concat(_packageActions)
        if (cfg?.enableSetup ?? true)      result = result.concat(_setupActions)
        if (cfg?.enableCustom ?? true)     result = result.concat(_userScriptActions)
        return result
    }

    // ── Legacy compatibility: action name → execute mapping ─────────────
    // This bridges the old `searchActions` format used by LauncherSearch/SearchWidget
    // so they can consume GlobalActions without rewriting their result building.
    readonly property var searchActions: {
        return allActions.map(a => ({
            action: a.id,
            name: a.name,
            description: a.description,
            icon: a.icon,
            category: a.category,
            keywords: a.keywords,
            execute: a.execute
        }))
    }
}
