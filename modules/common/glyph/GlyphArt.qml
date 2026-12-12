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
    // A poster or crossfade can change without a decoder delivering a frame.
    // Sample only while the visual transition runs, then settle once.
    property bool pictureTransitioning: false
    onPictureTransitioningChanged: {
        root._nextSample = 0
        root.invalidatePicture()
    }
    onAnimatedChanged: {
        root._nextSample = 0
        root._lastFrame = 0
        root.invalidatePicture()
    }
    onShownChanged: if (root.shown) root.invalidatePicture()
    function invalidatePicture(): void {
        pictureInvalidation.restart()
    }
    Timer {
        id: pictureInvalidation
        interval: 0
        onTriggered: {
            if (!root.shown || (!root.picture && !root.ownSubject)) return
            root.sampleCells()
            root.redraw()
            root.stepped(true)
        }
    }
    // Kept as one texture between its own frames: a surface that redraws for other reasons (a desktop under its
    // widgets) blits it instead of running the screen pass again.
    property bool cached: false
    property bool replica: false
    property real gridScale: 1
    // A consumer of a frosted texture has its own resolution and cadence.
    // The desktop retains its requested full density.
    property real renderScale: 1
    property int frameLimit: 0
    property bool cacheMipmaps: false
    // A GlyphAtlas to share; without one it paints its own.
    property Item atlas: null
    property string fontFamily: "monospace"

    readonly property var demo: Glyphs.demo(root.source)
    readonly property bool ownSubject: root.demo !== null || root.source === "word"
    readonly property var geometry: Glyphs.cellGeometry(root.width, root.height, Number(root.settings.cell) || 4, root.gridScale / Math.max(0.25, root.renderScale))
    readonly property real cellWidth: root.geometry.size
    readonly property int columns: root.geometry.columns
    readonly property int rows: root.geometry.rows
    readonly property int samples: root.geometry.samples
    readonly property size sampleSize: Qt.size(root.columns * root.samples, root.rows * root.samples)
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
    readonly property bool moving: root.seen && root.mirroredPhase === null && root.settings.motion && (root.smoothMotion || root.settings.shimmer > 0)
    readonly property real sway: root.sceneMoving && root.settings.sway
        ? (0.7 * Math.sin(root.sceneClock * 0.7) + 0.3 * Math.sin(root.sceneClock * 1.9 + 1)) * Math.PI / 180 : 0
    property real clock: 0
    property real grow: 1
    property var mirroredPhase: null
    readonly property real sceneClock: root.mirroredPhase?.clock ?? root.clock
    readonly property real sceneGrow: root.mirroredPhase?.grow ?? root.grow
    // Editorial reveals are a final-screen operation. Cell classification,
    // statistics and the bloom field need not be recomputed at display rate.
    readonly property int editorialIntro: root.settings.intro === "folio" ? 1 : root.settings.intro === "aperture" ? 2 : 0
    readonly property bool sceneMoving: root.mirroredPhase?.moving ?? root.moving
    readonly property Item texture: root.cached ? screenCache : null
    readonly property int mirroredFrame: root.mirroredPhase?.frame ?? -1
    // The phase synchronizes animation, not the independently decoded video.
    // Each replica samples only its own delivered frames at its own rate.
    property double _lastMirrorStep: 0
    onMirroredFrameChanged: {
        if (!root.animated || root.framed || root.mirroredFrame < 0) return
        const now = Date.now()
        if (now - root._lastMirrorStep < 1000 / root.readFps - 4) return
        root._lastMirrorStep = now
        root.sampleCells()
        root.redraw()
    }
    // The last intro frame must also recompose when its phase jumps to 1.
    onSceneGrowChanged: if (root.replica && root.mirroredPhase !== null && root.sceneGrow >= 1) root.redraw()
    onMirroredPhaseChanged: {
        if (root.animated) return
        const now = Date.now()
        if (root.mirroredPhase !== null && now - root._lastMirrorStep < 1000 / root.readFps - 4) return
        root._lastMirrorStep = now
        root.redraw(root.composeMotion || (root.sceneGrow < 1 && root.editorialIntro === 0))
    }
    onSettingsChanged: { stats.scheduleUpdate(); root.redraw() }
    onSheetChanged: root.redraw()
    onSetChanged: root.redraw()
    onInksChanged: root.redraw()
    onPictureChanged: root.invalidatePicture()
    // It is drawing new frames by itself (motion, a video or GIF read, the intro).
    readonly property bool ticking: ticker.running
    // While steps drive it (motion, a video or GIF read) each stage is drawn once per step, by the step. Left live,
    // every stage that redrew asked Qt for one more frame of the whole window after it, and drew itself again in it.
    readonly property bool paced: ((root.replica && root.mirroredPhase !== null && (root.sceneMoving || root.animated))
        || root.moving || ((root.animated || root.pictureTransitioning) && root.seen) || growing.running)
    function redraw(compose): void {
        if (compose !== false) {
            composed.scheduleUpdate()
            glowPass.item?.scheduleUpdate()
        }
        screenCache.scheduleUpdate()
    }
    function sampleCells(): void {
        cells.scheduleUpdate()
        stats.scheduleUpdate()
    }
    onColumnsChanged: { stats.scheduleUpdate(); root.redraw() }
    onRowsChanged: { stats.scheduleUpdate(); root.redraw() }
    onWidthChanged: root.redraw()
    onHeightChanged: root.redraw()
    // The picture announces its own frames (a playing video calls `pictureFrame()` on each): the glyphs then move on
    // those, one clock for both. Two clocks at fifteen a second redrew the desktop up to thirty times a second.
    property bool framed: false
    // What a reader of `picture` should hand it: a grid's worth of rows and the glyphs' pace, nothing finer.
    readonly property int readHeight: Math.ceil(Math.max(root.sampleSize.height,
        root.sampleSize.width * root.height / Math.max(1, root.width)))
    // Quantize still decode sizes to avoid reloading the image on each small
    // adjustment to the grid. Do not decode more than the displayed canvas.
    readonly property size readSize: {
        const tier = [360, 540, 720, 1080, 1440, 2160].find(h => h >= root.readHeight) ?? root.readHeight
        const h = Math.min(Math.ceil(root.height), tier)
        return Qt.size(Math.max(1, Math.ceil(h * root.width / Math.max(1, root.height))), Math.max(1, h))
    }
    // Video only needs enough source detail to cover each glyph's footprint,
    // not the supersampled intermediate texture's entire size. Keep extra
    // samples for optical zoom and coarse edge analysis.
    readonly property int videoReadHeight: root.settings.camera || (root.cellWidth >= 5 && root.settings.strokes > 0)
        ? root.readHeight : Math.min(root.readHeight, Math.ceil(Math.max(root.rows * 1.5,
            root.columns * root.height / Math.max(1, root.width) * 1.25)))
    readonly property int readFps: Math.max(1, Math.min(root.frameLimit > 0 ? root.frameLimit : 30,
        Math.max(10, Math.min(30, Number(root.settings.frameRate) || 20))))
    readonly property bool composeMotion: root.settings.motion && (root.settings.shimmer > 0 || root.settings.rain > 0
        || root.settings.drift > 0 || root.settings.camera || root.turning || root.settings.pulse)
    property double _lastFrame: 0
    property double _lastStep: 0
    property double _nextSample: 0

    // Each new frame of the glyphs: what copies them (a widget's glass) copies on these, in the frame already drawn.
    signal stepped(bool pictureChanged)
    function step(now: real, samplePicture: bool): void {
        const elapsed = root._lastStep > 0 ? Math.max(0, Math.min(250, now - root._lastStep)) : 0
        root._lastStep = now
        if (root.moving) root.clock += elapsed / 1000 * root.pace
        if (samplePicture) root.sampleCells()
        root.redraw(samplePicture || root.composeMotion || (growing.running && root.editorialIntro === 0))
        root.stepped(samplePicture)
    }
    function pictureFrame(): void {
        if (!root.seen || !root.animated) return
        const now = Date.now()
        root._lastFrame = now
        if (root.sampleDue(now)) root.step(now, true)
    }
    function sampleDue(now: real): bool {
        // Decoder callbacks can bunch up or jitter around the nominal 15 Hz.
        // Pace by a deadline rather than dropping a frame after every short interval.
        const period = 1000 / root.readFps
        if (now + Math.min(8, period * 0.12) < root._nextSample) return false
        root._nextSample = root._nextSample === 0 || now - root._nextSample >= period
            ? now + period : root._nextSample + period
        return true
    }

    Timer {
        id: ticker
        interval: root.pictureTransitioning || growing.running || root.smoothMotion || root.animated ? Math.round(1000 / root.readFps) : Math.max(Math.round(1000 / root.readFps), Math.round(1000 / (7 * Math.max(1, root.settings.shimmer / 100))))
        repeat: true
        running: root.seen && (root.moving || (root.animated && !root.framed && root.mirroredPhase === null) || growing.running || root.pictureTransitioning)
        onRunningChanged: {
            root._lastStep = running ? Date.now() : 0
            if (!running) root._lastFrame = 0
        }
        onTriggered: {
            // While the picture's frames drive it, this only stands in when they stop coming.
            const now = Date.now()
            if (root.framed && now - root._lastFrame < Math.max(150, 2000 / root.readFps)) return
            if (!root.sampleDue(now)) return
            // A motion-only step must not upload the same video frame again.
            root.step(now, root.pictureTransitioning || (root.animated && !root.framed))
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
        } else {
            root.invalidatePicture()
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
        duration: (root.editorialIntro === 1 ? 1900 : root.editorialIntro === 2 ? 2200 : 2600) / Math.max(0.25, root.pace)
        easing.type: root.editorialIntro ? Easing.Linear : Easing.OutCubic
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

    // At fine sizes two by two samples already span a glyph's screen footprint.
    // Coarse glyphs keep four by four; both read the cell average via mipmaps.
    // Redrawn only when the picture itself changes.
    ShaderEffectSource {
        id: cells
        sourceItem: root.ownSubject ? subject.item : root.picture
        hideSource: root.ownSubject || root.hidePicture
        textureSize: root.sampleSize
        smooth: true
        mipmap: true
        live: !root.animated && !root.pictureTransitioning
    }

    ShaderEffect {
        id: statsStage
        width: 2
        height: 1
        blending: false
        readonly property vector4d mode: Qt.vector4d(
            ["auto", "none", "dark", "light"].indexOf(root.settings.subject), (root.settings.invert ? 1 : 0) + (root.source === "word" ? 0.25 : 0),
            root.settings.cut / 100 * 0.55, root.settings.cut / 100 * 1.45)
        readonly property real sampleLod: Math.max(1, Math.min(5, Math.log2(Math.min(root.columns, root.rows) / 16) + Math.log2(root.samples)))
        readonly property var picture: cells
        fragmentShader: Qt.resolvedUrl("GlyphStats.frag.qsb")
    }
    ShaderEffectSource {
        id: stats
        // A paced picture and its statistics are sampled together. Leave automatic
        // propagation in place for pictures that are not explicitly sampled.
        live: cells.live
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
        readonly property vector4d clock: Qt.vector4d(root.sceneClock, !root.shown ? 0 : root.editorialIntro || root.sceneGrow >= 1 ? 2 : root.sceneGrow,
            root.settings.camera && root.settings.motion ? 1 + (Glyphs.cameraAt(root.sceneClock) - 0.6) * 0.875 : 1,
            root.width / Math.max(1, root.height))
        readonly property vector4d extra: Qt.vector4d(root.settings.pulse && root.settings.motion ? 1 : 0,
            Math.log2(root.samples), root.settings.fidelity / 100, root.cellWidth)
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
            textureSize: Qt.size(glowStage.width, glowStage.height)
            ShaderEffect {
                id: glowStage
                width: Math.max(1, Math.ceil(root.columns / 2))
                height: Math.max(1, Math.ceil(root.rows / 2))
                blending: false
                readonly property var cells: composed
                readonly property real spread: Math.log2(Math.max(0.25, root.settings.glowSpread / 100) * 5 / Math.max(2, root.cellWidth))
                fragmentShader: Qt.resolvedUrl("GlyphBloom.frag.qsb")
            }
        }
    }

    ShaderEffect {
        id: screenPass
        anchors.fill: parent
        readonly property vector4d box: Qt.vector4d(width, height, root.radius, width / root.columns * root.renderScale)
        readonly property vector4d grid: Qt.vector4d(root.columns, root.rows, root.settings.paper ? 1 : 0, root.plate ? 1 : 0)
        readonly property vector4d screen: Qt.vector4d(root.settings.glow / 100, root.settings.scan / 100,
            root.settings.grain / 100, root.settings.fringe / 100)
        readonly property vector4d warp: Qt.vector4d(root.settings.curve / 100, root.settings.glitch / 100, root.sceneClock, root.sway)
        readonly property color back: root.settings.back
        readonly property var cells: composed
        readonly property var atlas: root.sheet?.texture ?? null
        readonly property real atlasRows: root.sheet?.atlasRows ?? 28
        readonly property vector2d reveal: Qt.vector2d(root.editorialIntro, root.sceneGrow)
        readonly property real vignette: root.settings.vignette / 100
        readonly property var glowField: glowPass.item ?? composed
        fragmentShader: Qt.resolvedUrl("GlyphArt.frag.qsb")
    }
    ShaderEffectSource {
        id: screenCache
        anchors.fill: parent
        mipmap: root.cacheMipmaps
        // A material sampler never needs a larger texture than it consumes.
        textureSize: root.renderScale < 1 ? Qt.size(Math.max(1, Math.ceil(root.width * root.renderScale)),
            Math.max(1, Math.ceil(root.height * root.renderScale))) : Qt.size(-1, -1)
        visible: root.cached
        sourceItem: root.cached ? screenPass : null
        hideSource: root.cached
        live: !root.paced
    }
}
