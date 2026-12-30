pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
import qs
import qs.services

// Typing in niri's overview searches. niri (26.12) gives the first letter to this empty surface, by the rule
// NiriService.version brings, and the launcher of the family in use opens with what was typed.
Variants {
    model: Quickshell.screens

    PanelWindow {
        id: root
        required property var modelData
        readonly property bool searching: GlobalStates.overviewOpen || GlobalStates.searchOpen
        // niri wants it on screen first, and only then asking for the keys; asking anew is also what hands them back.
        property bool ready: false

        function rest(): void {
            root.ready = false
            line.text = ""
            arm.restart()
        }
        onSearchingChanged: if (!root.searching) root.rest()

        screen: root.modelData
        color: "transparent"
        implicitWidth: 1
        implicitHeight: 1
        exclusionMode: ExclusionMode.Ignore
        mask: Region {}
        WlrLayershell.namespace: "quickshell:overviewTyping"
        WlrLayershell.layer: WlrLayer.Top
        WlrLayershell.keyboardFocus: root.ready && !PolkitService.active ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None

        Timer {
            id: arm
            interval: 60
            running: true
            onTriggered: {
                // Qt marks a window active a moment after the keys reach it, and drops the letter that came first unless
                // an item already waits for it.
                line.forceActiveFocus()
                root.ready = true
            }
        }
        // It keeps the letters that come before the launcher has the keys.
        TextInput {
            id: line
            focus: true
            opacity: 0
            onTextEdited: if (line.text.length > 0) GlobalStates.searchFor(line.text)
        }
    }
}
