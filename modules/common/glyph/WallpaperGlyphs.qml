pragma ComponentBehavior: Bound

// The wallpaper drawn as glyph art (`background.effects.glyphs`), for every desktop that draws a wallpaper: it sits
// over the item that holds the picture (still, GIF or video) and reads it, or shows one of the built-in subjects or
// a word instead. Off, nothing of it exists.

import QtQuick
import qs
import qs.services
import qs.modules.common
import "GlyphArt.js" as Glyphs

Loader {
    id: root

    // The item that draws the wallpaper, and the wallpaper's path (a new one comes in with the intro).
    property Item picture
    property bool pictureReady: true
    property string path: ""
    // The output it is on: it moves where the shell lets a live wallpaper move (not locked, not in a game, not on
    // battery pause, not behind a fullscreen or covering window), and nowhere else.
    property string output: ""
    property bool live: true
    // The picture tells each new frame through the item's `pictureFrame()` (a playing video).
    property bool framed: false
    property bool pictureTransitioning: false
    // Keep the outgoing art settled during decoding; reveal only the requested media.
    // Blend the media without wiping the glyph field on every arrow repeat.
    // Keep the applied subject so cancellation never replays its intro.
    property bool browsing: false
    onBrowsingChanged: {
        if (browsing) root.item?.settle()
        else revealCheck.restart()
    }
    property bool requestedReady: pictureReady
    property string revealedSubject: ""
    function revealIfReady(): void {
        if (!root.item || !root.pictureReady || (!root.ownSubject && !root.requestedReady)) return
        const subject = root.item.subject
        if (root.browsing && !root.ownSubject) { root.item.invalidatePicture(); return }
        if (root.revealedSubject === subject) return
        root.revealedSubject = subject
        root.item.invalidatePicture()
        if (!root.replica && Appearance.animationsEnabled) root.item.appear()
        else root.item.settle()
        root.publish(false)
    }
    onRequestedReadyChanged: if (requestedReady) revealCheck.restart()
    Timer { id: revealCheck; interval: 0; onTriggered: root.revealIfReady() }
    function pictureInvalidated(): void { root.item?.invalidatePicture() }
    onPathChanged: if (!root.ownSubject) { root.item?.settle(); revealCheck.restart() }
    onPictureReadyChanged: if (root.pictureReady) { root.pictureInvalidated(); revealCheck.restart() }
    property bool publishPhase: false
    property bool replica: false
    property real cellScale: 1
    property real renderScale: 1
    property int frameLimit: 0
    property bool cacheMipmaps: false
    // A mapped but resting overview already retains its last compositor buffer.
    // Keep the final GPU cache only when that surface is being used.
    property bool cacheWhileIdle: true
    readonly property rect sceneRect: Qt.rect(root.x, root.y, root.width, root.height)
    property string publishedOutput: ""
    function clearPhase(): void {
        if (root.publishedOutput) Wallpapers.clearGlyphPhase(root.publishedOutput, root)
        root.publishedOutput = ""
    }
    function publish(frameChanged: bool): void {
        if (!root.publishPhase || !root.active || !root.item || !root.output) return
        if (root.publishedOutput !== root.output) root.clearPhase()
        root.publishedOutput = root.output
        const art = root.item
        Wallpapers.publishGlyphPhase(root.output, root, root.path, art.subject, art.clock, art.grow,
            art.moving, root.sceneRect, frameChanged)
    }
    onOutputChanged: { root.clearPhase(); root.publish(false) }
    onPublishPhaseChanged: if (root.publishPhase) root.publish(false); else root.clearPhase()
    onSceneRectChanged: root.publish(false)
    onActiveChanged: if (!root.active) { root.revealedSubject = ""; root.clearPhase() }
    onLoaded: { root.publish(false); revealCheck.restart() }
    Component.onDestruction: root.clearPhase()
    readonly property bool seen: root.live && (Config.options?.background?.enableAnimation ?? true)
        && !GlobalStates.screenLocked && !Appearance._gameModeActive && !Wallpapers.batteryPauseActive
        && Wallpapers.videoMotionAllowedOn(root.output)
    readonly property var options: Config.options?.background?.effects?.glyphs ?? ({})
    readonly property bool breeze: root.options.mode === "breeze"
    readonly property bool ownSubject: !root.breeze && (root.options.source === "word" || Glyphs.demo(String(root.options.source ?? "")) !== null)

    // The optional pointer pass reads the finished desktop. Replicas and glass never track the mouse.
    Loader {
        anchors.fill: parent
        z: 1
        active: root.publishPhase && root.active && root.seen && root.pictureReady && !!root.item?.texture && Glyph.allows("desktop")
        sourceComponent: GlyphField {
            surface: "desktop"
            picture: root.item?.texture ?? null
        }
    }

    active: Wallpapers.glyphs && root.picture !== null
    sourceComponent: GlyphArt {
        id: art
        picture: root.picture
        breeze: root.breeze ? root.options : null
        defaultHand: Glyph.hand
        breezeMotion: Appearance.animationsEnabled && Appearance.effectsEnabled
        source: {
            const chosen = String(root.options.source ?? "wallpaper")
            return root.breeze || chosen === "wallpaper" ? "picture" : chosen
        }
        word: String(root.options.word ?? "")
        settings: Glyphs.settings(key => root.options[key] ?? Glyphs.wallpaperFallback(Glyphs.option(key)))
        gridScale: root.cellScale
        renderScale: root.renderScale
        frameLimit: root.frameLimit
        replica: root.replica
        cacheMipmaps: root.cacheMipmaps
        theme: [Qt.darker(Appearance.colors.colPrimary, 2.2), Appearance.colors.colPrimary,
            Qt.lighter(Appearance.colors.colPrimary, 1.7), Appearance.colors.colTertiary]
        fontFamily: Appearance.font.family.monospace
        // The glyphs cover the picture whole: drawing it under them too was a full-screen pass every video frame.
        hidePicture: root.pictureReady
        shown: root.pictureReady
        visible: root.pictureReady
        live: root.seen
        mirroredPhase: {
            if (!root.replica || !root.live) return null
            const phase = Wallpapers.glyphPhases[root.output]
            return phase?.path === root.path && phase.subject === art.subject ? phase : null
        }
        // A video or GIF is read at this consumer's own bounded rate, not
        // at the desktop's phase or refresh rate.
        animated: !root.ownSubject && root.seen && (Wallpapers.isVideoFile(root.path) || /\.(gif|apng)$/i.test(root.path))
        cached: root.cacheWhileIdle || root.live
        framed: root.framed
        pictureTransitioning: root.pictureTransitioning

        readonly property string subject: art.source + (art.ownSubject ? art.word : root.path)
        onSubjectChanged: {
            art.settle()
            revealCheck.restart()
        }
        // Video replicas sample their own decoder's frames. Publish only real
        // phase changes (or unframed sources), not every decoded video frame.
        onStepped: pictureChanged => {
            if (!art.framed || art.moving || art.grow < 1) root.publish(pictureChanged && !art.framed)
        }
        onMovingChanged: root.publish(false)
        onGrowChanged: if (art.grow === 1) root.publish(false)
        Component.onCompleted: root.publish(false)
    }
}
