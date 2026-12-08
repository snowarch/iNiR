pragma ComponentBehavior: Bound

// A picture as glowing glyphs. `picture` is any item (a wallpaper, a cover, a video), or `source` names one of the
// built-in subjects (GlyphArt.js DEMOS) or "word". The picture is reduced to one texel per glyph cell; GlyphStats
// reads the whole of it (background to cut, levels), GlyphCompose decides every cell, GlyphArt.frag draws them and
// the screen over them. `settings` is every option of GlyphArt.js, as Glyphs.settings() returns them.
// With `settings.motion` a still picture is alive the way Afterglyph's is (shimmer, a gentle sway, slow camera
// moves, rings of light, moving grain), only while it is seen (`live`); without it a picture is drawn once.
// A port of winchxyz/afterglyph (MIT) to the GPU.

import QtQuick
import "GlyphArt.js" as Glyphs

Item {
    id: root

    property Item picture: null
    // The picture is only an input: never painted by itself.
    property bool hidePicture: false
    property string source: "picture"
    property string word: ""
    property var settings: Glyphs.settings(function () { return undefined })
    // The shell's own inks for the "theme" palette: dark, middle, light, stroke.
    property var theme: ["#3b37d6", "#7f8cff", "#e8ebff", "#63e6b4"]
    // Opaque over what is under it; off, only the glyphs and their glow are drawn.
    property bool plate: true
    property real radius: 0
    // Off hides every glyph (a picture not ready yet).
    property bool shown: true
    // Off, it never moves whatever the settings say (a surface that is covered).
    property bool live: true
    // The picture moves by itself (a video, a GIF): it is read at the glyphs' pace, never at its own frame rate.
    property bool animated: false
    // Kept as one texture between its own frames: a surface that redraws for other reasons (a desktop under its
    // widgets) blits it instead of running the screen pass again.
    property bool cached: false
    property bool replica: false
    property real gridScale: 1
    property bool cacheMipmaps: false
    // A GlyphAtlas to share; without one it paints its own.
    property Item atlas: null
    property string fontFamily: "monospace"

    readonly property var demo: Glyphs.demo(root.source)
    readonly property bool ownSubject: root.demo !== null || root.source === "word"
    // One effective cell size for both axes: independent caps used to squash glyphs
    // on 4K, portrait and ultrawide outputs.
    // Keep the old 480 x 300 worst-case cell budget, but distribute it over
    // the actual aspect ratio instead of wasting cells on wide or tall displays.
    readonly property real cellWidth: Math.max(Math.max(0.25, root.gridScale) * Math.max(4, Number(root.settings.cell) || 10),
        Math.sqrt(Math.max(0, root.width * root.height) * 7 / (144000 * 9)),
        root.width / 768, root.height * 7 / (512 * 9))
    readonly property int columns: Math.max(1, Math.min(768, Math.floor(root.width / root.cellWidth + 0.0001)))
    readonly property int rows: Math.max(1, Math.min(512, Math.floor(root.height / (root.cellWidth * 9 / 7) + 0.0001)))
    readonly property var inks: Glyphs.inks(root.settings.palette, root.theme,
        [root.settings.c1, root.settings.c2, root.settings.c3])
    readonly property Item sheet: root.atlas ?? ownAtlas.item
    readonly property var set: Glyphs.charset(root.settings.charset, root.sheet?.counts)
    readonly property real pace: root.settings.speed / 100

    // What moves, and how often it needs a new frame: the shimmer re-rolls 7 times a second, the rest is smooth.
    readonly property bool turning: root.demo !== null && root.settings.turn
    readonly property bool smoothMotion: root.settings.rain > 0 || root.settings.glitch > 0 || root.settings.drift > 0
        || root.settings.camera || root.settings.sway || root.settings.pulse || root.turning
    readonly property bool seen: root.live && root.visible && root.shown
    readonly property bool moving: root.seen && root.settings.motion && (root.smoothMotion || root.settings.shimmer > 0)
    readonly property real sway: root.sceneMoving && root.settings.sway
        ? (0.7 * Math.sin(root.sceneClock * 0.7) + 0.3 * Math.sin(root.sceneClock * 1.9 + 1)) * Math.PI / 180 : 0
    property real clock: 0
    property real grow: 1
    property var mirroredPhase: null
    readonly property real sceneClock: root.mirroredPhase?.clock ?? root.clock
    readonly property real sceneGrow: root.mirroredPhase?.grow ?? root.grow
    readonly property bool sceneMoving: root.mirroredPhase?.moving ?? root.moving
    readonly property Item texture: root.cached ? screenCache : null
    readonly property int mirroredFrame: root.mirroredPhase?.frame ?? -1
    onMirroredFrameChanged: if (root.animated && root.mirroredFrame >= 0) cells.scheduleUpdate()
    onMirroredPhaseChanged: root.redraw()
    onSettingsChanged: root.redraw()
    onSheetChanged: root.redraw()
    onSetChanged: root.redraw()
    onInksChanged: root.redraw()
    onPictureChanged: { cells.scheduleUpdate(); root.redraw() }
    // It is drawing new frames by itself (motion, a video or GIF read, the intro).
    readonly property bool ticking: ticker.running
    // While steps drive it (motion, a video or GIF read) each stage is drawn once per step, by the step. Left live,
    // every stage that redrew asked Qt for one more frame of the whole window after it, and drew itself again in it.
    readonly property bool paced: ((root.replica && root.mirroredPhase !== null && (root.sceneMoving || root.animated))
        || root.moving || (root.animated && root.seen) || growing.running)
    function redraw(): void {
        composed.scheduleUpdate()
        glowPass.item?.scheduleUpdate()
        screenCache.scheduleUpdate()
    }
    onColumnsChanged: root.redraw()
    onRowsChanged: root.redraw()
    onWidthChanged: root.redraw()
    onHeightChanged: root.redraw()
    // The picture announces its own frames (a playing video calls `pictureFrame()` on each): the glyphs then move on
    // those, one clock for both. Two clocks at fifteen a second redrew the desktop up to thirty times a second.
    property bool framed: false
    // What a reader of `picture` should hand it: a grid's worth of rows and the glyphs' pace, nothing finer.
    readonly property int readHeight: root.rows * 4
    readonly property int readFps: 15
    property double _lastFrame: 0
    property double _lastStep: 0
    property double _nextSample: 0

    // Each new frame of the glyphs: what copies them (a widget's glass) copies on these, in the frame already drawn.
    signal stepped(bool pictureChanged)
    function step(now: real, samplePicture: bool): void {
        const elapsed = root._lastStep > 0 ? Math.max(0, Math.min(250, now - root._lastStep)) : 0
        root._lastStep = now
        if (root.moving) root.clock += elapsed / 1000 * root.pace
        if (samplePicture) cells.scheduleUpdate()
        root.redraw()
        root.stepped(samplePicture)
    }
    function pictureFrame(): void {
        if (!root.seen || !root.animated) return
        const now = Date.now()
        root._lastFrame = now
        // Decoder callbacks can bunch up or jitter around the nominal 15 Hz.
        // Pace by a deadline rather than dropping a frame after every short interval.
        const period = 1000 / root.readFps
        if (now + 8 < root._nextSample) return
        root._nextSample = Math.max(now - period, root._nextSample) + period
        root.step(now, true)
    }

    Timer {
        id: ticker
        interval: growing.running ? 33 : root.smoothMotion || root.animated ? 66 : Math.max(66, Math.round(1000 / (7 * Math.max(1, root.settings.shimmer / 100))))
        repeat: true
        running: root.seen && (root.moving || (root.animated && !root.framed) || growing.running)
        onRunningChanged: {
            root._lastStep = running ? Date.now() : 0
            if (!running) root._lastFrame = 0
        }
        onTriggered: {
            // While the picture's frames drive it, this only stands in when they stop coming.
            const now = Date.now()
            if (root.framed && now - root._lastFrame < 150 && (!growing.running || now - root._lastStep < 50)) return
            // A motion-only step must not upload the same video frame again.
            root.step(now, root.animated && !root.framed)
        }
    }

    // A new picture comes in the way `settings.intro` says, once.
    function appear(): void {
        growing.stop()
        if (!root.seen || root.settings.intro === "off") {
            root.grow = 1
            return
        }
        root.grow = 0
        growing.start()
        root.redraw()
    }
    onSeenChanged: {
        if (!root.seen) {
            root._nextSample = 0
            root._lastFrame = 0
            if (growing.running) root.settle()
        }
    }
    function settle(): void {
        growing.stop()
        root.grow = 1
        root.redraw()
    }
    NumberAnimation {
        id: growing
        target: root
        property: "grow"
        to: 1
        duration: 2600 / Math.max(0.25, root.pace)
        easing.type: Easing.OutCubic
        onFinished: root.redraw()
    }

    Loader {
        id: ownAtlas
        active: root.atlas === null
        sourceComponent: GlyphAtlas {
            custom: root.settings.charset === "custom" ? root.settings.custom : ""
            family: root.fontFamily
            charset: root.settings.charset
        }
    }

    // A built-in subject, drawn at a few samples a cell.
    Loader {
        id: subject
        active: root.ownSubject
        width: Math.min(640, root.columns * 3)
        height: Math.min(480, root.rows * 4)
        sourceComponent: root.demo !== null ? formComponent : wordComponent
    }
    Component {
        id: formComponent
        ShaderEffect {
            readonly property vector4d view: Qt.vector4d(root.demo?.form < 0 ? 8 : (root.demo?.form ?? 0),
                root.turning ? root.sceneClock * 0.5 : 0.6,
                Math.sin(root.sceneClock * 1.6) * (root.demo?.breath ?? 0),
                root.width / Math.max(1, root.height))
            fragmentShader: Qt.resolvedUrl("GlyphForms.frag.qsb")
        }
    }
    Component {
        id: wordComponent
        GlyphWord {
            word: root.word
            family: root.fontFamily
        }
    }

    // Four by four texels a cell, mipmapped: the shaders read its third level, one texel that is the average of the
    // whole cell. One texel a cell read a 4K frame at a single point and the glyphs flickered with every detail.
    // Redrawn only when the picture itself changes.
    ShaderEffectSource {
        id: cells
        sourceItem: root.ownSubject ? subject.item : root.picture
        hideSource: root.ownSubject || root.hidePicture
        textureSize: Qt.size(root.columns * 4, root.rows * 4)
        smooth: true
        mipmap: true
        live: !root.animated
    }

    ShaderEffect {
        id: statsStage
        width: 2
        height: 1
        blending: false
        readonly property vector4d mode: Qt.vector4d(
            ["auto", "none", "dark", "light"].indexOf(root.settings.subject), (root.settings.invert ? 1 : 0) + (root.source === "word" ? 0.25 : 0),
            root.settings.cut / 100 * 0.55, root.settings.cut / 100 * 1.45)
        readonly property real sampleLod: Math.max(2, Math.min(4, Math.log2(Math.min(root.columns, root.rows) / 16) + 2))
        readonly property var picture: cells
        fragmentShader: Qt.resolvedUrl("GlyphStats.frag.qsb")
    }
    ShaderEffectSource {
        id: stats
        // Statistics depend on the sampled picture and subject settings, not the animation clock.
        live: true
        sourceItem: statsStage
        hideSource: true
        smooth: false
        textureSize: Qt.size(2, 1)
    }

    ShaderEffect {
        id: composeStage
        width: root.columns
        height: root.rows
        blending: false
        readonly property vector4d grid: Qt.vector4d(root.columns, root.rows, root.set[0],
            ["off", "two", "four"].indexOf(root.settings.mirror))
        readonly property vector4d chars: Qt.vector4d(root.set[1], root.set[2], root.settings.strokes / 100,
            root.settings.shimmer / 100)
        readonly property vector4d tone: Qt.vector4d(root.inks === null ? 1 : 0, root.settings.contrast / 100,
            root.settings.sat / 100, root.settings.invert ? 1 : 0)
        readonly property vector4d hue: Qt.vector4d(root.settings.hue / 360, root.settings.rainbow / 100,
            root.settings.drift / 100, root.settings.rain / 100)
        readonly property vector4d cut: Qt.vector4d(root.settings.cut / 100 * 0.55, root.settings.cut / 100 * 1.45,
            root.settings.outline ? 1 : 0, ["off", "grow", "scan", "type", "centre", "dissolve"].indexOf(root.settings.intro))
        readonly property vector4d clock: Qt.vector4d(root.sceneClock, !root.shown ? 0 : root.sceneGrow >= 1 ? 2 : root.sceneGrow,
            root.settings.camera && root.settings.motion ? 1 + (Glyphs.cameraAt(root.sceneClock) - 0.6) * 0.875 : 1,
            root.width / Math.max(1, root.height))
        readonly property vector4d extra: Qt.vector4d(root.settings.pulse && root.settings.motion ? 1 : 0, 0, 0, 0)
        readonly property color low: root.inks?.ramp[0] ?? "black"       // literal: unused with the picture's colours
        readonly property color mid: root.inks?.ramp[1] ?? "black"
        readonly property color high: root.inks?.ramp[2] ?? "black"
        readonly property color accent: root.inks?.accent ?? "#c9cede"   // literal: the outline over a picture's colours
        readonly property var picture: cells
        readonly property var stats: stats
        fragmentShader: Qt.resolvedUrl("GlyphCompose.frag.qsb")
    }
    ShaderEffectSource {
        id: composed
        live: !root.paced
        sourceItem: composeStage
        hideSource: true
        smooth: true
        mipmap: root.settings.glow > 0
        textureSize: Qt.size(root.columns, root.rows)
    }

    // Four blurred mip samples used to run for every screen pixel. The glow is
    // a smooth field; evaluate it at cell resolution, then bilinearly sample
    // that small texture in the full-resolution pass. No texture when off.
    Loader {
        id: glowPass
        active: root.settings.glow > 0
        sourceComponent: ShaderEffectSource {
            live: !root.paced
            sourceItem: glowStage
            hideSource: true
            smooth: true
            textureSize: Qt.size(root.columns, root.rows)
            ShaderEffect {
                id: glowStage
                width: root.columns
                height: root.rows
                blending: false
                readonly property var cells: composed
                fragmentShader: Qt.resolvedUrl("GlyphBloom.frag.qsb")
            }
        }
    }

    ShaderEffect {
        id: screenPass
        anchors.fill: parent
        readonly property vector4d box: Qt.vector4d(width, height, root.radius, width / root.columns)
        readonly property vector4d grid: Qt.vector4d(root.columns, root.rows, root.settings.paper ? 1 : 0, root.plate ? 1 : 0)
        readonly property vector4d screen: Qt.vector4d(root.settings.glow / 100, root.settings.scan / 100,
            root.settings.grain / 100, root.settings.fringe / 100)
        readonly property vector4d warp: Qt.vector4d(root.settings.curve / 100, root.settings.glitch / 100, root.sceneClock, root.sway)
        readonly property color back: root.settings.back
        readonly property var cells: composed
        readonly property var atlas: root.sheet?.texture ?? null
        readonly property real atlasRows: root.sheet?.atlasRows ?? 28
        readonly property var glowField: glowPass.item
        fragmentShader: Qt.resolvedUrl("GlyphArt.frag.qsb")
    }
    ShaderEffectSource {
        id: screenCache
        anchors.fill: parent
        mipmap: root.cacheMipmaps
        visible: root.cached
        sourceItem: root.cached ? screenPass : null
        hideSource: root.cached
        live: !root.paced
    }
}
