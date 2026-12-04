pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import qs.modules.common
import qs.services

/**
 * The active keyboard layout's name and xkb code for indicators, from NiriService (Niri, Hyprland and Rin).
 */
Singleton {
    id: root
    // You can read these
    property list<string> layoutCodes: []
    property var cachedLayoutCodes: ({})
    property string currentLayoutName: ""
    property string currentLayoutCode: ""
    // For the service
    property var baseLayoutFilePath: "/usr/share/X11/xkb/rules/base.lst"

    // The compositor gives the layout's name, not its code
    onCurrentLayoutNameChanged: {
        root.updateLayoutCode();
        // The on-screen keyboard labels its keys from the full xkb description ("Spanish (Latin American)")
        if (root.currentLayoutName.length > 0 && Config.options?.osk?.layout !== root.currentLayoutName)
            Config.setNestedValue(["osk", "layout"], root.currentLayoutName);
    }
    function updateLayoutCode() {
        if (cachedLayoutCodes.hasOwnProperty(currentLayoutName)) {
            root.currentLayoutCode = cachedLayoutCodes[currentLayoutName];
        } else {
            getLayoutProc.running = true;
        }
    }

    function syncFromNiri() {
        if (!CompositorService.isNiri || typeof NiriService === "undefined")
            return;
        const names = NiriService.keyboardLayoutNames || [];
        root.layoutCodes = names;
        root.currentLayoutName = NiriService.getCurrentKeyboardLayoutName();
    }

    // Get the layout code from the base.lst file by grabbing the line with the current layout name
    Process {
        id: getLayoutProc
        command: ["cat", root.baseLayoutFilePath]

        stdout: StdioCollector {
            id: layoutCollector

            onStreamFinished: {
                const lines = layoutCollector.text.split("\n");
                const targetDescription = root.currentLayoutName;
                const foundLine = lines.find(line => {
                    // Skip comment lines and empty lines
                    if (!line.trim() || line.trim().startsWith('!'))
                        return false;

                    // Match layout: (whitespace + ) key + whitespace + description
                    const matchLayout = line.match(/^\s*(\S+)\s+(.+)$/);
                    if (matchLayout && matchLayout[2] === targetDescription) {
                        root.cachedLayoutCodes[matchLayout[2]] = matchLayout[1];
                        root.currentLayoutCode = matchLayout[1];
                        return true;
                    }

                    // Match variant: (whitespace + ) variant + whitespace + key + whitespace + description
                    const matchVariant = line.match(/^\s*(\S+)\s+(\S+)\s+(.+)$/);
                    if (matchVariant && matchVariant[3] === targetDescription) {
                        const complexLayout = matchVariant[2] + matchVariant[1];
                        root.cachedLayoutCodes[matchVariant[3]] = complexLayout;
                        root.currentLayoutCode = complexLayout;
                        return true;
                    }
                    
                    return false;
                });
            }
        }
    }

    Connections {
        target: NiriService
        enabled: CompositorService.isNiri
        function onKeyboardLayoutNamesChanged() { root.syncFromNiri(); }
        function onCurrentKeyboardLayoutIndexChanged() { root.syncFromNiri(); }
    }

    Component.onCompleted: {
        if (CompositorService.isNiri)
            root.syncFromNiri();
    }
}
