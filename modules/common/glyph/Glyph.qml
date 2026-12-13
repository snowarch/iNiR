pragma Singleton

// The policy of the glyph effect, one for the whole shell: whether surfaces come apart at all, and in which hand.
// A family names its own hand in plugin.json (`glyph`); `appearance.glyph.hand` overrides it for every family.

import QtQuick
import "GlyphArt.js" as Glyphs
import Quickshell
import qs.services
import qs.modules.common
import qs.modules.common.functions

Singleton {
    id: root

    readonly property var hands: Glyphs.HANDS
    readonly property bool enabled: Appearance.animationsEnabled && Appearance.effectsEnabled
        && (Config.options?.appearance?.imageDust ?? false)
    /// The family on screen; the wizard, which tries families on, sets its own.
    property string family: Config.options?.panelFamily ?? "ii"
    readonly property string familyHand: String(Plugins.manifests[root.family]?.glyph ?? "dust")
    readonly property string hand: {
        const chosen = String(Config.options?.appearance?.glyph?.hand ?? "auto")
        return root.hands.includes(chosen) ? chosen : root.familyHand
    }
    readonly property real strength: Math.max(0.4, Math.min(1.6, Config.options?.appearance?.glyph?.reach ?? 1))
    readonly property var options: Config.options?.appearance?.glyph
    readonly property real intensity: Math.max(0.2, Math.min(1.4, options?.intensity ?? 1))
    readonly property real trail: Math.max(0.35, Math.min(2, options?.trail ?? 1))
    readonly property real size: Math.max(0.6, Math.min(2, options?.size ?? 1))
    function allows(surface: string): bool {
        return root.enabled && (root.options?.[surface] ?? (surface !== "desktop"))
    }
    readonly property var choices: [
        { value: "auto", name: Translation.tr("Automatic"), description: Translation.tr("Each desktop keeps its own.") },
        { value: "type", name: Translation.tr("Letters"), description: Translation.tr("Fine type that swirls with the light.") },
        { value: "dash", name: Translation.tr("Dashes"), description: Translation.tr("Short lines woven into the picture.") },
        { value: "coin", name: Translation.tr("Discs"), description: Translation.tr("Round dots that take the theme's tones.") },
        { value: "tile", name: Translation.tr("Tiles"), description: Translation.tr("Small squares sized by the light.") },
        { value: "dust", name: Translation.tr("Dust"), description: Translation.tr("Loose grains, the quietest of them.") }
    ]
    function pitch(hand: string): real {
        return Glyphs.pitch(hand)
    }
}
