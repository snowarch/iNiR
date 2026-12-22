pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import qs
import qs.modules.common
import qs.modules.shared.overlay
import qs.modules.shared.overlay.recorder
import qs.services

Scope {
    id: root

    function _sanitizeRecorderMessage(text: string): string {
        var message = String(text ?? "")
            .replace(/[\r\n\t]+/g, " ")
            .replace(/([?&](?:key|token|secret|password|passwd|auth)=)[^&\s]+/gi, "$1[redacted]")
            .replace(/((?:stream[_-]?key|password|passwd|token|secret|auth)\s*[:=]\s*)\S+/gi, "$1[redacted]")
            .replace(/(:\/\/)[^/@\s]+@/g, "$1[redacted]@")
            .trim()
        if (message.length > 240) message = message.slice(0, 237) + "..."
        return message
    }

    function _onRecorderOutcome(action, outcome, state): void {
        const name = String(action ?? "")
        if (name.length === 0 || name === "reloadConfig") return
        if (outcome !== "failed" && outcome !== "uncertain" && outcome !== "skipped") return
        const reason = String(RecorderEngine.lastError ?? "").trim()
        if (outcome === "skipped" && reason.length === 0) return
        const label = String(RecorderEngine.actionLabel(name, null) ?? name)
        const title = outcome === "skipped"
            ? Translation.tr("Recorder action skipped")
            : Translation.tr("Recorder action failed")
        const body = reason.length > 0
            ? label + ": " + root._sanitizeRecorderMessage(reason)
            : label
        Notifications.send(title, body, outcome === "skipped" ? "low" : "normal", 8000)
    }

    Connections {
        target: RecorderEngine
        function onActionOutcome(action, outcome, state) {
            root._onRecorderOutcome(action, outcome, state)
        }
    }

    function open(action, mode): void {
        GlobalStates.regionSelectorAction = action
        GlobalStates.regionSelectorMode = mode
        GlobalStates.regionSelectorWholeScreen = false
        GlobalStates.regionSelectorOpen = true
    }
    // Dedicated screenshot calls are always a rectangular capture. The unified
    // menu is the only entry point allowed to restore a previous toolbar choice.
    function screenshot(): void { GlobalStates.openRegionScreenshot() }
    function screen(): void { GlobalStates.openScreenScreenshot() }
    function dismiss(): void {
        if (OverlayContext.recorderSelectionAction.length > 0)
            OverlayContext.recorderSelectionAction = ""
        GlobalStates.regionSelectorOpen = false
    }
    function recorderAction(name: string): bool {
        const id = String(name ?? "")
        if (!OverlayContext.recorderActionIds.includes(id)) return false
        OverlayContext.routeRecorderAction(id, RecorderEngine, null)
        return true
    }
    // Niri shoots a window itself; on Umbriel and Rin a window's id is the identifier grim captures it by.
    function window(): void {
        if (CompositorService.niriNative) {
            Quickshell.execDetached(["niri", "msg", "action", "screenshot-window"])
            return
        }
        const focused = (NiriService.windows ?? []).find(w => w.is_focused)
        const key = focused ? NiriService.umbrielWindowKey(focused.id) : null
        const size = focused?.layout?.window_size
        if (key && size?.[0] > 0 && size?.[1] > 0)
            GlobalStates.openWindowScreenshot(String(key), size)
    }
    function search(): void {
        open(RegionSelection.SnipAction.Search,
            (Config.options?.search?.imageSearch?.useCircleSelection ?? false)
                ? RegionSelection.SelectionMode.Circle : RegionSelection.SelectionMode.RectCorners)
    }
    function ocr(): void { open(RegionSelection.SnipAction.CharRecognition, RegionSelection.SelectionMode.RectCorners) }
    function record(): void { open(RegionSelection.SnipAction.Record, RegionSelection.SelectionMode.RectCorners) }
    function recordWithSound(): void { open(RegionSelection.SnipAction.RecordWithSound, RegionSelection.SelectionMode.RectCorners) }
    function menu(): void { GlobalStates.openRememberedRegionTool() }
    function pin(): void { LivePins.frame() }

    /// Native GPU Screen Recorder actions for hotkeys and scripts.
    IpcHandler {
        target: "recorder"
        /// Run an allowlisted native recorder action
        function action(name: string): bool { return root.recorderAction(name) }
        /// Inspect the current native capture state and most recent error
        function status(): string {
            return JSON.stringify({
                state: RecorderEngine.state,
                busy: RecorderEngine.busy,
                error: root._sanitizeRecorderMessage(RecorderEngine.lastError)
            })
        }
    }

    /// Region selection tools. Screenshots, OCR, recording. Draw a box, get stuff done.
    ///
    /// ```kdl
    /// Super+Shift+S { spawn "inir" "region" "screenshot"; }
    /// Super+Shift+X { spawn "inir" "region" "ocr"; }
    /// Super+Shift+A { spawn "inir" "region" "search"; }
    /// Ctrl+Shift+S { spawn "inir" "region" "menu"; }
    /// ```
    IpcHandler {
        target: "region"
        /// Take a rectangular region screenshot
        function screenshot(): void { root.screenshot() }
        /// Screenshot the focused screen whole: saved and copied, nothing to draw
        function screen(): void { root.screen() }
        /// Screenshot the focused window: its own pixels, saved and copied
        function window(): void { root.window() }
        /// Image search (Google Lens)
        function search(): void { root.search() }
        /// Start a region capture for Google Lens
        function googleLens(): void { root.search() }
        /// OCR text recognition
        function ocr(): void { root.ocr() }
        /// Record region (no audio)
        function record(): void { root.record() }
        /// Record region with audio
        function recordWithSound(): void { root.recordWithSound() }
        /// Open the unified snip menu, optionally restoring its last toolbar choice
        function menu(): void { root.menu() }
        /// Pin part of a window live: pick the window, drag over the part to keep (qs-rs on niri)
        function pin(): void { root.pin() }
        /// Close the selector overlay
        function dismiss(): void { root.dismiss() }
        /// Return the selector state (open/action/mode) as JSON
        function current(): string {
            return JSON.stringify({
                open: GlobalStates.regionSelectorOpen,
                action: GlobalStates.regionSelectorAction,
                mode: GlobalStates.regionSelectorMode
            })
        }
    }
}
