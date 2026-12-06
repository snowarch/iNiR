import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import qs.services
import QtQuick
import QtQuick.Effects
import Qt5Compat.GraphicalEffects as GE
import Quickshell

// Hidden instances release their blur FBO; decoded wallpaper pixmaps remain shared.
Rectangle {
    id: root
    
    property color fallbackColor: Appearance.colors.colLayer1
    property color inirColor: Appearance.inir.colLayer1
    property color overlayColor: Appearance.colors.colLayer0Base
    property real auroraTransparency: Appearance.editorialEverywhere && Appearance.editorial.glassActive
        ? 1 - Appearance.editorial.glassOpacity : Appearance.aurora.popupTransparentize
    property bool wallpaperBackdropEnabled: true
    property string wallpaperUrl: WallpaperListener.wallpaperUrlForScreen(root.QsWindow?.window?.screen ?? null)
    
    // Sample in output coordinates. A layout, a moving ancestor or a popup's anchor may change without
    // changing this plate's own x/y, so track the complete transform instead of a timer or imperative assignments.
    property real screenX: root.followWindow ? root._place.x : 0
    property real screenY: root.followWindow ? root._place.y : 0
    property real screenWidth: root.QsWindow.window?.screen?.width ?? Quickshell.screens[0]?.width ?? 1920
    property real screenHeight: root.QsWindow.window?.screen?.height ?? Quickshell.screens[0]?.height ?? 1080
    property bool followWindow: false
    readonly property var _win: root.followWindow && root.useWallpaperBackdrop ? (root.QsWindow.window ?? null) : null
    function _watchTransform(item: Item): void {
        while (item) {
            void item.x; void item.y; void item.width; void item.height
            void item.scale; void item.rotation; void item.transformOrigin
            item = item.parent
        }
    }
    readonly property point _place: {
        if (!root._win) return Qt.point(0, 0)
        root._watchTransform(root)
        const origin = root._origin(root._win)
        const local = root.mapToItem(null, 0, 0)
        return Qt.point(origin.x + local.x, origin.y + local.y)
    }

    function _origin(w): point {
        const sw = w.screen?.width ?? root.screenWidth
        const sh = w.screen?.height ?? root.screenHeight
        const an = w.anchor
        if (an?.window && an.window !== w) {
            const p = root._origin(an.window)
            const r = an.rect
            root._watchTransform(an.item ?? null)
            const tl = an.item ? an.item.mapToItem(null, r.x, r.y) : Qt.point(r.x, r.y)
            const aw = r.width || (an.item?.width ?? 0)
            const ah = r.height || (an.item?.height ?? 0)
            const e = an.edges, g = an.gravity
            const px = p.x + tl.x + ((e & Edges.Left) ? 0 : (e & Edges.Right) ? aw : aw / 2)
            const py = p.y + tl.y + ((e & Edges.Top) ? 0 : (e & Edges.Bottom) ? ah : ah / 2)
            const x = (g & Edges.Left) ? px - w.width : (g & Edges.Right) ? px : px - w.width / 2
            const y = (g & Edges.Top) ? py - w.height : (g & Edges.Bottom) ? py : py - w.height / 2
            // The compositor slides a popup back onto the screen.
            return Qt.point(Math.max(0, Math.min(x, sw - w.width)), Math.max(0, Math.min(y, sh - w.height)))
        }
        const a = w.anchors, m = w.margins
        return Qt.point(!a ? 0 : a.left ? (m?.left ?? 0) : a.right ? sw - w.width - (m?.right ?? 0) : (sw - w.width) / 2,
            !a ? 0 : a.top ? (m?.top ?? 0) : a.bottom ? sh - w.height - (m?.bottom ?? 0) : (sh - w.height) / 2)
    }
    readonly property bool angelEverywhere: Appearance.angelEverywhere
    readonly property bool auroraEverywhere: Appearance.auroraEverywhere
    readonly property bool inirEverywhere: Appearance.inirEverywhere
    // Bypasses the style gate, which is what its callers always documented it as
    // doing. It used to be AND-ed inside the backend check, so a surface asking
    // for a backdrop outside aurora — island glass, or a backdrop the user turned
    // on explicitly — silently got nothing. The effects gate still applies.
    property bool forceBackdrop: false
    property string blurArea: "panels"
    property bool forceNeutralMaterial: false
    // Blur radius as a fraction of blurMax. 1 is the house default every existing
    // caller inherits; lower values are for surfaces that expose it to the user.
    property real blurStrength: Appearance.editorialEverywhere && Appearance.editorial.glassActive
        ? Appearance.editorial.glassBlur : 1
    property int blurMax: 64
    property real contrastStrength: Appearance.aurora.backdropContrast
    property real brightnessStrength: Appearance.aurora.backdropBrightness
    property real saturationStrength: Appearance.editorialEverywhere && Appearance.editorial.glassActive ? 0.04 : Appearance.aurora.backdropSaturation
    // The compositor blurs what is behind this plate (its window publishes the plate's region): the plate keeps its
    // veil and edges, and draws no wallpaper of its own beneath them.
    property bool compositorBacked: false
    readonly property bool useWallpaperBackdrop: !root.compositorBacked && (root.forceBackdrop
        ? Appearance.effectsEnabled && (Config.options?.performance?.blurAreas?.[root.blurArea] ?? "inherit") !== "off"
            && ((Config.options?.performance?.blurAreas?.[root.blurArea] ?? "inherit") !== "inherit"
                || (Config.options?.performance?.blurBackend ?? "auto") !== "off")
        : (Appearance.blurBackendFor(root.blurArea, Appearance.blurTopology.unsupported) === "wallpaper"
            && root.wallpaperBackdropEnabled))
    // A lens (LiquidGlass) instead of frost: the Liquid style's every glass surface, or any one by choice.
    // A scrim over the whole screen is no lens: it says `liquid: false`.
    property bool liquid: Appearance.liquidEverywhere && !root.forceNeutralMaterial
    property bool liquidLight: !Appearance.m3colors.darkmode
    property bool liquidReadable: true
    property real liquidBlur: LiquidStyle.blur
    property real liquidRimStrength: LiquidStyle.rim
    readonly property bool frosted: root.useWallpaperBackdrop && !root.liquid
    readonly property bool backdropReady: !root.useWallpaperBackdrop || root.liquid
        || frost.ready
    
    // Never expose a raw transparent hole while the wallpaper is loading or
    // unavailable. Consumers can provide a solid style base as fallback; once
    // the backdrop is ready this becomes transparent and the glass stack takes over.
    readonly property color veilColor: root.compositorBacked && Config.family?.glassOpacity !== undefined
        && (Appearance.globalStyle === "material" || Appearance.globalStyle === "cards")
        ? Appearance.glassTint(root.fallbackColor, true)
        : root.angelEverywhere && !root.forceNeutralMaterial
        ? ColorUtils.transparentize(Appearance.colors.colLayer0Base, Appearance.angel.overlayOpacity)
        : ColorUtils.transparentize(root.overlayColor, root.auroraTransparency)
    color: root.compositorBacked ? (root.liquid ? "transparent" : root.veilColor)
        : root.useWallpaperBackdrop && root.backdropReady ? "transparent"
        : root.inirEverywhere ? root.inirColor
        : root.fallbackColor
    antialiasing: true

    property bool hovered: false

    border.width: 0
    border.color: "transparent"

    clip: true

    WallpaperFrostSource {
        id: frost
        active: root.visible && root.frosted && root.width > 0 && root.height > 0
        wallpaperUrl: root.wallpaperUrl
        blur: root.angelEverywhere ? Appearance.angel.blurIntensity : root.blurStrength
        blurMax: root.blurMax
        saturation: root.angelEverywhere && !root.forceNeutralMaterial
            ? Appearance.angel.blurSaturation * Appearance.angel.colorStrength : root.saturationStrength
        contrast: root.contrastStrength
        brightness: root.brightnessStrength
    }

    // Only the backdrop is masked. The content stays out of every layer: a layer draws its subtree into a texture,
    // and at a fractional size or position that texture is resampled, which blurs each text and icon in it.
    // Hidden persistent surfaces must not retain their mask FBO. The decoded
    // wallpaper stays in Qt's shared image cache, so remapping remains warm.
    Item {
        id: backdrop
        anchors.fill: parent
        layer.enabled: root.visible && (root.frosted
            || (root.angelEverywhere && !root.forceNeutralMaterial))
        layer.effect: GE.OpacityMask {
            maskSource: Rectangle {
                width: backdrop.width
                height: backdrop.height
                radius: root.radius
                topLeftRadius: root.topLeftRadius
                topRightRadius: root.topRightRadius
                bottomLeftRadius: root.bottomLeftRadius
                bottomRightRadius: root.bottomRightRadius
                antialiasing: true
            }
        }

        // The frost recipe is shared by every plate of this window that asks for it.
        ShaderEffect {
            x: -root.screenX
            y: -root.screenY
            width: root.screenWidth
            height: root.screenHeight
            visible: root.frosted && frost.ready
            property variant source: frost.texture
        }

        Rectangle {
            anchors.fill: parent
            visible: root.frosted && frost.ready
            color: root.veilColor
        }

        // Inset glow — light-from-above on top edge, angel only
        Rectangle {
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.right: parent.right
            height: Appearance.angel.insetGlowHeight
            visible: root.angelEverywhere && !root.forceNeutralMaterial
            color: Appearance.angel.colInsetGlow
        }
    }

    Loader {
        anchors.fill: parent
        active: root.visible && root.liquid && (root.useWallpaperBackdrop || root.compositorBacked)
        sourceComponent: LiquidGlass {
            topLeftRadius: root.topLeftRadius
            topRightRadius: root.topRightRadius
            bottomRightRadius: root.bottomRightRadius
            bottomLeftRadius: root.bottomLeftRadius
            screenX: root.screenX
            screenY: root.screenY
            screenWidth: root.screenWidth
            screenHeight: root.screenHeight
            wallpaperUrl: root.wallpaperUrl
            compositorBacked: root.compositorBacked
            tint: root.overlayColor
            tintOpacity: 1 - root.auroraTransparency
            light: root.liquidLight
            readable: root.liquidReadable
            blur: root.liquidBlur
            rimStrength: root.liquidRimStrength
        }
    }

    // Partial border — elegant half-borders, angel only
    AngelPartialBorder {
        visible: root.angelEverywhere && !root.forceNeutralMaterial
        targetRadius: root.radius
        hovered: root.hovered
    }
}
