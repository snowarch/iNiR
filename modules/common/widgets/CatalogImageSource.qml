pragma ComponentBehavior: Bound
import QtQuick
import qs.services

// Resolve only the catalog media that needs a request identity. Other images
// retain their usual direct Qt loader and its existing caching behavior.
QtObject {
    id: root
    property string remote: ""
    property string resolved: ""
    // The status of the picture that shows it. A server may close a shared connection under a request (HTTP/2 GOAWAY)
    // and that picture would stay empty for good: it is asked for once more.
    property int status: Image.Null
    property bool asked: false
    onStatusChanged: if (root.status === Image.Error && !root.asked && root.resolved.startsWith("http")) {
        root.asked = true
        Qt.callLater(root.again)
    }
    function again(): void {
        root.resolved = ""
        root.refresh()
    }
    function refresh(): void {
        const url = root.remote
        root.resolved = Wallhaven.catalogNeedsAgent(url) ? Wallhaven.catalogCachedImage(url) : url
        if (url && !root.resolved) Wallhaven.requestCatalogImage(url)
    }
    onRemoteChanged: {
        root.asked = false
        refresh()
    }
    Component.onCompleted: refresh()
    property Connections result: Connections {
        target: Wallhaven
        function onCatalogImageFinished(remote, local): void {
            if (remote === root.remote) root.resolved = local
        }
    }
}
