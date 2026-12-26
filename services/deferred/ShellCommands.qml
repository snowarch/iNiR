pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import qs.services
import qs.modules.common
import "root:modules/common/functions/Find.js" as Find

/**
 * Everything `inir` can be told, to look through in plain words, try, and put on a key: the shell's actions under their
 * translated names, and after them every other function of its command, as its own reference says it (English). Whoever
 * shows it calls ensure(); each family draws it with its own controls.
 *
 * An entry: { id, name, note, icon, kind, words: ["record", "toggle"], args: ["name"], values: [] }
 */
Singleton {
    id: root

    property bool wanted: false
    property var targets: []
    function ensure(): void { root.wanted = true }
    FileView {
        path: root.wanted ? Quickshell.shellPath("scripts/lib/ipc.json") : ""
        onLoaded: try { root.targets = JSON.parse(text()).targets ?? [] } catch (error) {}
    }

    // The shorter way to say an action that is a function of the command as it is.
    readonly property var shorter: ({
        "screen-record": ["record", "toggle"], "screenshot": ["region", "screenshot"], "color-picker": ["colorPicker", "pick"], "open-clipboard": ["clipboard", "toggle"], "lock-screen": ["lock", "activate"],
        "open-session": ["session", "toggle"], "open-settings": ["settings", "open"], "open-cheatsheet": ["cheatsheet", "toggle"], "toggle-overview": ["overview", "toggle"], "toggle-dashboard": ["dashboard", "toggle"],
        "open-sidebar-left": ["sidebarLeft", "toggle"], "open-sidebar-right": ["sidebarRight", "toggle"], "toggle-control-panel": ["controlPanel", "toggle"], "toggle-media-controls": ["mediaControls", "toggle"],
        "toggle-osk": ["osk", "toggle"], "toggle-tiling": ["tiling", "toggle"], "toggle-gamemode": ["gamemode", "toggle"], "toggle-dnd": ["notifications", "toggleSilent"], "change-wallpaper": ["wallpaperSelector", "toggle"],
        "toggle-mute": ["audio", "mute"], "toggle-mic-mute": ["audio", "micMute"], "volume-up": ["audio", "volumeUp"], "volume-down": ["audio", "volumeDown"], "brightness-up": ["brightness", "increment"], "brightness-down": ["brightness", "decrement"],
        "media-play-pause": ["mpris", "playPause"], "media-next": ["mpris", "next"], "media-previous": ["mpris", "previous"], "zoom-in": ["zoom", "zoomIn"], "zoom-out": ["zoom", "zoomOut"],
        "dark-mode": ["colorMode", "set", "dark"], "light-mode": ["colorMode", "set", "light"]
    })
    // Actions that want something written after them.
    readonly property var asking: ({ "install-package": "vim", "remove-package": "vim", "todo": Translation.tr("buy milk"), "accent-color": "#88c0d0" })
    readonly property var kinds: [["tools", Translation.tr("Tools")], ["media", Translation.tr("Media")], ["system", Translation.tr("System")], ["appearance", Translation.tr("Appearance")], ["settings", Translation.tr("Settings")],
        ["custom", Translation.tr("Yours")], ["setup", Translation.tr("Setup")], ["rest", Translation.tr("More")]]
    function kindName(kind: string): string { return root.kinds.find(one => one[0] === kind)?.[1] ?? "" }

    readonly property var actions: {
        const order = root.kinds.map(kind => kind[0])
        return Array.from(GlobalActions.allActions ?? []).map(action => {
            const sample = root.asking[action.id]
            return root.entry(action.id, action.name, action.description ?? "", action.icon ?? "", order.includes(action.category) ? action.category : "system",
                sample ? ["globalActions", "runWithArgs", action.id] : action.command ?? root.shorter[action.id] ?? ["globalActions", "run", action.id], sample ? [sample] : [], [], Array.from(action.keywords ?? []))
        }).map((one, at) => ({ one, at })).sort((a, b) => order.indexOf(a.one.kind) - order.indexOf(b.one.kind) || a.at - b.at).map(each => each.one)
    }
    // Answers for scripts and tools of whoever works on the shell are left to `inir help`.
    readonly property var rest: {
        const said = {}, out = []
        for (const one of root.actions) said[one.words.join(" ")] = true
        for (const target of root.targets) {
            if (target.family !== "shared" && target.family !== Plugins.active || /^(dev|irisDev|settingsNav|globalActions|loginScreen)$/.test(target.name)) continue
            for (const one of target.functions ?? []) {
                if (said[target.name + " " + one.name] || !one.description || (one.args ?? []).length > 2 || /^(status|state|get|list|diagnose|simulate|current|tokens|proof|refresh|motioned)$|State$|Snapshot$|Rects$/.test(one.name)) continue
                out.push(root.entry(target.name + "." + one.name, one.description, "", "terminal", "rest", [target.name, one.name], one.args ?? [], one.values ?? [], [target.name, one.name]))
            }
        }
        return out
    }
    readonly property var entries: root.actions.concat(root.rest)
    function entry(id: string, name: string, note: string, icon: string, kind: string, words: var, args: var, values: var, keywords: var): var {
        return { id, name, note, icon, kind, words, args, values, find: Find.entry(name, keywords.concat(keywords.map(word => Translation.tr(word.charAt(0).toUpperCase() + word.slice(1))), id.replace(/[-.]/g, " ")).join(" "), root.kindName(kind), note) }
    }

    function among(query: string): var { return query.trim().length === 0 ? root.entries : Find.among(root.entries, query) }
    // Only what is called by those words, for a list that has other things in it.
    function likely(query: string): var {
        const terms = Find.asked(query)
        return terms.length === 0 ? [] : Find.among(root.actions, query).filter(one => one.args.length === 0 && terms.every(term => Find.weigh(term, one.find) >= 2.2))
    }

    // ── What to do with one ─────────────────────────────────────────────
    function withArgs(one: var, text: string): var {
        const said = text.trim()
        return one.args.length === 0 || said.length === 0 ? one.words : one.words.concat(one.args.length === 1 ? [said] : said.split(/\s+/))
    }
    function line(words: var): string { return "inir " + words.map(word => /^[\w.,:\/#+-]+$/.test(word) ? word : "'" + word.replace(/'/g, "'\\''") + "'").join(" ") }
    // The command goes to the shell on screen, also from the window of Settings, that is a program of its own.
    function run(words: var): void { Quickshell.execDetached([Directories.inir].concat(words)) }
    function copy(words: var): void { Quickshell.clipboardText = root.line(words) }
    // As the compositor's own shortcuts are written.
    readonly property bool keysWritable: NiriKeybinds.tomlBinds || CompositorService.niriNative
    function bindAction(words: var): string { return NiriKeybinds.tomlBinds ? "spawn " + root.line(words) : "spawn " + ["inir"].concat(words).map(word => JSON.stringify(word)).join(" ") }
    // The keys that already do it: { "record toggle": "Mod+Alt+R" }.
    readonly property var bound: {
        const out = {}
        for (const bind of NiriKeybinds.allBinds ?? []) {
            const said = String(bind.action_raw ?? "").replace(/["';]/g, "").replace(/^spawn(-sh)?\s+/, "").trim().split(/\s+/)
            if (bind.commented || said[0]?.split("/").pop() !== "inir") continue
            const words = said.slice(1).join(" ")
            if (!out[words]) out[words] = String(bind.key_combo)
        }
        if (out["settings"]) out["settings open"] = out["settings open"] ?? out["settings"]
        return out
    }
    readonly property string modKey: { CompositorConfig.revision; return String(CompositorConfig.value({ comp: "input", key: "mod-key", fallback: "Super" }) || "Super") }
    function keysOf(one: var): string { return one ? (root.bound[one.words.join(" ")] ?? root.bound["globalActions run " + one.id] ?? "").replace(/^Mod(?=\+)/, root.modKey) : "" }
    // The keys held as the compositor writes them, for a field that hears them: "" for plain typing. What another
    // shortcut already uses never gets here, so the field is also written in.
    readonly property var heard: ({ 9: "Escape", 20: "Minus", 21: "Equal", 22: "BackSpace", 23: "Tab", 34: "BracketLeft", 35: "BracketRight", 36: "Return", 47: "Semicolon", 48: "Apostrophe", 49: "grave", 51: "Backslash", 59: "Comma", 60: "Period",
        61: "Slash", 65: "Space", 107: "Print", 110: "Home", 111: "Up", 112: "Page_Up", 113: "Left", 114: "Right", 115: "End", 116: "Down", 117: "Page_Down", 118: "Insert", 119: "Delete" })
    function pressed(event: var): string {
        const code = event.nativeScanCode, lone = event.key >= Qt.Key_F1 && event.key <= Qt.Key_F35
        const key = lone ? "F" + (event.key - Qt.Key_F1 + 1) : event.key >= Qt.Key_A && event.key <= Qt.Key_Z ? String.fromCharCode(event.key) : code >= 10 && code <= 19 ? String((code - 9) % 10) : root.heard[code] ?? ""
        const held = event.modifiers, mods = []
        if (key.length === 0 || !lone && code !== 107 && !(held & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier))) return ""
        if (held & Qt.MetaModifier) mods.push(root.modKey === "Super" ? "Mod" : "Super")
        if (held & Qt.ControlModifier) mods.push("Ctrl")
        if (held & Qt.AltModifier) mods.push(root.modKey === "Alt" ? "Mod" : "Alt")
        if (held & Qt.ShiftModifier) mods.push("Shift")
        return mods.concat([key]).join("+")
    }
    // On those keys from now on; a key that did something else stops doing it.
    function bind(words: var, combo: string): void { NiriKeybinds.applyBinds([{ combo: combo, action: root.bindAction(words), options: "" }]) }
}
