pragma Singleton
import QtQuick
import Quickshell
import qs.modules.common

/**
 * Recolour - one owner for every change of colour the shell makes: a new wallpaper's palette, a song's, a scheme, a theme,
 * a Design. A palette reaches hundreds of bindings, so animating it repaints every surface on every frame, and letting it
 * land where it falls snaps the desktop in waves. Here it turns as one: whoever changes a palette asks for a turn, each
 * visible surface takes a picture of itself (PaletteFade), the new colours land once underneath, the late ones have a
 * moment to join them, and the pictures dissolve. The surfaces pay for one repaint and a fade the graphics card draws.
 *
 *     Recolour.turn("family.role", () => root.palette = next)
 */
Singleton {
    id: root

    /// How long the old colours take to dissolve: with the wallpaper when it moves, a breath of its own otherwise.
    readonly property int duration: Math.max(460, Math.min(900, Wallpapers.transitionMs))
    /// What a surface needs to join: nothing turns before the desktop has arrived, or with motion off.
    readonly property bool armed: root.arrived && Appearance.animationsEnabled
    property bool arrived: false
    Timer { running: Config.ready && !root.arrived; interval: 2500; onTriggered: root.arrived = true }

    /// Take your picture now, and call hold() while you do.
    signal taking()
    /// The colours are in: let the picture go.
    signal dissolving()

    // "rest", "taking" (pictures being made), "landing" (colours going in, pictures still whole), "dissolving"
    property string phase: "rest"
    readonly property bool turning: root.phase !== "rest"
    property var waiting: ({})
    property int holds: 0

    /// Change colours: `apply` runs once every surface is covered. The last ask under a key wins.
    function turn(key: string, apply: var): void {
        if (!root.armed || root.phase === "landing") {
            delete root.waiting[key]
            apply()
            return
        }
        root.waiting[key] = apply
        if (root.phase === "rest") root.begin()
    }
    /// Colours no surface on screen wears (a palette the family only hands to its apps): no picture is taken, and they wait
    /// for a turn to end, whose dissolve they would hold up with a repaint.
    property var quiet: ({})
    function quietly(key: string, apply: var): void {
        if (!root.turning) apply()
        else root.quiet[key] = apply
    }
    function run(asked: var): void {
        for (const key in asked) {
            try { asked[key]() } catch (e) { console.warn("[Recolour]", key, e) }
        }
    }
    function begin(): void {
        root.phase = "taking"
        root.holds = 0
        root.taking()
        if (root.holds === 0) {
            root.land()
            if (root.phase === "landing") root.rest()
        } else patience.restart()
    }
    function hold(): void { root.holds++ }
    function release(): void {
        if (root.phase !== "taking") return
        root.holds = Math.max(0, root.holds - 1)
        if (root.holds === 0) root.land()
    }
    function land(): void {
        patience.stop()
        root.phase = "landing"
        const asked = root.waiting
        root.waiting = ({})
        root.run(asked)
        settle.restart()
    }
    function rest(): void {
        settle.stop()
        root.phase = "rest"
        const quiet = root.quiet
        root.quiet = ({})
        root.run(quiet)
        if (Object.keys(root.waiting).length > 0) root.begin()
    }
    // A hidden window never answers: the colours do not wait for it.
    Timer { id: patience; interval: 160; onTriggered: root.land() }
    // One palette arrives in steps (the picture's, then what is solved from it): they share the turn.
    Timer {
        id: settle
        interval: 140
        onTriggered: { root.phase = "dissolving"; root.dissolving(); over.restart() }
    }
    Timer { id: over; interval: root.duration + 32; onTriggered: root.rest() }
}
