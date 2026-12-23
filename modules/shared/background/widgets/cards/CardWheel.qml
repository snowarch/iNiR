import QtQuick

// One card per gesture: a touchpad sends many small steps, a wheel one of 120.
WheelHandler {
    id: wheel
    signal stepped(int by)
    property real travel: 0
    readonly property Timer rest: Timer { interval: 260; onTriggered: wheel.travel = 0 }
    readonly property Timer cooldown: Timer { interval: 300 }
    acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
    onWheel: event => {
        const step = Math.abs(event.angleDelta.x) > Math.abs(event.angleDelta.y) ? event.angleDelta.x : event.angleDelta.y
        rest.restart()
        if (cooldown.running) return
        travel += step
        if (Math.abs(travel) < 90) return
        stepped(travel < 0 ? 1 : -1)
        travel = 0
        cooldown.start()
    }
}
