pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Qt.labs.folderlistmodel
import Quickshell
import Quickshell.Io
import qs.modules.common
import "Edid.js" as Edid
import "UmbrielToml.js" as Toml

// What the running compositor can be told, by function, and the one place that tells it. Every family's Settings
// draws from here: a row carries a section and a key of this vocabulary (`comp`, `key`), never a compositor's file
// or option name. has() says whether the compositor in use can do it; what it cannot is not shown.
//   Niri     its own config through inir-accel niri-config (it reloads the file itself).
//   Umbriel  one file Settings owns, config.d/95-settings.toml, included last; Umbriel applies it on save.
//   Rin      its settings service, through `rin msg settings`; Rin applies each write at once and keeps it.
//   Hyprland one file Settings owns, config.d/95-settings.lua, loaded last; `hyprctl reload` applies it.
Singleton {
    id: root

    readonly property string accelRun: Quickshell.shellPath("scripts/lib/accel-run")
    readonly property bool niri: CompositorService.niriNative
    readonly property bool umbriel: CompositorService.isUmbriel
    readonly property bool rin: CompositorService.isRin
    readonly property bool hyprland: CompositorService.isHyprland
    readonly property bool jayActive: CompositorService.isJay
    readonly property bool available: root.niri || root.umbriel || root.rin || root.hyprland || root.jayActive
    readonly property string compositorName: root.niri ? "Niri" : root.umbriel ? "Umbriel" : root.rin ? "Rin" : root.hyprland ? "Hyprland" : root.jayActive ? "Jay" : ""
    readonly property string jayCompatibility: Translation.tr("Jay uses native tiling and separators, not true window gaps or rounded corners. Compositor blur is unavailable; iNiR's own glass and solid materials still work.")
    function openJayControlCenter(): void {
        if (root.jayActive) Quickshell.execDetached(["jay", "control-center"])
    }
    // The arrangements the compositor in use offers, in the shell's words.
    readonly property var layoutModes: root.rin ? ["scrolling", "dwindle", "stacking"] : root.hyprland ? ["dwindle", "master", "scrolling", "monocle"] : ["scrolling", "dwindle", "master", "stacking"]
    // A fullscreen window stays above the Top layer at rest on both; in the overview both draw Top above it (Niri
    // since 25.05), so a surface there never needs Overlay to be seen. The keyboard differs: Niri gives a Top surface
    // the keys in the overview, Umbriel refuses Top the keys while its output has a fullscreen window, overview or not.
    readonly property bool overviewTopTakesKeys: root.niri

    property int revision: 0
    // A section the compositor's file took a write for: a family mirroring one reads it back.
    signal written(string section)
    property string error: ""
    // The file the error is in, to open it from Settings.
    property string errorFile: ""
    property var outputs: []
    property var cursorThemes: []
    property bool hasTouchpad: false
    property bool hasTrackpoint: false
    property bool hasTablet: false
    property bool hasTouch: false
    property bool hasNvidia: false
    // The laptop's own panel, when the machine has one.
    readonly property var builtin: root.outputs.find(entry => /^(eDP|LVDS|DSI)/.test(String(entry.name))) ?? null
    function hardware(kind: string): bool {
        return kind === "tablet" ? root.hasTablet : kind === "touch" ? root.hasTouch : kind === "nvidia" ? root.hasNvidia : kind === "lid" ? root.builtin !== null : true
    }
    property string selectedOutput: ""
    readonly property var output: root.outputs.find(entry => entry.name === root.selectedOutput) ?? root.outputs.find(entry => entry.enabled !== false) ?? root.outputs[0] ?? null
    readonly property var activeOutputs: root.outputs.filter(entry => entry.enabled !== false)

    // A display change waits for Keep; unanswered it goes back.
    property var pending: null
    property int secondsLeft: 0
    readonly property int revertAfter: 15

    // ---- Niri: sections as its config has them ----
    property var data: ({ input: {}, layout: {}, animations: {}, "window-rules": {} })
    // The same sections read from iNiR's own Niri files as shipped (`defaults/niri`), once: what Restore goes back to.
    property var shipped: ({})
    // What the shipped files cannot know: the person's language and their machine. Restore never sends these to "us".
    readonly property var personal: ["input:keyboard.layout", "input:keyboard.variant", "input:keyboard.options", "input:tablet.output", "input:touch.output"]
    property var local: ({})
    property var queue: []
    property var stale: ({ input: true, layout: true, animations: true, "window-rules": true, outputs: true })

    // ---- Umbriel: every included file merged as Umbriel merges them, and the file Settings owns ----
    readonly property string umbrielDir: `${Directories.configPath}/umbriel`
    readonly property string umbrielMain: `${root.umbrielDir}/config.toml`
    readonly property string umbrielOwn: `${root.umbrielDir}/config.d/95-settings.toml`
    property var effective: ({})
    // Every file but Settings' own: what a key goes back to when Settings' line for it is dropped.
    property var below: ({})
    property var own: ({})
    property var schema: ({})
    property var effects: ({ presets: [], pools: [] })
    property bool umbrielRead: false
    // False when the person's config.toml does not include Settings' file: link() adds the line, on their click.
    property bool linked: true
    property var files: ({})
    property var wanted: []

    // ---- Rin: each domain as its settings service reads it (defaults included), and its schema ----
    readonly property var rinDomains: ["rin.windows", "rin.pointer", "rin.animation", "rin.ime", "rin.displays", "rin.appearance"]
    // Rin's screens as its outputs reply gives them; takeRinOutputs() adds what rin.displays says of each.
    property var rinHeads: []
    property var rinData: ({})
    // domain -> key -> its default; "domain/key" -> { min, max }.
    property var rinDefaults: ({})
    property var rinLimits: ({})
    property bool rinRead: false
    property var rinQueue: []
    // The shared vocabulary under Rin. `key` is the one key a row reads, `read` and `write` turn its value into the
    // row's and back (`write` also gets the domain as it stands); `whole` reads the domain and writes several keys; `round` marks a whole number; `only` marks
    // what Niri has no equal for.
    readonly property var rinKeys: ({
        "layout:mode": { domain: "rin.windows", whole: true,
            read: table => table.layout === "floating" ? "stacking" : table.scrolling === false ? "dwindle" : "scrolling",
            write: mode => mode === "stacking" ? { layout: "floating" } : { layout: "tiling", scrolling: mode !== "dwindle" } },
        "layout:gaps": { domain: "rin.windows", key: "gap-inner", round: true },
        "layout:gap-outer": { domain: "rin.windows", key: "gap-outer", round: true, only: true },
        "overview:layout": { domain: "rin.windows", key: "overview-layout", only: true },
        "overview:show-workspaces": { domain: "rin.windows", key: "overview-show-workspaces", only: true },
        "overview:show-labels": { domain: "rin.windows", key: "overview-show-labels", only: true },
        "overview:dim": { domain: "rin.windows", key: "overview-dim", round: true, only: true },
        "overview:scale": { domain: "rin.windows", key: "overview-scale", round: true, only: true },
        "switcher:scale": { domain: "rin.windows", key: "switcher-scale", round: true, only: true },
        "layout:focus-ring.enabled": { domain: "rin.windows", key: "focus-outline" },
        "layout:focus-ring.width": { domain: "rin.windows", key: "focus-outline-width", round: true },
        "layout:stacking.drop-zones": { domain: "rin.windows", key: "snap" },
        "layout:stacking.snap-bar": { domain: "rin.windows", key: "snap-bar", only: true },
        "layout:stacking.snap-assist": { domain: "rin.windows", key: "snap-assist", only: true },
        "layout:stacking.resize-together": { domain: "rin.windows", key: "snap-resize-together", only: true },
        "window-rules:corner-radius": { domain: "rin.windows", key: "corner-radius", round: true },
        "titlebar:shown": { domain: "rin.windows", key: "title-bars", only: true },
        "windows:resize-on-border": { domain: "rin.windows", key: "resize-on-border", only: true },
        "windows:tearing": { domain: "rin.windows", key: "allow-tearing", only: true },
        "input:focus-on-activate": { domain: "rin.windows", key: "focus-on-activate" },
        "blur:enabled": { domain: "rin.appearance", key: "blur" },
        "blur:radius": { domain: "rin.appearance", key: "blur-radius", round: true, only: true },
        "blur:background": { domain: "rin.appearance", key: "background", only: true },
        "blur:liquid-bevel": { domain: "rin.appearance", key: "liquid-bevel", round: true, only: true },
        "blur:liquid-depth": { domain: "rin.appearance", key: "liquid-depth", round: true, only: true },
        "blur:liquid-bulge": { domain: "rin.appearance", key: "liquid-bulge", only: true },
        "blur:liquid-frost": { domain: "rin.appearance", key: "liquid-frost", only: true },
        "blur:liquid-ior": { domain: "rin.appearance", key: "liquid-ior", only: true },
        "blur:liquid-dispersion": { domain: "rin.appearance", key: "liquid-dispersion", only: true },
        "glass:enabled": { domain: "rin.appearance", key: "blur" },
        "glass:blur-radius": { domain: "rin.appearance", key: "blur-radius", round: true, only: true },
        "glass:style": { domain: "rin.appearance", key: "background", only: true },
        "animations:enabled": { domain: "rin.animation", key: "enabled" },
        // Each keyboard layout is a source of its own, with its variant and input method: a layout that stays keeps them.
        "input:keyboard.layout": { domain: "rin.ime", whole: true,
            read: table => (table.sources ?? []).map(source => String(source.layout ?? "")).join(","),
            write: (text, table) => {
                const layouts = String(text).split(",").map(layout => layout.trim()).filter(layout => layout.length > 0)
                const old = table.sources ?? []
                return { sources: (layouts.length > 0 ? layouts : ["us"]).map(layout => old.find(source => source.layout === layout) ?? { layout: layout }) }
            } },
        "input:keyboard.variant": { domain: "rin.ime", whole: true,
            read: table => (table.sources ?? []).map(source => String(source.variant ?? "")).join(",").replace(/,+$/, ""),
            write: (text, table) => {
                const variants = String(text).split(",").map(variant => variant.trim())
                return { sources: (table.sources ?? []).map((source, at) => {
                    const next = Object.assign({}, source)
                    if (variants[at]) next.variant = variants[at]
                    else delete next.variant
                    return next
                }) }
            } },
        "input:keyboard.options": { domain: "rin.ime", key: "keyboard-options" },
        "input:keyboard.numlock": { domain: "rin.ime", key: "numlock" },
        "input:mouse.accel-speed": { domain: "rin.pointer", key: "mouse-speed" },
        "input:mouse.accel-profile": { domain: "rin.pointer", key: "mouse-acceleration" },
        "input:mouse.natural-scroll": { domain: "rin.pointer", key: "mouse-natural-scroll" },
        "input:mouse.left-handed": { domain: "rin.pointer", key: "mouse-left-handed" },
        "input:mouse.middle-emulation": { domain: "rin.pointer", key: "mouse-middle-emulation" },
        "input:touchpad.tap": { domain: "rin.pointer", key: "touchpad-tap" },
        "input:touchpad.natural-scroll": { domain: "rin.pointer", key: "touchpad-natural-scroll" },
        "input:touchpad.accel-speed": { domain: "rin.pointer", key: "touchpad-speed" },
        "input:touchpad.dwt": { domain: "rin.pointer", key: "touchpad-disable-while-typing" },
        "input:touchpad.click-method": { domain: "rin.pointer", key: "touchpad-click-method",
            read: method => method === "fingers" ? "clickfinger" : "button-areas", write: method => method === "clickfinger" ? "fingers" : "areas" },
        "input:touchpad.disabled-on-external-mouse": { domain: "rin.pointer", key: "touchpad-used",
            read: used => used === "no-mouse", write: off => off ? "no-mouse" : "always" },
        // Unset, Rin takes the theme it started with, which it hands on to everything as XCURSOR_THEME.
        "input:cursor.xcursor-theme": { domain: "rin.pointer", key: "cursor-theme",
            read: value => String(value ?? "").length > 0 ? value : Quickshell.env("XCURSOR_THEME") || "default" },
        "input:cursor.xcursor-size": { domain: "rin.pointer", key: "cursor-size", round: true },
        // Hot corners are Rin's keys, not its settings: `corner` names the line of [hot-corners] in binds.d.
        "corners:top-left": { corner: "top-left", only: true },
        "corners:top-right": { corner: "top-right", only: true },
        "corners:bottom-left": { corner: "bottom-left", only: true },
        "corners:bottom-right": { corner: "bottom-right", only: true }
    })
    // One row's value in one of Rin's tables (what it reads, or its defaults).
    function rinValue(entry: var, from: var, spec: var): var {
        const table = from[entry.domain]
        if (!table) return spec.fallback
        const found = entry.whole ? entry.read(table) : table[entry.key]
        if (found === undefined || found === null) return spec.fallback
        return entry.read && !entry.whole ? entry.read(found) : found
    }
    function readRin(): void {
        if (!rinReader.running) rinReader.running = true
        if (Object.keys(root.rinDefaults).length === 0 && !rinDescriber.running) rinDescriber.running = true
    }
    // Rin's keys and hot corners: every *.toml of binds.d in name order, a later file's line over an earlier one's.
    // Settings writes its corners to its own file there, which loads after iNiR's keys (70-inir.toml) and the person's.
    readonly property string rinBindsDir: `${Directories.configPath}/rin/binds.d`
    readonly property string rinBindsOwn: `${root.rinBindsDir}/95-settings.toml`
    // [hot-corners] as Rin runs it, as the files below Settings' give it, and Settings' own lines; in the choices' words.
    property var rinCorners: ({})
    property var rinCornersBelow: ({})
    property var rinCornersOwn: ({})
    // Every file of binds.d that parses, in name order ({ path, text }), and the keys Settings' own file binds: what
    // NiriKeybinds shows and edits on Rin.
    property var rinBindFiles: []
    property var rinOwnBinds: ({})
    property bool rinBindsRead: false
    // A read asked for while one runs follows it: the running one may have started before the last change.
    function readRinBinds(): void {
        if (rinBindsReader.running) rinBindsReader.again = true
        else rinBindsReader.running = true
    }
    function takeRinBinds(text: string): void {
        // Settings' lines in memory are newer than the files while a write runs; its own read follows it.
        if (rinBindsWriter.running) return
        const below = {}, own = {}
        const files = []
        let ownBinds = {}
        for (const chunk of text.split("\n#@@inir-file ").slice(1)) {
            const cut = chunk.indexOf("\n")
            const name = chunk.slice(0, cut < 0 ? chunk.length : cut)
            const body = cut < 0 ? "" : chunk.slice(cut + 1)
            let parsed = null
            // One file that does not parse (an editor's half-written save) and Rin takes none of the folder: it keeps
            // the keys it had, and so does iNiR, saying which file stops it.
            try { parsed = Toml.parse(body) } catch (e) {
                root.error = Translation.tr("%1 does not parse: Rin keeps the keys it had.").arg(name.split("/").pop())
                root.errorFile = name
                return
            }
            files.push({ path: name, text: body })
            const corners = parsed["hot-corners"] ?? {}
            if (name === root.rinBindsOwn) ownBinds = parsed.binds ?? {}
            for (const corner of Object.keys(corners)) (name === root.rinBindsOwn ? own : below)[corner] = root.cornerAction(corners[corner])
        }
        // With no file at all Rin runs its own keys, and its top-left corner opens the overview.
        if (files.length === 0) below["top-left"] = root.cornerAction("overview-toggle")
        root.rinOwnBinds = ownBinds
        root.rinBindFiles = files
        if (root.errorFile.startsWith(root.rinBindsDir + "/")) { root.error = ""; root.errorFile = "" }
        root.rinCornersBelow = below
        root.rinCornersOwn = own
        root.rinCorners = Object.assign({}, below, own)
        root.rinBindsRead = true
        root.forget("corners:")
        root.revision++
    }
    // A key's value in Rin's words: the action, or an inline table with its options ({ action = "…", allow-when-locked = true }).
    function rinBindText(value: var): string {
        if (value === null || typeof value !== "object") return JSON.stringify(String(value ?? ""))
        return "{ " + Object.keys(value).map(name => (/^[A-Za-z0-9_-]+$/.test(name) ? name : JSON.stringify(name)) + " = "
            + (typeof value[name] === "string" ? JSON.stringify(value[name]) : String(value[name]))).join(", ") + " }"
    }
    function rinOwnText(): string {
        const lines = ["# iNiR Settings writes this file: the keys and hot corners changed in Settings. It loads after iNiR's",
            "# keys (70-inir.toml) and yours (90-user.toml); a key or corner set in both follows Settings."]
        const combos = Object.keys(root.rinOwnBinds)
        if (combos.length > 0) lines.push("", "[binds]")
        for (const combo of combos) lines.push(`${JSON.stringify(combo)} = ${root.rinBindText(root.rinOwnBinds[combo])}`)
        const corners = ["top-left", "top-right", "bottom-left", "bottom-right"].filter(corner => corner in root.rinCornersOwn)
        if (corners.length > 0) lines.push("", "[hot-corners]")
        for (const corner of corners) lines.push(`${corner} = ${JSON.stringify(String(root.rinCornersOwn[corner]))}`)
        return lines.join("\n") + "\n"
    }
    function writeRinBinds(): void {
        // What is written shows at once; the read after the write gives the folder as Rin takes it.
        const text = root.rinOwnText()
        root.rinBindFiles = root.rinBindFiles.filter(file => file.path !== root.rinBindsOwn)
            .concat([{ path: root.rinBindsOwn, text: text }]).sort((a, b) => a.path < b.path ? -1 : a.path > b.path ? 1 : 0)
        root.revision++
        if (rinBindsWriter.running) { rinBindsWriter.again = true; return }
        rinBindsWriter.command = ["sh", "-c", root.rinBindsScript, "sh", root.rinBindsDir, text,
            Quickshell.shellPath("defaults/rin/binds.d/70-inir.toml")]
        rinBindsWriter.running = true
    }
    // Once binds.d holds a file, Rin takes the folder as the whole keymap: iNiR's keys go in first, as a login under Rin
    // puts them. Each file is written beside its place and renamed, so Rin never reads half of one.
    readonly property string rinBindsScript: [
        'd="$1"; mkdir -p "$d" || exit 1',
        'if [ -z "$(find "$d" -maxdepth 1 -name "*.toml" ! -name 95-settings.toml -print -quit)" ] && [ -f "$3" ]; then',
        '  install -m 644 "$3" "$d/.70-inir.part" && mv -f "$d/.70-inir.part" "$d/70-inir.toml" || exit 1',
        'fi',
        'printf %s "$2" > "$d/.95-settings.part" && mv -f "$d/.95-settings.part" "$d/95-settings.toml"'
    ].join("\n")
    // Every line of a read answers one domain, in the order asked; a domain that failed leaves what was known.
    function takeRin(text: string, into: var): var {
        const next = Object.assign({}, into)
        const lines = text.trim().split("\n")
        root.rinDomains.forEach((domain, at) => {
            try {
                const parsed = JSON.parse(lines[at] ?? "")
                if (parsed && typeof parsed === "object" && !("error" in parsed)) next[domain] = parsed
            } catch (e) {}
        })
        return next
    }
    function rinNext(): void {
        if (rinWriter.running || root.rinQueue.length === 0) return
        const item = root.rinQueue[0]
        root.rinQueue = root.rinQueue.slice(1)
        rinWriter.item = item
        rinWriter.command = item.reset ? ["rin", "msg", "settings", "reset", item.domain, item.key]
            : ["rin", "msg", "settings", "set", item.domain, item.key, JSON.stringify(item.value)]
        rinWriter.running = true
    }

    // The shared vocabulary under Umbriel. A string is the option's path; `dash` trades Niri's a-b for a_b; `only`
    // marks what Niri has no equal for. Colours are not here: the theme writes Umbriel's.
    readonly property var umbrielKeys: ({
        "layout:gaps": "layout.gap",
        "layout:center-focused-column": { toml: "layout.scrolling.center_focused", dash: true },
        "layout:always-center-single-column": "layout.scrolling.center_underfull_strip",
        "layout:default-column-display": "layout.tabs.default_display",
        "layout:empty-workspace-above-first": "workspaces.empty_above",
        "layout:border.enabled": { toml: "appearance.border_width", read: value => Number(value) > 0, write: value => value ? 2 : 0 },
        "layout:border.width": "appearance.border_width",
        "layout:shadow.enabled": "appearance.shadow.enabled",
        "layout:shadow.softness": "appearance.shadow.softness",
        "layout:overview.zoom": "overview.zoom",
        "window-rules:corner-radius": "appearance.corner_radius",
        "animations:enabled": "animation.enabled",
        "input:workspace-auto-back-and-forth": "workspaces.back_and_forth",
        "input:keyboard.layout": "input.keyboard.layout",
        "input:keyboard.variant": "input.keyboard.variant",
        "input:keyboard.options": "input.keyboard.options",
        "input:keyboard.track-layout": "input.keyboard.track_layout",
        "input:keyboard.repeat-delay": "input.keyboard.repeat_delay",
        "input:keyboard.repeat-rate": "input.keyboard.repeat_rate",
        "input:keyboard.numlock": "input.keyboard.numlock_toggle",
        "input:mod-key": "general.mod_key",
        "input:mouse.accel-speed": "input.mouse.sensitivity",
        "input:mouse.accel-profile": "input.mouse.accel_profile",
        // `device`: what the pointer does with no line anywhere (libinput's own default; Umbriel's schema leaves these to it).
        "input:mouse.natural-scroll": { toml: "input.mouse.natural_scroll", device: false },
        "input:mouse.left-handed": { toml: "input.mouse.left_handed", device: false },
        "input:touchpad.tap": "input.touchpad.tap",
        "input:touchpad.natural-scroll": { toml: "input.touchpad.natural_scroll", device: false },
        "input:touchpad.accel-speed": { toml: "input.touchpad.sensitivity", device: 0 },
        "input:touchpad.dwt": { toml: "input.touchpad.disable_while_typing", device: true },
        "input:touchpad.click-method": { toml: "input.touchpad.click_method", dash: true },
        "input:touchpad.disabled-on-external-mouse": { toml: "input.touchpad.disable_on_external_mouse", device: false },
        "input:cursor.xcursor-theme": "input.cursor.theme",
        "input:cursor.xcursor-size": "input.cursor.size",
        "input:cursor.hide-when-typing": "input.cursor.hide_when_typing",
        "input:focus-follows-mouse": { toml: "input.focus.follows_mouse",
            read: value => value === "sloppy" || value === "always", write: on => on ? "sloppy" : "off" },
        "input:warp-mouse-to-focus": "input.cursor.follows_focus",

        "layout:mode": { toml: "layout.mode", only: true },
        "layout:master.position": { toml: "layout.master.position", only: true },
        "layout:master.share": { toml: "layout.master.default_width_fraction", only: true },
        "layout:master.new-is-master": { toml: "layout.master.new_becomes_master", only: true },
        "layout:dwindle.toward-pointer": { toml: "layout.dwindle.new_toward_cursor", only: true },
        "layout:dwindle.keep-split": { toml: "layout.dwindle.preserve_split", only: true },
        "layout:stacking.drop-zones": { toml: "layout.stacking.drop_zones", only: true },
        "layout:maximize": { toml: "layout.client_maximize", only: true },
        "layout:outer-border.width": { toml: "appearance.outer_border_width", only: true },
        "layout:shadow.offset-x": { toml: "appearance.shadow.offset_x", only: true },
        "layout:shadow.offset-y": { toml: "appearance.shadow.offset_y", only: true },
        "layout:drag-opacity": { toml: "appearance.drag_opacity", only: true },
        "tabs:position": { toml: "appearance.tab_bar.position", only: true },
        "tabs:style": { toml: "appearance.tab_bar.style", only: true },
        "tabs:height": { toml: "appearance.tab_bar.height", only: true },
        "tabs:hide-when-single": { toml: "appearance.tab_bar.hide_when_single", only: true },
        "tabs:middle-click-closes": { toml: "layout.tabs.middle_click_closes", only: true },
        "tabs:scroll-switches": { toml: "layout.tabs.scroll_switches_tabs", only: true },
        "tabs:new-tab": { toml: "layout.tabs.new_tab_position", only: true },
        "titlebar:mode": { toml: "appearance.title_bar.mode", only: true },
        "titlebar:height": { toml: "appearance.title_bar.height", only: true },
        "titlebar:buttons-side": { toml: "appearance.title_bar.button_position", only: true },
        "glass:enabled": { toml: "appearance.blur.enabled", only: true },
        "glass:radius": { toml: "appearance.blur.radius", only: true },
        "glass:passes": { toml: "appearance.blur.passes", only: true },
        "glass:noise": { toml: "appearance.blur.noise", only: true },
        "glass:brightness": { toml: "appearance.blur.brightness", only: true },
        "glass:contrast": { toml: "appearance.blur.contrast", only: true },
        "glass:saturation": { toml: "appearance.blur.saturation", only: true },
        "glass:overview": { toml: "overview.background_blur", only: true },
        "animations:duration": { toml: "animation.duration_ms", only: true },
        "effects:border": { toml: "effects.border", only: true, effect: "border" },
        "effects:window": { toml: "effects.window", only: true, effect: "window" },
        "effects:screen": { toml: "effects.screen", only: true, effect: "screen" },
        "effects:cursor": { toml: "effects.cursor", only: true, effect: "cursor" },
        // How windows open, close and move and workspaces change: the compositor's own styles and its effects in one list
        // (`style` holds the built-in way, `needs` what an effect there asks of its table).
        "animations:open": { toml: "animation.windows_in.effect", only: true, effect: "animation", slot: "open", style: "animation.windows_in.style" },
        "animations:close": { toml: "animation.windows_out.effect", only: true, effect: "animation", slot: "close", style: "animation.windows_out.style" },
        "animations:move": { toml: "animation.windows_move.effect", only: true, effect: "animation", slot: "move" },
        "animations:workspaces": { toml: "animation.workspaces.effect", only: true, effect: "animation", slot: "workspaces", needs: { toml: "animation.workspaces.style", value: "reveal" } },
        "corners:top-left": { toml: "hot_corners.top_left", only: true, corner: true },
        "corners:top-right": { toml: "hot_corners.top_right", only: true, corner: true },
        "corners:bottom-left": { toml: "hot_corners.bottom_left", only: true, corner: true },
        "corners:bottom-right": { toml: "hot_corners.bottom_right", only: true, corner: true },
        "corners:delay": { toml: "hot_corners.top_left.delay_ms", only: true },
        "input:middle-click-paste": { toml: "input.middle_click_paste", only: true },
        "input:cursor.hide-after": { toml: "input.cursor.hide_timeout_ms", only: true },
        "input:focus.hover-raises": { toml: "input.focus.hover_raises", only: true },
        "input:focus-on-activate": { toml: "general.focus_on_activate", only: true },
        "overview:wallpaper": { toml: "overview.workspace_wallpaper", only: true },
        "layout:new-width": { toml: "layout.scrolling.default_extent_fraction", only: true },
        "apps:x11-native": { toml: "general.xwayland_native_resolution", only: true },
        // Room kept free at each edge of every screen, beyond what panels already take.
        "layout:struts.top": { toml: "layout.struts.top", only: true },
        "layout:struts.bottom": { toml: "layout.struts.bottom", only: true },
        "layout:struts.left": { toml: "layout.struts.left", only: true },
        "layout:struts.right": { toml: "layout.struts.right", only: true },
        "windows:dialogs-attached": { toml: "general.attach_modal_dialogs", only: true },
        "windows:restored-maximize": { toml: "general.honor_restored_maximize", only: true },
        "input:cheatsheet": { toml: "general.show_cheatsheet", only: true },
        // `wants`: the hardware a row is about; without it the row is not shown.
        "apps:gpu-sync": { toml: "general.nvidia_sync_workaround", only: true, wants: "nvidia" },
        "input:tablet.output": { toml: "input.tablet.map_to_output", only: true, wants: "tablet", screens: true },
        "input:tablet.follows-focus": { toml: "input.tablet.map_to_focused_output", only: true, wants: "tablet" },
        "input:tablet.left-handed": { toml: "input.tablet.left_handed", only: true, wants: "tablet" },
        "input:touch.output": { toml: "input.touch.map_to_output", only: true, wants: "touch", screens: true },
        // Closing the lid takes the laptop's own screen out of the desktop and opening it brings it back.
        "power:lid-screen-off": { toml: "events.lid_close", only: true, wants: "lid", lid: true }
    })
    // What a hot corner can do, in the shell's words; the value is what the compositor runs. Rin hands `shell` words to
    // iNiR over its socket, so a corner there spawns nothing; its overview is iNiR's own.
    readonly property var cornerActions: root.rin ? [
        { label: "Nothing", value: "", glyph: "block" },
        { label: "Overview", value: "overview-toggle", also: ["toggle-overview", "overview-open", "open-overview"], glyph: "overview_key" },
        { label: "App launcher", value: "shell overview toggle", also: ["spawn inir overview toggle"], glyph: "apps" },
        { label: "Windows", value: "shell taskview toggle", also: ["spawn inir taskview toggle"], glyph: "select_window" },
        { label: "Search", value: "shell search toggle", also: ["spawn inir search toggle"], glyph: "search" },
        { label: "Clipboard", value: "shell clipboard toggle", also: ["spawn inir clipboard toggle"], glyph: "content_paste" },
        { label: "Screenshot", value: "shell region screenshot", also: ["spawn inir region screenshot"], glyph: "screenshot_region" },
        { label: "Power menu", value: "shell session toggle", also: ["spawn inir session toggle"], glyph: "power_settings_new" },
        { label: "Lock", value: "shell lock activate", also: ["spawn inir lock activate"], glyph: "lock" }
    ] : [
        { label: "Nothing", value: "", glyph: "block" },
        { label: "Overview", value: "overview-toggle", also: ["overview-open"], glyph: "overview_key" },
        { label: "App launcher", value: "spawn inir overview toggle", glyph: "apps" },
        { label: "Search", value: "spawn inir search toggle", glyph: "search" },
        { label: "Clipboard", value: "spawn inir clipboard toggle", glyph: "content_paste" },
        { label: "Screenshot", value: "spawn inir region screenshot", glyph: "screenshot_region" },
        { label: "Power menu", value: "spawn inir session toggle", glyph: "power_settings_new" },
        { label: "Lock", value: "spawn inir lock activate", glyph: "lock" }
    ]
    // An action as the corner choices name it: one of their other spellings reads as that choice.
    function cornerAction(action: var): string {
        const text = String(action ?? "").trim()
        return root.cornerActions.find(known => known.value === text || (known.also ?? []).includes(text))?.value ?? text
    }

    // A corner the compositor itself acts on (Niri's overview corner, any of Umbriel's hot corners), in the shell's
    // names (topLeft ...): a shell piece aiming at a corner leaves it free.
    function cornerTaken(outputName: string, corner: string): bool {
        if (root.niri) return NiriService.isOverviewHotCornerActive(outputName, corner)
        if (!root.umbriel && !root.rin) return false
        if (!root.asked) Qt.callLater(root.ask)
        root.revision
        const key = ({ topLeft: "top-left", topRight: "top-right", bottomLeft: "bottom-left", bottomRight: "bottom-right" })[corner]
        if (root.rin) return key !== undefined && String(root.rinCorners[key] ?? "").length > 0
        return key !== undefined && String(root.value({ comp: "corners", key: key, fallback: "" })).length > 0
    }
    // Loaded, it does nothing: a surface reading a capability is not asking. Umbriel's files are read once a corner
    // (cornerTaken) or Settings (ensure) asks; the screens are followed only once Settings has.
    property bool asked: false
    property bool settingsAsked: false
    function ask(): void {
        root.asked = true
        if (root.jayActive) { root.jay.load(); return }
        if (root.umbriel && !root.umbrielRead) root.readUmbriel()
        if (root.rin && !root.rinBindsRead) root.readRinBinds()
        if (root.hyprland && !root.hypr.read) root.hypr.load()
    }
    onUmbrielChanged: if (root.asked) root.ask()
    onHyprlandChanged: if (root.asked) root.ask()
    onRinChanged: if (root.asked) root.ask()
    onJayActiveChanged: if (root.asked && root.jayActive) root.ensure()

    function entryOf(section: string, key: string): var {
        const entry = root.umbrielKeys[section + ":" + key]
        return typeof entry === "string" ? { toml: entry } : entry ?? null
    }
    // Can the compositor in use do this? A row asks before it is shown.
    function has(section: string, key: string): bool {
        if (!root.available) return false
        if (section === "jay") { root.revision; return root.jayActive && root.jay.has(key) }
        if (root.jayActive) return section === "display" && root.displayHas(key, false)
        if (section === "display") return root.displayHas(key, false)
        if (root.hyprland) {
            root.revision
            return root.hypr.has(section, key)
        }
        if (root.rin) {
            root.revision
            const rinEntry = root.rinKeys[section + ":" + key]
            if (rinEntry?.corner) return root.rinBindsRead
            return Boolean(rinEntry) && rinEntry.domain in root.rinData
        }
        const entry = root.entryOf(section, key)
        if (root.niri) return !entry?.only && !root.rinKeys[section + ":" + key]?.only
        if (!entry) return false
        root.revision
        if (entry.wants && !root.hardware(entry.wants)) return false
        if (entry.style) return (root.schemaValues[entry.style] ?? []).length > 0
        if (entry.effect) return root.effectChoices(entry.effect, entry.slot ?? "").length > 0
        return true
    }
    function ensure(): void {
        root.asked = true
        root.settingsAsked = true
        if (!root.available) return
        if (root.jayActive) { root.jay.load(); root.jay.readOutputs(); return }
        if (!devices.running) devices.running = true
        if (!cursorReader.running) cursorReader.running = true
        if (root.rin) { root.readRin(); root.readRinBinds(); root.reload(["outputs"]); return }
        if (root.hyprland) { root.hypr.load(); root.reload(["outputs"]); return }
        if (root.niri) { root.reload(Object.keys(root.stale).filter(part => root.stale[part])); return }
        if (!schemaReader.running && Object.keys(root.schema).length === 0) {
            schemaReader.running = true
            effectFinder.running = true
            Quickshell.execDetached(["mkdir", "-p", `${root.umbrielDir}/config.d`])
        }
        root.readUmbriel()
        root.reload(["outputs"])
    }
    Connections {
        target: NiriService
        function onConfigLoadFinished(ok: bool): void {
            if (!ok) return
            for (const part of ["input", "layout", "animations", "window-rules", "outputs"]) root.stale[part] = true
            if (root.niri && root.settingsAsked) staleSettle.restart()
        }
        function onOutputsChanged(): void {
            root.stale.outputs = true
            if (root.settingsAsked) outputsSettle.restart()
        }
    }
    Timer {
        id: staleSettle
        interval: 250
        onTriggered: root.reload(Object.keys(root.stale).filter(part => root.stale[part] && !(writer.running && writer.section === part) && root.queue.every(item => item.section !== part)))
    }
    function reload(parts: var): void {
        if (root.jayActive) {
            if (parts.includes("outputs")) root.jay.readOutputs()
            if (parts.some(part => part !== "outputs")) root.jay.load()
            return
        }
        for (const part of parts) {
            if (root.rin) {
                if (part === "outputs" && !rinOutputsReader.running) rinOutputsReader.running = true
                continue
            }
            if (root.hyprland) {
                if (part === "outputs" && !hyprOutputsReader.running) hyprOutputsReader.running = true
                else if (part !== "outputs") root.hypr.load()
                continue
            }
            if (root.umbriel) {
                if (part === "outputs" && !umbrielState.running) umbrielState.running = true
                else if (part !== "outputs") root.readUmbriel()
                continue
            }
            const reader = ({ input: inputReader, layout: layoutReader, animations: animationsReader, "window-rules": rulesReader, outputs: outputsReader })[part]
            if (reader && !reader.running) { reader.running = true; if (part in root.stale) root.stale[part] = false }
            const factoryReader = ({ input: shippedInput, layout: shippedLayout, animations: shippedAnimations, "window-rules": shippedRules })[part]
            if (factoryReader && !(part in root.shipped) && !factoryReader.running) factoryReader.running = true
        }
    }

    // ---- values ----
    function readPath(spec: var): string {
        return String(spec.read ?? String(spec.key).replace(/-/g, "_"))
    }
    function lookup(section: string, path: string, from: var): var {
        let at = from[section] ?? {}
        for (const part of path.split(".")) {
            if (at === undefined || at === null) return undefined
            at = at[part]
        }
        return at
    }
    function value(spec: var): var {
        root.revision
        if (spec.comp === "jay") return root.jay.value(spec)
        if (spec.comp === "display") return root.displayValue(spec.key)
        const id = spec.comp + ":" + spec.key
        if (id in root.local) return root.local[id]
        if (root.hyprland) return root.hypr.value(spec)
        if (root.rin) {
            const entry = root.rinKeys[id]
            if (entry?.corner) return root.rinCorners[entry.corner] ?? spec.fallback
            return entry ? root.rinValue(entry, root.rinData, spec) : spec.fallback
        }
        if (root.umbriel) {
            const entry = root.entryOf(spec.comp, spec.key)
            return entry ? root.readFrom(root.effective, entry, spec) : spec.fallback
        }
        const found = root.lookup(spec.comp, root.readPath(spec), root.data)
        return found === undefined ? spec.fallback : found
    }
    // What a row reads with nothing set in Settings, so a row knows when it left it and Restore puts it back: under
    // Umbriel the files below Settings' own and Umbriel's defaults, under Niri iNiR's own files as shipped.
    function factory(spec: var): var {
        root.revision
        if (spec.comp === "jay") return root.jay.factory(spec)
        if (spec.comp === "display") return undefined
        if (root.hyprland) return root.hypr.factory(spec)
        if (root.rin) {
            const entry = root.rinKeys[spec.comp + ":" + spec.key]
            if (entry?.corner) return root.rinBindsRead ? root.rinCornersBelow[entry.corner] ?? "" : undefined
            return entry && entry.domain in root.rinDefaults ? root.rinValue(entry, root.rinDefaults, spec) : undefined
        }
        if (root.niri) {
            if (!(spec.comp in root.shipped) || root.personal.includes(spec.comp + ":" + spec.key)) return undefined
            const found = root.lookup(spec.comp, root.readPath(spec), root.shipped)
            return found === undefined ? spec.fallback : found
        }
        if (!root.umbriel || !root.umbrielRead) return undefined
        const entry = root.entryOf(spec.comp, spec.key)
        return entry ? root.readFrom(root.below, entry, spec) : undefined
    }
    // One row's value in one of Umbriel's tables, Umbriel's own default under it.
    function readFrom(table: var, entry: var, spec: var): var {
        if (entry.corner) {
            const corner = Toml.get(table, entry.toml.split(".")) ?? {}
            if (corner.enabled !== true) return ""
            const action = String(corner.action ?? "")
            return root.cornerActions.find(known => (known.also ?? []).includes(action))?.value ?? action
        }
        if (entry.style) {
            const effect = String(Toml.get(table, entry.toml.split(".")) ?? root.schema[entry.toml] ?? "")
            return effect.length > 0 ? effect : "style:" + String(Toml.get(table, entry.style.split(".")) ?? root.schema[entry.style] ?? "")
        }
        let found = Toml.get(table, entry.toml.split("."))
        if (entry.lid) return String(found ?? "").includes("output-disable")
        if (found === undefined) found = root.schema[entry.toml]
        if (found === undefined) found = entry.device
        if (found === undefined || found === null) return spec.fallback
        if (entry.read) return entry.read(found)
        return entry.dash && typeof found === "string" ? found.replace(/_/g, "-") : found
    }
    function set(spec: var, next: var): void {
        if (spec.comp === "jay" && !root.jayActive) return
        if (root.jayActive && spec.comp !== "display") {
            if (spec.comp === "jay") root.jay.set(spec, next)
            return
        }
        if (spec.comp === "display") { root.applyDisplay(spec.key, next); return }
        const local = Object.assign({}, root.local)
        local[spec.comp + ":" + spec.key] = next
        root.local = local
        root.revision++
        if (root.hyprland) { root.hypr.set(spec, next); return }
        if (root.rin) {
            const entry = root.rinKeys[spec.comp + ":" + spec.key]
            if (!entry) return
            if (entry.corner) {
                // Settings' file keeps only the corners it changed: one put back as the files below have it leaves no line.
                if (!root.rinBindsRead) return
                const own = Object.assign({}, root.rinCornersOwn)
                const wanted = root.cornerAction(next)
                if (wanted === String(root.rinCornersBelow[entry.corner] ?? "")) delete own[entry.corner]
                else own[entry.corner] = wanted
                root.rinCornersOwn = own
                root.rinCorners = Object.assign({}, root.rinCornersBelow, own)
                root.writeRinBinds()
                return
            }
            const written = entry.write ? entry.write(next, root.rinData[entry.domain] ?? ({})) : next
            const values = entry.whole ? Object.assign({}, written) : ({ [entry.key]: written })
            if (entry.round) for (const key of Object.keys(values)) values[key] = Math.round(Number(values[key]))
            const data = Object.assign({}, root.rinData)
            data[entry.domain] = Object.assign({}, data[entry.domain], values)
            root.rinData = data
            const queue = root.rinQueue.filter(item => !(item.domain === entry.domain && item.key in values))
            for (const key of Object.keys(values)) queue.push({ domain: entry.domain, key: key, value: values[key] })
            root.rinQueue = queue
            root.rinNext()
            return
        }
        if (root.umbriel) {
            const entry = root.entryOf(spec.comp, spec.key)
            if (!entry) return
            const path = entry.toml.split(".")
            let made = root.own
            if (entry.corner) {
                // A corner put back as the files below have it leaves no line of its own.
                const under = Toml.get(root.below, path) ?? {}
                const wantedAction = String(next)
                const same = wantedAction.length === 0 ? under.enabled !== true : under.enabled === true && String(under.action ?? "") === wantedAction
                if (same) made = Toml.set(made, path, undefined)
                else {
                    made = Toml.set(made, path.concat(["enabled"]), wantedAction.length > 0)
                    made = Toml.set(made, path.concat(["action"]), wantedAction.length > 0 ? wantedAction : undefined)
                }
            } else if (entry.effect) {
                // A built-in style clears the effect; an effect leaves the style under it, which it replaces while it runs.
                const wanted = String(next)
                const styled = wanted.startsWith("style:")
                made = root.ownLine(made, entry.toml, styled ? "" : wanted)
                if (styled && entry.style) made = root.ownLine(made, entry.style, wanted.slice(6))
                if (entry.needs) made = root.ownLine(made, entry.needs.toml, wanted.length > 0 ? entry.needs.value : undefined)
                made = root.withEffectFiles(made)
            } else if (entry.lid) {
                const panel = root.builtin?.name ?? ""
                const on = next === true && panel.length > 0
                made = Toml.set(made, ["events", "lid_close"], on ? `umbriel msg output-disable ${panel}` : undefined)
                made = Toml.set(made, ["events", "lid_open"], on ? `umbriel msg output-enable ${panel}` : undefined)
            } else if (spec.key === "delay" && spec.comp === "corners") {
                const delay = Math.round(Number(next))
                for (const corner of ["top_left", "top_right", "bottom_left", "bottom_right"]) {
                    const at = ["hot_corners", corner, "delay_ms"]
                    const under = Toml.get(root.below, at) ?? root.schema[at.join(".")]
                    made = Toml.set(made, at, root.same(under, delay) ? undefined : delay)
                }
            } else {
                let written = entry.write ? entry.write(next) : entry.dash && typeof next === "string" ? next.replace(/-/g, "_") : next
                const kind = root.schemaKinds[entry.toml]
                if (kind === "int") written = Math.round(Number(written))
                else if (kind === "float") written = Number(written)
                // A value outside what the compositor takes would make it refuse the whole file.
                const range = root.schemaLimits[entry.toml]
                if (range && typeof written === "number") written = Math.max(range.min, Math.min(range.max, written))
                // Put back to what the files below (or Umbriel, or the device) give, the line goes: the file keeps only
                // changes. Compared as written and as the row reads it (a click method the device picks reads as the row's).
                const under = Toml.get(root.below, path) ?? root.schema[entry.toml] ?? entry.device
                const plain = root.same(under, written) || root.same(root.readFrom(root.below, entry, spec), next)
                made = Toml.set(made, path, plain ? undefined : written)
            }
            root.writeOwn(made)
            // The layout of the workspace in front follows at once; the file decides the ones opened after.
            if (spec.comp === "layout" && spec.key === "mode") Quickshell.execDetached(["umbriel", "msg", "workspace-set-layout", String(next)])
            return
        }
        const written = spec.write ? spec.write(next) : typeof next === "boolean" ? (next ? "on" : "off") : String(next)
        root.queue = root.queue.filter(item => !(item.section === spec.comp && item.key === spec.key)).concat([{ section: spec.comp, key: spec.key, value: written }])
        root.next()
    }
    function same(a: var, b: var): bool {
        if (typeof a === "number" && typeof b === "number") return Math.abs(a - b) < 1e-6
        return a !== undefined && JSON.stringify(a) === JSON.stringify(b)
    }
    function next(): void {
        if (writer.running || root.queue.length === 0) return
        const item = root.queue[0]
        root.queue = root.queue.slice(1)
        writer.section = item.section
        writer.command = [root.accelRun, "niri-config", "set", item.section, item.key, item.value]
        writer.running = true
    }
    function parse(text: string, onValue: var): bool {
        try {
            const parsed = JSON.parse(text)
            if (parsed && parsed.error) { root.error = String(parsed.error); return false }
            onValue(parsed)
            return true
        } catch (e) {
            root.error = String(e)
            return false
        }
    }
    function store(section: string, value: var): void {
        const next = Object.assign({}, root.data)
        next[section] = value ?? {}
        root.data = next
        root.forget(section + ":")
        root.revision++
    }
    function forget(prefix: string): void {
        const local = {}
        for (const id of Object.keys(root.local)) if (prefix.length > 0 && !id.startsWith(prefix)) local[id] = root.local[id]
        root.local = local
    }
    // The limits the compositor itself gives a range, when it says them.
    function limits(spec: var): var {
        if (root.hyprland) return root.hypr.limits(spec)
        if (root.rin) {
            const rinEntry = root.rinKeys[spec.comp + ":" + spec.key]
            return rinEntry ? root.rinLimits[rinEntry.domain + "/" + (rinEntry.limits ?? rinEntry.key)] ?? null : null
        }
        const entry = root.umbriel ? root.entryOf(spec.comp, spec.key) : null
        return entry ? root.schemaLimits[entry.toml] ?? null : null
    }
    // The effects Umbriel ships, found where it is installed: { kind, name, file }. Offered before they are defined; the
    // one picked is included from Settings' own file (withEffectFiles).
    property var bundledEffects: []
    // What each shipped effect does, in the shell's words. `slots` keeps a motion to the moment it was made for; `feed`
    // marks one that stays dark until a program feeds it, offered only once the person defines it.
    readonly property var effectWords: ({
        pulse: { label: "Pulse", glyph: "favorite", detail: "The border of the window you are in breathes in your colours." },
        audio: { label: "Sound", glyph: "graphic_eq", detail: "The border lights with the lowest notes playing.", feed: true },
        scanlines: { label: "Scanlines", glyph: "tv", detail: "Every window wears the lines of an old screen." },
        vignette: { label: "Vignette", glyph: "vignette", detail: "The edges of the screen fall softly into shade." },
        glow: { label: "Glow", glyph: "flare", detail: "A soft light in your colours follows the pointer." },
        trail: { label: "Trail", glyph: "gesture", detail: "A short violet and gold tail follows the pointer." },
        "trail-path": { label: "Long trail", glyph: "draw", detail: "A two-second tail draws where the pointer went." },
        reveal: { label: "Wipe", glyph: "swipe_right", detail: "Windows wipe in from the left and out to it.", slots: ["open", "close"] },
        squash: { label: "Squash", glyph: "compress", detail: "A moved window squashes a little, then settles.", slots: ["move"] },
        workspace_wipe: { label: "Wipe", glyph: "swipe_left", detail: "The next workspace wipes over the one you leave.", slots: ["workspaces"] }
    })
    readonly property var styleWords: ({
        popin: { label: "Pop", glyph: "open_in_full" },
        zoom: { label: "Zoom", glyph: "zoom_in" },
        slide: { label: "Slide", glyph: "swipe_up" },
        fade: { label: "Fade", glyph: "gradient" },
        none: { label: "None", glyph: "block" }
    })
    function effectChoices(kind: string, slot: string): var {
        const words = name => root.effectWords[name] ?? {}
        const defined = (root.effects.presets ?? []).concat(root.effects.pools ?? []).filter(item => item.kind === kind).map(item => String(item.name))
        const offered = root.bundledEffects.filter(effect => effect.kind === kind && !words(effect.name).feed).map(effect => effect.name)
        return defined.concat(offered).filter((name, at, all) => all.indexOf(name) === at && (!slot || !words(name).slots || words(name).slots.includes(slot)))
            .map(name => ({ label: words(name).label ?? name.replace(/[_-]/g, " ").replace(/^./, c => c.toUpperCase()), value: name,
                glyph: words(name).glyph ?? "auto_awesome", detail: words(name).detail }))
    }
    function choicesFor(spec: var): var {
        root.revision
        const entry = root.hyprland ? root.hypr.entry(spec.comp, spec.key) : root.entryOf(spec.comp, spec.key)
        if (entry?.effect) {
            const effects = root.effectChoices(entry.effect, entry.slot ?? "")
            if (entry.style) return (root.schemaValues[entry.style] ?? []).map(style => ({ label: root.styleWords[style]?.label ?? style, value: "style:" + style, glyph: root.styleWords[style]?.glyph ?? "animation" })).concat(effects)
            const plain = entry.slot === "workspaces" ? { label: "Slide", glyph: "swipe_up" } : entry.slot === "move" ? { label: "Glide", glyph: "open_with" } : { label: "None", glyph: "block" }
            return [{ label: plain.label, value: "", glyph: plain.glyph }].concat(effects)
        }
        if (entry?.corner) return root.cornerActions
        if (entry?.screens) return [{ label: "Every screen", value: "", glyph: "select_all" }].concat(root.displayChoices("screen"))
        return []
    }
    // One line of Settings' file, gone when it says what the files below (or Umbriel) already do.
    function ownLine(made: var, at: string, written: var): var {
        const path = at.split(".")
        const under = Toml.get(root.below, path) ?? root.schema[at]
        return Toml.set(made, path, written === undefined || root.same(under, written) ? undefined : written)
    }
    // Settings' file includes the shipped effects it names and no other: one the person's own files already define is
    // theirs (defined twice, Umbriel refuses both), and one nothing names any more goes.
    function withEffectFiles(made: var): var {
        const named = Object.values(root.umbrielKeys).filter(entry => typeof entry === "object" && entry.effect)
            .map(entry => Toml.get(made, entry.toml.split("."))).filter(name => typeof name === "string" && name.length > 0)
        const shipped = root.bundledEffects.map(effect => effect.file)
        const kept = [].concat(made.include?.files ?? []).filter(file => !shipped.includes(file))
        const wanted = root.bundledEffects.filter(effect => named.includes(effect.name) && Toml.get(root.below, ["effects", "preset", effect.name]) === undefined).map(effect => effect.file)
        const files = kept.concat(wanted)
        return Toml.set(made, ["include", "files"], files.length > 0 ? files : undefined)
    }
    Process {
        id: effectFinder
        // Next to the binary first (a Nix store, /usr/local), then the data dirs; the first that has them wins.
        command: ["sh", "-c", 'b=$(command -v umbriel) || exit 0; for d in "$(dirname "$(readlink -f "$b")")/../share" $(printf %s "${XDG_DATA_DIRS:-/usr/local/share:/usr/share}" | tr : " "); do e="$d/umbriel/effects"; [ -d "$e" ] || continue; for f in "$e"/*/*/effect.toml; do [ -f "$f" ] && readlink -f "$f"; done; exit 0; done']
        stdout: StdioCollector {
            onStreamFinished: {
                root.bundledEffects = text.split("\n").filter(line => line.endsWith("/effect.toml")).map(file => {
                    const parts = file.split("/")
                    return { kind: parts[parts.length - 3], name: parts[parts.length - 2], file: file }
                })
                root.revision++
            }
        }
    }

    // ---- Umbriel's files ----
    property var schemaKinds: ({})
    property var schemaLimits: ({})
    property var schemaValues: ({})
    function pathFrom(file: string, holder: string): string {
        if (file.startsWith("~/")) return Directories.homePath + file.slice(1)
        if (file.startsWith("/")) return file
        return holder.replace(/\/[^\/]*$/, "") + "/" + file
    }
    function includesOf(file: string): var {
        const parsed = root.files[file]?.data ?? {}
        const list = [].concat(parsed.include?.files ?? [], parsed.include?.optional?.files ?? [])
        return list.filter(entry => typeof entry === "string").map(entry => root.pathFrom(entry, file))
    }
    function readUmbriel(): void {
        if (!root.umbriel || fileReader.running) return
        root.files = {}
        root.wanted = [root.umbrielMain, root.umbrielOwn]
        fileReader.command = root.catCommand(root.wanted)
        fileReader.running = true
    }
    function catCommand(list: var): var {
        return ["sh", "-c", 'for f in "$@"; do printf "\\n#@@inir-file %s\\n" "$f"; cat -- "$f" 2>/dev/null; done', "sh"].concat(list)
    }
    function takeFiles(text: string): void {
        if (ownSettle.running) { root.rereadFiles = true; return }
        const files = Object.assign({}, root.files)
        for (const chunk of text.split("\n#@@inir-file ").slice(1)) {
            const cut = chunk.indexOf("\n")
            const name = chunk.slice(0, cut < 0 ? chunk.length : cut)
            let parsed = {}
            try { parsed = Toml.parse(cut < 0 ? "" : chunk.slice(cut + 1)) } catch (e) { root.error = `${name}: ${e}` }
            files[name] = { data: parsed }
        }
        root.files = files
        const more = []
        for (const name of Object.keys(files)) for (const inner of root.includesOf(name)) if (!(inner in files) && !more.includes(inner)) more.push(inner)
        if (more.length > 0 && Object.keys(files).length < 64) {
            fileReader.command = root.catCommand(more)
            fileReader.running = true
            return
        }
        let seen = []
        // What Settings' file includes (the effects it picked) is Settings' too: never "below" it.
        const whole = (file, skip) => {
            if (seen.includes(file)) return {}
            seen.push(file)
            if (file === skip) return {}
            let made = {}
            for (const inner of root.includesOf(file)) made = Toml.merge(made, whole(inner, skip))
            const mine = Object.assign({}, files[file]?.data ?? {})
            delete mine.include
            return Toml.merge(made, mine)
        }
        root.below = whole(root.umbrielMain, root.umbrielOwn)
        seen = []
        root.effective = whole(root.umbrielMain, "")
        root.linked = seen.includes(root.umbrielOwn)
        root.own = files[root.umbrielOwn]?.data ?? {}
        // A shipped effect the person's own files came to define is theirs now: Settings' include of it goes.
        if (root.bundledEffects.length > 0) {
            const healed = root.withEffectFiles(root.own)
            if (JSON.stringify(healed.include?.files ?? []) !== JSON.stringify(root.own.include?.files ?? [])) root.writeOwn(healed)
        }
        root.umbrielRead = true
        const followed = Object.keys(files).sort()
        if (JSON.stringify(followed) !== JSON.stringify(root.followed)) root.followed = followed
        root.forget("")
        root.revision++
        root.syncRange()
    }
    property var followed: []
    Variants {
        model: root.umbriel && root.settingsAsked ? root.followed : []
        FileView {
            required property string modelData
            path: modelData
            preload: false
            printErrors: false
            watchChanges: true
            onFileChanged: filesSettle.restart()
        }
    }
    Timer {
        id: filesSettle
        interval: 250
        onTriggered: if (ownSettle.running || fileReader.running) filesSettle.restart(); else root.readUmbriel()
    }
    // A key of Umbriel's [keybinds] in Settings' own file, which loads last: an action (or a table with its options),
    // "" to unbind a key the files below set, undefined to drop Settings' line. False until the files were read: a
    // write before that would replace Settings' file with this one line.
    // On Rin the same goes to binds.d's 95-settings.toml, [binds].
    function bind(combo: string, action: var): bool {
        if (combo.length === 0) return false
        if (root.rin) {
            if (!root.rinBindsRead) return false
            const own = Object.assign({}, root.rinOwnBinds)
            if (action === undefined) delete own[combo]
            else own[combo] = action
            root.rinOwnBinds = own
            root.writeRinBinds()
            return true
        }
        if (!root.umbriel || !root.umbrielRead) return false
        root.writeOwn(Toml.set(root.own, ["keybinds", combo], action))
        return true
    }
    function writeOwn(made: var): void {
        made = root.withRange(made, root.rangeMarked())
        root.own = made
        root.effective = Toml.merge(root.below, made)
        ownFile.setText(Toml.stringify(made, "iNiR Settings writes this file: what you change in Settings lands here and loads last.\nYour own additions go in 90-user-extra.toml; a key set in both follows Settings."))
        root.revision++
        ownSettle.restart()
    }
    readonly property string linkScript: [
        'f="$1"; mkdir -p "$(dirname "$f")/config.d"; [ -f "$f" ] || : > "$f"',
        // Only a listed file counts: the header's comments name both files too.
        `grep -qE '^[^#]*"([^"]*/)?config.d/95-settings.toml"' "$f" && exit 0`,
        `if grep -qE '^[^#]*"config.d/90-user-extra.toml"' "$f"; then`,
        "  sed -i 's|^\\( *\\)\"config.d/90-user-extra.toml\",\\{0,1\\}|\\1\"config.d/90-user-extra.toml\",\\n\\1\"config.d/95-settings.toml\",|' \"$f\"",
        'elif ! grep -q "^\\[include" "$f"; then',
        '  printf "\\n# What iNiR Settings changes\\n[include.optional]\\nfiles = [\\"config.d/95-settings.toml\\"]\\n" >> "$f"',
        'else exit 3; fi'
    ].join("\n")
    // Adds Settings' file to the person's config.toml, the one line it needs. Asked for by a click, never done alone.
    function link(): void {
        if (root.hyprland) { root.hypr.link(); return }
        if (root.linked || !root.umbriel) return
        linker.command = ["sh", "-c", root.linkScript, "sh", root.umbrielMain]
        linker.running = true
    }
    FileView { id: ownFile; path: root.umbrielOwn; printErrors: false; watchChanges: false }
    // Each app's own rule (where and how its windows open): CompositorRules.qml.
    readonly property CompositorRules appRules: CompositorRules { config: root }
    readonly property CompositorHyprland hypr: CompositorHyprland { config: root }
    readonly property CompositorJay jay: CompositorJay { config: root }
    Process {
        id: linker
        onExited: (code) => {
            root.error = code === 0 ? "" : Translation.tr("config.toml lists its own files: add config.d/95-settings.toml to that list.")
            root.errorFile = code === 0 ? "" : root.umbrielMain
            root.readUmbriel()
        }
    }
    Process {
        id: fileReader
        stdout: StdioCollector { onStreamFinished: root.takeFiles(text) }
    }
    Process {
        id: schemaReader
        command: ["umbriel", "config", "schema", "--json"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const defaults = {}, kinds = {}, limits = {}, values = {}
                    // { version, revision, options: [{ path, type, default?, min?, max?, values? }] }
                    const told = JSON.parse(text)
                    for (const option of (Array.isArray(told) ? told : told.options ?? [])) {
                        if (option.default !== undefined && option.default !== null) defaults[option.path] = option.default
                        kinds[option.path] = option.type
                        if (option.min !== undefined && option.max !== undefined) limits[option.path] = { min: option.min, max: option.max }
                        if (Array.isArray(option.values)) values[option.path] = option.values
                    }
                    root.schema = defaults
                    root.schemaKinds = kinds
                    root.schemaLimits = limits
                    root.schemaValues = values
                    root.revision++
                } catch (e) { root.error = String(e) }
            }
        }
    }
    // Umbriel applies a saved file by itself; the screens are read back once it has.
    property bool rereadFiles: false
    Timer {
        id: ownSettle
        interval: 450
        onTriggered: {
            if (root.rereadFiles) { root.rereadFiles = false; root.readUmbriel() }
            root.reload(["outputs"])
            if (!validator.running) validator.running = true
        }
    }
    // Umbriel keeps its last good config when a file is refused: the refusal is said, never silent.
    Process {
        id: validator
        command: ["umbriel", "config", "validate", "-c", root.umbrielMain]
        stdout: StdioCollector { id: validOut }
        stderr: StdioCollector { id: validErr }
        // "warning: FILE:LINE:COL: what" is a setting Umbriel skipped (the rest applies); "error:" a file it could not
        // read at all. The first is said in a person's words, with the file it is in.
        onExited: (code) => {
            // Its log lines come coloured and stamped ("21:50:14.577 [ERR] [config] …"): Settings says only the words.
            const lines = `${validErr.text}\n${validOut.text}`.split("\n")
                .map(line => line.replace(/\x1b\[[0-9;]*m/g, "").replace(/^\d{2}:\d{2}:\d{2}(\.\d+)?\s+(\[\w+\]\s*)+/, "").trim())
                .filter(line => line.length > 0)
            const told = lines.map(line => /^(warning|error): (.+?):(\d+):\d+: (.*)$/.exec(line)).filter(found => found !== null)
            const first = told.find(found => found[1] === "error") ?? told[0]
            root.errorFile = first ? first[2] : code === 0 ? "" : root.umbrielOwn
            if (code === 0) root.error = ""
            else if (!first) root.error = lines[0] ?? ""
            else if (first[1] === "error") root.error = Translation.tr("%1, line %2 can't be read, so the compositor keeps its last good settings.").arg(first[2].split("/").pop()).arg(first[3])
            else root.error = Translation.tr("%1, line %2: %3. Everything else applies.").arg(first[2].split("/").pop()).arg(first[3]).arg(first[4])
        }
    }
    Timer { id: outputsSettle; interval: 250; onTriggered: root.reload(["outputs"]) }
    function takeOutputs(list: var): void {
        if (JSON.stringify(list) === JSON.stringify(root.outputs)) return
        root.outputs = list
        root.revision++
    }
    readonly property int watchEvery: 2500
    property bool watched: false
    property var edids: ({})
    function watchDisplays(): void {
        root.watched = true
        watchEnd.restart()
        edidScan.item?.read()
        for (const out of root.outputs) root.brightnessOf(out)?.refresh()
        if (!root.pending && !applier.running && !persister.running && !ownSettle.running && !outputsSettle.running) root.reload(["outputs"])
    }
    Timer { id: watchEnd; interval: root.watchEvery * 2; onTriggered: root.watched = false }
    Connections {
        target: Quickshell
        enabled: root.watched
        function onScreensChanged(): void { root.watched = false }
    }
    LazyLoader {
        id: edidScan
        active: root.watched
        Scope {
            function read(): void { for (let at = 0; at < edidFiles.count; at++) edidFiles.objectAt(at)?.reload() }
            FolderListModel {
                id: connectors
                folder: "file:///sys/class/drm"
                showFiles: false
                showDirs: true
                showDotAndDotDot: false
            }
            Instantiator {
                id: edidFiles
                model: connectors
                FileView {
                    id: edidFile
                    required property string fileName
                    path: edidFile.fileName.includes("-") ? `/sys/class/drm/${edidFile.fileName}/edid` : ""
                    printErrors: false
                    onLoaded: root.takeEdid(edidFile.fileName.replace(/^card\d+-/, ""), edidFile.data())
                }
            }
        }
    }
    function takeEdid(connector: string, bytes: var): void {
        const said = Edid.parse(bytes)
        if (JSON.stringify(said) === JSON.stringify(root.edids[connector] ?? null)) return
        const all = Object.assign({}, root.edids)
        if (said) all[connector] = said
        else delete all[connector]
        root.edids = all
        root.revision++
    }
    function edidOf(out: var): var { return root.edids[String(out?.name ?? "")] ?? null }
    function brightnessOf(out: var): var {
        const monitor = Brightness.monitors.find(entry => entry.screen?.name === out?.name) ?? null
        if (!monitor || !Number.isFinite(monitor.brightness)) return null
        return monitor.isDdc || (Brightness.backlightDevice.length > 0 && root.builtIn(out)) ? monitor : null
    }
    function builtIn(out: var): bool { return /^(eDP|LVDS|DSI)/i.test(String(out?.name ?? "")) }
    function vrrState(out: var): string {
        if (!out) return ""
        if (out.vrr_supported === true) return out.vrr_enabled === true ? "active" : String(out.vrr_mode ?? "off") === "on-demand" ? "waiting" : "off"
        const edid = root.edidOf(out)
        return edid?.vrr ? "refused" : edid ? "silent" : ""
    }
    function vrrRange(out: var): string {
        const edid = root.edidOf(out)
        const range = edid?.vrr ?? (out?.vrr_supported === true ? edid?.range : null)
        if (!range || !(range.max > range.min)) return ""
        return `${range.name} ${range.min}–${range.max} Hz`.trim()
    }
    function displayFacts(out: var): var {
        root.revision
        if (!out || out.enabled === false) return []
        const facts = []
        const add = (key, label, value, more) => facts.push(Object.assign({ key: key, label: label, value: value, state: "", status: "", note: "" }, more ?? {}))
        if (root.jayActive) {
            add("resolution", Translation.tr("Resolution"), String(out.current_resolution).replace("x", " × "))
            add("rate", Translation.tr("Refresh rate"), root.rateLabel(out.current_rate))
            add("scale", Translation.tr("Scale"), `${Math.round(out.scale * 100)} %`)
            add("vrr", Translation.tr("Variable refresh"), out.vrr_supported ? (out.vrr_enabled ? Translation.tr("On now") : Translation.tr("Off")) : Translation.tr("Not offered"))
            if (out.flip_margin_ms > 0) add("flip-margin", Translation.tr("Current flip margin"), `${Number(out.flip_margin_ms).toFixed(2)} ms`)
            if (out.renderer) add("renderer", Translation.tr("Active graphics API"), out.renderer)
            return facts
        }
        const sizes = out.resolutions ?? []
        const best = sizes.find(entry => entry.preferred) ?? sizes.slice().sort((a, b) => b.width * b.height - a.width * a.height)[0]
        if (best) {
            add("native", Translation.tr("Native resolution"), `${best.width} × ${best.height}`)
            const fastest = (best.rates ?? []).reduce((most, entry) => Math.max(most, entry.rate), 0)
            if (fastest > 0) add("rate", Translation.tr("Fastest refresh"), root.rateLabel(fastest))
        }
        const state = root.vrrState(out)
        if (state === "silent") add("vrr", Translation.tr("Variable refresh"), Translation.tr("Not offered"), { state: state,
            note: root.builtIn(out) ? "" : Translation.tr("If this screen has FreeSync or Adaptive-Sync, turn it on in its own menu.") })
        else if (state.length > 0) add("vrr", Translation.tr("Variable refresh"), root.vrrRange(out) || Translation.tr("Supported"), { state: state,
            status: state === "active" ? Translation.tr("On now") : state === "waiting" ? Translation.tr("Waiting for a game") : state === "off" ? Translation.tr("Off") : Translation.tr("Blocked"),
            note: state !== "refused" ? "" : /^HDMI/i.test(String(out.name)) ? Translation.tr("The graphics driver blocks variable refresh on this HDMI connection; DisplayPort usually allows it.")
                : Translation.tr("The graphics driver blocks variable refresh on this connection.") })
        const edid = root.edidOf(out)
        if (edid) {
            add("hdr", Translation.tr("HDR"), !edid.hdr ? Translation.tr("Not offered") : edid.peak > 0 ? Translation.tr("Up to %1 nits").arg(edid.peak) : Translation.tr("Supported"),
                out.hdr_active === true ? { state: "active", status: Translation.tr("On now") } : {})
            add("depth", Translation.tr("Colour depth"), edid.depth > 8 ? Translation.tr("Up to %1 bit").arg(edid.depth) : "8 bit")
        }
        return facts
    }
    Process {
        id: umbrielState
        command: ["sh", "-c", 'umbriel outputs --json; printf "\\n@@\\n"; umbriel color --json; printf "\\n@@\\n"; umbriel tearing --json; printf "\\n@@\\n"; umbriel effects --json']
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const parts = text.split("\n@@\n").map(part => JSON.parse(part))
                    const colour = parts[1]?.outputs ?? [], tearing = parts[2]?.outputs ?? []
                    const effects = parts[3] ?? { presets: [], pools: [] }
                    if (JSON.stringify(effects) !== JSON.stringify(root.effects)) { root.effects = effects; root.revision++ }
                    root.takeOutputs((Array.isArray(parts[0]) ? parts[0] : []).filter(out => !root.hostOutput(out))
                        .map(out => root.fromUmbriel(out, colour.find(entry => entry.name === out.name), tearing.find(entry => entry.name === out.name))))
                    root.stale.outputs = false
                    root.syncRange()
                } catch (e) { root.error = String(e) }
            }
        }
    }
    // A nested session's host window is not a screen a person owns.
    function hostOutput(out: var): bool {
        return out.enabled === false && Number(out.modes?.[0]?.refresh_mhz ?? 1) === 0
    }
    // Umbriel's output in the shape every face reads (inir-accel's for Niri), with what only Umbriel says added.
    function fromUmbriel(out: var, colour: var, tearing: var): var {
        const modes = out.modes ?? []
        const current = modes.find(mode => mode.current) ?? modes.find(mode => mode.preferred) ?? modes[0] ?? { width: 0, height: 0, refresh_mhz: 0 }
        const rateText = mhz => (Number(mhz) / 1000).toFixed(3)
        const resolutions = []
        for (const mode of modes) {
            let res = resolutions.find(entry => entry.width === mode.width && entry.height === mode.height)
            if (!res) resolutions.push(res = { width: mode.width, height: mode.height, rates: [], preferred: false })
            if (!res.rates.some(rate => rate.rate_string === rateText(mode.refresh_mhz)))
                res.rates.push({ rate: mode.refresh_mhz / 1000, rate_string: rateText(mode.refresh_mhz), preferred: mode.preferred === true })
            if (mode.preferred) res.preferred = true
        }
        const config = root.outputConfig(out)
        return {
            name: out.name, make: out.make ?? "", model: out.model ?? "", serial: out.serial ?? "", description: out.description ?? "",
            configName: out.config_name || out.name,
            enabled: out.enabled !== false, powered: out.powered !== false,
            physical_size: [Number(out.physical_size?.width_mm ?? 0), Number(out.physical_size?.height_mm ?? 0)],
            current_resolution: `${current.width}x${current.height}`, current_rate: current.refresh_mhz / 1000, current_rate_string: rateText(current.refresh_mhz),
            scale: Number(out.scale ?? 1), transform: String(out.transform ?? "normal"), position: { x: Number(out.position?.x ?? 0), y: Number(out.position?.y ?? 0) },
            vrr_supported: out.adaptive_sync !== null && out.adaptive_sync !== undefined, vrr_enabled: out.adaptive_sync === true,
            vrr_mode: ({ always: "on", fullscreen: "on-demand" })[String(config.vrr ?? "disabled")] ?? "off",
            resolutions: resolutions,
            hdr_supported: (colour?.supported_transfer_functions ?? []).length > 0, hdr_mode: String(colour?.hdr_mode ?? config.hdr ?? "off"), hdr_active: out.hdr_active === true,
            sdr_white: Number(colour?.sdr_white ?? 203), bit_depth: Number(colour?.bit_depth ?? 8), deep_colour: (colour?.supported_transfer_functions ?? []).length > 0 || Number(colour?.bit_depth ?? 8) > 8,
            tearing: config.tearing === true || tearing?.requested === true, main: config.focus_at_startup === true,
            scanout: out.direct_scanout?.active === true, workspace_axis: String(config.workspace_axis ?? "vertical"),
            // A list of names is the person's own inventory: shown as it is, never replaced by a count.
            workspaces: Array.isArray(config.workspaces) ? config.workspaces.map(String) : Number(config.workspaces) > 0 ? Math.round(Number(config.workspaces)) : "dynamic",
            min_workspaces: Math.max(1, Math.round(Number(config.min_workspaces ?? 1))), cyclic: config.cyclic_workspaces === true,
            direct_scanout: config.direct_scanout !== false, sdr_transfer: String(config.sdr_transfer ?? "gamma22"),
            new_width: Number(config.layout?.scrolling?.default_extent_fraction ?? 0)
        }
    }
    // Rin names each screen in rin.displays by a slug, its "<slug>-name" key holding "Make Model (connector)".
    function rinSlug(out: var): string {
        const table = root.rinData["rin.displays"] ?? {}
        for (const key of Object.keys(table)) {
            if (!key.endsWith("-name")) continue
            const label = String(table[key])
            if (label === out.name || label.endsWith(`(${out.name})`)) return key.slice(0, -5)
        }
        return ""
    }
    // Rin's outputs reply has Umbriel's shape; what only rin.displays says (VRR, HDR) is read from there.
    function takeRinOutputs(): void {
        const table = root.rinData["rin.displays"] ?? {}
        root.takeOutputs(root.rinHeads.map(out => {
            const slug = root.rinSlug(out)
            const said = key => table[`${slug}-${key}`]
            return Object.assign(root.fromUmbriel(out, null, null), {
                configName: slug,
                vrr_supported: out.adaptive_sync_supported === true,
                vrr_mode: ({ always: "on", automatic: "on-demand" })[String(said("adaptive-sync") ?? "automatic")] ?? "off",
                hdr_supported: said("hdr") !== undefined,
                hdr_mode: said("hdr") === true ? "on" : "off",
                sdr_white: Number(said("sdr-brightness") ?? 203),
                tearing: (root.rinData["rin.windows"]?.["allow-tearing"] ?? true) === true
            })
        }))
        root.stale.outputs = false
    }
    // One of rin.displays' keys: shown at once, then written. A value equal to Rin's own leaves the file.
    function setRinDisplay(key: string, value: var): void {
        const data = Object.assign({}, root.rinData)
        data["rin.displays"] = Object.assign({}, data["rin.displays"], { [key]: value })
        root.rinData = data
        const asRin = root.same(value, root.rinDefaults["rin.displays"]?.[key])
        root.rinQueue = root.rinQueue.filter(item => !(item.domain === "rin.displays" && item.key === key))
            .concat([{ domain: "rin.displays", key: key, value: value, reset: asRin }])
        root.patchRinHead(key, value)
        root.revision++
        root.takeRinOutputs()
        root.rinNext()
    }
    // The screen as written until the next outputs read brings Rin's own: a row never snaps back meanwhile.
    function patchRinHead(key: string, value: var): void {
        const found = /^(.*)-(mode|scale|transform|enabled|position)$/.exec(key)
        if (!found) return
        root.rinHeads = root.rinHeads.map(out => {
            if (root.rinSlug(out) !== found[1]) return out
            const next = Object.assign({}, out)
            if (found[2] === "scale") next.scale = Number(value)
            else if (found[2] === "transform") next.transform = String(value)
            else if (found[2] === "enabled") next.enabled = value === true
            else if (found[2] === "position") {
                const place = String(value).split(",").map(Number)
                next.position = { x: place[0] || 0, y: place[1] || 0 }
            } else {
                const mode = /^(\d+)x(\d+)@([\d.]+)$/.exec(String(value))
                if (mode) next.modes = (out.modes ?? []).map(each => Object.assign({}, each, {
                    current: each.width === Number(mode[1]) && each.height === Number(mode[2])
                        && Math.abs(each.refresh_mhz - Number(mode[3]) * 1000) < 1.5
                }))
            }
            return next
        })
    }
    function outputConfig(out: var): var {
        const all = root.effective.output ?? {}
        return Object.assign({}, all[out.name] ?? {}, all[out.config_name ?? out.configName ?? ""] ?? {})
    }

    // ---- the HDMI range ----
    // The driver sends limited range (16-235) at a TV (CTA-861) mode and full range at a screen's own modes, and
    // neither compositor can set DRM's "Broadcast RGB". A screen that reads every HDMI signal as limited shows its own
    // modes crushed and darker (11-10: an LG at 75 Hz, fine at 60). The person marks it in Settings; Settings' file
    // then squeezes the picture with a screen effect, only while that screen runs a mode the driver sends full.
    readonly property string rangeEffect: "inir-limited-range"
    readonly property string rangeFile: Quickshell.shellPath("defaults/umbriel/effects/inir-limited-range/effect.toml")
    function rangeMarked(): var {
        return [].concat(Config.options?.display?.limitedRange ?? [])
    }
    // The TV modes a screen offers in practice, 1000/1001 rates (59.94) included; anything else goes out full.
    function sendsLimited(mode: string): bool {
        const found = /^(\d+)x(\d+)@([\d.]+)$/.exec(mode)
        if (!found) return false
        const tv = [24, 25, 30, 48, 50, 60, 100, 120]
        const rates = ({ "720x480": [60, 120, 240], "720x576": [50, 100, 200], "1280x720": tv, "1920x1080": tv, "2560x1080": tv,
            "3840x2160": tv, "4096x2160": tv })[`${found[1]}x${found[2]}`] ?? []
        const hz = Number(found[3])
        return rates.some(rate => Math.abs(hz - rate) < 0.005 || Math.abs(hz - rate * 1000 / 1001) < 0.005)
    }
    // Settings' file with the squeeze on each marked HDMI screen whose mode (the file's, else the running one) goes out
    // full, off everywhere else, and the effect's file included only while a screen uses it.
    function withRange(made: var, marked: var): var {
        if (!root.umbriel || root.outputs.length === 0) return made
        let used = false
        for (const out of root.outputs) {
            const path = ["output", out.configName, "screen_effect"]
            const set = String(Toml.get(made, ["output", out.configName, "mode"]) ?? "")
            const mode = set.includes("@") ? set : root.modeOf(out)
            if (marked.includes(out.configName) && String(out.name).startsWith("HDMI") && !root.sendsLimited(mode)) {
                made = Toml.set(made, path, root.rangeEffect)
                used = true
            } else if (Toml.get(made, path) === root.rangeEffect) made = Toml.set(made, path, undefined)
        }
        const files = [].concat(made.include?.files ?? []).filter(file => !String(file).endsWith(`/${root.rangeEffect}/effect.toml`)).concat(used ? [root.rangeFile] : [])
        return Toml.set(made, ["include", "files"], files.length > 0 ? files : undefined)
    }
    // A mode changed outside Settings (or the shell started) puts the squeeze right once both the file and the screens are read.
    function syncRange(): void {
        if (!root.umbrielRead || root.pending) return
        const made = root.withRange(root.own, root.rangeMarked())
        if (JSON.stringify(made) !== JSON.stringify(root.own)) root.writeOwn(made)
    }

    // ---- displays ----
    // `anyScreen` asks what the compositor can do at all, whether or not the chosen screen is on.
    function displayHas(key: string, anyScreen: bool): bool {
        root.revision
        const out = root.output
        if (!out) return false
        if (root.jayActive) return key === "screen" || (out.enabled !== false && (key === "brightness" ? root.brightnessOf(out) !== null : ["resolution", "rate"].includes(key) ? out.resolutions.length > 0 : ["scale", "transform"].includes(key)))
        // Two screens or more are drawn on their desk, the ones turned off waiting under it.
        if (key === "arrange") return root.outputs.length > 1
        // A screen turned off has only its switch.
        if (!anyScreen && out.enabled === false && key !== "on" && key !== "screen") return false
        if (key === "brightness") return root.brightnessOf(out) !== null
        if (key === "vrr") return out.vrr_supported === true || (root.rin && Boolean(out.configName))
        if (["screen", "resolution", "rate", "scale", "transform"].includes(key)) return true
        if (!root.umbriel && !root.rin && !root.hyprland) return false
        // The last screen on has no switch: nothing would be left to turn it on from.
        if (key === "on") return root.outputs.length > 1 && (out.enabled === false || root.activeOutputs.length > 1)
        if (key === "hdr" || key === "sdr-white") return out.hdr_supported === true
        if (root.hyprland) return false
        // Rin sets a screen's mode, scale, turn, place, switch, VRR, HDR and fullscreen tearing; the rest is Umbriel's.
        if (root.rin) return key === "tearing"
        if (key === "bit-depth") return out.deep_colour === true
        if (key === "limited-range") return String(out.name).startsWith("HDMI")
        if (key === "sdr-transfer") return out.hdr_supported === true
        if (key === "workspaces") return !Array.isArray(out.workspaces)
        return ["tearing", "main", "workspace-axis", "direct-scanout", "new-width"].includes(key)
    }
    function modeOf(output: var): string {
        return output ? `${output.current_resolution}@${output.current_rate_string}` : ""
    }
    // The compositor says "60.000" and "74.973"; people read "60 Hz" and "74.97 Hz". Two decimals at most, never
    // rounded to a whole number the screen does not run at.
    function rateLabel(rate: var): string {
        const hz = Number(rate)
        return hz > 0 ? `${Math.round(hz * 100) / 100} Hz` : ""
    }
    function resolutionLabel(output: var): string {
        return String(output?.current_resolution ?? "").replace("x", " × ")
    }
    // The name on the box: "LG Electronics" sells as LG. The connector stands in when the EDID names nothing.
    function screenName(output: var): string {
        const make = String(output?.make ?? "").replace(/\s+(Electronics|Electronic|Electric Company|Display|Displays|Technology|Corporation|Corp\.?|Co\.?,? Ltd\.?|Inc\.?)$/i, "").trim()
        return `${make} ${String(output?.model ?? "").trim()}`.trim() || String(output?.name ?? "")
    }
    // The diagonal from the EDID's millimetres; 0 when the screen does not say (projectors, some TVs, nested outputs).
    function inchesOf(output: var): real {
        const size = output?.physical_size ?? [0, 0]
        const mm = Math.hypot(Number(size?.[0] ?? 0), Number(size?.[1] ?? 0))
        return mm > 0 ? mm / 25.4 : 0
    }
    // Width over height as the screen shows it now, rotation included.
    function aspectOf(output: var): real {
        const rect = root.logicalRect(output)
        return rect.width > 0 && rect.height > 0 ? rect.width / rect.height : 16 / 9
    }
    // "Flipped90" and "flipped-90" are one turn: one spelling, the config's.
    function transformOf(out: var): string {
        return String(out?.transform ?? "Normal").toLowerCase().replace(/^flipped(\d)/, "flipped-$1")
    }
    function displayValue(key: string): var {
        const out = root.output
        if (key === "screen") return out?.name ?? ""
        if (!out) return ""
        if (key === "resolution") return out.current_resolution
        if (key === "rate") return out.current_rate_string
        if (key === "scale") return Number(out.scale)
        if (key === "transform") return root.transformOf(out)
        if (key === "vrr") return String(out.vrr_mode ?? "off")
        if (key === "brightness") return Math.round((root.brightnessOf(out)?.brightness ?? 0) * 100) / 100
        if (key === "place") return root.placeOf(out, root.neighbour(out))
        if (key === "on") return out.enabled !== false
        if (key === "hdr") return String(out.hdr_mode ?? "off")
        if (key === "sdr-white") return Number(out.sdr_white ?? 203)
        if (key === "bit-depth") return Number(out.bit_depth ?? 8)
        if (key === "tearing") return root.rin ? (root.rinData["rin.windows"]?.["allow-tearing"] ?? true) === true : out.tearing === true
        if (key === "main") return out.main === true
        if (key === "workspace-axis") return String(out.workspace_axis ?? "vertical")
        if (key === "limited-range") return root.rangeMarked().includes(out.configName)
        if (key === "workspaces") return Array.isArray(out.workspaces) ? out.workspaces.length : out.workspaces ?? "dynamic"
        if (key === "min-workspaces") return Number(out.min_workspaces ?? 1)
        if (key === "cyclic") return out.cyclic === true
        if (key === "direct-scanout") return out.direct_scanout !== false
        if (key === "sdr-transfer") return String(out.sdr_transfer ?? "gamma22")
        if (key === "new-width") return Number(out.new_width ?? 0)
        return ""
    }
    // Where a screen sits, read against the first other screen: the side it touches, in logical pixels.
    function neighbour(out: var): var {
        return root.activeOutputs.find(entry => entry.name !== out?.name) ?? null
    }
    function logicalRect(out: var): var {
        const size = String(out?.current_resolution ?? "0x0").split("x").map(Number)
        const turned = ["90", "270", "flipped-90", "flipped-270"].includes(root.transformOf(out))
        const scale = Number(out?.scale ?? 1) || 1
        return { x: Number(out?.position?.x ?? 0), y: Number(out?.position?.y ?? 0),
            width: Math.round((turned ? size[1] : size[0]) / scale), height: Math.round((turned ? size[0] : size[1]) / scale) }
    }
    function placeOf(out: var, other: var): string {
        if (!out || !other) return ""
        const a = root.logicalRect(out), b = root.logicalRect(other)
        if (a.x >= b.x + b.width) return "right"
        if (a.x + a.width <= b.x) return "left"
        if (a.y >= b.y + b.height) return "below"
        return "above"
    }
    function displayChoices(key: string): var {
        root.revision
        const out = root.output
        if (key === "screen") return root.outputs.map(entry => ({ label: `${entry.make ?? ""} ${entry.model ?? ""}`.trim() || entry.name, value: entry.name }))
        if (!out) return []
        if (key === "resolution") return (out.resolutions ?? []).map(entry => ({ label: `${entry.width} × ${entry.height}`, value: `${entry.width}x${entry.height}` }))
        if (key === "rate") {
            const res = (out.resolutions ?? []).find(entry => `${entry.width}x${entry.height}` === out.current_resolution)
            return (res?.rates ?? []).slice().sort((a, b) => b.rate - a.rate).map(entry => ({ label: root.rateLabel(entry.rate), value: entry.rate_string }))
        }
        if (key === "scale") {
            const base = [1, 1.25, 1.5, 1.75, 2]
            if (!base.includes(Number(out.scale))) base.push(Number(out.scale))
            return base.sort((a, b) => a - b).map(scale => ({ label: `${Math.round(scale * 100)} %`, value: scale }))
        }
        if (key === "transform") {
            const turns = [{ label: "Normal", value: "normal" }, { label: "90°", value: "90" }, { label: "180°", value: "180" }, { label: "270°", value: "270" }]
            // A mirrored screen names its own turn instead of reading Custom.
            const current = root.transformOf(out)
            if (current.startsWith("flipped")) turns.push({ label: "Mirrored" + (current === "flipped" ? "" : " " + current.slice(8) + "°"), value: current })
            return turns
        }
        if (key === "vrr") return [{ label: "Off", value: "off" }, { label: "In games", value: "on-demand" }, { label: "Always", value: "on" }]
        if (key === "place") return [{ label: "Left", value: "left", glyph: "west" }, { label: "Right", value: "right", glyph: "east" }, { label: "Above", value: "above", glyph: "north" }, { label: "Below", value: "below", glyph: "south" }]
        if (key === "hdr" && root.rin) return [{ label: "Off", value: "off" }, { label: "On", value: "on" }]
        if (key === "hdr") return [{ label: "Off", value: "off" }, { label: "When asked", value: "auto" }, { label: "Fullscreen", value: "fullscreen" }, { label: "Always", value: "on" }]
        if (key === "bit-depth") return [{ label: "8 bit", value: 8 }, { label: "10 bit", value: 10 }]
        if (key === "workspace-axis") return [{ label: "Stacked", value: "vertical", glyph: "swap_vert" }, { label: "Side by side", value: "horizontal", glyph: "swap_horiz" }]
        if (key === "sdr-transfer") return [{ label: "Gamma 2.2", value: "gamma22" }, { label: "sRGB", value: "srgb" }]
        return []
    }
    function applyDisplay(key: string, next: var): void {
        if (key === "screen") { root.selectedOutput = String(next); root.revision++; return }
        if (key === "brightness" && root.jayActive) {
            if (root.displayHas(key, false)) root.brightnessOf(root.output)?.setBrightness(Number(next))
            return
        }
        if (root.jayActive && !root.displayHas(key, false)) return
        if (key === "place") { root.place(String(next)); return }
        const out = root.output
        if (key === "brightness") { root.brightnessOf(out)?.setBrightness(Number(next)); return }
        if (!out || root.pending) return
        let setting = key
        let wanted = String(next)
        let previous = ""
        if (key === "resolution") {
            const res = (out.resolutions ?? []).find(entry => `${entry.width}x${entry.height}` === wanted)
            const best = (res?.rates ?? []).slice().sort((a, b) => (b.preferred - a.preferred) || (b.rate - a.rate))[0]
            if (!best) return
            setting = "mode"
            wanted = `${wanted}@${best.rate_string}`
            previous = root.modeOf(out)
        } else if (key === "rate") {
            setting = "mode"
            wanted = `${out.current_resolution}@${wanted}`
            previous = root.modeOf(out)
        } else previous = String(root.displayValue(key))
        if (wanted === previous) return
        if (root.jayActive) { root.jay.geometry(out, setting, wanted, previous); return }
        if (key === "limited-range") {
            if (!root.umbriel || !root.umbrielRead) return
            const marked = root.rangeMarked().filter(name => name !== out.configName).concat(next === true || next === "true" ? [out.configName] : [])
            Config.setNestedValue("display.limitedRange", marked)
            root.writeOwn(root.withRange(root.own, marked))
            return
        }
        if (root.rin) {
            if (setting === "tearing") {
                const allow = next === true || next === "true"
                root.set({ comp: "windows", key: "tearing" }, allow)
                root.outputs = root.outputs.map(entry => Object.assign({}, entry, { tearing: allow }))
                return
            }
            const suffix = ({ mode: "mode", scale: "scale", transform: "transform", on: "enabled", vrr: "adaptive-sync", hdr: "hdr", "sdr-white": "sdr-brightness" })[setting]
            if (!suffix || !out.configName) return
            // A value as the row says it, in rin.displays' own words.
            const inRin = value => {
                if (setting === "scale" || setting === "sdr-white") return Number(value)
                if (setting === "on") return value === true || value === "true"
                if (setting === "hdr") return value === "on"
                if (setting === "vrr") return ({ on: "always", "on-demand": "automatic" })[value] ?? "never"
                return value
            }
            const written = inRin(wanted)
            if (setting === "on" && written === false && root.activeOutputs.length < 2) return
            const rinKey = `${out.configName}-${suffix}`
            if (["mode", "scale", "transform", "on", "hdr"].includes(setting)) {
                root.pending = { output: out.name, key: setting, value: wanted, previous: previous, rinKey: rinKey, back: inRin(previous) }
                root.secondsLeft = root.revertAfter
                countdown.restart()
            }
            root.setRinDisplay(rinKey, written)
            return
        }
        if (root.hyprland) {
            if (setting === "on" && wanted === "false" && root.activeOutputs.length < 2) return
            const before = root.hypr.display(out, setting, wanted)
            if (before === null) return
            if (setting === "vrr") root.outputs = root.outputs.map(entry => entry.name === out.name ? Object.assign({}, entry, { vrr_mode: wanted }) : entry)
            if (["mode", "scale", "transform", "on"].includes(setting)) {
                root.pending = { output: out.name, key: setting, value: wanted, previous: previous, before: before }
                root.secondsLeft = root.revertAfter
                countdown.restart()
            }
            return
        }
        if (root.umbriel) {
            const names = ({ on: "enabled", vrr: "vrr", hdr: "hdr", "sdr-white": "sdr_white", "bit-depth": "bit_depth", main: "focus_at_startup", "workspace-axis": "workspace_axis",
                workspaces: "workspaces", "min-workspaces": "min_workspaces", cyclic: "cyclic_workspaces", "direct-scanout": "direct_scanout", "sdr-transfer": "sdr_transfer" })
            // How wide a new window opens on this screen: its own line, or none and it follows Layout.
            if (setting === "new-width") {
                const share = Math.max(0, Math.min(1, Number(next)))
                root.outputs = root.outputs.map(entry => entry.name === out.name ? Object.assign({}, entry, { new_width: share }) : entry)
                root.writeOwn(Toml.set(root.own, ["output", out.configName, "layout", "scrolling", "default_extent_fraction"], share >= 0.1 ? share : undefined))
                return
            }
            const path = ["output", out.configName, names[setting] ?? setting]
            // A value as the row says it, in the file's own words.
            const inFile = value => {
                if (setting === "scale" || setting === "sdr-white") return Number(value)
                if (setting === "bit-depth") return Math.round(Number(value))
                if (["on", "tearing", "main", "cyclic", "direct-scanout"].includes(setting)) return value === true || value === "true"
                if (setting === "workspaces") return Number(value) > 0 ? Math.round(Number(value)) : "dynamic"
                if (setting === "min-workspaces") return Math.max(1, Math.round(Number(value)))
                if (setting === "vrr") return ({ on: "always", "on-demand": "fullscreen" })[value] ?? "disabled"
                return value
            }
            const written = inFile(wanted)
            // The last screen is never turned off: nothing would be left to turn it on from.
            if (setting === "on" && written === false && root.activeOutputs.length < 2) return
            const before = Toml.get(root.own, path)
            let made = Toml.set(root.own, path, written)
            // A fixed count has no floor (Umbriel refuses both together); the floor comes back with "as needed".
            if (setting === "workspaces" && written !== "dynamic") made = Toml.set(made, ["output", out.configName, "min_workspaces"], undefined)
            if (setting === "min-workspaces") made = Toml.set(made, ["output", out.configName, "workspaces"], undefined)
            // Games and older apps (X11) ask which screen is the main one: the same answer.
            if (setting === "main") made = Toml.set(made, ["general", "xwayland_primary_output"], written === true ? out.name : undefined)
            // One main screen: choosing it takes the mark from the others.
            if (setting === "main" && written === true) for (const other of root.outputs) if (other.name !== out.name) made = Toml.set(made, ["output", other.configName, "focus_at_startup"], undefined)
            // The shell's one-screen panels (the wallpaper gallery and its kin) open on the same main screen.
            if (setting === "main") Config.setNestedValue("display.primaryMonitor", written === true ? out.name : "")
            // What can leave a person without a picture waits for Keep; the rest is simply set.
            if (["mode", "scale", "transform", "on", "hdr", "bit-depth"].includes(setting)) {
                root.pending = { output: out.name, key: setting, value: wanted, previous: previous, path: path, before: before, back: inFile(previous) }
                root.secondsLeft = root.revertAfter
                countdown.restart()
            }
            // The row shows the new value now; the compositor's own answer replaces it when it comes.
            const shown = ({ vrr: { vrr_mode: wanted }, tearing: { tearing: written }, main: { main: written }, "sdr-white": { sdr_white: written },
                "workspace-axis": { workspace_axis: wanted }, workspaces: written === "dynamic" ? { workspaces: written } : { workspaces: written, min_workspaces: 1 },
                "min-workspaces": { min_workspaces: written, workspaces: "dynamic" }, cyclic: { cyclic: written },
                "direct-scanout": { direct_scanout: written }, "sdr-transfer": { sdr_transfer: wanted }, hdr: { hdr_mode: wanted }, "bit-depth": { bit_depth: written }, scale: { scale: written }, transform: { transform: wanted } })[setting]
            if (shown) root.outputs = root.outputs.map(entry => entry.name === out.name ? Object.assign({}, entry, shown) : entry)
            root.writeOwn(made)
            if (!root.pending) root.tidyLater(path)
            return
        }
        root.pending = { output: out.name, key: setting, value: wanted, previous: previous }
        root.secondsLeft = root.revertAfter
        applier.command = [root.accelRun, "niri-config", "apply-output", out.name, `${setting}=${wanted}`]
        applier.running = true
        countdown.restart()
    }
    // Moves the chosen screen to one side of the other, edges aligned, and saves every position at once.
    function place(side: string): void {
        if (root.jayActive) return
        const out = root.output, other = root.neighbour(out)
        if (!out || !other || side === root.placeOf(out, other)) return
        const a = root.logicalRect(out), b = root.logicalRect(other)
        const at = side === "right" ? { x: b.x + b.width, y: b.y } : side === "left" ? { x: b.x - a.width, y: b.y }
            : side === "below" ? { x: b.x, y: b.y + b.height } : { x: b.x, y: b.y - a.height }
        const layout = {}
        for (const entry of root.activeOutputs) {
            const rect = root.logicalRect(entry)
            layout[entry.name] = entry.name === out.name ? at : { x: rect.x, y: rect.y }
        }
        root.arrange(layout)
    }
    // Where a dragged screen comes to rest: against the nearest edge of another, never over one, corners and centres
    // caught when close. `rects` are logical { name, x, y, width, height }; returns every screen's place, the
    // top-left one at 0,0, ready for arrange().
    function settle(rects: var, name: string, x: real, y: real): var {
        const moved = rects.find(rect => rect.name === name)
        const others = rects.filter(rect => rect.name !== name)
        if (!moved) return {}
        let best = null
        const catchAt = Math.max(moved.width, moved.height) * 0.12
        const near = (at, marks) => {
            let pick = at, gap = catchAt
            for (const mark of marks) if (Math.abs(mark - at) <= gap) { pick = mark; gap = Math.abs(mark - at) }
            return pick
        }
        const clamp = (at, low, high) => Math.max(low, Math.min(high, at))
        for (const other of others) {
            const alongY = near(clamp(y, other.y - moved.height + 1, other.y + other.height - 1), [other.y, other.y + other.height - moved.height, other.y + (other.height - moved.height) / 2])
            const alongX = near(clamp(x, other.x - moved.width + 1, other.x + other.width - 1), [other.x, other.x + other.width - moved.width, other.x + (other.width - moved.width) / 2])
            const tries = [{ x: other.x + other.width, y: alongY }, { x: other.x - moved.width, y: alongY }, { x: alongX, y: other.y + other.height }, { x: alongX, y: other.y - moved.height }]
            for (const at of tries) {
                const over = others.some(rect => at.x < rect.x + rect.width && at.x + moved.width > rect.x && at.y < rect.y + rect.height && at.y + moved.height > rect.y)
                const far = Math.hypot(at.x - x, at.y - y)
                if (!over && (!best || far < best.far)) best = { x: Math.round(at.x), y: Math.round(at.y), far: far }
            }
        }
        const placed = rects.map(rect => rect.name === name && best ? Object.assign({}, rect, { x: best.x, y: best.y }) : rect)
        const left = Math.min(...placed.map(rect => rect.x)), top = Math.min(...placed.map(rect => rect.y))
        const layout = {}
        for (const rect of placed) layout[rect.name] = { x: rect.x - left, y: rect.y - top }
        return layout
    }
    // Saves where every screen sits ({ name: { x, y } }, logical pixels). Both compositors apply it by themselves.
    function arrange(layout: var): void {
        if (root.jayActive) return
        if (Object.keys(layout).length === 0) return
        root.outputs = root.outputs.map(out => layout[out.name] ? Object.assign({}, out, { position: layout[out.name] }) : out)
        root.revision++
        if (root.hyprland) { root.hypr.arrange(layout, root.outputs); return }
        if (root.rin) {
            for (const out of root.outputs) if (layout[out.name] && out.configName)
                root.setRinDisplay(`${out.configName}-position`, `${Math.round(layout[out.name].x)},${Math.round(layout[out.name].y)}`)
            return
        }
        if (root.umbriel) {
            let made = root.own
            for (const out of root.outputs) if (layout[out.name]) made = Toml.set(made, ["output", out.configName, "position"], [Math.round(layout[out.name].x), Math.round(layout[out.name].y)])
            root.writeOwn(made)
            return
        }
        if (layoutWriter.running) return
        layoutWriter.command = [root.accelRun, "niri-config", "persist-layout", JSON.stringify(layout)]
        layoutWriter.running = true
    }
    // A screen's line that says what the files below or Umbriel already say leaves once the screen took it (Umbriel
    // keeps a screen as it is when its line goes, so the line is needed only until then).
    function tidyLater(path: var): void {
        const under = Toml.get(root.below, path) ?? root.schema[["output", "<name>", path[2]].join(".")]
        if (under === undefined || !root.same(under, Toml.get(root.own, path))) return
        tidyDisplay.path = path
        tidyDisplay.restart()
    }
    function confirmJayDisplay(change: var): void {
        root.pending = change
        root.secondsLeft = root.revertAfter
        countdown.restart()
    }
    function keepDisplay(): void {
        const change = root.pending
        if (!change) return
        countdown.stop()
        root.pending = null
        if (root.jayActive) { root.jay.keepGeometry(change); return }
        if (root.rin || root.hyprland) return
        if (root.umbriel) { root.tidyLater(change.path); return }
        persister.command = [root.accelRun, "niri-config", "persist-output", change.output, `${change.key}=${change.value}`]
        persister.running = true
    }
    function revertDisplay(): void {
        const change = root.pending
        if (!change) return
        countdown.stop()
        root.pending = null
        if (root.jayActive) { root.jay.runGeometry(change, true); return }
        if (root.rin) { root.setRinDisplay(change.rinKey, change.back); return }
        if (root.hyprland) { root.hypr.restore(change.output, change.before); return }
        if (root.umbriel) {
            // Umbriel keeps a screen as it is when its line goes: the old value is written so the screen returns, and
            // a line that was not there before leaves once the screen is back.
            root.rereadFiles = true
            root.writeOwn(Toml.set(root.own, change.path, change.back))
            if (change.before === undefined) { tidyDisplay.path = change.path; tidyDisplay.restart() }
            else if (!root.same(change.before, change.back)) root.writeOwn(Toml.set(root.own, change.path, change.before))
            return
        }
        applier.command = [root.accelRun, "niri-config", "apply-output", change.output, `${change.key}=${change.previous}`]
        applier.running = true
    }

    Timer {
        id: tidyDisplay
        property var path: []
        interval: 1500
        onTriggered: if (Toml.get(root.own, tidyDisplay.path) !== undefined) root.writeOwn(Toml.set(root.own, tidyDisplay.path, undefined))
    }
    Timer {
        id: countdown
        interval: 1000
        repeat: true
        onTriggered: {
            root.secondsLeft--
            if (root.secondsLeft <= 0) root.revertDisplay()
        }
    }

    // `shipped`: the same read of iNiR's own Niri files. niri-config reads `$XDG_CONFIG_HOME/niri`, so pointed at the
    // shell's defaults it reads them as it reads a person's config.
    component Reader: Process {
        id: reader
        required property string section
        property bool shipped: false
        command: [root.accelRun, "niri-config", "get-" + reader.section]
        environment: reader.shipped ? ({ XDG_CONFIG_HOME: Quickshell.shellPath("defaults") }) : ({})
        stdout: StdioCollector {
            onStreamFinished: {
                if (reader.shipped) {
                    try {
                        const parsed = JSON.parse(text)
                        if (!parsed || parsed.error) return
                        const next = Object.assign({}, root.shipped)
                        next[reader.section] = parsed
                        root.shipped = next
                        root.revision++
                    } catch (e) {}
                    return
                }
                // A read that failed is read again on the next open.
                if (!root.parse(text, value => root.store(reader.section, value))) root.stale[reader.section] = true
            }
        }
    }
    Reader { id: inputReader; section: "input" }
    Reader { id: layoutReader; section: "layout" }
    Reader { id: animationsReader; section: "animations" }
    Reader { id: rulesReader; section: "window-rules" }
    Reader { id: shippedInput; section: "input"; shipped: true }
    Reader { id: shippedLayout; section: "layout"; shipped: true }
    Reader { id: shippedAnimations; section: "animations"; shipped: true }
    Reader { id: shippedRules; section: "window-rules"; shipped: true }
    Process {
        id: layoutWriter
        stdout: StdioCollector {
            onStreamFinished: {
                try { root.error = JSON.parse(text)?.error ? String(JSON.parse(text).error) : "" } catch (e) {}
            }
        }
        onExited: layoutSettle.restart()
    }
    // Niri reloads its config on its own; read the outputs back once it has.
    Timer { id: layoutSettle; interval: 600; onTriggered: root.reload(["outputs"]) }
    Process {
        id: outputsReader
        command: [root.accelRun, "niri-config", "outputs"]
        stdout: StdioCollector {
            onStreamFinished: if (!root.parse(text, value => root.takeOutputs(Array.isArray(value) ? value : []))) root.stale.outputs = true
        }
    }
    Process {
        id: cursorReader
        command: [root.accelRun, "niri-config", "list-cursor-themes"]
        stdout: StdioCollector {
            onStreamFinished: root.parse(text, value => { root.cursorThemes = Array.isArray(value) ? value : [] })
        }
    }
    Process {
        id: devices
        command: ["sh", "-c", "grep -i '^N: Name=' /proc/bus/input/devices; [ -d /sys/module/nvidia ] && echo nvidia-driver-loaded"]
        stdout: StdioCollector {
            onStreamFinished: {
                const names = text.toLowerCase()
                root.hasTouchpad = names.includes("touchpad")
                root.hasTrackpoint = names.includes("trackpoint")
                root.hasTablet = /wacom|huion|xp-pen|tablet|stylus/.test(names)
                root.hasTouch = /touchscreen|touch screen|goodix|elan.*touch(?!pad)/.test(names)
                root.hasNvidia = names.includes("nvidia-driver-loaded")
            }
        }
    }
    Process {
        id: writer
        property string section: ""
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const parsed = JSON.parse(text)
                    root.error = parsed?.error ? String(parsed.error) : ""
                } catch (e) {}
            }
        }
        onExited: {
            root.written(writer.section)
            if (root.queue.every(item => item.section !== writer.section)) root.reload([writer.section])
            root.next()
        }
    }
    Process {
        id: applier
        onExited: root.reload(["outputs"])
    }
    Process {
        id: hyprOutputsReader
        command: ["hyprctl", "-j", "monitors", "all"]
        stdout: StdioCollector {
            onStreamFinished: root.parse(text, value => root.takeOutputs(root.hypr.outputs(value)))
        }
    }
    // Whoever changes Rin's settings, its event says which domains: read them again, so no row shows a stale value.
    Connections {
        target: NiriService
        enabled: root.rin
        function onRinSettingsChanged(domains: var): void {
            if (domains.some(domain => root.rinDomains.includes(domain))) root.readRin()
        }
    }
    Process {
        id: rinReader
        command: ["rin", "msg", "settings", "read"].concat(root.rinDomains)
        stdout: StdioCollector {
            onStreamFinished: {
                root.rinData = root.takeRin(text, root.rinData)
                root.forget("")
                root.rinRead = true
                root.revision++
                root.takeRinOutputs()
            }
        }
    }
    Process {
        id: rinOutputsReader
        command: ["rin", "msg", "-j", "outputs"]
        stdout: StdioCollector {
            onStreamFinished: root.parse(text, value => {
                root.rinHeads = Array.isArray(value?.ok) ? value.ok : []
                root.takeRinOutputs()
            })
        }
    }
    Process {
        id: rinDescriber
        command: ["rin", "msg", "settings", "describe"].concat(root.rinDomains)
        stdout: StdioCollector {
            onStreamFinished: {
                const lines = text.trim().split("\n")
                const defaults = Object.assign({}, root.rinDefaults)
                const limits = Object.assign({}, root.rinLimits)
                for (const line of lines) {
                    try {
                        const schema = JSON.parse(line)
                        if (!schema?.domain) continue
                        const table = {}
                        for (const key of schema.keys ?? []) {
                            table[key.name] = key.default
                            const range = key.constraint?.range
                            if (range) limits[schema.domain + "/" + key.name] = { min: Number(range.min), max: Number(range.max) }
                        }
                        defaults[schema.domain] = table
                    } catch (e) {}
                }
                root.rinDefaults = defaults
                root.rinLimits = limits
                root.revision++
            }
        }
    }
    Process {
        id: rinWriter
        property var item: null
        stderr: StdioCollector { id: rinWriterErrors }
        onExited: exitCode => {
            root.error = exitCode === 0 ? "" : rinWriterErrors.text.trim().replace(/^rin msg: /, "")
            if (exitCode !== 0) root.readRin()
            if (rinWriter.item?.domain === "rin.displays") outputsSettle.restart()
            root.written(String(rinWriter.item?.domain ?? ""))
            root.rinNext()
        }
    }
    Process {
        id: rinBindsReader
        property bool again: false
        command: ["sh", "-c", 'for f in "$1"/*.toml; do [ -f "$f" ] && printf "\\n#@@inir-file %s\\n" "$f" && cat -- "$f"; done; :', "sh", root.rinBindsDir]
        stdout: StdioCollector { id: rinBindsText }
        onExited: {
            if (!rinBindsReader.again) { root.takeRinBinds(rinBindsText.text); return }
            rinBindsReader.again = false
            rinBindsReader.running = true
        }
    }
    Process {
        id: rinBindsWriter
        property bool again: false
        stderr: StdioCollector { id: rinBindsErrors }
        onExited: exitCode => {
            root.error = exitCode === 0 ? "" : rinBindsErrors.text.trim() || Translation.tr("Could not save Rin's keys.")
            root.errorFile = exitCode === 0 ? "" : root.rinBindsOwn
            if (rinBindsWriter.again) { rinBindsWriter.again = false; root.writeRinBinds() }
            else root.readRinBinds()
        }
    }
    Process {
        id: persister
        onExited: root.reload(["outputs"])
    }
}
