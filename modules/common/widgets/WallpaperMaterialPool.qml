pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell

// Requests are registered outside binding evaluation. The registry owns no GPU objects:
// providers remain in their original window and release their loaders on loss of leadership.
Singleton {
    id: root
    property var requests: []

    function register(request: Item): void {
        const host = request.host
        const key = request.recipeKey
        const old = root.requests.find(entry => entry.request === request)
        if (old?.host === host && old?.key === key) return
        const entry = { request: request, host: host, key: key }
        // Preserve order when a recipe changes, so a follower never evicts an unchanged provider.
        root.requests = old ? root.requests.map(item => item.request === request ? entry : item)
            : root.requests.concat([entry])
    }

    function unregister(request: Item): void {
        if (!root.requests.some(entry => entry.request === request)) return
        root.requests = root.requests.filter(entry => entry.request && entry.request !== request)
    }

    function leader(request: Item): Item {
        const host = request.host
        const key = request.recipeKey
        if (!host) return null
        // Read the registered snapshot, not other items' live active/recipe bindings.
        // A frost provider may itself activate a clear provider; reading that binding here forms a cycle.
        const find = wanted => root.requests.find(entry => entry.request && entry.host === host && entry.key === wanted)?.request ?? null
        // A changed recipe registers a turn later: until then its old provider stays, or the picture is torn down.
        return find(key) ?? find(root.requests.find(entry => entry.request === request)?.key)
    }
}
