import QtQuick
import Quickshell
import qs.services

// A window's live picture where the runtime can capture one (qs-rs on niri and Umbriel), laid over the cached still
// its caller keeps underneath: the still shows at once and the stream covers it from its first frame.
// Each live view holds a compositor session, so `active` follows whether the surface is on screen.
// On Rin the compositor draws the window into the shell itself (LiveWindowViewer): no session, no copy, always live.
Item {
    id: root
    property int windowId: -1
    property var jayToplevel: null
    readonly property string jayCaptureId: root.active && CompositorService.jayWindowCapture
        ? CompositorService.jayCaptureId(root.jayToplevel) : ""
    property bool active: true
    property bool live: true
    property int fillMode: Image.PreserveAspectCrop
    // The picture's corner radius. Rin rounds the window itself; a capture is rounded by what the caller wraps it in.
    property real radius: 0
    // The caller cuts the picture with a mask (a slanted slice, rounded bottom corners). Rin clips a window to a
    // rounded rect only, so a masked picture is a capture there too.
    property bool masked: false
    // A stream starts only once the view has wanted it this long: a surface that opens for a moment, or a delegate
    // rebuilt while its list settles, keeps the still instead of opening and closing a compositor session each time.
    property int settleMs: 250
    // A capture reads this instead of `live`: a recording freezes the streams without closing them. A window Rin draws
    // itself costs no copy, so it has nothing to freeze.
    readonly property bool effectiveLive: root.live && !CompositorService.isJay && !RecorderStatus.isRecording
    // Whether a stream is drawing: a caller may stop refreshing its still while it is.
    readonly property bool streaming: capture.item?.streaming ?? false

    // The view sets properties only qs-rs has, so it lives in its own file and is compiled only where they exist.
    readonly property bool viewed: CompositorService.windowViews && !root.masked
    readonly property bool supported: CompositorService.windowCapture || root.viewed || root.jayCaptureId.length > 0
    // A game gets the GPU to itself: the still stays.
    readonly property bool wanted: root.active && !GameMode.active
        && (root.jayCaptureId.length > 0 || (root.supported && NiriService.modelReady && root.windowId >= 0))
    property bool settled: false

    onWantedChanged: {
        root.settled = false
        if (root.wanted) settle.restart()
        else settle.stop()
    }
    Component.onCompleted: if (root.wanted) settle.start()

    Timer {
        id: settle
        interval: root.settleMs
        onTriggered: root.settled = true
    }

    Loader {
        id: capture
        anchors.fill: parent
        // A view opens nothing in the compositor: it needs no settling.
        active: root.wanted && (root.settled || root.viewed)
        source: root.viewed ? "LiveWindowViewer.qml" : "LiveWindowCaptureView.qml"
        onLoaded: item.host = root
    }
}
