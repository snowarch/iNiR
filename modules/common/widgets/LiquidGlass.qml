import QtQuick
import Quickshell
import qs.modules.common
import qs.services

// Liquid glass: the wallpaper behind the surface, softened and bent through a lens the way Rin's liquid bends it, in one
// pass with no offscreen texture (LiquidGlass.frag). It draws only its own rounded box, so it needs no mask and no clip.
// The recipe is LiquidStyle's; any of it can be overridden on one surface.
//
//     LiquidGlass { anchors.fill: parent; radius: 20; screenX: panel.x; screenY: panel.y }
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
    // What is behind comes from the compositor: the glass lays its tint and its rim over it.
    property bool compositorBacked: false
    // A live copy of what is behind (a mipmapped ShaderEffectSource) instead of the wallpaper's picture: it covers
    // screenWidth by screenHeight, and screenX and screenY are the surface's place in it.
    property Item backdrop: null

    property bool light: !Appearance.m3colors.darkmode
    property color tint: Appearance.colors.colLayer0Base
    property real tintOpacity: LiquidStyle.tint
    // The surface carries text: what is behind gives up the luminance its ink needs.
    property bool readable: true
    property real blur: LiquidStyle.blur
    property real bevel: LiquidStyle.bevel
    property real depth: LiquidStyle.depth
    property real strength: LiquidStyle.strength
    property real dispersion: LiquidStyle.dispersion
    property real bulge: LiquidStyle.bulge
    property real adapt: LiquidStyle.adapt
    property real rimStrength: LiquidStyle.rim
    property color rimColor: LiquidStyle.rimColor(root.light)

    readonly property bool ready: !root.compositorBacked
        && (root.backdrop !== null || (picture.status !== Image.Error && picture.implicitWidth > 0))

    // The shader's uniforms (LiquidGlass.frag).
    readonly property vector4d box: Qt.vector4d(root.width, root.height, 1 / Math.max(0.5, root.QsWindow?.window?.devicePixelRatio ?? Screen.devicePixelRatio), root.bevel)
    readonly property vector4d radii: Qt.vector4d(root.topLeftRadius, root.topRightRadius, root.bottomRightRadius, root.bottomLeftRadius)
    readonly property vector4d lens: Qt.vector4d(root.depth, root.strength, root.dispersion, root.bulge)
    // With nothing behind to see (the picture still loading, or none) the glass is nearly solid, never a hole.
    readonly property vector4d tone: Qt.vector4d(root.tint.r, root.tint.g, root.tint.b,
        root.ready || root.compositorBacked ? root.tintOpacity : Math.max(0.92, root.tintOpacity))
    readonly property vector4d rim: Qt.vector4d(root.rimColor.r, root.rimColor.g, root.rimColor.b, root.rimColor.a * root.rimStrength)
    readonly property vector4d place: Qt.vector4d(root.screenX, root.screenY, root.screenWidth, root.screenHeight)
    readonly property vector4d back: Qt.vector4d(root.ready ? 1 : 0, root.blur / 3,
        root.backdrop ? root.screenWidth : picture.implicitWidth, root.backdrop ? root.screenHeight : picture.implicitHeight)
    readonly property vector4d read: Qt.vector4d(root.adapt, root.readable ? 1 : 0, root.light ? 1 : 0, 0)
    readonly property var behind: root.backdrop ?? picture

    fragmentShader: Qt.resolvedUrl("LiquidGlass.frag.qsb")

    // Mipmapped, so a blur of any size is the shader's dozen taps. Its size is one no other Image asks for: the scene
    // graph shares a texture by source and size, and a copy without mipmaps would be handed here.
    Image {
        id: picture
        visible: false
        source: root.compositorBacked || root.backdrop ? "" : root.wallpaperUrl
        sourceSize.height: root.blur < 10 ? 1082 : 542
        fillMode: Image.PreserveAspectCrop
        mipmap: true
        asynchronous: true
        cache: true
        retainWhileLoading: true
    }
}
