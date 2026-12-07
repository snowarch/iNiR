import QtQuick
import Quickshell.Io

Item {
    id: root

    property alias path: socket.path
    property alias parser: socket.parser
    property bool connected: false
    // Whether the socket is open now (`connected` is only what was asked for).
    property bool socketConnected: false

    property int reconnectBaseMs: 400
    property int reconnectMaxMs: 15000

    property int _reconnectAttempt: 0

    signal connectionStateChanged()

    onConnectedChanged: {
        if (!connected) {
            reconnectTimer.stop()
            root._reconnectAttempt = 0
        }
        socket.connected = connected
    }

    Socket {
        id: socket

        onConnectionStateChanged: {
            // Set before the signal: a handler reading it sees the state that fired it.
            root.socketConnected = connected
            root.connectionStateChanged()
            if (connected) {
                reconnectTimer.stop()
                root._reconnectAttempt = 0
                return
            }
            if (root.connected) {
                root._scheduleReconnect()
            }
        }
    }

    Timer {
        id: reconnectTimer
        interval: 0
        repeat: false
        onTriggered: {
            if (!root.connected || root.socketConnected) return
            socket.connected = false
            Qt.callLater(() => { if (root.connected) socket.connected = true })
        }
    }

    function send(data) {
        const json = typeof data === "string" ? data : JSON.stringify(data)
        const message = json.endsWith("\n") ? json : json + "\n"
        socket.write(message)
        socket.flush()
    }

    function _scheduleReconnect() {
        const pow = Math.min(_reconnectAttempt, 10)
        const base = Math.min(reconnectBaseMs * Math.pow(2, pow), reconnectMaxMs)
        const jitter = Math.floor(Math.random() * Math.floor(base / 4))
        reconnectTimer.interval = base + jitter
        reconnectTimer.restart()
        _reconnectAttempt++
    }
}
