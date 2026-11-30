pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import qs.modules.common
import qs.modules.common.functions

// Liquid: the lens every liquid surface is cut from (`appearance.liquid`), whatever the family: the Liquid global style
// (Appearance.liquidEverywhere, drawn by GlassBackground and LiquidGlass) and iRiS's Liquid glass (its field). The
// factory values are Rin's own, so the shell and the compositor bend light alike.
Singleton {
    id: root

    // Config.revision: setNestedValue writes nested keys in JS, which raises no property change of their own.
    readonly property var cfg: { Config.revision; return Config.options?.appearance?.liquid ?? null }

    readonly property var factory: ({ blur: 13, tint: 0, bevel: 64, depth: 210, ior: 152, dispersion: 40, bulge: 5, adapt: 35,
        rim: 100, behind: "wallpaper" })
    readonly property var presets: ({
        liquid: ({}),
        clear: { blur: 4, tint: 16, adapt: 60 },
        soft: { blur: 30, tint: 44, dispersion: 20 },
        frosted: { blur: 48, tint: 54, depth: 140, dispersion: 0, bulge: 0 },
        drop: { blur: 8, bevel: 96, depth: 260, ior: 170, bulge: 9 }
    })

    function number(key: string, low: real, high: real): real {
        const value = Number(root.cfg?.[key] ?? root.factory[key])
        return Math.max(low, Math.min(high, isNaN(value) ? root.factory[key] : value))
    }
    // The blur's radius, three sigmas of it.
    readonly property real blur: root.number("blur", 0, 64)
    // How much of the glass's own colour lies over what is behind it; 0 asks for the scheme's own, as Rin picks it.
    readonly property int autoTint: Appearance.m3colors.darkmode ? 30 : 36
    readonly property int tintPercent: root.number("tint", 0, 95) || root.autoTint
    readonly property real tint: root.tintPercent / 100
    // How far in from the rim the lens reaches, and how far the rim can throw its picture.
    readonly property real bevel: root.number("bevel", 4, 160)
    readonly property real depth: root.number("depth", 0, 400)
    readonly property real ior: root.number("ior", 100, 250) / 100
    readonly property real strength: 1 - 1 / root.ior
    readonly property real dispersion: root.number("dispersion", 0, 100) / 100
    readonly property real bulge: root.number("bulge", 0, 20) / 100
    readonly property real adapt: root.number("adapt", 0, 100) / 100
    readonly property real rim: root.number("rim", 0, 200) / 100
    // "wallpaper" refracts the wallpaper; "compositor" lays the glass over what the compositor blurs, where it can.
    readonly property bool refracts: String(root.cfg?.behind ?? "wallpaper") !== "compositor"

    // How far past its own edge a lens of this size reaches for its picture: what a copy cut for it must hold.
    function throwOf(width: real, height: real): real {
        const half = Math.min(width, height) / 2
        return root.depth * Math.min(1, half / root.bevel) * (1 + root.dispersion)
    }

    // The hairline on the rim: the accent, muted.
    function rimColor(light: bool): color {
        return light ? ColorUtils.applyAlpha(Appearance.m3colors.m3onPrimaryFixedVariant, 0.11)
            : ColorUtils.applyAlpha(Appearance.m3colors.m3primaryFixed, 0.14)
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
            updates["appearance.liquid." + key] = values[key]
        Config.setNestedValues(updates)
    }
    // The preset the recipe is, "" when it is the person's own.
    readonly property string preset: Object.keys(root.presets).find(name => {
        const values = root.presetValues(name)
        return Object.keys(values).every(key => Number(root.cfg?.[key] ?? root.factory[key]) === values[key])
    }) ?? ""
}
