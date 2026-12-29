pragma ComponentBehavior: Bound
import QtQuick
import QtMultimedia
import qs.services
import qs.modules.common
import qs.modules.common.widgets

// One online wallpaper, large: its thumbnail at once, the better picture over it and, once the choice rests, the original
// or its motion. The next one dissolves over the one before, never through an empty frame.
Item {
    id: root

    clip: true
    property var entry: null
    property int fillMode: Image.PreserveAspectCrop
    property bool playing: true
    // Which part of a picture taller than its frame is kept, 0 top to 1 bottom: what it is about stands above its middle.
    property real keep: 0.28
    // The original is megabytes: only for a frame as large as it, or where the catalog has nothing but small thumbnails.
    property bool full: false
    readonly property bool ready: root.front !== null
    readonly property bool moving: root.front?.moving ?? false

    property Print front: null
    readonly property Print back: root.front === one ? two : one
    property bool rested: false
    Timer { id: rest; interval: 450; onTriggered: root.rested = true }
    function turn(): void {
        root.rested = false
        rest.restart()
        if (!root.entry) {
            root.front = null
            one.entry = null
            two.entry = null
            return
        }
        if (root.front?.entry === root.entry) { root.back.entry = null; return }
        root.back.entry = root.entry
        root.land()
    }
    function land(): void {
        if (!root.back.entry || !root.back.ready) return
        root.front = root.back
    }
    onEntryChanged: root.turn()
    Component.onCompleted: root.turn()

    component Layer: Image {
        id: layer_
        property string remote: ""
        readonly property real tall: layer_.implicitWidth > 0 ? root.width * layer_.implicitHeight / layer_.implicitWidth : 0
        readonly property bool towers: root.fillMode === Image.PreserveAspectCrop && layer_.tall > root.height
        width: root.width
        height: layer_.towers ? layer_.tall : root.height
        y: layer_.towers ? Math.round((root.height - layer_.tall) * root.keep) : 0
        CatalogImageSource { id: found; remote: layer_.remote; status: layer_.status }
        source: found.resolved
        asynchronous: true
        fillMode: root.fillMode
        opacity: layer_.status === Image.Ready ? 1 : 0
        Behavior on opacity { enabled: FamilyStyle.motionEnabled; NumberAnimation { duration: FamilyStyle.revealDuration * 2 } }
    }

    component Print: Item {
        id: print_
        property var entry: null
        readonly property bool front: root.front === print_
        readonly property bool ready: small.status === Image.Ready || sample.status === Image.Ready
        readonly property bool moving: film.item?.shown ?? false
        readonly property string movie: String(print_.entry?.motion_url || (print_.entry?.is_video && print_.entry?.file_size <= 24000000 ? print_.entry.file_url : "") || "")
        anchors.fill: parent
        z: print_.front ? 1 : 0
        // The one leaving stays whole under the one that arrives.
        opacity: print_.front ? 1 : 0
        Behavior on opacity {
            enabled: FamilyStyle.motionEnabled
            SequentialAnimation {
                PauseAnimation { duration: print_.front ? 0 : FamilyStyle.moveDuration }
                NumberAnimation { duration: print_.front ? FamilyStyle.moveDuration : 0; easing.type: Easing.InOutSine }
            }
        }
        onReadyChanged: if (print_.ready && !print_.front) root.land()
        onOpacityChanged: if (print_.opacity === 0 && !print_.front && print_.entry !== root.entry) print_.entry = null

        Layer { id: small; remote: String(print_.entry?.thumb_url || print_.entry?.preview_url || print_.entry?.sample_url || "") }
        Layer { id: sample; remote: print_.entry?.thumb_url ? "" : root.rested || print_.entry?.sample_url !== print_.entry?.file_url ? String(print_.entry?.sample_url ?? "") : ""; sourceSize.width: 1600 }
        Layer {
            remote: print_.entry && (root.full || print_.entry.thumb_url) && print_.front && root.rested && !print_.entry.is_video
                && Number(print_.entry.file_size || 0) <= 20000000 ? String(print_.entry.file_url ?? "") : ""
            sourceSize.width: Math.min(2560, Math.round(root.width * 1.5))
        }
        Loader {
            id: film
            anchors.fill: parent
            active: print_.front && root.playing && root.rested && print_.movie.length > 0 && FamilyStyle.motionEnabled
            sourceComponent: Video {
                id: motion
                property bool shown: false
                source: print_.movie
                visible: motion.shown
                muted: true
                loops: MediaPlayer.Infinite
                fillMode: root.fillMode === Image.PreserveAspectFit ? VideoOutput.PreserveAspectFit : VideoOutput.PreserveAspectCrop
                autoPlay: true
                onPositionChanged: if (motion.position > 0) motion.shown = true
            }
        }
    }
    Print { id: one }
    Print { id: two }
}
