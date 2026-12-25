pragma Singleton

import qs.modules.common
import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.services

Singleton {
    id: root

    readonly property bool sortingEnabled: Plugins.flag(Plugins.active, "taskbarSorting")
    property int _identityRulesRevision: 0
    readonly property var apps: _apps
    property var _apps: []

    Connections {
        target: Config.options?.windows
        function onAppIdentityRulesChanged() {
            root._identityRulesRevision++
            root.scheduleAppsRebuild()
        }
    }

    Connections {
        target: Config.options?.apps
        function onPinnedChanged() { root.scheduleAppsRebuild() }
        function onIgnoredRegexesChanged() { root.scheduleAppsRebuild() }
    }

    Connections {
        target: CompositorService
        function onSortedToplevelsChanged() { root.scheduleAppsRebuild() }
        function onIsNiriChanged() { root.scheduleAppsRebuild() }
    }

    Connections {
        target: ToplevelManager.toplevels
        function onValuesChanged() { root.scheduleAppsRebuild() }
    }

    Connections {
        target: DesktopEntries.applications
        function onValuesChanged() { root.scheduleAppsRebuild() }
    }

    Timer {
        id: appsRebuildTimer
        interval: 0
        repeat: false
        onTriggered: root._apps = root._buildApps()
    }

    function scheduleAppsRebuild(): void {
        appsRebuildTimer.restart()
    }

    function syncSortingDemand(): void {
        CompositorService.setSortingConsumer("waffleTaskbar",
            root.sortingEnabled)
    }

    onSortingEnabledChanged: syncSortingDemand()
    Component.onCompleted: {
        syncSortingDemand()
        scheduleAppsRebuild()
    }
    Component.onDestruction:
        CompositorService.setSortingConsumer("waffleTaskbar", false)

    // The dock keys apps by lowercase id while the pinned list keeps the desktop entry's
    // case (org.gnome.Nautilus): an exact match missed it, so Unpin pinned it a second time.
    function togglePin(appId) {
        const id = String(appId ?? "")
        if (id.length === 0)
            return
        const lower = id.toLowerCase()
        const pinned = Config.options?.apps?.pinned ?? []
        const exists = pinned.some(p => String(p).toLowerCase() === lower)
        const next = exists ? pinned.filter(p => String(p).toLowerCase() !== lower)
            : pinned.concat([AppSearch.lookupDesktopEntry(id)?.id || id])
        Config.setNestedValue(["apps", "pinned"], next)
    }

    // Puts a pinned app before another pinned one, or after them all when `beforeId` is empty.
    function movePin(appId: string, beforeId: string): void {
        const pinned = Array.from(Config.options?.apps?.pinned ?? [])
        const find = id => pinned.findIndex(p => String(p).toLowerCase() === id.toLowerCase())
        const from = find(appId)
        if (from < 0) return
        const moved = pinned.splice(from, 1)[0]
        const to = beforeId.length > 0 ? find(beforeId) : -1
        pinned.splice(to < 0 ? pinned.length : to, 0, moved)
        Config.setNestedValue(["apps", "pinned"], pinned)
    }

    function _buildApps(): var {
        const identityRulesRevision = root._identityRulesRevision;
        var map = new Map();

        // Pinned apps
        const pinnedApps = Config.options?.apps?.pinned ?? [];
        for (const appId of pinnedApps) {
            // Skip pinned apps with no desktop entry installed
            if (!AppSearch.lookupDesktopEntry(appId))
                continue;
            if (!map.has(appId.toLowerCase())) map.set(appId.toLowerCase(), ({
                pinned: true,
                toplevels: []
            }));
        }

        // Separator
        if (pinnedApps.length > 0) {
            map.set("SEPARATOR", { pinned: false, toplevels: [] });
        }

        // Ignored apps
        const ignoredRegexStrings = Config.options?.apps?.ignoredRegexes ?? [];
        const systemIgnored = [
            "^$", "^portal$", "^x-run-dialog$", "^kdialog$",
            "^xembedsniproxy$",
            "^org.freedesktop.impl.portal.*"
        ];
        const ignoredRegexes = ignoredRegexStrings.concat(systemIgnored)
            .map(pattern => new RegExp(pattern, "i"));

        // Niri's event stream is authoritative. CompositorService enriches
        // live foreign-toplevel handles with exact Niri ids and drops stale
        // handles instead of letting ghost apps survive in the taskbar.
        const sorted = CompositorService.sortedToplevels ?? [];
        const sourceToplevels = CompositorService.isNiri
            ? sorted
            : (sorted.length > 0
                ? sorted
                : (ToplevelManager.toplevels?.values ?? []));

        // Open windows
        for (const toplevel of sourceToplevels) {
            const appId = AppSearch.resolveWindowIdentity(toplevel);
            if (appId.length === 0 || ignoredRegexes.some(re => re.test(appId)))
                continue;
            const lowerAppId = appId.toLowerCase();
            if (!map.has(lowerAppId)) map.set(lowerAppId, ({
                pinned: false,
                toplevels: []
            }));
            map.get(lowerAppId).toplevels.push(toplevel);
        }

        var values = [];

        for (const [key, value] of map) {
            values.push({
                appId: key,
                toplevels: value.toplevels,
                pinned: value.pinned
            });
        }

        return values;
    }

}
