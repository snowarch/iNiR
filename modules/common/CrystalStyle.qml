pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import qs.modules.common
import qs.modules.common.functions

// Crystal: the recipe every crystal surface is cut from (`appearance.crystal`), whatever the family: the Crystal global
// style (Appearance.crystalEverywhere, drawn by GlassBackground and CrystalGlass) and iRiS's Crystal texture (its field).
// Colours are how far each channel of the light crossing a slab travels before it dies, so a palette is two sheets of
// light, not a gradient.
Singleton {
    id: root

    // Config.revision: setNestedValue writes nested keys in JS, which raises no property change of their own.
    readonly property var cfg: { Config.revision; return Config.options?.appearance?.crystal ?? null }

    readonly property var factory: ({ blur: 24, tint: 46, refraction: 100, dispersion: 80, light: 100, iridescence: 90,
        depth: 10, angle: 234, lean: 40, colours: "prism", behind: "wallpaper" })
    readonly property var presets: ({
        crystal: ({}),
        clear: { blur: 5, tint: 24, refraction: 130, iridescence: 75, depth: 12 },
        frost: { blur: 46, tint: 60, refraction: 60, dispersion: 45, iridescence: 55, depth: 8, colours: "ice" },
        liquid: { blur: 10, tint: 30, refraction: 180, dispersion: 100, iridescence: 45, depth: 18, lean: 0 },
        ember: { tint: 50, iridescence: 100, angle: 305, colours: "ember" },
        quiet: { blur: 36, tint: 62, refraction: 70, dispersion: 20, light: 60, iridescence: 30, depth: 7, colours: "mono" }
    })

    function number(key: string, low: real, high: real): real {
        const value = Number(root.cfg?.[key] ?? root.factory[key])
        return Math.max(low, Math.min(high, isNaN(value) ? root.factory[key] : value))
    }
    readonly property real blur: root.number("blur", 0, 64)
    // How much of the glass's own colour lies over what is behind it.
    readonly property real tint: root.number("tint", 0, 95) / 100
    readonly property real refraction: root.number("refraction", 0, 200) / 100
    readonly property real dispersion: root.number("dispersion", 0, 100) / 100
    readonly property real light: root.number("light", 0, 150) / 100
    readonly property real iridescence: root.number("iridescence", 0, 150) / 100
    readonly property real depth: root.number("depth", 0, 24)
    // Where the key light stands, in degrees clockwise from the right.
    readonly property real angle: root.number("angle", 0, 360) * Math.PI / 180
    readonly property real lean: root.number("lean", 0, 100) / 100
    readonly property string colours: ["prism", "ice", "emerald", "ember", "mono", "accent", "wallpaper"].includes(String(root.cfg?.colours ?? ""))
        ? root.cfg.colours : "prism"
    // "wallpaper" refracts the wallpaper; "compositor" lights what the compositor blurs, where it can.
    readonly property bool refracts: String(root.cfg?.behind ?? "wallpaper") !== "compositor"

    readonly property var reach: root.reachOf(root.colours)

    // Two sheets of light: [far edge, key corner], each as r, g, b reach in surface widths.
    function reachOf(colours: string): var {
        switch (colours) {
        case "ice": return [Qt.vector3d(0.18, 0.30, 0.40), Qt.vector3d(0.12, 0.24, 0.38)]
        case "emerald": return [Qt.vector3d(0.10, 0.34, 0.18), Qt.vector3d(0.30, 0.34, 0.14)]
        case "ember": return [Qt.vector3d(0.40, 0.22, 0.10), Qt.vector3d(0.34, 0.14, 0.26)]
        case "mono": return [Qt.vector3d(0.26, 0.27, 0.29), Qt.vector3d(0.18, 0.18, 0.19)]
        case "accent": return root.reachFrom(Appearance.colors.colPrimary, Appearance.colors.colTertiary)
        case "wallpaper": return root.reachFrom(Appearance.wallpaperDominantColor, null)
        default: return [Qt.vector3d(0.13, 0.27, 0.46), Qt.vector3d(0.36, 0.22, 0.08)]
        }
    }
    // The light a colour leaves behind: its strongest channel goes furthest. A grey has no hue to travel, so it runs as
    // the prism does.
    function reachFrom(from, other): var {
        const seed = Qt.color(from)
        const hue = seed.hslHue < 0 || seed.hslSaturation < 0.06 ? 0.58 : seed.hslHue
        const pair = other ? Qt.color(other) : null
        const second = pair && pair.hslHue >= 0 && pair.hslSaturation >= 0.06 ? pair.hslHue : (hue + 0.44) % 1
        const sheet = (h, low, span) => {
            const c = Qt.hsla(h, 1, 0.5, 1)
            return Qt.vector3d(low + span * c.r, low + span * c.g, low + span * c.b)
        }
        return [sheet(hue, 0.13, 0.31), sheet(second, 0.09, 0.26)]
    }

    // A wall no thicker than the surface can carry: a bar or a pill is cut thinner than a panel.
    function depthFor(width: real, height: real): real {
        return Math.min(root.depth, 0.12 * Math.min(width, height))
    }

    // A preset's whole recipe: what it leaves out is the factory's. `behind` is a choice about the machine, not a look.
    function presetValues(name: string): var {
        const values = Object.assign({}, root.factory, root.presets[name] ?? ({}))
        delete values.behind
        return values
    }
    function applyPreset(name: string): void {
        const values = root.presetValues(name)
        const updates = {}
        for (const key of Object.keys(values))
            updates["appearance.crystal." + key] = values[key]
        Config.setNestedValues(updates)
    }
    // The preset the recipe is, "" when it is the person's own.
    readonly property string preset: Object.keys(root.presets).find(name => {
        const values = root.presetValues(name)
        return Object.keys(values).every(key => (root.cfg?.[key] ?? root.factory[key]) === values[key])
    }) ?? ""
}
