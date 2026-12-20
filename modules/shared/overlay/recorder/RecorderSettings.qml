pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.shared.overlay
import qs.services
import qs.services.deferred
import "controls"
import "recorderView.js" as View
import "config.js" as ConfigModel

// Replay & advanced settings inside the native Recorder tool.
// Backend-free: `config` in, `edit(entry, value, runtimeChoices)` out; the host owns parsing, writing and reloads.
Item {
    id: root

    // Contract.
    property var schema: ({})
    property var config: ({})
    property string group: ""
    // Live state for mode-page action labels (optional; defaults to idle).
    property var state: ({})
    // Verified duration of the replay buffer currently running, in seconds. 0 = unknown; never guess from config.
    property real runningBufferSeconds: 0
    // Capability results keyed by entry.path: arrays of strings or { value, label, unavailable? }.
    // Present key (even []) is authoritative; absent key falls back to schema choices + monitors.
    property var dynamicChoices: ({})
    // Optional capabilities.catalog.audio for structured audio input picking.
    property var audioCatalog: ({})
    // Full capabilities catalog for webcam setup choices and visibility predicates.
    property var catalog: ({})
    signal edit(var entry, var value, var runtimeChoices)
    signal batchEdit(var edits, var runtimeChoices)
    signal captureRequested(var entry)
    signal action(string logicalName)
    signal openFolder(string path)
    signal back()

    // Optional host feedback (fallback when `banners` is empty) and structured persistent banners.
    // banners: [{ id, text, kind: "error"|"warning"|"info", actionLabel?, dismissLabel? }]
    property string errorText: ""
    property string noticeText: ""
    property bool busy: false
    property var banners: []
    signal bannerAction(string id)
    signal bannerDismiss(string id)
    // True while chord capture owns the keyboard, so Settings Esc does not fire.
    property bool captureActive: false
    // Field whose popup currently owns the first Escape press.
    property var openFieldPopup: null

    readonly property real d: OverlayLook.d
    property string currentGroup: ""

    readonly property var groups: {
        var gs = View.asArray(root.schema ? root.schema.groups : null);
        if (gs.length === 0) {
            var entries = View.asArray(root.schema ? root.schema.entries : null);
            gs = [];
            var seen = {};
            for (var i = 0; i < entries.length; i++) {
                var id = entries[i] && entries[i].group ? String(entries[i].group) : "";
                if (!id || seen[id]) continue;
                seen[id] = true;
                gs.push({ id: id, label: id.charAt(0).toUpperCase() + id.slice(1) });
            }
        }
        return View.visibleGroups(root.schema, gs, root.config, root.catalog);
    }
    readonly property var monitorNames: root.screenNames()
    readonly property var pageSections: View.visibleSections(root.schema, root.currentGroup, root.config, root.catalog)
    readonly property string configuredBufferText: {
        var seconds = View.replayDuration(root.config);
        return seconds > 0 ? Translation.tr("%1 s buffer").arg(seconds) : "";
    }
    readonly property real verifiedBufferSeconds: Number(root.runningBufferSeconds) > 0
        ? Number(root.runningBufferSeconds) : 0
    readonly property string saveReplayLabel: root.verifiedBufferSeconds > 0
        ? Translation.tr("Save last %1 s").arg(Math.round(root.verifiedBufferSeconds))
        : Translation.tr("Save replay")
    readonly property bool recording: root.state !== null && root.state !== undefined && root.state.record === true
    readonly property bool paused: root.state !== null && root.state !== undefined && root.state.paused === true
    readonly property bool replaying: root.state !== null && root.state !== undefined && root.state.replay === true
    readonly property bool streaming: root.state !== null && root.state !== undefined && root.state.stream === true
    readonly property bool stateKnown: root.state !== null && root.state !== undefined && typeof root.state === "object"
        && (root.hasOwn(root.state, "replay") || root.hasOwn(root.state, "record") || root.hasOwn(root.state, "idle"))
    readonly property bool canSaveReplay: !root.stateKnown || root.replaying
    readonly property string homeDir: Quickshell.env("HOME") || ""
    readonly property string recordingsPath: View.recordingsDirectory(root.config, { record: true }, root.homeDir)
    readonly property string replaysPath: View.recordingsDirectory(root.config, { replay: true }, root.homeDir)
    readonly property string screenshotsPath: View.screenshotsDirectory(root.config, root.homeDir)
    readonly property var pageActions: root.actionsFor(root.currentGroup)
    readonly property string pageActionsNote: root.actionsNote(root.currentGroup)

    readonly property string pageTitle: root.currentGroup.length === 0
        ? Translation.tr("Replay & advanced") : Translation.tr(View.groupLabel(root.schema, root.currentGroup))
    readonly property string pageSubtitle: root.currentGroup.length === 0 ? Translation.tr("Choose a mode") : ""
    readonly property string pageLimitation: {
        if (root.currentGroup !== "hotkeys") return "";
        var parts = [];
        if (RecorderHotkeys.available) {
            parts.push(Translation.tr("Keyboard shortcuts are saved as niri key bindings. The GSR-UI keyboard hotkey enable option is not used on niri; clear a shortcut to remove its binding."));
            if (RecorderHotkeys.error.length > 0) parts.push(RecorderHotkeys.error);
        } else {
            parts.push(RecorderHotkeys.limitation);
        }
        parts.push(Translation.tr("Controller hotkeys are not available in this recorder. Saved controller bindings are preserved."));
        return parts.join("\n");
    }
    readonly property string backTip: Translation.tr("Back to recorder home")

    readonly property var bannerList: {
        var list = View.asArray(root.banners);
        var out = [];
        for (var i = 0; i < list.length; i++) {
            var b = list[i];
            if (!b || typeof b !== "object") continue;
            var text = String(b.text ?? "").trim();
            if (!text) continue;
            var kind = String(b.kind ?? "info");
            if (kind !== "error" && kind !== "warning") kind = "info";
            var id = String(b.id ?? "");
            // Only setup is actionable; restart / capture notices never carry process or dismiss actions.
            var action = id === "setup" ? String(b.actionLabel ?? "") : "";
            out.push({
                id: id,
                text: text,
                kind: kind,
                actionLabel: action,
                dismissLabel: ""
            });
        }
        if (out.length === 0) {
            var fallback = root.errorText.length > 0 ? root.errorText
                : (root.noticeText.length > 0 ? root.noticeText : (root.busy ? Translation.tr("Saving…") : ""));
            if (fallback.length > 0)
                out.push({ id: "", text: fallback, kind: root.errorText.length > 0 ? "error" : "info", actionLabel: "", dismissLabel: "" });
        }
        return out;
    }

    implicitWidth: Math.round(340 * root.d)
    implicitHeight: Math.round(460 * root.d)
    width: parent ? parent.width : implicitWidth
    height: parent ? parent.height : implicitHeight

    function screenNames(): var {
        var list = Quickshell.screens || [];
        var out = [];
        for (var i = 0; i < list.length; i++) {
            var name = list[i] && list[i].name ? String(list[i].name) : "";
            if (name.length > 0) out.push(name);
        }
        return out;
    }
    function isKnownGroup(id: string): bool {
        if (!id || id.length === 0) return false;
        var gs = root.groups;
        for (var i = 0; i < gs.length; i++) {
            if (gs[i] && gs[i].id === id) return true;
        }
        return false;
    }
    function dismissFieldPopup(): void {
        var field = root.openFieldPopup;
        root.openFieldPopup = null;
        if (field && typeof field.closePopup === "function") field.closePopup();
    }
    function syncGroup(): void {
        root.dismissFieldPopup();
        root.currentGroup = root.isKnownGroup(root.group) ? root.group : "";
        pageScroll.contentY = 0;
        indexScroll.contentY = 0;
    }
    function selectGroup(id: string): void {
        root.dismissFieldPopup();
        root.currentGroup = id;
        pageScroll.contentY = 0;
        indexScroll.contentY = 0;
    }
    function goBack(): void {
        root.back();
    }
    function runPageAction(action: var): void {
        if (!action) return;
        var folder = String(action.folder ?? "");
        if (folder === "recordings") root.openFolder(root.recordingsPath);
        else if (folder === "replays") root.openFolder(root.replaysPath);
        else if (folder === "screenshots") root.openFolder(root.screenshotsPath);
        else root.action(String(action.id ?? ""));
    }
    function valueFor(entry: var): var {
        if (!entry) return undefined;
        if (entry.type === "hotkey") {
            // A shortcut is active only when its owned niri binding was read back.
            var live = RecorderHotkeys.bindings ? RecorderHotkeys.bindings[String(entry.path)] : null;
            if (live && live.owned && live.value !== undefined) return live.value;
            return null;
        }
        if (entry.type === "webcam_setup" || entry.path === View.WEBCAM_SETUP_PATH)
            return View.webcamSetupValue(root.schema, root.config, entry.group || root.currentGroup);
        var raw = ConfigModel.getPath(root.config, entry.path, undefined);
        if (raw === undefined || raw === null) {
            var fallback = View.defaultFor(root.schema, entry);
            return fallback === undefined || fallback === null ? fallback : View.cloneValue(fallback);
        }
        return raw;
    }
    function hotkeyIssue(entry: var): string {
        if (!entry || entry.type !== "hotkey") return "";
        var live = RecorderHotkeys.bindings ? RecorderHotkeys.bindings[String(entry.path)] : null;
        if (live && live.conflict) {
            var where = live.conflict.file
                ? " (" + String(live.conflict.file).split("/").pop() + ":" + live.conflict.line + ")" : "";
            return Translation.tr("%1 is already used in niri%2").arg(String(live.conflict.chord)).arg(where);
        }
        return "";
    }
    function fieldEditable(entry: var): bool {
        if (!entry) return false;
        if (entry.type === "hotkey")
            return RecorderHotkeys.available && RecorderHotkeys.writable && !RecorderHotkeys.busy && !root.busy && root.captureActive === false;
        if (entry.type === "joystick" || String(entry.path || "").indexOf("main.joystick") === 0)
            return false;
        if (entry.path === "main.hotkeys_enable_option")
            return false;
        return true;
    }
    function hasOwn(obj: var, key: string): bool {
        return obj !== null && obj !== undefined && typeof obj === "object"
            && Object.prototype.hasOwnProperty.call(obj, key);
    }
    function webcamSetupChoicesFor(entry: var): var {
        return View.webcamSetupChoices(root.schema, root.config,
            entry && entry.group ? entry.group : root.currentGroup, root.catalog);
    }
    function runtimeChoicesFor(entry: var): var {
        if (entry && (entry.type === "webcam_setup" || entry.path === View.WEBCAM_SETUP_PATH))
            return root.webcamSetupChoicesFor(entry);
        if (!entry || entry.dynamic !== true) return undefined;
        var map = root.dynamicChoices;
        if (map && root.hasOwn(map, String(entry.path))) return map[String(entry.path)];
        // Absent key: choice field falls back to schema labels + live monitors. Never synthesize label-less values.
        return undefined;
    }
    function editOptionsFor(entry: var): var {
        if (!entry || entry.dynamic !== true) return undefined;
        var supplied = root.runtimeChoicesFor(entry);
        if (supplied !== undefined) return supplied;
        if (typeof entry.path === "string" && /(?:^|\.)record_area_option$/.test(entry.path)) {
            var fallback = View.fallbackChoicesFor(entry, root.monitorNames);
            var values = [];
            for (var i = 0; i < fallback.length; i++) values.push(fallback[i].value);
            return values;
        }
        return undefined;
    }
    function emitEdit(entry: var, value: var): void {
        if (!entry) return;
        if (entry.type === "webcam_setup" || entry.path === View.WEBCAM_SETUP_PATH) {
            root.emitWebcamSetup(entry, value);
            return;
        }
        root.edit(entry, value, root.editOptionsFor(entry));
    }
    function emitWebcamSetup(entry: var, value: var): void {
        if (!entry) return;
        var edits = View.webcamSetupEdits(root.schema,
            entry.group ? String(entry.group) : root.currentGroup, String(value ?? ""));
        if (edits.length > 0) root.batchEdit(edits, undefined);
    }
    function emitCapture(entry: var): void {
        if (!entry) return;
        root.captureRequested(entry);
    }
    function componentFor(entry: var): var {
        if (!entry) return null;
        switch (String(entry.type || "")) {
        case "bool": return boolComp;
        case "enum":
        case "webcam_setup": return choiceComp;
        case "int":
        case "double": return numberComp;
        case "hotkey": return hotkeyComp;
        case "joystick": return joystickComp;
        case "audio_tracks": return audioComp;
        case "string":
        case "dir": return textComp;
        default: return null;
        }
    }
    function wireField(item: var, entry: var): void {
        if (!item || !entry) return;
        item.entry = entry;
        item.value = Qt.binding(function() { return root.valueFor(entry); });
        if (item.edited !== undefined) {
            item.edited.connect(function(value) { root.emitEdit(entry, value); });
        }
        if (entry.type === "enum" && item.monitorNames !== undefined) {
            item.monitorNames = Qt.binding(function() { return root.monitorNames; });
        }
        if ((entry.type === "enum" || entry.type === "webcam_setup") && item.runtimeChoices !== undefined) {
            item.runtimeChoices = Qt.binding(function() { return root.runtimeChoicesFor(entry); });
        }
        if (entry.type === "audio_tracks" && item.audioCatalog !== undefined) {
            item.audioCatalog = Qt.binding(function() { return root.audioCatalog; });
        }
        if (entry.type === "audio_tracks" && item.advancedView !== undefined) {
            item.advancedView = Qt.binding(function() {
                return View.advancedViewEnabled(root.schema, root.config, entry.group || root.currentGroup);
            });
        }
        if (entry.type === "audio_tracks" && item.supportApplications !== undefined) {
            item.supportApplications = Qt.binding(function() {
                var catalogAudio = root.audioCatalog;
                return !(catalogAudio && catalogAudio.supportsAppAudio === false);
            });
        }
        if ((entry.type === "hotkey" || entry.type === "joystick") && item.schema !== undefined) {
            item.schema = root.schema;
        }
        if (entry.type === "hotkey") {
            if (item.error !== undefined)
                item.error = Qt.binding(function() { return root.hotkeyIssue(entry); });
            item.enabled = Qt.binding(function() { return root.fieldEditable(entry); });
        }
        if (entry.type === "joystick" || String(entry.path || "").indexOf("main.joystick") === 0
                || entry.path === "main.hotkeys_enable_option") {
            item.enabled = Qt.binding(function() { return root.fieldEditable(entry); });
        }
        if (entry.type === "hotkey" && item.captureRequested !== undefined) {
            item.captureRequested.connect(function() { root.emitCapture(entry); });
        }
        if (item.popupOpen !== undefined) {
            item.popupOpenChanged.connect(function() {
                if (item.popupOpen) root.openFieldPopup = item;
                else if (root.openFieldPopup === item) root.openFieldPopup = null;
            });
            if (item.popupOpen) root.openFieldPopup = item;
        }
    }
    function groupGlyph(id: string): string {
        switch (id) {
        case "record": return "screen_record";
        case "replay": return "replay";
        case "stream": return "live_tv";
        case "screenshot": return "screenshot_region";
        case "general": return "tune";
        case "hotkeys": return "keyboard";
        case "editor": return "movie_edit";
        default: return "settings";
        }
    }
    function audioDetailLabel(summary: string): string {
        switch (summary) {
        case "Both": return Translation.tr("System + mic");
        case "System": return Translation.tr("System audio");
        case "Mic": return Translation.tr("Microphone");
        case "Apps": return Translation.tr("Applications");
        case "Device": return Translation.tr("Audio device");
        case "Audio": return Translation.tr("Audio");
        case "No audio": return Translation.tr("No audio");
        default: return summary;
        }
    }
    function groupMeta(id: string): string {
        var count = View.countForGroup(root.schema, id);
        var settingsText = Translation.tr("%1 settings").arg(count);
        if (id === "replay" && root.configuredBufferText.length > 0)
            return Translation.tr("%1 configured · %2").arg(root.configuredBufferText).arg(settingsText);
        if (id === "record") {
            var audioKey = View.audioSummary(root.config, { record: true });
            if (audioKey !== "No audio")
                return Translation.tr("%1 · %2").arg(root.audioDetailLabel(audioKey)).arg(settingsText);
        }
        return settingsText;
    }
    function actionsFor(id: string): var {
        switch (id) {
        case "record":
            if (root.recording) {
                return [
                    { id: "record", label: Translation.tr("Stop recording"), glyph: "stop", primary: true },
                    { id: "pause", label: root.paused ? Translation.tr("Resume recording") : Translation.tr("Pause recording"),
                        glyph: root.paused ? "play_arrow" : "pause" },
                    { folder: "recordings", label: Translation.tr("Open folder"), glyph: "folder_open" }
                ];
            }
            return [
                { id: "recordRegion", label: Translation.tr("Record region"), glyph: "screen_record" },
                { id: "record", label: Translation.tr("Record screen"), glyph: "capture" },
                { id: "recordWindow", label: Translation.tr("Record window"), glyph: "picture_in_picture" },
                { folder: "recordings", label: Translation.tr("Open folder"), glyph: "folder_open" }
            ];
        case "replay":
            return [
                { id: "replay", label: root.replaying ? Translation.tr("Stop replay") : Translation.tr("Start replay"),
                    glyph: root.replaying ? "stop" : "replay" },
                { id: "replaySave", label: root.saveReplayLabel, glyph: "save", primary: true, enabled: root.canSaveReplay },
                { id: "replaySave1Min", label: Translation.tr("Save 1 min"), glyph: "history", enabled: root.canSaveReplay },
                { id: "replaySave10Min", label: Translation.tr("Save 10 min"), glyph: "history", enabled: root.canSaveReplay },
                { folder: "replays", label: Translation.tr("Open folder"), glyph: "folder_open" }
            ];
        case "stream":
            return [
                { id: "stream", label: root.streaming ? Translation.tr("Stop livestream") : Translation.tr("Start livestream"), glyph: "live_tv" }
            ];
        case "screenshot":
            return [
                { id: "screenshot", label: Translation.tr("Screenshot"), glyph: "capture", primary: true },
                { id: "screenshotRegion", label: Translation.tr("Region"), glyph: "screenshot_region" },
                { id: "screenshotWindow", label: Translation.tr("Window"), glyph: "picture_in_picture" },
                { id: "copyScreen", label: Translation.tr("Copy screen"), glyph: "content_copy" },
                { folder: "screenshots", label: Translation.tr("Open folder"), glyph: "folder_open" }
            ];
        default:
            return [];
        }
    }
    function actionsNote(id: string): string {
        if (id === "record" || id === "screenshot")
            return Translation.tr("Window and region capture depend on what your desktop portal supports.");
        return "";
    }
    function bannerGlyph(kind: string): string {
        if (kind === "error") return "error";
        if (kind === "warning") return "warning";
        return "info";
    }
    function bannerInk(kind: string): color {
        return kind === "error" ? OverlayLook.colOnErrorContainer : OverlayLook.colOnLayer1;
    }
    function bannerIconColor(kind: string): color {
        if (kind === "error") return OverlayLook.colOnErrorContainer;
        if (kind === "warning") return OverlayLook.colPrimary;
        return OverlayLook.colSubtext;
    }
    function bannerTint(kind: string): color {
        return kind === "error" ? OverlayLook.colError : OverlayLook.colPrimary;
    }

    onGroupChanged: root.syncGroup()
    onGroupsChanged: {
        if (root.currentGroup.length === 0 && root.isKnownGroup(root.group)) root.syncGroup();
        else if (root.currentGroup.length > 0 && !root.isKnownGroup(root.currentGroup)) root.selectGroup("");
    }
    onVisibleChanged: {
        if (root.visible) root.syncGroup();
        else root.dismissFieldPopup();
    }
    Component.onCompleted: root.syncGroup()

    Shortcut {
        sequence: "Escape"
        enabled: root.visible && root.currentGroup.length > 0 && !root.captureActive && !root.openFieldPopup
        onActivated: root.goBack()
    }

    Component { id: boolComp; BoolField {} }
    Component { id: choiceComp; ChoiceField {} }
    Component { id: numberComp; NumberField {} }
    Component { id: textComp; TextValueField {} }
    Component { id: hotkeyComp; HotkeyField {} }
    Component { id: joystickComp; JoystickField {} }
    Component { id: audioComp; AudioTracksEditor {} }

    ColumnLayout {
        anchors.fill: parent
        spacing: Math.round(4 * root.d)

        // ---------------------------------------------------------------- header: Back + page heading
        RowLayout {
            Layout.fillWidth: true
            Layout.topMargin: Math.round(2 * root.d)
            Layout.leftMargin: Math.round(4 * root.d)
            Layout.rightMargin: Math.round(8 * root.d)
            spacing: Math.round(6 * root.d)

            OverlayButton {
                Layout.alignment: Qt.AlignVCenter
                size: Math.round(30 * root.d)
                glyph: "arrow_back"
                label: Translation.tr("Back")
                filled: true
                tip: root.backTip
                onClicked: root.goBack()
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 0

                StyledText {
                    Layout.fillWidth: true
                    text: root.pageTitle
                    elide: Text.ElideRight
                    color: OverlayLook.colOnLayer1
                    font.family: OverlayLook.fontMain
                    font.pixelSize: OverlayLook.typeBody
                    font.weight: Font.DemiBold
                }
                StyledText {
                    Layout.fillWidth: true
                    visible: root.pageSubtitle.length > 0
                    text: root.pageSubtitle
                    elide: Text.ElideRight
                    color: OverlayLook.colSubtext
                    font.family: OverlayLook.fontMain
                    font.pixelSize: OverlayLook.typeFootnote
                }
            }
        }

        // ---------------------------------------------------------------- persistent banners (push content)
        ColumnLayout {
            Layout.fillWidth: true
            visible: root.bannerList.length > 0
            spacing: Math.round(5 * root.d)

            Repeater {
                model: root.bannerList
                delegate: Rectangle {
                    id: banner
                    required property var modelData
                    Layout.fillWidth: true
                    implicitHeight: bannerBody.implicitHeight + Math.round(16 * root.d)
                    radius: OverlayLook.roundingSmall
                    color: banner.modelData.kind === "error" ? OverlayLook.colErrorContainer : OverlayLook.colLayer2
                    border.width: banner.modelData.kind === "warning" ? 1 : 0
                    border.color: OverlayLook.colHairline

                    RowLayout {
                        id: bannerBody
                        x: Math.round(10 * root.d)
                        y: Math.round(8 * root.d)
                        width: parent.width - Math.round(20 * root.d)
                        spacing: Math.round(8 * root.d)

                        Item {
                            Layout.alignment: Qt.AlignTop
                            implicitWidth: Math.round(16 * root.d)
                            implicitHeight: Math.round(20 * root.d)

                            Rectangle {
                                visible: String(banner.modelData.kind) === "warning"
                                anchors.centerIn: parent
                                implicitWidth: Math.round(8 * root.d)
                                implicitHeight: implicitWidth
                                radius: width / 2
                                color: Appearance.colors.colWarning
                            }
                            MaterialSymbol {
                                visible: String(banner.modelData.kind) !== "warning"
                                anchors.centerIn: parent
                                text: root.bannerGlyph(String(banner.modelData.kind))
                                iconSize: Math.round(16 * root.d)
                                color: root.bannerIconColor(String(banner.modelData.kind))
                            }
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: Math.round(6 * root.d)

                            StyledText {
                                Layout.fillWidth: true
                                text: String(banner.modelData.text)
                                wrapMode: Text.Wrap
                                color: root.bannerInk(String(banner.modelData.kind))
                                font.family: OverlayLook.fontMain
                                font.pixelSize: OverlayLook.typeMeta
                            }

                            OverlayButton {
                                visible: String(banner.modelData.actionLabel).length > 0
                                Layout.alignment: Qt.AlignLeft
                                size: Math.round(28 * root.d)
                                label: String(banner.modelData.actionLabel ?? "")
                                strong: true
                                tint: root.bannerTint(String(banner.modelData.kind))
                                onClicked: root.bannerAction(String(banner.modelData.id ?? ""))
                            }
                        }
                    }
                }
            }
        }

        // ---------------------------------------------------------------- content
        Item {
            id: contentArea
            Layout.fillWidth: true
            Layout.fillHeight: true

            // All-groups index (default page)
            StyledFlickable {
                id: indexScroll
                anchors.fill: parent
                visible: root.currentGroup.length === 0
                clip: true
                contentWidth: width
                contentHeight: indexColumn.implicitHeight + Math.round(12 * root.d)
                interactive: contentHeight > height

                ColumnLayout {
                    id: indexColumn
                    width: indexScroll.width
                    spacing: Math.round(2 * root.d)

                    Repeater {
                        model: root.groups
                        delegate: RippleButton {
                            id: groupRow
                            required property var modelData
                            Layout.fillWidth: true
                            implicitHeight: Math.round(48 * root.d)
                            padding: 0
                            rippleEnabled: !OverlayLook.own && !Appearance.regaliaEverywhere && !Appearance.editorialEverywhere
                            buttonRadius: OverlayLook.roundingSmall
                            colBackground: "transparent"
                            colBackgroundHover: OverlayLook.colLayer2Hover
                            colRipple: OverlayLook.colLayer2Active
                            Accessible.name: Translation.tr("%1 settings").arg(Translation.tr(String(groupRow.modelData.label)))
                            onClicked: root.selectGroup(String(groupRow.modelData.id))

                            contentItem: Item {
                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: Math.round(8 * root.d)
                                    anchors.rightMargin: Math.round(8 * root.d)
                                    spacing: Math.round(10 * root.d)

                                    Rectangle {
                                        Layout.alignment: Qt.AlignVCenter
                                        implicitWidth: Math.round(32 * root.d)
                                        implicitHeight: Math.round(32 * root.d)
                                        radius: OverlayLook.roundingSmall
                                        color: OverlayLook.colLayer2

                                        MaterialSymbol {
                                            anchors.centerIn: parent
                                            text: root.groupGlyph(String(groupRow.modelData.id))
                                            iconSize: Math.round(18 * root.d)
                                            color: OverlayLook.colPrimary
                                        }
                                    }

                                    ColumnLayout {
                                        Layout.fillWidth: true
                                        spacing: Math.round(1 * root.d)

                                        StyledText {
                                            Layout.fillWidth: true
                                            text: Translation.tr(String(groupRow.modelData.label))
                                            elide: Text.ElideRight
                                            color: OverlayLook.colOnLayer1
                                            font.family: OverlayLook.fontMain
                                            font.pixelSize: OverlayLook.typeBody
                                            font.weight: Font.DemiBold
                                        }
                                        StyledText {
                                            Layout.fillWidth: true
                                            text: root.groupMeta(String(groupRow.modelData.id))
                                            elide: Text.ElideRight
                                            color: OverlayLook.colSubtext
                                            font.family: OverlayLook.fontMain
                                            font.pixelSize: OverlayLook.typeFootnote
                                        }
                                    }

                                    MaterialSymbol {
                                        Layout.alignment: Qt.AlignVCenter
                                        text: "chevron_right"
                                        iconSize: Math.round(18 * root.d)
                                        color: OverlayLook.colSubtext
                                    }
                                }
                            }
                        }
                    }

                    StyledText {
                        visible: root.groups.length === 0
                        Layout.fillWidth: true
                        Layout.margins: Math.round(8 * root.d)
                        text: Translation.tr("No settings are available.")
                        wrapMode: Text.Wrap
                        color: OverlayLook.colSubtext
                        font.family: OverlayLook.fontMain
                        font.pixelSize: OverlayLook.typeMeta
                    }
                }
            }

            // Category page: mode actions, then sections and rows
            StyledFlickable {
                id: pageScroll
                anchors.fill: parent
                visible: root.currentGroup.length > 0
                clip: true
                contentWidth: width
                contentHeight: pageColumn.implicitHeight + Math.round(12 * root.d)
                interactive: contentHeight > height

                ColumnLayout {
                    id: pageColumn
                    width: pageScroll.width
                    spacing: 0

                    // Mode-specific actions
                    ColumnLayout {
                        visible: root.pageActions.length > 0
                        Layout.fillWidth: true
                        Layout.topMargin: Math.round(2 * root.d)
                        spacing: Math.round(6 * root.d)

                        Flow {
                            Layout.fillWidth: true
                            Layout.leftMargin: Math.round(8 * root.d)
                            Layout.rightMargin: Math.round(8 * root.d)
                            spacing: Math.round(5 * root.d)

                            Repeater {
                                model: root.pageActions
                                delegate: OverlayButton {
                                    id: actionButton
                                    required property var modelData
                                    size: Math.round(30 * root.d)
                                    label: String(actionButton.modelData.label ?? "")
                                    glyph: String(actionButton.modelData.glyph ?? "")
                                    strong: actionButton.modelData.primary === true
                                    filled: actionButton.modelData.primary !== true
                                    enabled: actionButton.modelData.enabled !== false
                                    onClicked: root.runPageAction(actionButton.modelData)
                                }
                            }
                        }

                        StyledText {
                            visible: root.pageActionsNote.length > 0
                            Layout.fillWidth: true
                            Layout.leftMargin: Math.round(8 * root.d)
                            Layout.rightMargin: Math.round(8 * root.d)
                            text: root.pageActionsNote
                            wrapMode: Text.Wrap
                            color: OverlayLook.colSubtext
                            font.family: OverlayLook.fontMain
                            font.pixelSize: OverlayLook.typeFootnote
                        }
                    }

                    StyledText {
                        visible: root.pageLimitation.length > 0
                        Layout.fillWidth: true
                        Layout.leftMargin: Math.round(8 * root.d)
                        Layout.rightMargin: Math.round(8 * root.d)
                        Layout.topMargin: Math.round(4 * root.d)
                        text: root.pageLimitation
                        wrapMode: Text.Wrap
                        color: OverlayLook.colSubtext
                        font.family: OverlayLook.fontMain
                        font.pixelSize: OverlayLook.typeFootnote
                    }

                    Repeater {
                        model: root.pageSections
                        delegate: ColumnLayout {
                            id: sectionBlock
                            required property var modelData
                            Layout.fillWidth: true
                            spacing: 0

                            Item {
                                Layout.fillWidth: true
                                Layout.topMargin: Math.round(8 * root.d)
                                implicitHeight: Math.round(24 * root.d)

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: Math.round(8 * root.d)
                                    anchors.rightMargin: Math.round(8 * root.d)
                                    spacing: Math.round(8 * root.d)

                                    StyledText {
                                        text: sectionBlock.modelData.title
                                            ? Translation.tr(String(sectionBlock.modelData.title)) : ""
                                        color: OverlayLook.colSubtext
                                        font.family: OverlayLook.fontMain
                                        font.pixelSize: OverlayLook.typeMeta
                                        font.weight: Font.DemiBold
                                    }
                                    Rectangle {
                                        Layout.fillWidth: true
                                        implicitHeight: 1
                                        color: OverlayLook.colHairline
                                    }
                                }
                            }

                            Repeater {
                                model: sectionBlock.modelData.entries
                                delegate: ColumnLayout {
                                    id: entryDelegate
                                    required property var modelData
                                    Layout.fillWidth: true
                                    spacing: 0

                                    Loader {
                                        id: fieldLoader
                                        Layout.fillWidth: true
                                        height: item ? item.implicitHeight : 0
                                        sourceComponent: root.componentFor(entryDelegate.modelData)
                                        onLoaded: root.wireField(item, entryDelegate.modelData)
                                    }
                                }
                            }
                        }
                    }

                    StyledText {
                        visible: root.pageSections.length === 0
                        Layout.fillWidth: true
                        Layout.margins: Math.round(12 * root.d)
                        text: Translation.tr("No settings in this category.")
                        wrapMode: Text.Wrap
                        color: OverlayLook.colSubtext
                        font.family: OverlayLook.fontMain
                        font.pixelSize: OverlayLook.typeMeta
                    }
                }
            }
        }
    }
}
