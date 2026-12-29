pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell

// Requests are registered outside binding evaluation. The registry owns no GPU objects:
// providers remain in their original window and release their loaders on loss of leadership.
Singleton {
    id: root
    readonly property var requests: new Set()

    function sync(request: Item): void {
        if (request.active && request.host) {
            root.requests.add(request)
            Qt.callLater(root.distribute)
        } else {
            root.unregister(request)
            request.provider = null
        }
    }

    function unregister(request: Item): void {
        if (root.requests.delete(request)) Qt.callLater(root.distribute)
    }

    // Index once per turn, in registration order. Changing a recipe keeps its
    // place. Publishing a frost provider can activate its clear source, so
    // finish the snapshot before writing back and handle new requests next turn.
    function distribute(): void {
        const windows = new Map()
        const providers = new Map()
        for (const request of root.requests) {
            const host = request.host
            if (!host) continue
            if (!windows.has(host)) windows.set(host, new Map())
            const recipes = windows.get(host)
            const key = request.recipeKey
            if (!recipes.has(key)) recipes.set(key, request)
            providers.set(request, recipes.get(key))
        }
        for (const [request, provider] of providers) {
            if (root.requests.has(request) && request.provider !== provider)
                request.provider = provider
        }
    }
}
