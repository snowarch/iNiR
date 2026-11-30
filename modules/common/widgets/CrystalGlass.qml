import QtQuick
import Quickshell
import qs.modules.common
import qs.services

// A slab of cut glass: it refracts and blurs the wallpaper behind it, disperses it in its walls and is crossed by coloured
// light, all in one pass with no offscreen texture (CrystalGlass.frag). It draws only its own rounded box, so it needs no
// mask and no clip. The recipe is CrystalStyle's; any of it can be overridden on one surface.
//
//     CrystalGlass { anchors.fill: parent; radius: 20; screenX: panel.x; screenY: panel.y }
ShaderEffect {
    id: root

    property real radius: Appearance.rounding.normal
    property real topLeftRadius: root.radius
    property real topRightRadius: root.radius
    property real bottomRightRadius: root.radius
    property real bottomLeftRadius: root.radius

    // Where the surface sits on its screen, so it bends the wallpaper that is under it.
    property real screenX: 0
    property real screenY: 0
    property real screenWidth: root.QsWindow?.window?.screen?.width ?? Quickshell.screens[0]?.width ?? 1920
    property real screenHeight: root.QsWindow?.window?.screen?.height ?? Quickshell.screens[0]?.height ?? 1080
    property string wallpaperUrl: WallpaperListener.wallpaperUrlForScreen(root.QsWindow?.window?.screen ?? null)
    // What is behind comes from the compositor: the slab lays its tint and its light over it.
    property bool compositorBacked: false
    // A live copy of what is behind (a mipmapped ShaderEffectSource) instead of the wallpaper's picture: it covers
    // screenWidth by screenHeight, and screenX and screenY are the surface's place in it.
    property Item backdrop: null

    property bool light: !Appearance.m3colors.darkmode
    property color tint: Appearance.colors.colLayer0Base
    property real tintOpacity: CrystalStyle.tint
    // The surface carries text: what is behind is pressed toward the scheme's tone and the light is held under its ink.
    property bool readable: true
    property bool pressed: root.readable
    property real blur: CrystalStyle.blur
    property real depth: CrystalStyle.depthFor(root.width, root.height)
    property real refraction: CrystalStyle.refraction
    property real dispersion: CrystalStyle.dispersion
    property real lightStrength: CrystalStyle.light
    property real iridescence: CrystalStyle.iridescence
    property real lightAngle: CrystalStyle.angle
    property vector2d tilt: Qt.vector2d(0, CrystalStyle.lean)
    property var reach: CrystalStyle.reach

    readonly property bool ready: !root.compositorBacked
        && (root.backdrop !== null || (picture.status !== Image.Error && picture.implicitWidth > 0))

    // The shader's uniforms (CrystalGlass.frag).
    readonly property vector4d box: Qt.vector4d(root.width, root.height, root.depth, 1 / Math.max(0.5, root.QsWindow?.window?.devicePixelRatio ?? Screen.devicePixelRatio))
    readonly property vector4d radii: Qt.vector4d(root.topLeftRadius, root.topRightRadius, root.bottomRightRadius, root.bottomLeftRadius)
    readonly property vector4d pose: Qt.vector4d(root.tilt.x, root.tilt.y, root.lightAngle, root.depth * 2.6 * root.refraction)
    readonly property vector4d look: Qt.vector4d(root.lightStrength, root.dispersion, root.iridescence, root.light ? 1 : 0)
    // With nothing behind to see (the picture still loading, or none) the glass is nearly solid, never a hole.
    readonly property vector4d tone: Qt.vector4d(root.tint.r, root.tint.g, root.tint.b,
        root.ready || root.compositorBacked ? root.tintOpacity : Math.max(0.92, root.tintOpacity))
    readonly property vector4d press: Qt.vector4d(root.pressed ? Appearance.aurora.backdropContrast : 0,
        root.pressed ? Appearance.aurora.backdropBrightness : 0, root.pressed ? Appearance.aurora.backdropSaturation : 0.1,
        root.readable ? 0.16 : 1)
    readonly property vector4d reachA: Qt.vector4d(root.reach[0].x, root.reach[0].y, root.reach[0].z, 0)
    readonly property vector4d reachB: Qt.vector4d(root.reach[1].x, root.reach[1].y, root.reach[1].z, 0)
    readonly property vector4d place: Qt.vector4d(root.screenX, root.screenY, root.screenWidth, root.screenHeight)
    readonly property vector4d back: Qt.vector4d(root.ready ? 1 : 0, root.blur,
        root.backdrop ? root.screenWidth : picture.implicitWidth, root.backdrop ? root.screenHeight : picture.implicitHeight)
    readonly property var behind: root.backdrop ?? picture

    fragmentShader: Qt.resolvedUrl("CrystalGlass.frag.qsb")

    // Mipmapped, so a blur of any size is the shader's dozen taps. Its size is one no other Image asks for: the scene
    // graph shares a texture by source and size, and a copy without mipmaps would be handed here.
    Image {
        id: picture
        visible: false
        source: root.compositorBacked || root.backdrop ? "" : root.wallpaperUrl
        sourceSize.height: root.blur < 8 ? 1082 : 542
        fillMode: Image.PreserveAspectCrop
        mipmap: true
        asynchronous: true
        cache: true
        retainWhileLoading: true
    }
}
