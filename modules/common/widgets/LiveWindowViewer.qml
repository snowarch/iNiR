import QtQuick
import Quickshell.Wayland
import qs.services

// Loaded by LiveWindowCapture only where Rin draws windows into the shell itself (CompositorService.windowViews):
// `WindowView` exists only in qs-rs. Nothing is copied and nothing waits for a frame: the window shows, live, from the
// first commit, beneath the shell's own pixels, so what the caller draws over the picture stays over it.
WindowView {
    id: view
    property Item host: null
    readonly property bool streaming: view.showing
    readonly property int windowId: view.host?.windowId ?? -1

    toplevelId: String(NiriService.umbrielWindowKey(view.windowId) ?? "")
    fillMode: view.host?.fillMode ?? Image.PreserveAspectCrop
    radius: view.host?.radius ?? 0
    sourceSize: {
        const size = NiriService.windows.find(w => w.id === view.windowId)?.layout?.window_size ?? [0, 0]
        return Qt.size(size[0], size[1])
    }
}
