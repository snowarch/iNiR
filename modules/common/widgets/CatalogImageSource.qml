pragma ComponentBehavior: Bound
import QtQuick
import qs.services

// Resolve only the catalog media that needs a request identity. Other images
// retain their usual direct Qt loader and its existing caching behavior.
QtObject {
    id: root
    property string remote: ""
    property string resolved: ""
    function refresh(): void {
        const url = root.remote
        root.resolved = Wallhaven.catalogNeedsAgent(url) ? Wallhaven.catalogCachedImage(url) : url
        if (url && !root.resolved) Wallhaven.requestCatalogImage(url)
    }
    onRemoteChanged: refresh()
    Component.onCompleted: refresh()
    property Connections result: Connections {
        target: Wallhaven
        function onCatalogImageFinished(remote, local): void {
            if (remote === root.remote) root.resolved = local
        }
    }
}
