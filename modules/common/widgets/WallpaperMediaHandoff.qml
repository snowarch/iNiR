pragma ComponentBehavior: Bound
import QtQuick
import qs.services
import qs.modules.common
import "../functions/WallpaperTransitions.js" as TransitionPolicy

Item {
    id: root
    required property string path
    required property Item still
    required property Item video
    property bool available: true
    property int captureHeight: 0
    readonly property bool managed: available && Wallpapers.transitionEnabled && TransitionPolicy.isShader(Wallpapers.transitionType) && supported(path)
    property bool initialized: false
    property string target: ""
    property var swap: null
    property bool animating: false
    property real progress: 0
    readonly property bool busy: swap !== null
    readonly property bool fromVideo: busy && Wallpapers.isVideoFile(swap.from)
    readonly property string stillPath: busy ? (fromVideo ? swap.to : swap.from) : target
    readonly property string videoPath: busy ? (fromVideo ? swap.from : swap.to)
        : Wallpapers.isVideoFile(target) ? target : ""
    readonly property bool incomingReady: busy && (fromVideo
        ? still.showingRequested && still.source === swap.to
        // The wallpaper daemon may be the one showing the picture: the shell's own copy of it is read first.
        : still.ready && still.settled && video.media === swap.to && (video.currentFrame || (video.mediaFailed && video.posterReady)))
    readonly property bool visualTransition: animating
    // A video on its way in, with the picture it replaces still on show: nothing of the video is seen yet.
    readonly property bool videoWaits: busy && !fromVideo && !animating
    visible: busy
    z: 40

    function supported(value): bool { return !!value && !/\.(gif|apng)$/i.test(value) }
    function request(): void {
        const next = path
        if (!managed || !supported(target)) {
            stop(next)
            return
        }
        if (animating) {
            if (next !== swap.to && !hurry.running) { animation.stop(); hurry.start() }
            return
        }
        if (busy) {
            if (Wallpapers.isVideoFile(next) === fromVideo) {
                stop(next)
                return
            }
            swap = {from: swap.from, to: next, shader: swap.shader, duration: swap.duration}
            deadline.restart()
            startCheck.restart()
            return
        }
        if (next === target) return
        const oldVideo = Wallpapers.isVideoFile(target)
        if (oldVideo === Wallpapers.isVideoFile(next) || oldVideo && !video.covers) {
            target = next
            return
        }
        const shader = TransitionPolicy.resolve(Wallpapers.transitionType)
        const duration = Appearance.calcEffectiveDuration(Wallpapers.previewDuration(next, TransitionPolicy.duration(shader, Wallpapers.configuredTransitionDuration)))
        if (!shader || duration <= 0) {
            target = next
            return
        }
        swap = {from: target, to: next, shader: shader, duration: duration}
        progress = 0
        deadline.restart()
        startCheck.restart()
    }
    function stop(next): void {
        animation.stop()
        hurry.stop()
        deadline.stop()
        startCheck.stop()
        target = next
        swap = null
        animating = false
        progress = 0
    }
    function finish(): void {
        if (!busy) return
        const next = swap.to
        stop(next)
        request()
    }
    onPathChanged: if (initialized) request()
    onManagedChanged: if (initialized) request()
    onIncomingReadyChanged: if (incomingReady) startCheck.restart()
    Component.onCompleted: { initialized = true; request() }
    Timer {
        id: startCheck
        interval: 0
        onTriggered: {
            if (!root.busy || root.animating || !root.incomingReady) return
            deadline.stop()
            root.animating = true
            animation.restart()
        }
    }
    Timer {
        id: deadline
        interval: 8500
        onTriggered: root.finish()
    }
    NumberAnimation {
        id: animation
        target: root
        property: "progress"
        from: 0
        to: 1
        duration: root.swap?.duration ?? 0
        easing.type: TransitionPolicy.isStudio(root.swap?.shader ?? "") ? Easing.Linear : Easing.BezierSpline
        easing.bezierCurve: [...(Config.options?.background?.transition?.bezier ?? [0.54, 0, 0.34, 0.99]), 1, 1]
        onFinished: root.finish()
    }
    // Asked for another one midway: this one lands at once and the next begins.
    NumberAnimation {
        id: hurry
        target: root
        property: "progress"
        to: 1
        duration: Appearance.calcEffectiveDuration(200)
        easing.type: Easing.OutCubic
        onFinished: root.finish()
    }
    Loader {
        anchors.fill: parent
        active: root.animating
        sourceComponent: WallpaperVideoTransition {
            shaderName: root.swap?.shader ?? "softWarp"
            outgoing: root.fromVideo ? root.video : root.still
            incoming: root.fromVideo ? root.still : root.video
            progress: root.progress
            captureHeight: root.captureHeight
            liveFrames: root.video.shouldPlay
            outgoingLive: root.fromVideo && liveFrames
            incomingLive: !root.fromVideo && liveFrames
            onShaderFailed: root.finish()
        }
    }
}
