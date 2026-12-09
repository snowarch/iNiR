pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import qs.modules.common
import qs.modules.common.functions

Singleton {
    id: root

    property list<var> widgets: []
    readonly property bool ready: _scanDone
    readonly property string widgetsDir: `${Directories.configPath}/inir/widgets`
    readonly property bool standalone: Quickshell.env("INIR_STANDALONE_WINDOW") === "1"
    property string scanError: ""
    property string operationError: ""
    property bool _scanDone: false
    property bool _native: false
    property bool _checked: false
    property bool _scanBusy: false
    property bool _queued: true
    property bool _forceQueued: false
    property int _generation: 0
    readonly property string _session: String(Date.now())

    Component.onCompleted: capability.running = true

    Instantiator {
        model: ScriptModel {
            objectProp: "servicePath"
            values: root.standalone ? [] : root.widgets.filter(w => w.servicePath.length > 0)
        }
        delegate: Loader {
            required property var modelData
            source: modelData.servicePath
        }
    }

    Connections {
        target: Config
        function onReadyChanged() { root._seedMissingConfig() }
        function onCustomWidgetDataSyncedChanged() { root._seedMissingConfig() }
    }

    function reload(): void {
        root._requestScan(true)
        if (root.standalone) ShellExec.ipc("customWidgets", "reload")
    }

    function refresh(): void { root._requestScan(false) }

    function _requestScan(force: bool): void {
        root._queued = true
        root._forceQueued = root._forceQueued || force
        root._nextScan()
    }

    function _nextScan(): void {
        if (!root._checked || root._scanBusy || !root._queued) return
        root._queued = false
        const force = root._forceQueued
        root._forceQueued = false
        root._scanBusy = true
        root._generation++
        _scanProcess.command = root._native
            ? [Directories.inir, "cli", "widgets", "scan", String(Quickshell.processId), root._session, force ? "reload" : "refresh"]
            : [Directories.scriptsPath + "/lib/accel-run", "scan-widgets", root.widgetsDir,
                "p" + Quickshell.processId + "-" + root._session + "-" + root._generation]
        _scanProcess.running = true
    }

    function _scanFinished(): void {
        root._scanBusy = false
        Qt.callLater(root._nextScan)
    }

    Process {
        id: capability
        command: [Directories.inir, "cli", "widgets", "--probe"]
        stdout: StdioCollector { id: capabilityOut }
        onExited: code => {
            root._native = code === 0 && capabilityOut.text.trim() === "widgets-v1"
            root._checked = true
            root._nextScan()
            root._nextMutation()
        }
    }

    Process {
        id: _scanProcess
        stdout: StdioCollector { id: _scanCollector }
        stderr: StdioCollector { id: _scanStderr }
        onExited: code => {
            if (code !== 0) {
                root.scanError = _scanStderr.text.trim() || "Widget discovery failed"
                root._scanFinished()
                return
            }
            try {
                const reply = JSON.parse(_scanCollector.text)
                const entries = root._native ? reply.entries : reply
                if (!Array.isArray(entries)) throw new Error("Invalid widget catalogue")
                const next = root._parseResults(entries)
                root.scanError = root._native ? (reply.issues ?? []).join("\n") : ""
                root._publish(next)
            } catch (e) {
                root.scanError = String(e)
                root._scanFinished()
            }
        }
    }

    function _publish(next: var): void {
        const kept = root.widgets.filter(w => next.some(n => n.id === w.id && n.qmlPath === w.qmlPath && n.servicePath === w.servicePath))
        if (kept.length !== root.widgets.length) {
            root.widgets = kept
            Qt.callLater(() => root._completeScan(next))
        } else root._completeScan(next)
    }

    function _completeScan(next: var): void {
        root._scanDone = true
        root._seedMissingConfig(next)
        if (JSON.stringify(root.widgets) !== JSON.stringify(next)) root.widgets = next
        root._scanFinished()
    }

    // Validate manifest fields, returns array of warning strings (empty = valid)
    function _validateManifest(id: string, m: var, dir: string): list<string> {
        const warnings = [];
        if (!m.name) warnings.push(`${id}: missing "name" field`);
        if (!m.version) warnings.push(`${id}: missing "version" field`);
        if (m.keyboardFocus !== undefined && typeof m.keyboardFocus !== "boolean")
            warnings.push(`${id}: "keyboardFocus" must be true or false`);
        const qmlFile = m.main || (id.charAt(0).toUpperCase() + id.slice(1) + ".qml");
        // configKeys type validation
        if (m.configKeys && typeof m.configKeys === "object") {
            for (const key in m.configKeys) {
                const spec = m.configKeys[key];
                const validTypes = ["int", "real", "bool", "string"];
                if (spec?.type && validTypes.indexOf(spec.type) < 0)
                    warnings.push(`${id}: configKey "${key}" has unknown type "${spec.type}"`);
            }
        }
        return warnings;
    }

    function _parseResults(entries: var): var {
        const result = [];
        for (const entry of entries) {
            if (typeof entry.id !== "string" || entry.id.startsWith(".") || !entry.manifest || typeof entry.manifest !== "object" || Array.isArray(entry.manifest)) continue
            const m = entry.manifest;
            const warnings = root._validateManifest(entry.id, m, entry.dir);
            if (warnings.length > 0)
                console.warn("[CustomWidgets]", warnings.join("; "));
            const qmlFile = m.main || (entry.id.charAt(0).toUpperCase() + entry.id.slice(1) + ".qml");
            const load = entry.load || entry.dir;
            // A face per family, under the family's id: { main, slots, desktop }, `main` or `desktop` at least. `desktop` names the widget's own
            // drawing for each of that family's widget designs ({ "<design>": "File.qml" }): worn on the desktop
            // in place of `main`'s card while the person has that design.
            const faces = {};
            for (const key of Object.keys(m)) {
                const face = m[key];
                const file = face && typeof face === "object" && typeof face.main === "string" ? face.main.trim() : "";
                const desktop = {};
                const drawn = face && typeof face === "object" && !Array.isArray(face) && face.desktop && typeof face.desktop === "object" ? face.desktop : {};
                for (const design of Object.keys(drawn)) {
                    if (typeof drawn[design] === "string" && drawn[design].trim().length > 0)
                        desktop[design] = `file://${load}/${drawn[design].trim()}`;
                }
                if (file.length > 0 || Object.keys(desktop).length > 0)
                    faces[key] = { path: file.length > 0 ? `file://${load}/${file}` : "", slots: Array.isArray(face.slots) ? face.slots : [], desktop: desktop };
            }
            result.push({
                id: entry.id,
                managed: entry.managed === true,
                name: m.name || entry.id,
                icon: m.icon || "widgets",
                version: m.version || "1.0",
                author: m.author || "",
                description: m.description || "",
                category: m.category || "",
                qmlPath: `file://${load}/${qmlFile}`,
                servicePath: typeof m.service === "string" && m.service.trim().length > 0 ? `file://${load}/${m.service.trim()}` : "",
                faces: faces,
                dirPath: entry.dir,
                configKeys: m.configKeys || {},
                options: Array.isArray(m.options) ? m.options : [],
                conditions: m.conditions || {},
                resizableAxes: m.resizableAxes || {},
                defaultSize: m.defaultSize || { width: 200, height: 100 },
                sizes: Array.isArray(m.sizes) ? m.sizes : [],
                defaultConfig: m.defaultConfig || {},
                keyboardFocus: m.keyboardFocus === true,
                valid: warnings.length === 0,
                warnings: warnings
            });
        }
        return result;
    }


    function _readCustomConfig(widgetId: string, key: string): var {
        return Config.getNestedValue("background.widgets.custom." + widgetId + "." + key, undefined);
    }

    function _defaultForSpec(spec: var): var {
        if (spec && spec.default !== undefined)
            return spec.default;
        const type = spec?.type ?? "bool";
        if (type === "bool") return false;
        if (type === "string") {
            if (spec?.options && spec.options.length > 0) {
                const first = spec.options[0];
                return (first && typeof first === "object") ? (first.value ?? first.label ?? first.displayName ?? "") : first;
            }
            return "";
        }
        return 0;
    }

    function _widgetDefaults(widget: var, index: int): var {
        let defaults = {
            enable: false,
            placementStrategy: "free",
            x: 240 + index * 36,
            y: 240 + index * 28,
            widgetScale: 100,
            widgetOpacity: 100,
            colorMode: "auto",
            dim: 0,
            backgroundOpacity: 0.06,
            borderWidth: 1,
            borderOpacity: 0.08,
            cornerRadius: -1
        };
        const axes = widget.resizableAxes || {};
        const size = widget.defaultSize || {};
        if (axes.width && size.width !== undefined) defaults[axes.width] = size.width;
        if (axes.height && size.height !== undefined) defaults[axes.height] = size.height;
        if (axes.uniform && axes.uniform !== "widgetScale" && size.width !== undefined)
            defaults[axes.uniform] = size.width;
        const extraDefaults = widget.defaultConfig || {};
        for (const key in extraDefaults)
            defaults[key] = extraDefaults[key];
        const configKeys = widget.configKeys || {};
        for (const key in configKeys)
            defaults[key] = root._defaultForSpec(configKeys[key]);
        for (const option of widget.options || [])
            if (option?.key && option.default !== undefined && !option.shell) defaults[option.key] = option.default;
        return defaults;
    }

    function _seedMissingConfig(entries = root.widgets): void {
        if (!Config.ready || !Config.customWidgetDataSynced || !root._scanDone || entries.length === 0)
            return;
        let updates = {};
        for (let i = 0; i < entries.length; i++) {
            const widget = entries[i];
            const defaults = root._widgetDefaults(widget, i);
            for (const key in defaults) {
                if (root._readCustomConfig(widget.id, key) === undefined)
                    updates["background.widgets.custom." + widget.id + "." + key] = defaults[key];
            }
        }
        if (Object.keys(updates).length > 0)
            Config.setNestedValues(updates);
    }

    // Get a custom widget's config value (freeform namespace)
    function getConfigValue(widgetId: string, key: string, defaultValue: var): var {
        return Config.getNestedValue("background.widgets.custom." + widgetId + "." + key, defaultValue);
    }

    // Set a custom widget's config value
    function setConfigValue(widgetId: string, key: string, value: var): void {
        Config.setNestedValue("background.widgets.custom." + widgetId + "." + key, value);
    }

    // Create a new widget from template
    function create(name: string): bool {
        if (!/^[a-z][a-z0-9-]{0,63}$/.test(name) || name === "constructor" || name === "prototype") {
            root.operationError = "Widget name must start with a letter and contain lowercase letters, digits and dashes"
            return false
        }
        const pascal = name.charAt(0).toUpperCase() + name.slice(1).replace(/-([a-z])/g, (_, c) => c.toUpperCase());
        // Each installed plugin that offers a face for custom widgets hands its template over (plugin.json `customWidget`).
        const faces = {};
        const templates = [];
        for (const id of Object.keys(Plugins.manifests).sort()) {
            const offer = Plugins.manifests[id]?.customWidget;
            const template = Plugins.path(id, String(offer?.face ?? ""));
            if (template.length === 0) continue;
            faces[id] = Object.assign({ main: template.split("/").pop() }, Array.isArray(offer.slots) ? { slots: offer.slots } : {});
            templates.push(template);
        }
        const manifest = Object.assign({
            name: pascal,
            icon: "widgets",
            version: "1.0",
            author: "",
            description: "Custom desktop widget",
            category: "custom",
            main: `${pascal}.qml`
        }, faces, {
            defaultConfig: { placementStrategy: "free", widgetScale: 100, widgetOpacity: 100, colorMode: "auto", dim: 0, x: 200, y: 200 },
            configKeys: {
                label: { type: "string", default: pascal, label: "Widget label" },
                showIcon: { type: "bool", default: true, label: "Show icon" }
            },
            resizableAxes: { uniform: "widgetScale" },
            defaultSize: { width: 200, height: 80 }
        });
        const source = `// ${pascal} — custom iNiR desktop widget
// Full SDK reference: inir-hub guides/widgets.md
// Example widget: defaults/widgets/example-widget/

import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import qs
import qs.services              // Audio, Battery, DateTime, Network, Weather, ResourceUsage, MprisController, Notifications
import qs.modules.common        // Config, Appearance, Directories, GlobalStates
import qs.modules.common.functions // ColorUtils, StringUtils, DateUtils, FileUtils
import qs.modules.common.widgets   // 130+ components (StyledText, MaterialSymbol, RippleButton, CircularProgress, Graph, CavaVisualizer...)
import qs.modules.shared.background.widgets // AbstractBackgroundWidget base class

AbstractBackgroundWidget {
    id: root

    configEntryName: "custom.${name}"
    defaultConfig: ({
        placementStrategy: "free", widgetScale: 100, widgetOpacity: 100,
        colorMode: "auto", dim: 0, x: 200, y: 200
    })

    implicitWidth: content.implicitWidth + Math.round(16 * scaleFactor)
    implicitHeight: content.implicitHeight + Math.round(16 * scaleFactor)
    resizableAxes: ({ uniform: "widgetScale" })
    resizeMinWidth: 80
    resizeMinHeight: 40

    // Read your widget's config keys with null-safe access:
    //   _readConfigKey("label") ?? "fallback"
    // Write config:
    //   Config.setNestedValue("background.widgets.custom.${name}.label", value)

    // Card background using inherited appearance controls
    Rectangle {
        anchors.fill: parent
        radius: root.cornerRadiusOverride >= 0 ? root.cornerRadiusOverride : Appearance.rounding.normal
        color: root.backgroundOpacity > 0 ? ColorUtils.applyAlpha(root.colText, root.backgroundOpacity) : "transparent"
        border { width: root.borderWidth; color: ColorUtils.applyAlpha(root.colText, root.borderOpacity) }
    }

    Column {
        id: content
        anchors.centerIn: parent
        spacing: Math.round(6 * root.scaleFactor)

        Row {
            spacing: Math.round(6 * root.scaleFactor)
            anchors.horizontalCenter: parent.horizontalCenter
            MaterialSymbol {
                text: "schedule"
                iconSize: Math.round(20 * root.scaleFactor)
                color: root.colText
                anchors.verticalCenter: parent.verticalCenter
            }
            StyledText {
                text: DateTime.time
                font {
                    pixelSize: Math.round(Appearance.font.pixelSize.large * root.scaleFactor)
                    family: Appearance.font.family.numbers
                }
                color: root.colText
                anchors.verticalCenter: parent.verticalCenter
            }
        }
        StyledText {
            text: root._readConfigKey("label") ?? "${pascal}"
            font.pixelSize: Math.round(Appearance.font.pixelSize.small * root.scaleFactor)
            color: ColorUtils.applyAlpha(root.colText, 0.6)
            anchors.horizontalCenter: parent.horizontalCenter
        }
    }

    // Available services (all reactive, auto-update):
    //   DateTime.time, DateTime.date, DateTime.uptime
    //   Weather.data.temp, Weather.data.description, Weather.enabled
    //   Battery.percentage (0-1), Battery.isCharging, Battery.available
    //   Audio.value (0-2.0), Audio.sink?.audio?.muted, Audio.ready
    //   Network.wifi, Network.networkName, Network.networkStrength (0-100)
    //   ResourceUsage.cpuUsage (0-1), ResourceUsage.memoryUsedPercentage (call ensureRunning() first)
    //   MprisController.titleOf(MprisController.activePlayer), MprisController.displayPlayers
    //   Notifications.unread, Notifications.list

    // Available components (import qs.modules.common.widgets):
    //   Text:     StyledText, MaterialSymbol (icon font — "wifi", "battery_full", "volume_up", etc)
    //   Buttons:  RippleButton, FloatingActionButton, MenuButton, GroupButton
    //   Progress: CircularProgress, StyledProgressBar, Graph (line chart)
    //   Input:    StyledSlider, StyledSpinBox, StyledSwitch, MaterialTextField
    //   Layout:   FadeLoader (animated show/hide), CollapsibleSection, Revealer
    //   Shapes:   MaterialShape, Circle, GlassBackground
    //   Audio:    CavaVisualizer (spectrum), CavaProcess, WaveVisualizer
    //   Effects:  StyledDropShadow, StyledRectangularShadow, StyledBlurEffect

    // Theming — always use tokens, never hardcode:
    //   Colors:   Appearance.colors.colPrimary, .colOnLayer0, .colError, .colSecondaryContainer
    //   Fonts:    Appearance.font.pixelSize.{small,normal,large,huge}, .family.{main,numbers,monospace}
    //   Rounding: Appearance.rounding.{small,normal,large,full}
    //   root.colText adapts to wallpaper brightness automatically
}`;
        root._enqueue({ verb: "create", id: name, args: [name, JSON.stringify(manifest, null, 4), source, ...templates] })
        return true
    }

    function remove(widgetId: string): bool {
        if (!/^[A-Za-z0-9][A-Za-z0-9_-]{0,63}$/.test(widgetId)) {
            root.operationError = "Invalid widget id"
            return false
        }
        root._enqueue({ verb: "remove", id: widgetId, args: [widgetId] })
        return true
    }

    function installExample(): void {
        root._enqueue({ verb: "example", id: "example-widget", args: [root._exampleWidgetPath] })
    }

    function openWidgetDir(widgetId: string): void {
        const dirPath = widgetId ? `${root.widgetsDir}/${widgetId}` : root.widgetsDir
        Qt.openUrlExternally("file://" + dirPath)
    }

    readonly property string _exampleWidgetPath: FileUtils.trimFileProtocol(Quickshell.shellPath("defaults/widgets/example-widget"))
    property var _mutations: []
    property var _current: null

    function _enqueue(job: var): void {
        root._mutations = root._mutations.concat([job])
        root._nextMutation()
    }

    function _nextMutation(): void {
        if (!root._checked || root._current !== null || root._mutations.length === 0) return
        root._current = root._mutations[0]
        root._mutations = root._mutations.slice(1)
        root.operationError = ""
        const job = root._current
        mutation.command = root._native
            ? [Directories.inir, "cli", "widgets", job.verb, ...job.args]
            : root._legacyCommand(job)
        mutation.running = true
    }

    function _changed(): void {
        root.refresh()
        if (root.standalone) ShellExec.ipc("hub", "changed", ["widget"])
        else Hub.refreshCached()
    }

    Process {
        id: mutation
        stdout: StdioCollector { id: mutationOut }
        stderr: StdioCollector { id: mutationError }
        onExited: code => {
            const job = root._current
            if (code !== 0) {
                root.operationError = mutationError.text.trim() || ("Widget " + job.verb + " failed")
                console.warn("[CustomWidgets]", root.operationError)
            } else {
                if (job.verb !== "discard") root._changed()
                if (job.verb === "remove") {
                    try {
                        const reply = JSON.parse(mutationOut.text)
                        if (reply.undo) {
                            const args = [job.id, String(reply.undo)]
                            Undo.offer(Translation.tr("Removed %1").arg(job.id),
                                () => root._enqueue({ verb: "restore", id: job.id, args: args }),
                                () => root._enqueue({ verb: "discard", id: job.id, args: args }))
                        }
                    } catch (e) {
                        root.operationError = String(e)
                    }
                }
            }
            root._current = null
            Qt.callLater(root._nextMutation)
        }
    }

    function _legacyCommand(job: var): var {
        return ["bash", "-c", root._legacyMutation, "inir-widgets", root.widgetsDir, Directories.inir,
            (Quickshell.env("XDG_STATE_HOME") || Directories.homePath + "/.local/state"), job.verb, ...job.args]
    }

    // Only for CLI releases without widgets-v1. Values are positional arguments.
    readonly property string _legacyMutation: `
set -eu
root="$1"; cli="$2"; state="$3"; verb="$4"; shift 4
mkdir -p "$root"
case "$verb" in
create|example)
    if [ "$verb" = create ]; then id="$1"; manifest="$2"; source="$3"; shift 3; else id=example-widget; fi
    [ ! -e "$root/$id" ] && [ ! -L "$root/$id" ] || { echo "$id already exists" >&2; exit 3; }
    stage=$(mktemp -d -p "$root" .local-create-XXXXXXXX)
    trap 'rm -rf -- "$stage"' EXIT
    if [ "$verb" = create ]; then
        main=$(printf '%s' "$manifest" | jq -er .main)
        for face in "$@"; do cp -- "$face" "$stage/"; done
        printf '%s\n' "$manifest" >"$stage/widget.json"
        printf '%s' "$source" >"$stage/$main"
    else
        cp -a -- "$1/." "$stage/"
    fi
    chmod 755 "$stage"
    mv -T -n -- "$stage" "$root/$id"
    [ ! -e "$stage" ] || { echo "$id already exists" >&2; exit 3; }
    ;;
remove)
    id="$1"
    registry="$state/inir/hub/installed.json"
    if [ -f "$registry" ]; then
        kind=$(jq -er --arg id "$id" '.items[$id].kind // ""' "$registry")
        if [ "$kind" = widget ]; then
            "$cli" hub remove "$id" --json >/dev/null
            printf '%s\n' '{"managed":true}'
            exit 0
        fi
    fi
    [ -f "$root/$id/widget.json" ] || exit 7
    held=$(mktemp -d -p "$root" .local-undo-XXXXXXXX)
    printf '%s' "$id" > "$held/id"
    if ! mv -T -- "$root/$id" "$held/widget"; then rm -rf -- "$held"; exit 1; fi
    printf '{"undo":"%s"}\n' "\${held##*/}"
    ;;
restore|discard)
    id="$1"; token="$2"
    case "$token" in .local-undo-*) ;; *) exit 2;; esac
    case "$token" in */*) exit 2;; esac
    held="$root/$token"
    [ -d "$held" ] && [ ! -L "$held" ] && [ "$(cat "$held/id")" = "$id" ] || exit 6
    if [ "$verb" = restore ]; then
        mv -T -n -- "$held/widget" "$root/$id"
        [ ! -e "$held/widget" ] && [ ! -L "$held/widget" ] || { echo "$id already exists; undo copy retained" >&2; exit 3; }
    fi
    rm -rf -- "$held"
    ;;
esac
`
}
