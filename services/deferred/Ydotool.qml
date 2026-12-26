pragma Singleton

import qs
import qs.modules.common
import QtQuick
import Quickshell
import Quickshell.Io
import qs.services

Singleton {
    id: root
    property int shiftMode: 0 // 0: off, 1: on, 2: lock
    property list<int> shiftKeys: [42, 54] // Keycodes for Shift keys (left and right)
    property list<int> altKeys: [56, 100] // Keycodes for Alt keys (left and right) 
    property list<int> ctrlKeys: [29, 97] // Keycodes for Ctrl keys (left and right)

    // Whichever family drew the keyboard, closing it must not leave Shift, Ctrl or Alt held system-wide.
    Connections {
        target: GlobalStates
        function onOskOpenChanged(): void {
            if (!GlobalStates.oskOpen)
                root.releaseAllKeys();
        }
    }

    // One hand types: what was asked goes out in the order it was asked. Two processes at once can arrive the other way
    // round, and a key let go before it was pressed stays down.
    property var _asked: []
    function _send(keys: var): void {
        root._asked = root._asked.concat(keys)
        if (!hand.running) root._next()
    }
    function _next(): void {
        if (root._asked.length === 0) return
        const keys = root._asked
        root._asked = []
        hand.exec(["ydotool", "key", "--key-delay", "0", ...keys])
    }
    Process { id: hand; onRunningChanged: if (!hand.running) root._next() }

    function releaseAllKeys() {
        root._send(Array.from(Array(249).keys()).map(keycode => `${keycode}:0`))
        root.shiftMode = 0; // Reset shift mode
    }
    function releaseShiftKeys() {
        root._send(root.shiftKeys.map(keycode => `${keycode}:0`))
        root.shiftMode = 0; // Reset shift mode
    }
    function press(keycode) { root._send([`${keycode}:1`]) }
    function release(keycode) { root._send([`${keycode}:0`]) }
}
