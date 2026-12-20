pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.modules.common.widgets
import qs.modules.shared.overlay
import "hotkeys.js" as Hotkeys

// Focused chord capture surface. It requests focus only while loaded, consumes
// keys only while it owns activeFocus, and loses its claim as soon as capture
// finishes. Esc cancels, Backspace clears. A key without a native scan code
// shows an inline issue and never emits a guessed evdev keycode.
OverlayPlate {
    id: root

    property string actionLabel: ""

    readonly property real d: OverlayLook.d
    readonly property real padding: Math.round(14 * root.d)
    readonly property bool active: root._loaded && !root._done && root._armed && root.activeFocus
    readonly property string issue: root._issue
    readonly property string titleText: root.actionLabel.length > 0
        ? "Capture shortcut: " + root.actionLabel
        : "Capture shortcut"
    readonly property string helpText: "Press the keys together. Esc cancels · Backspace clears."
    readonly property string previewText: {
        if (root._heldModifiers !== 0) {
            const mods = Hotkeys.formatHotkey({ key: 0, modifiers: root._heldModifiers, keycode: -1 }, true);
            if (mods.length > 0) return mods + " + …";
        }
        return root.active ? "Waiting for a key…" : "Click to start capture";
    }

    signal accepted(var chord)
    signal cancelled()

    // State (private).
    property bool _loaded: false
    property bool _done: false
    property bool _armed: false
    property bool _everActive: false
    property int _heldModifiers: 0
    property string _issue: ""

    focus: root._armed
    implicitWidth: Math.round(340 * root.d)
    implicitHeight: Math.round(column.implicitHeight + 2 * root.padding)
    width: implicitWidth
    height: implicitHeight
    radius: OverlayLook.plateRadius
    fillOpacity: 1

    Accessible.name: root.titleText + ". " + root.helpText
        + (root._issue.length > 0 ? ". " + root._issue : "")

    // Re-arm the same component after an accepted or cancelled capture.
    function restart(): void {
        root._done = false
        root._issue = ""
        root._heldModifiers = 0
        root._everActive = false
        root._armed = true
        if (!root._loaded) return
        root.forceActiveFocus()
        if (root.activeFocus) root._everActive = true
    }

    // Host-initiated cancel (for example an outside click or closing the sheet).
    function cancel(): void {
        root._cancel()
    }

    function _finishAccepted(chord: var): void {
        if (root._done) return
        root._done = true
        root._armed = false
        root._heldModifiers = 0
        root._issue = ""
        root.accepted(chord)
    }

    function _cancel(): void {
        if (root._done) return
        root._done = true
        root._armed = false
        root._heldModifiers = 0
        root._issue = ""
        root.cancelled()
    }

    function _keyPressed(event: var): void {
        if (!root.active) return
        event.accepted = true
        if (event.isAutoRepeat) return
        const keycode = Hotkeys.evdevFromNativeScanCode(event.nativeScanCode)
        // Qt.Key_Escape / Qt.Key_Backspace, so cancel/clear work even if a
        // platform omits the native scan code for them.
        if (keycode === 1 || event.key === 0x01000000) {
            root._cancel()
            return
        }
        if (keycode === 14 || event.key === 0x01000003) {
            root._finishAccepted(Hotkeys.clearedHotkey())
            return
        }
        const modBit = Hotkeys.modifierBitFromEvdev(keycode)
        if (modBit !== 0) {
            root._heldModifiers |= modBit
            root._issue = ""
            return
        }
        const result = Hotkeys.chordFromKeyEvent(event, root._heldModifiers)
        if (!result.ok) {
            root._issue = result.error
            return
        }
        root._finishAccepted(result.chord)
    }

    function _keyReleased(event: var): void {
        if (!root.active) return
        event.accepted = true
        if (event.isAutoRepeat) return
        const keycode = Hotkeys.evdevFromNativeScanCode(event.nativeScanCode)
        const modBit = Hotkeys.modifierBitFromEvdev(keycode)
        if (modBit !== 0) root._heldModifiers &= ~modBit
    }

    onActiveFocusChanged: {
        if (root._done) return
        if (root.activeFocus) {
            if (root._loaded) {
                root._everActive = true
                root._issue = ""
            }
        } else if (root._loaded && root._everActive) {
            root._cancel()
        }
    }

    Component.onCompleted: {
        root._loaded = true
        root._armed = true
        root.forceActiveFocus()
        if (root.activeFocus) root._everActive = true
    }

    Keys.onPressed: event => root._keyPressed(event)
    Keys.onReleased: event => root._keyReleased(event)

    TapHandler {
        onTapped: {
            if (root._loaded && !root._done) root.forceActiveFocus()
        }
    }

    ColumnLayout {
        id: column
        anchors.fill: parent
        anchors.margins: root.padding
        spacing: Math.round(6 * root.d)

        RowLayout {
            Layout.fillWidth: true
            spacing: Math.round(8 * root.d)

            MaterialSymbol {
                Layout.alignment: Qt.AlignVCenter
                text: "keyboard"
                iconSize: Math.round(20 * root.d)
                fill: 1
                color: OverlayLook.colPrimary
            }
            StyledText {
                Layout.fillWidth: true
                text: root.titleText
                elide: Text.ElideRight
                color: OverlayLook.colOnLayer1
                font.family: OverlayLook.fontMain
                font.pixelSize: OverlayLook.typeBody
                font.weight: Font.DemiBold
            }
        }

        StyledText {
            Layout.fillWidth: true
            text: root.previewText
            wrapMode: Text.Wrap
            color: root._heldModifiers !== 0 ? OverlayLook.colPrimary : OverlayLook.colOnLayer1
            font.family: OverlayLook.fontMain
            font.pixelSize: OverlayLook.typeLabel
            font.weight: Font.DemiBold
        }

        StyledText {
            Layout.fillWidth: true
            text: root.helpText
            wrapMode: Text.Wrap
            color: OverlayLook.colSubtext
            font.family: OverlayLook.fontMain
            font.pixelSize: OverlayLook.typeFootnote
        }

        StyledText {
            Layout.fillWidth: true
            visible: root._issue.length > 0
            text: root._issue
            wrapMode: Text.Wrap
            color: OverlayLook.colError
            font.family: OverlayLook.fontMain
            font.pixelSize: OverlayLook.typeMeta
            font.weight: Font.Medium
        }
    }
}
