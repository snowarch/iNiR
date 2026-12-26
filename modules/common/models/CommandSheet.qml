import QtQuick
import qs.services
import qs.services.deferred

/**
 * What a page of commands does, for a family to draw: the kinds of ShellCommands or what `query` finds among them, the
 * one that is open, and what is written for it until the compositor takes its keys.
 */
QtObject {
    id: root

    property string query: ""
    property var open: null
    property string extra: ""
    property string combo: ""
    property string said: ""
    property bool failed: false
    property bool saving: false
    readonly property var icons: ({ tools: "construction", media: "music_note", system: "settings_power", appearance: "palette", settings: "tune", custom: "person", setup: "build", rest: "terminal" })
    readonly property var groups: {
        const asked = root.query.trim(), all = ShellCommands.among(asked)
        if (asked.length > 0) return all.length > 0 ? [{ kind: "", name: Translation.tr("Commands"), icon: "terminal", rows: all.slice(0, 40) }] : []
        return ShellCommands.kinds.map(kind => ({ kind: kind[0], name: kind[1], icon: root.icons[kind[0]], rows: all.filter(one => one.kind === kind[0]) })).filter(group => group.rows.length > 0)
    }
    readonly property var words: root.open ? ShellCommands.withArgs(root.open, root.extra) : []
    readonly property string line: root.open ? ShellCommands.line(root.words) : ""
    readonly property bool ready: root.open !== null && (root.open.args.length === 0 || root.extra.trim().length > 0)
    readonly property string hint: root.open ? (root.open.values.length > 0 ? root.open.values.join(", ") : root.open.args.join(" ")) : ""
    // What those keys do now, and would stop doing.
    readonly property string taken: {
        const keys = root.combo.trim(), found = keys.length > 0 ? (NiriKeybinds.allBinds ?? []).find(bind => bind.key_combo === keys && !bind.commented) : null
        return found ? Translation.trLabel(String(found.description || found.action || keys)) : ""
    }
    onQueryChanged: root.close()

    function close(): void { root.open = null; root.extra = ""; root.combo = ""; root.said = ""; root.saving = false }
    function toggle(one: var): void { const same = root.open?.id === one.id; root.close(); if (!same) root.open = one }
    function run(): void { if (root.ready) ShellCommands.run(root.words) }
    function copy(): void { if (root.open) { ShellCommands.copy(root.words); root.tell(Translation.tr("Copied"), false) } }
    function save(): void {
        if (!root.ready || root.combo.trim().length === 0 || root.saving) return
        root.said = ""
        root.saving = NiriKeybinds.setBind(root.combo.trim(), ShellCommands.bindAction(root.words), "")
    }
    function tell(words: string, failed: bool): void { root.saving = false; root.failed = failed; root.said = words }

    property Connections saved: Connections {
        target: NiriKeybinds
        enabled: root.saving
        function onBindSaved(keyCombo) { root.tell(Translation.tr("Saved: %1").arg(keyCombo), false); root.combo = "" }
        function onBindError(message) { root.tell(message, true) }
    }
    Component.onCompleted: ShellCommands.ensure()
}
