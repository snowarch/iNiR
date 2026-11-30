pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import qs.services

// What every option is before anyone touches it: the value a fresh install gets (defaults/config.json), else the one
// its schema declares (ConfigOptions, or the plugin's own part). A settings row asks whether it left it, and goes back.
Singleton {
    id: root

    // Values asked for, by path. What they were read from (file, schemas) is large and goes back once the asking stops.
    // Filled in place: a row's binding asks here, and must not depend on the reading its own question starts.
    readonly property var _held: ({ known: {}, file: null, schemas: {} })

    // undefined: the option has no factory value (a Hub widget's own, a path no schema declares)
    function value(path: string): var {
        const known = root._held.known
        if (!(path in known)) {
            const keys = path.split(".")
            let found = root._walk(root._fresh(), keys)
            if (found === undefined) found = root._declared(keys)
            known[path] = found
            letGo.restart()
        }
        return known[path]
    }

    function current(path: string): var {
        return Config.getNestedValue(path, undefined)
    }

    function modified(paths: var): bool {
        for (const path of paths) {
            const now = root.current(path), factory = root.value(path)
            if (now !== undefined && factory !== undefined && !root.same(now, factory)) return true
        }
        return false
    }

    function restore(paths: var): void {
        const updates = {}
        for (const path of paths)
            if (root.modified([path])) updates[path] = root.value(path)
        if (Object.keys(updates).length > 0) Config.setNestedValues(updates)
    }

    // What a list option holds of some items (one panel, one widget of a sidebar), as a setting: the rest of the list
    // stays as it is. `factory` when the list is not the one a fresh install gets.
    function member(path: string, items: var, factory: var): var {
        const held = Array.from(factory ?? root.value(path) ?? [])
        const strays = () => {
            const now = Array.from(root.current(path) ?? held)
            return items.filter(item => held.includes(item) !== now.includes(item))
        }
        return { modified: strays().length > 0, restore: () => {
            const out = strays()
            Config.setNestedValue(path, Array.from(root.current(path) ?? held).filter(item => !out.includes(item))
                .concat(out.filter(item => held.includes(item))))
        } }
    }

    // A value kept elsewhere (a compositor option, a widget's own), as a setting. Without a factory value it has no way back.
    function kept(now: var, factory: var, put: var): var {
        return { modified: now !== undefined && factory !== undefined && !root.same(now, factory), restore: () => put(factory) }
    }

    // The same value, whatever holds it: a schema's list or object against a plain one. An object is the same when it
    // holds everything the factory one does.
    function same(now: var, factory: var): bool {
        if (now === factory) return true
        if (typeof factory === "number") return typeof now === "number" && Math.abs(now - factory) < 1e-6
        if (factory === null || typeof factory !== "object" || now === null || typeof now !== "object") return false
        if (Array.isArray(factory)) {
            if (typeof now.length !== "number" || now.length !== factory.length) return false
            return factory.every((item, index) => root.same(now[index], item))
        }
        return Object.keys(factory).every(key => root.same(now[key], factory[key]))
    }

    function _walk(from: var, keys: var): var {
        let at = from
        for (const key of keys) {
            if (at === undefined || at === null || typeof at !== "object") return undefined
            at = at[key]
        }
        return at === null ? undefined : at
    }

    function _fresh(): var {
        if (root._held.file === null) {
            freshConfig.reload()
            try { root._held.file = JSON.parse(freshConfig.text() || "{}") }
            catch (e) { console.warn("[ConfigFactory] defaults/config.json unreadable:", e.message); root._held.file = {} }
        }
        return root._held.file
    }

    // A schema nobody loaded a file into holds what it declares.
    function _declared(keys: var): var {
        const owner = Object.keys(Plugins.manifests).find(id => Plugins.manifests[id].configKey === keys[0]) ?? ""
        const schemas = root._held.schemas
        if (!(owner in schemas)) {
            const component = Qt.createComponent(owner.length > 0 ? Plugins.part(owner, "config") : Qt.resolvedUrl("ConfigOptions.qml"),
                Component.PreferSynchronous)
            schemas[owner] = component.status === Component.Ready ? component.createObject(root) : null
        }
        const found = root._walk(schemas[owner], owner.length > 0 ? keys.slice(1) : keys)
        return found === undefined || Config._isQtObject(found) ? undefined : Config._plain(found)
    }

    Timer {
        id: letGo
        interval: 5000
        onTriggered: {
            for (const owner of Object.keys(root._held.schemas)) root._held.schemas[owner]?.destroy()
            root._held.schemas = {}
            root._held.file = null
        }
    }

    FileView {
        id: freshConfig
        path: Quickshell.shellPath("defaults/config.json")
        preload: false
        blockAllReads: true
    }
}
