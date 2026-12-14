pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.UPower
import qs.modules.common
import qs.services

Singleton {
    id: root

    property bool _initialized: false
    readonly property bool _native: SystemInfo.runtimeHas(["power-profile-state"])
    property bool _legacyAvailable: false
    // Native availability means the daemon's actual initial profile and
    // capabilities have arrived, not merely that a bus name is registered.
    property bool available: root._native ? PowerProfiles.available : root._legacyAvailable
    onAvailableChanged: {
        if (root._native && !available) root._initialized = false
        if (available && Config.ready) Qt.callLater(() => root._applyPreferredProfile())
    }

    Process {
        running: !root._native
        command: ["sh", "-c", "command -v gdbus >/dev/null || exit 0; for m in ListNames ListActivatableNames; do gdbus call --system --dest org.freedesktop.DBus --object-path /org/freedesktop/DBus --method org.freedesktop.DBus.$m; done | grep -q \"'org.freedesktop.UPower.PowerProfiles'\""]
        onExited: code => root._legacyAvailable = code === 0
    }

    function _profileToString(profile): string {
        switch (profile) {
            case PowerProfile.PowerSaver: return "power-saver"
            case PowerProfile.Balanced: return "balanced"
            case PowerProfile.Performance: return "performance"
        }
        return ""
    }

    function _stringToProfile(value: string): int {
        switch (String(value ?? "").trim()) {
            case "power-saver": return PowerProfile.PowerSaver
            case "balanced": return PowerProfile.Balanced
            case "performance": return PowerProfile.Performance
        }
        return -1
    }

    function _applyPreferredProfile(): void {
        if (!Config.ready || !root.available || root._initialized)
            return

        root._initialized = true
        // On battery the saver owns the profile; the remembered one comes back when it is plugged in.
        if (PowerSaver.active) return

        const restore = Config.options?.powerProfiles?.restoreOnStart ?? true
        const preferred = Config.options?.powerProfiles?.preferredProfile ?? ""

        if (!restore)
            return

        const desired = root._stringToProfile(preferred)
        if (desired < 0)
            return

        if (!PowerProfiles.hasPerformanceProfile && desired === PowerProfile.Performance)
            return

        if (PowerProfiles.profile !== desired) {
            PowerProfiles.profile = desired
        }
    }

    Connections {
        target: Config
        function onReadyChanged() {
            if (Config.ready) {
                Qt.callLater(() => root._applyPreferredProfile())
            }
        }
    }

    // Covers the path where Config was ALREADY ready before this singleton was
    // instantiated (hot-reload, or deferred loading after Config.ready fired) —
    // onReadyChanged never re-arms in that case. _applyPreferredProfile is
    // idempotent via _initialized, so running both is safe.
    Component.onCompleted: {
        if (Config.ready) {
            Qt.callLater(() => root._applyPreferredProfile())
        }
    }

    Connections {
        target: root.available ? PowerProfiles : null
        ignoreUnknownSignals: true
        function onProfileChanged() {
            if (!root._native) root._remember(PowerProfiles.profile)
        }
        function onConfirmedProfileChanged() {
            if (root._native) root._remember(PowerProfiles.confirmedProfile)
        }
    }
    function _remember(profile: int): void {
        if (!root.available || !root._initialized || !Config.ready || PowerSaver.active) return
        const s = root._profileToString(profile)
        if (s.length > 0 && Config.options?.powerProfiles?.preferredProfile !== s)
            Config.setNestedValue("powerProfiles.preferredProfile", s)
    }
}
