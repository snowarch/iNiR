pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import qs
import qs.modules.common
import qs.modules.common.widgets
import qs.services
import "japaneseTypography/JapaneseTypographyPresets.js" as JapanesePresets
import "root:modules/common/glyph/GlyphArt.js" as Glyphs

// Every desktop widget's options as rows: Settings and the edit sheets draw them. A widget lists its own in `options` of
// its widget.json and a family its rows in `widgetOptions` of its plugin.json; this file adds what every widget carries
// (being on the desktop, size, design, plate, position) and answers the conditions. A row names its widget and key: it
// reads what the screen in front shows and writes the base value with every screen's own copy cleared
// (`DesktopWidgetLayout.setEverywhere`), so a value set from the quick controls never silently beats the row.
QtObject {
    id: root

    readonly property string output: String((GlobalStates.focusedScreen ?? Quickshell.screens[0])?.name ?? "")
    // Widgets the active family draws a face for, and the ones on by default.
    readonly property var faced: DesktopWidgetRegistry.entries.filter(entry => DesktopWidgetRegistry.hasFace(entry.key, Plugins.active))
        .map(entry => entry.key)
    readonly property var onByDefault: DesktopWidgetRegistry.entries.filter(entry => entry.defaultOn).map(entry => entry.key)

    function value(widget: string, key: string, fallback: var, outputName: var): var {
        Config.revision
        return DesktopWidgetLayout.value(outputName || root.output, widget, key, fallback)
    }
    function on(widget: string): bool {
        Config.revision
        return DesktopWidgetLayout.effectiveEnabled(widget, root.onByDefault.includes(widget))
    }
    function onOutput(widget: string, outputName: var): bool {
        if (!outputName) return root.on(widget)
        void Config.revision
        return DesktopWidgetLayout.enabled(outputName, widget, root.onByDefault.includes(widget))
    }
    function resolved(widget: string, outputName: var): var {
        Config.revision
        const own = String(root.value(widget, DesktopWidgetDesign.spec.key, DesktopWidgetDesign.defaultFor(widget), outputName))
        const hasFace = root.faced.includes(widget) || (widget.startsWith("custom.")
            && DesktopWidgetRegistry.customFace(widget, DesktopWidgetDesign.faceDesign).length > 0)
        return DesktopWidgetDesign.resolve(widget, own, hasFace)
    }
    function face(widget: string, outputName: var): bool { return root.onOutput(widget, outputName) && root.resolved(widget, outputName).face }
    // The widget's own Material drawing, with no design laid over it: its style rows mean something.
    function material(widget: string, outputName: var): bool {
        const design = root.resolved(widget, outputName)
        return root.onOutput(widget, outputName) && !design.face && (design.design === "individual" || design.design === "original")
    }
    // Not the face (Material, iNstrument or Readout): the shared card and its plate.
    function plain(widget: string, outputName: var): bool {
        const design = root.resolved(widget, outputName)
        return root.onOutput(widget, outputName) && !design.face && design.design !== "original"
    }
    // What iNstrument or Readout lays over the widget's own keys, or the keys a face design draws its own way
    // (`ignores` in its `faces` entry): those rows have nothing to change while it does.
    function overlay(widget: string, outputName: var): var {
        const design = root.resolved(widget, outputName)
        if (!design.face)
            return DesktopWidgetDesign.values(widget, design.design)
        const own = ({})
        if (!root.faced.includes(widget) && !DesktopWidgetDesign.drawsIn(widget, design.wear))
            return own
        const ignored = DesktopWidgetDesign.faceDesignOf(design.wear)?.ignores
            ?? (design.wear === DesktopWidgetDesign.faceDesign ? DesktopWidgetDesign.spec.ignores : [])
        for (const key of ignored ?? [])
            own[key] = null
        return own
    }
    function effective(widget: string, key: string, fallback: var, outputName: var): var {
        const over = root.overlay(widget, outputName)
        return over[key] !== undefined ? over[key] : root.value(widget, key, fallback, outputName)
    }
    function is(widget: string, key: string, fallback: var, wanted: var): bool {
        return String(root.effective(widget, key, fallback)) === String(wanted)
    }

    readonly property var groups: DesktopWidgetRegistry.groups
    // Clusters of the section's column, in the order people look for them.
    readonly property var clusters: [
        { caption: "Every widget", groups: ["Arranging", "Power saving"] },
        { caption: "Time", groups: ["Clock", "World clock", "Month Calendar", "Upcoming Events", "Date badge", "Day progress", "Timers", "System uptime"] },
        { caption: "Music", groups: ["Media Controls", "Now Cards", "Lyrics", "Visualizer"] },
        { caption: "System", groups: ["System Monitor", "Battery", "Controls", "Screen time", "Weather", "News"] },
        { caption: "Yours", groups: ["Notes", "Todo", "User card", "Palette", "Custom image", "Image converter", "Recent Cards", "Wallpaper Cards", "Type Cards"] },
        { caption: "Art", groups: ["Decorative shape", "Japanese Typography", "Editorial", "Mascot"] }
    ]
    readonly property var order: root.clusters.reduce((all, cluster) => all.concat(cluster.groups), [])

    function row(widget: string, key: string, label: string, kind: string, fallback: var, extra: var): var {
        const spec = Object.assign({ section: "widgets", group: root.groups[widget], page: "widget", widget: widget, key: key,
            path: "background.widgets." + widget + "." + key, label: label, kind: kind, fallback: fallback }, extra ?? {})
        // A run of switches is the wall the page must not be: a widget's switches refine it, so they wait behind its
        // Fine-tune unless a row says `tune: false` (the plate, which people come to turn off).
        if (spec.tune === undefined && kind === "switch") spec.tune = true
        // `shell`: the row shows a shell key every surface reads (the weather's place), not one of the widget's own.
        if (spec.shell) spec.path = spec.shell
        const when = spec.when
        // A Hub widget's own options are read by every face it has (Material's sidebars, the Island, Waffle), so they
        // show while it is off the desktop too; its size, look and place stay with the desktop card.
        const everyFace = widget.startsWith("custom.") && spec.page === "widget" && key !== "sizeClass"
        spec.showIf = outputName => (everyFace || root.onOutput(widget, outputName))
            && root.overlay(widget, outputName)[key] === undefined && (when === undefined || when(outputName))
        delete spec.when
        return spec
    }
    function choices(list: var): var {
        return list.map(entry => ({ label: entry[1], value: entry[0], glyph: entry[2] }))
    }
    // The colours a `colour` row offers when its manifest lists none: nobody types a hex code.
    readonly property var inks: Glyphs.INKS
    // A `file` or `folder` row opens the system's chooser: nobody types a path.
    property var _picking: null
    property string _pickingOutput: ""
    readonly property FilePickerDialog filePicker: FilePickerDialog {
        title: Translation.tr(String(root._picking?.label ?? ""))
        currentFolder: Directories.pictures
        nameFilters: root._picking?.filters ?? [Translation.tr("Images and animations") + " (*.png *.jpg *.jpeg *.webp *.gif *.apng *.svg)",
            Translation.tr("All files") + " (*)"]
        onAccepted: if (root._picking) root.write(root._picking, root._path(selectedFile), root._pickingOutput)
    }
    readonly property FilePickerDialog folderPicker: FilePickerDialog {
        selectFolder: true
        title: Translation.tr(String(root._picking?.label ?? ""))
        currentFolder: Directories.pictures
        onAccepted: if (root._picking) root.write(root._picking, root._path(selectedFolder), root._pickingOutput)
    }
    function _path(url: var): string { return decodeURIComponent(String(url).replace(/^file:\/\//, "")) }
    function pick(spec: var, outputName: var): void {
        root._picking = spec
        root._pickingOutput = String(outputName ?? "")
        if (spec.picks === "folder") root.folderPicker.open()
        else root.filePicker.open()
    }
    // What a row says under its name: a chooser's row names what was chosen.
    function captionOf(spec: var, outputName: var): string {
        if (!spec.picks) return String(spec.caption ?? "")
        const chosen = String(root.read(spec, outputName) ?? "")
        return chosen.length > 0 ? chosen.replace(/\/+$/, "").split("/").pop() : Translation.tr("Nothing chosen")
    }

    // What every widget carries: being on the desktop, its design, its plate and where it sits.
    function opening(widget: string): var {
        return [{ section: "widgets", group: root.groups[widget], widget: widget, widgetEnable: true, path: "background.widgets." + widget + ".enable",
            label: "On the desktop", kind: "switch", fallback: root.onByDefault.includes(widget),
            keywords: ["show", "add", "remove", "enable", "widget", "desktop", "mostrar"] }]
    }
    function closing(widget: string, plate: bool): var {
        const designs = [["auto", "Same as every widget"]]
        const initial = DesktopWidgetDesign.defaultFor(widget)
        if (initial === "original") designs.unshift(["original", "Original"])
        if (root.faced.includes(widget) && DesktopWidgetDesign.faceDesign) {
            designs.push([DesktopWidgetDesign.faceDesign, DesktopWidgetDesign.spec.faceLabel])
        }
        for (const entry of DesktopWidgetDesign.faceDesigns) {
            if (DesktopWidgetDesign.drawsIn(widget, entry.value))
                designs.push([entry.value, entry.label, entry.glyph])
        }
        if (!DesktopWidgetDesign.faceDesign || !DesktopWidgetRegistry.entry(widget)?.faceOnly)
            designs.push([DesktopWidgetDesign.spec.plain, "Material"])
        if (DesktopWidgetDesign.supports(widget)) designs.push(["instrument", "iNstrument"], ["readout", "Readout"])
        const out = [
            root.row(widget, DesktopWidgetDesign.spec.key, "Design", "choice", initial, { page: "look", tune: true, scope: "instance", choices: root.choices(designs),
                when: () => designs.length > 2, keywords: ["design", "look", "style", "material", "instrument", "readout"] })
        ]
        const plated = output => (plate && root.resolved(widget, output).design !== "original") || root.face(widget, output)
        out.push(
            root.row(widget, "showBackground", "Background", "switch", root.bareDefault(widget), { page: "look", tune: false, when: plated,
                apply: (next, output) => root.plateValues(next, root.value(widget, "backgroundOpacity", 0.16, output)),
                description: "The plate behind the widget.", keywords: ["background", "plate", "card", "surface", "fondo", "superficie"] }),
            root.row(widget, "showBorder", "Outline", "switch", root.bareDefault(widget), { page: "look", when: plated,
                apply: (next, output) => Object.assign({ showBorder: next }, next && Number(root.value(widget, "borderOpacity", 0.08, output)) <= 0 ? { borderOpacity: 0.2 } : {},
                    next && Number(root.value(widget, "borderWidth", 1, output)) <= 0 ? { borderWidth: 1 } : {}),
                keywords: ["outline", "border", "line", "borde"] }),
            root.row(widget, "borderOpacity", "Outline strength", "range", 0.08, { page: "look", tune: true, min: 0, max: 1, step: 0.02, scale: 100, unit: " %",
                when: output => plated(output) && Boolean(root.value(widget, "showBorder", root.outlineDefault(widget, output), output)) }),
            root.row(widget, "borderWidth", "Outline width", "range", 1, { page: "look", tune: true, min: 0, max: 8, step: 1, unit: " px",
                when: output => plated(output) && Boolean(root.value(widget, "showBorder", root.outlineDefault(widget, output), output)) }))
        out.push(...root._familyOptionsFor(widget, "*").map(option => root._row(widget, option)))
        if (plate) out.push(
            root.row(widget, "backgroundOpacity", "Background strength", "range", root.bareDefault(widget) ? 0.16 : 0, { page: "look", min: 0, max: 1, step: 0.02, scale: 100, unit: " %",
                when: output => root.plain(widget, output) && Boolean(root.value(widget, "showBackground", root.plateDefault(widget, output), output)) }),
            // Settings kept these two; the edit sheet lost them when it took over the widget manager (his 10-30)
            // A style without glass ignores the switch: no row rather than a dead one.
            root.row(widget, "useBlur", "Blur background", "switch", false, { page: "look", tune: true,
                when: output => root.plain(widget, output) && Boolean(root.value(widget, "showBackground", root.plateDefault(widget, output), output))
                    && root.blurAvailable(widget, output),
                keywords: ["blur", "frosted", "glass", "desenfoque"] }),
            root.row(widget, "blurStrength", "Blur strength", "range", 100, { page: "look", tune: true, min: 0, max: 150, step: 5, unit: " %",
                when: output => root.plain(widget, output) && Boolean(root.value(widget, "showBackground", root.plateDefault(widget, output), output))
                    && Boolean(root.value(widget, "useBlur", false, output)) && root.blurAvailable(widget, output),
                keywords: ["blur", "frost", "glass", "strength", "desenfoque"] }))
        out.push(
            root.row(widget, "cornerRadius", "Corners", "range", -1, { page: "look", tune: true, min: -1, max: 48, step: 1, unit: " px", lowLabel: "Theme",
                when: output => plated(output) && (Boolean(root.value(widget, "showBackground", root.plateDefault(widget, output), output))
                    || (root.overlay(widget, output).showBorder === undefined && Boolean(root.value(widget, "showBorder", root.outlineDefault(widget, output), output)))),
                keywords: ["corner", "radius", "round", "esquinas", "redondeo"] }),
            root.row(widget, "colorMode", "Ink", "choice", "auto", { page: "look", tune: true, when: output => root.plain(widget, output),
                choices: root.choices([["auto", "Auto"], ["light", "Light ink"], ["dark", "Dark ink"]]), keywords: ["ink", "text", "colour", "color", "contrast"] }),
            root.row(widget, "widgetScale", "Scale", "range", 100, { page: "arrange", min: 50, max: 200, step: 10, unit: " %", keywords: ["size", "scale", "zoom", "tamaño"] }),
            root.row(widget, "widgetOpacity", "Opacity", "range", 100, { page: "look", min: 10, max: 100, step: 5, unit: " %" }),
            root.row(widget, "dim", "Dimming", "range", 0, { page: "look", min: 0, max: 100, step: 5, unit: " %", zeroLabel: "Off" }),
            root.row(widget, "placementStrategy", "Position", "choice", "free", { page: "arrange", tune: true,
                choices: root.choices([["free", "Free position"], ["leastBusy", "Quietest spot"], ["mostBusy", "Busiest spot"]]),
                keywords: ["position", "place", "auto", "quiet", "busy", "posición"] }),
            root.row(widget, "locked", "Lock position", "switch", false, { page: "arrange", tune: true, keywords: ["lock", "pin", "fixed", "bloquear"] }))
        return out
    }
    // Material's medium and large weather is the forecast face: the pill's own sizes and parts mean nothing there.
    function weatherForecast(): bool { return root.holds("weather", "forecast") }
    // Switched on over a strength of 0 (a bare widget's default) the plate stayed invisible: it comes with one.
    function plateValues(on: bool, strength: var): var {
        return on && Number(strength) <= 0 ? { showBackground: true, backgroundOpacity: 0.16 } : { showBackground: on }
    }
    // The rows are built once per registry: a fallback read there made every Settings row rebuild when the shared
    // material changed (1.5 s frozen). Built with the bare default; `read` asks the material when it reads.
    function bareDefault(widget: string): bool { return !(DesktopWidgetRegistry.byKey[widget]?.bare ?? false) }
    function blurAvailable(widget: string, outputName: var): bool {
        return DesktopWidgetLook.look.blurAvailable({ bare: !root.bareDefault(widget), familyFaced: root.face(widget, outputName) })
    }
    function plateDefault(widget: string, outputName: var): bool {
        const familyFaced = root.face(widget, outputName)
        const lender = familyFaced ? DesktopWidgetDesign.faceDesignOf(root.resolved(widget, outputName).wear)?.family ?? "" : ""
        return DesktopWidgetLook.lookOf(lender).plateByDefault({ bare: !root.bareDefault(widget), familyFaced })
    }
    function outlineDefault(widget: string, outputName: var): bool {
        return root.bareDefault(widget) || root.face(widget, outputName)
    }
    readonly property var _allRows: root.widgetRows.concat(root.customRows)
    readonly property var batchAppearance: ["showBackground", "backgroundOpacity", "useBlur", "blurStrength", "cornerRadius",
        "showBorder", "borderOpacity", "borderWidth", "widgetOpacity", "dim", "colorMode"]
    readonly property var batchPrism: ["iris.prism", "iris.shadow", "iris.grain"]
    readonly property var _batchOutputs: {
        void Config.revision
        const outputs = new Set(Quickshell.screens.map(screen => screen.name))
        for (const output of DesktopWidgetLayout.savedOutputNames()) outputs.add(output)
        return [...outputs].filter(output => output && DesktopWidgetLayout.outputAllowed(output))
    }
    function _everyRows(key: string): var {
        const out = []
        for (const spec of root._allRows) {
            if (spec.key !== key || !spec.widget || spec.shell) continue
            for (const output of root._batchOutputs) {
                if (!spec.showIf(output)) continue
                const bare = Boolean(DesktopWidgetRegistry.byKey[spec.widget]?.bare) && !root.face(spec.widget, output)
                if (bare && ["showBorder", "showBackground"].includes(key) && !root.read(spec, output)) continue
                out.push({ spec, output })
            }
        }
        return out
    }
    function batchRows(keys: var): var {
        return keys.map(key => {
            const spec = root._everyRows(key)[0]?.spec
            return spec ? Object.assign({}, spec, { batchKey: key, path: "batch:" + key }) : null
        }).filter(spec => spec !== null)
    }
    function everyState(key: string): string {
        void Config.revision
        const seen = root._everyRows(key).map(entry => String(root.read(entry.spec, entry.output)))
        if (seen.length === 0) return ""
        return seen.every(value => value === seen[0]) ? seen[0] : "mixed"
    }
    function batchId(key: string): string { return "batch:" + key }
    function setEvery(key: string, next: var): int {
        const widgets = new Map()
        for (const { spec, output } of root._everyRows(key)) {
            const values = spec.apply ? spec.apply(next, output) : { [key]: next }
            const existing = widgets.get(spec.widget) ?? {}
            widgets.set(spec.widget, Object.assign(existing, values))
        }
        const entries = [...widgets]
        for (const [widget, values] of entries)
            DesktopEditHistory.rememberOption(root.batchId(key), widget, "", Object.keys(values), "")
        if (entries.length > 0) DesktopWidgetLayout.setEverywhereMany(entries)
        return entries.length
    }
    function size(widget: string): var {
        const sizes = DesktopWidgetRegistry.sizesOf(widget)
        const labels = { small: "Small", medium: "Medium", large: "Large" }
        return root.row(widget, "sizeClass", "Size", "choice", sizes[0] ?? "medium", { when: () => sizes.length > 1,
            choices: root.choices(["small", "medium", "large"].filter(size => sizes.includes(size)).map(size => [size, labels[size]])),
            keywords: ["size", "small", "medium", "large", "tamaño"] })
    }
    // A family's own rows for a widget (`widgetOptions` in its plugin.json; "*": for every widget it wears).
    readonly property var familyOptions: Plugins.manifests[Plugins.active]?.widgetOptions ?? ({})
    function _familyOptionsFor(widget: string, group: string): var {
        const own = Array.from(root.familyOptions[group] ?? [])
        const seen = new Set(own.map(option => option.key))
        const sources = new Map()
        for (const face of DesktopWidgetDesign.faceDesigns) {
            if (!face.family || face.family === Plugins.active || !DesktopWidgetDesign.drawsIn(widget, face.value))
                continue
            sources.set(face.family, (sources.get(face.family) ?? []).concat(face.value))
        }
        for (const [family, designs] of sources) {
            for (const option of Plugins.manifests[family]?.widgetOptions?.[group] ?? []) {
                if (seen.has(option.key)) continue
                seen.add(option.key)
                own.push(Object.assign({}, option, { when: [{ wears: designs }, option.when] }))
            }
        }
        return own
    }
    readonly property var widgetRows: DesktopWidgetRegistry.entries.reduce((all, entry) => all.concat(root._rowsOf(entry)), [])
    function _rowsOf(entry: var): var {
        const widget = entry.key
        const rows = list => (list ?? []).map(option => root._row(widget, option))
        return root.opening(widget).concat([root.size(widget)], rows(root._familyOptionsFor(widget, widget)), rows(entry.options),
            root.closing(widget, entry.plate !== false))
    }
    // A person's own widget: the `options` of its widget.json, the same rows a built-in widget lists (order, pages,
    // conditions, choices, colours, choosers). One from before that only has `configKeys` gets a row per key.
    readonly property var customRows: CustomWidgets.widgets.reduce((all, entry) => all.concat(
        root._customRows(entry), root.closing("custom." + entry.id, true)), [])
    function _customRows(entry: var): var {
        const widget = "custom." + entry.id
        if ((entry.options ?? []).length > 0)
            return [root.size(widget)].concat(entry.options.map(option => root._row(widget, Object.assign({ restorable: true }, option))), [
                root.row(widget, "restoreDefaults", "Restore defaults", "action", undefined, { button: "Restore", page: "look",
                    run: () => root.restore(widget), when: () => root.changed(widget),
                    keywords: ["reset", "default", "restore", "restaurar", "predeterminado"] })])
        return Object.keys(entry.configKeys ?? {}).map(key => root._customRow(widget, key, entry.configKeys[key]))
    }
    function _customRow(widget: string, key: string, option: var): var {
        const number = option.type === "int" || option.type === "real"
        const ranged = number && option.min !== undefined && option.max !== undefined
        const listed = option.type === "string" && Array.isArray(option.options) && option.options.length > 0
        return root.row(widget, key, option.label ?? key, option.type === "bool" ? "switch" : ranged ? "range" : listed ? "choice" : "text", option.default,
            Object.assign({ restorable: true }, ranged ? { min: option.min, max: option.max, step: option.step ?? (option.type === "int" ? 1 : 0.1) } : {},
                listed ? { choices: option.options.map(one => typeof one === "object" ? { label: String(one.label ?? one.displayName ?? one.value), value: one.value ?? one.label }
                    : { label: String(one), value: one }) } : {}))
    }
    // A person's widget back to what its manifest says, every option at once.
    function _restorable(widget: string): var {
        return root.customRows.filter(spec => spec.widget === widget && spec.restorable && spec.fallback !== undefined && !spec.shell)
    }
    function changed(widget: string): bool {
        Config.revision
        return root._restorable(widget).some(spec => String(root.read(spec)) !== String(spec.fallback))
    }
    function restore(widget: string): void {
        const values = ({})
        for (const spec of root._restorable(widget)) values[spec.key] = spec.fallback
        DesktopWidgetLayout.setEverywhere(widget, values)
    }
    // A sheet's page of a widget's rows, minus the keys it draws itself.
    function sheetRows(widget: string, page: string, exclude: var): var {
        Config.revision
        return root._allRows.filter(spec => spec.widget === widget && spec.page === page && !spec.widgetEnable
            && !(exclude ?? []).includes(spec.key))
    }
    function _row(widget: string, option: var): var {
        const extra = Object.assign({}, option)
        for (const field of ["key", "label", "type", "default", "when", "sets", "write"])
            delete extra[field]
        if (option.choices)
            extra.choices = root.choices(option.choices)
        // A colour is picked from swatches; a file or a folder from the system's chooser.
        let kind = option.type
        if (kind === "colour") {
            kind = "choice"
            extra.choices = (option.choices ?? root.inks).map(entry => ({ label: entry[1], value: entry[0], colour: entry[0], swatch: entry[0] }))
        } else if (kind === "file" || kind === "folder") {
            extra.picks = kind
            extra.button = "Choose"
            kind = "action"
        }
        if (option.when !== undefined)
            extra.when = outputName => root.holds(widget, option.when, outputName)
        const writer = root.writers[option.write]
        if (writer)
            extra.apply = next => writer(widget, option.key, next)
        else if (option.sets)
            extra.apply = (next, outputName) => root._sets(widget, option, next, outputName)
        const spec = root.row(widget, option.key, option.label, kind, option.default, extra)
        if (spec.picks) spec.run = () => root.pick(spec)
        return spec
    }
    // A manifest's `when`: "face", "material", "plain", a name from its `conditions`, { key: value or values }, { key:
    // { above: n } }, { key: { is: value, otherwise: value while unset } }, a list (all of them), { any: [...] }, { not: ... },
    // { wears: design or designs } (which of the family's face designs draws it), { widget: key or keys } (which widget).
    function holds(widget: string, when: var, outputName: var): bool {
        if (when === undefined)
            return true
        if (Array.isArray(when))
            return when.every(part => root.holds(widget, part, outputName))
        if (typeof when === "string") {
            if (when === "face") return root.face(widget, outputName)
            if (when === "material") return root.material(widget, outputName)
            if (when === "plain") return root.plain(widget, outputName)
            return root.holds(widget, (DesktopWidgetRegistry.byKey[widget] ?? DesktopWidgetRegistry.customEntry(widget))?.conditions?.[when], outputName)
        }
        if (when.any)
            return when.any.some(part => root.holds(widget, part, outputName))
        if (when.not !== undefined)
            return !root.holds(widget, when.not, outputName)
        if (when.wears !== undefined)
            return root.face(widget, outputName) && [].concat(when.wears).includes(root.resolved(widget, outputName).wear)
        if (when.widget !== undefined)
            return [].concat(when.widget).includes(widget)
        return Object.keys(when).every(key => {
            const wanted = when[key]
            const seen = root.effective(widget, key, wanted?.otherwise !== undefined ? wanted.otherwise : root._default(widget, key, outputName), outputName)
            return root._matches(seen, wanted?.is !== undefined ? wanted.is : wanted)
        })
    }
    function _matches(seen: var, wanted: var): bool {
        if (Array.isArray(wanted))
            return wanted.some(one => root._matches(seen, one))
        if (typeof wanted === "boolean")
            return Boolean(seen) === wanted
        if (wanted?.above !== undefined)
            return Number(seen) > wanted.above
        return String(seen) === String(wanted)
    }
    function _default(widget: string, key: string, outputName: var): var {
        if (key === "sizeClass")
            return DesktopWidgetRegistry.sizesOf(widget)[0]
        if (key === "showBackground")
            return root.plateDefault(widget, outputName)
        if (key === "showBorder")
            return root.outlineDefault(widget, outputName)
        const custom = widget.startsWith("custom.") ? DesktopWidgetRegistry.customEntry(widget) : null
        if (custom)
            return (custom.options ?? []).find(row => row.key === key)?.default ?? custom.configKeys?.[key]?.default ?? custom.defaultConfig?.[key]
        const entry = DesktopWidgetRegistry.byKey[widget]
        const option = (entry?.options ?? []).concat(root._familyOptionsFor(widget, widget), root._familyOptionsFor(widget, "*"))
            .find(row => row.key === key)
        return option ? option.default : entry?.defaultConfig?.[key]
    }
    // A choice that writes more: `sets` by value; { if, to } changes a key only while it holds that value.
    function _sets(widget: string, option: var, next: var, outputName: var): var {
        const out = { [option.key]: next }
        const also = option.sets[String(next)] ?? {}
        for (const key of Object.keys(also)) {
            const entry = also[key]
            if (entry?.to === undefined)
                out[key] = entry
            else if (String(root.value(widget, key, root._default(widget, key, outputName), outputName)) === String(entry.if))
                out[key] = entry.to
        }
        return out
    }
    // Japanese typography keeps a preset's values together, so its rows write through it (`write` in the manifest).
    readonly property string _japanese: "background.widgets.japaneseTypography"
    readonly property var writers: ({
        "japanese.layout": (widget, key, next) => root.relative(widget, JapanesePresets.composition(root._japanese, next)),
        "japanese.type": (widget, key, next) => root.relative(widget, JapanesePresets.font(root._japanese, next)),
        "japanese.colours": (widget, key, next) => next === "custom" ? { palettePreset: "custom", paletteMode: "manual" }
            : root.relative(widget, JapanesePresets.palette(root._japanese, next)),
        "japanese.composition": (widget, key, next) => root.relative(widget, JapanesePresets.setValue(root._japanese, key, next, "composition")),
        "japanese.font": (widget, key, next) => root.relative(widget, JapanesePresets.setValue(root._japanese, key, next, "font")),
        "japanese.palette": (widget, key, next) => root.relative(widget, JapanesePresets.setValue(root._japanese, key, next, "palette"))
    })
    // What a row shows and what it writes (IrisOptions.currentValue / commit route `spec.widget` rows here).
    function read(spec: var, outputName: var): var {
        if (spec.batchKey) {
            const state = root.everyState(spec.batchKey)
            return state === "mixed" || state === "" ? undefined
                : spec.kind === "switch" ? state === "true" : spec.kind === "range" ? Number(state) : state
        }
        if (spec.widgetEnable) return root.on(spec.widget)
        if (spec.shell) return Config.getNestedValue(spec.shell, spec.fallback)
        if (spec.key === "sizeClass")
            return root.value(spec.widget, "sizeClass", undefined, outputName) ?? DesktopWidgetStacks.reported[spec.widget]?.size ?? spec.fallback
        const plate = spec.key === "showBackground" ? root.plateDefault(spec.widget, outputName)
            : spec.key === "showBorder" ? root.outlineDefault(spec.widget, outputName)
            : spec.key === "backgroundOpacity" ? (root.plateDefault(spec.widget, outputName) ? 0.16 : 0) : spec.fallback
        return outputName && !root.instanceOption(spec)
            ? DesktopWidgetLayout.baseValue(spec.widget, spec.key, undefined) ?? root.value(spec.widget, spec.key, plate, outputName)
            : root.value(spec.widget, spec.key, plate, outputName)
    }
    // Only readers known to honor the output record get local writes. Legacy Clock components,
    // service-owned data (e.g. world-clock cities), and Hub content still use the shared model.
    function instanceOption(spec: var): bool {
        return !spec.shell && (spec.scope === "instance"
            || ["widgetOpacity", "dim", "showBackground", "showBorder", "borderOpacity", "borderWidth",
                "backgroundOpacity", "useBlur", "blurStrength", "cornerRadius", "colorMode"].includes(spec.key)
            || Plugins.families.includes(String(spec.key ?? "").split(".")[0]))
    }
    function optionId(spec: var, outputName: var): string {
        if (spec.batchKey) return root.batchId(spec.batchKey)
        if (spec.shell) return String(spec.shell)
        if (!spec.widget || !spec.key || spec.widgetEnable) return ""
        return JSON.stringify([spec.widget, spec.key, root.instanceOption(spec) ? String(outputName ?? "") : ""])
    }
    function write(spec: var, next: var, outputName: var): void {
        if (spec.batchKey) { root.setEvery(spec.batchKey, next); return }
        if (spec.widgetEnable) { DesktopWidgetLayout.setGloballyEnabled(spec.widget, Boolean(next)); return }
        if (spec.shell) {
            DesktopEditHistory.rememberOption(root.optionId(spec, outputName), "", "", [spec.shell], spec.shell)
            DesktopEditHistory.trackBasePaths([spec.shell])
            Config.setNestedValue(spec.shell, next)
            return
        }
        let value = next
        if (spec.key === "timezones") value = Array.from(next ?? []).slice(0, WorldClock.maxTimezones)
        const values = spec.apply ? spec.apply(value, outputName) : ({})
        if (!spec.apply) values[spec.key] = value
        const target = root.instanceOption(spec) ? String(outputName ?? "") : ""
        DesktopEditHistory.rememberOption(root.optionId(spec, outputName), spec.widget, target, Object.keys(values), "")
        if (target)
            DesktopWidgetLayout.setValues(target, spec.widget, values)
        else
            DesktopWidgetLayout.setEverywhere(spec.widget, values)
    }
    function choicesFor(source: string): var {
        if (source === "timezones") return WorldClock.comboModel.map(entry => ({ label: entry.label, value: entry.tz }))
        if (source === "shapes") return DesktopWidgetShapes.choices.map(entry => ({ label: entry.label, value: entry.value }))
        if (source === "mascotPoses") return MascotCatalog.desktopWidgetPosesForGroup(String(root.value("mascot", "poseFilter", "all")))
            .map(pose => ({ label: String(pose).replace(/[-_]/g, " ").replace(/^./, first => first.toUpperCase()), value: pose }))
        if (source === "screens") return Quickshell.screens.map(screen => ({ label: String(screen.name), value: String(screen.name) }))
        return []
    }
    // A preset's updates come as full paths; rows write keys relative to their widget.
    function relative(widget: string, updates: var): var {
        const prefix = "background.widgets." + widget + "."
        const out = ({})
        for (const path of Object.keys(updates)) out[path.startsWith(prefix) ? path.slice(prefix.length) : path] = updates[path]
        return out
    }

    // Arranging and power: what every widget shares.
    readonly property var sharedRows: [
        { section: "widgets", group: "Arranging", label: "Edit desktop widgets", description: "Carry a widget near another and it lines up; drop it on one that is taken and it finds the nearest free spot. Hold Alt to place it freely.",
            kind: "action", button: "Edit", run: () => { GlobalStates.settingsOverlayOpen = false; GlobalStates.setWidgetEditMode(true) },
            keywords: ["arrange", "move", "edit", "drag", "editar", "mover"] },
        { section: "widgets", group: "Arranging", label: "Snap", description: "To the grid, the screen's edges and centre, and the widgets around.", path: "background.widgets.editGrid.snap", kind: "switch", fallback: true,
            keywords: ["snap", "magnet", "grid", "align", "guides", "imán", "alinear"] },
        { section: "widgets", group: "Arranging", label: "Grid", path: "background.widgets.editGrid.size", visibleWhen: "background.widgets.editGrid.snap", kind: "range", fallback: 32, min: 8, max: 128, step: 8, unit: " px" },
        { section: "widgets", group: "Arranging", label: "Fade with windows", description: "Widgets fade when windows are open on the workspace.", path: "background.widgets.dynamicOpacity", kind: "range", fallback: 0, min: 0, max: 100, step: 10, unit: " %", zeroLabel: "Off",
            keywords: ["fade", "windows", "opacity", "hide"] },
        { section: "widgets", group: "Power saving", label: "Power saving", path: "background.widgets.powerSaving.enable", kind: "switch", fallback: true, keywords: ["power", "battery", "pause", "energía"] },
        { section: "widgets", group: "Power saving", label: "Pause in game mode", tune: true, path: "background.widgets.powerSaving.pauseOnGameMode", visibleWhen: "background.widgets.powerSaving.enable", kind: "switch", fallback: true },
        { section: "widgets", group: "Power saving", label: "Pause on fullscreen", tune: true, path: "background.widgets.powerSaving.pauseOnFullscreen", visibleWhen: "background.widgets.powerSaving.enable", kind: "switch", fallback: true },
        { section: "widgets", group: "Power saving", label: "Pause while windows are open", tune: true, path: "background.widgets.powerSaving.pauseWhenWindowsPresent", visibleWhen: "background.widgets.powerSaving.enable", kind: "switch", fallback: false },
        { section: "widgets", group: "Power saving", label: "Show paused effect", path: "background.widgets.powerSaving.showPausedEffect", visibleWhen: "background.widgets.powerSaving.enable", kind: "switch", fallback: false, tune: true }
    ]
    readonly property var rows: root.sharedRows.concat(root.widgetRows)

}
