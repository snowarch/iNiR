pragma Singleton
import QtQuick
import Quickshell
import qs.modules.common

/**
 * Recolour - one owner for every change of colour the shell makes: a new wallpaper's palette, a song's, a scheme, a theme.
 * The colours themselves travel from the old palette to the new one, all together and in a breath; nothing is covered,
 * frozen or faded, so what is on screen stays sharp and answers the hand while it turns.
 *
 * Whoever holds a palette keeps where it was when a turn begins and shows the way between (`shade`):
 *
 *     property var held: null
 *     readonly property var shown: Recolour.shade(root.held, root.wanted, Recolour.way)
 *     Connections { target: Recolour; function onTurning(): void { root.held = root.shown } }
 *     Recolour.turn("family.role", () => root.wanted = next)
 */
Singleton {
    id: root

    /// How long the colours travel. A change of colour is an answer, not a scene.
    readonly property int duration: 260
    /// Nothing travels before the desktop has arrived, or with motion off.
    readonly property bool armed: root.arrived && Appearance.animationsEnabled
    property bool arrived: false
    Timer { running: Config.ready && !root.arrived; interval: 2500; onTriggered: root.arrived = true }

    /// Keep the palette you show now: the next one is about to land. Then it has, and `way` sets off.
    signal turning()
    signal landed()
    /// 0 the palette it left, 1 the one it goes to.
    property real way: 1
    readonly property bool moving: root.way < 1

    property var waiting: ({})
    /// Change colours. What asks in the same moment travels together; the last ask under a key wins.
    function turn(key: string, apply: var): void {
        if (!root.armed) { apply(); return }
        root.waiting[key] = apply
        gather.restart()
    }
    // One palette arrives in steps (the picture's, then what is solved from it), some a frame apart.
    Timer { id: gather; interval: 24; onTriggered: root.land() }
    function land(): void {
        const asked = root.waiting
        root.waiting = ({})
        root.turning()
        travel.stop()
        root.way = 0
        for (const key in asked) {
            try { asked[key]() } catch (e) { console.warn("[Recolour]", key, e) }
        }
        root.landed()
        travel.start()
    }
    NumberAnimation { id: travel; target: root; property: "way"; from: 0; to: 1; duration: root.duration; easing.type: Easing.InOutSine }

    /// Two palettes, or two colours, `way` between them: maps are walked, colours are mixed, anything else is already the new one.
    function shade(from: var, to: var, way: real): var {
        if (way >= 1 || from === null || from === undefined || from === to) return to
        if (typeof to === "string") return to[0] === "#" && (from[0] === "#" || from.hslHue !== undefined) ? root.mixed(Qt.color(String(from)), Qt.color(to), way).toString() : to
        if (typeof to !== "object" || to === null || Array.isArray(to)) return to
        if (to.hslHue !== undefined) return typeof from === "string" ? from[0] === "#" ? root.mixed(Qt.color(from), to, way) : to
            : from.hslHue === undefined || Qt.colorEqual(from, to) ? to : root.mixed(from, to, way)
        if (typeof from !== "object") return to
        const out = {}
        // What the family hands its apps is not on this screen.
        for (const key in to) out[key] = key === "apps" ? to[key] : root.shade(from[key], to[key], way)
        return out
    }
    function mixed(from: color, to: color, way: real): color {
        return Qt.rgba(from.r + (to.r - from.r) * way, from.g + (to.g - from.g) * way, from.b + (to.b - from.b) * way, from.a + (to.a - from.a) * way)
    }
}
