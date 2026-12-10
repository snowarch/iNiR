pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import qs.modules.common

/**
 * FontSyncService - Synchronizes shell fonts with GTK and KDE applications, and hands the shell's type and shape to
 * iNiR's own apps.
 *
 * When the user changes typography settings in iNiR, this service automatically
 * updates the system font settings for GTK (via gsettings) and KDE (via kwriteconfig6).
 */
Singleton {
    id: root

    function _log(...args): void {
        if (Quickshell.env("QS_DEBUG") === "1") console.log(...args);
    }

    // Track the current font from config
    // The active family's own font when it keeps one (plugin.json setting `font`), Material's typography otherwise.
    readonly property string mainFont: String(Plugins.setting(Plugins.active, "font",
        Config.options?.appearance?.typography?.mainFont ?? "Roboto Flex"))
    readonly property string monoFont: Config.options?.appearance?.typography?.monospaceFont ?? "JetBrainsMono Nerd Font"
    readonly property real sizeScale: Config.options?.appearance?.typography?.sizeScale ?? 1.0

    // What the shell hands its own apps (iNiR Files) in generated/app-look.json, beside app-palette.json: the faces it
    // draws with (the family's own when it keeps one), its size scale and how round its corners are (1 is Material's
    // standard ladder, 0 square). It touches no system setting, so it is written whether syncWithSystem is on or not.
    readonly property string familyFont: String(Plugins.setting(Plugins.active, "font", ""))
    readonly property string appLook: JSON.stringify({
        font: root.familyFont || Appearance.font.family.main,
        title: root.familyFont || Appearance.font.family.title,
        mono: root.monoFont,
        sizeScale: root.sizeScale,
        rounding: Math.round(Math.max(0, Math.min(2, Appearance.rounding.normal / 17)) * 100) / 100
    })
    onAppLookChanged: lookWrite.restart()
    Timer {
        id: lookWrite
        interval: 300
        onTriggered: lookFile.setText(root.appLook + "\n")
    }
    FileView {
        id: lookFile
        path: Directories.generatedAppLookPath
        printErrors: false
    }

    // Calculate font size (base 11pt scaled)
    readonly property int fontSize: Math.round(11 * sizeScale)

    // Full font string for GTK (format: "Font Name Size")
    readonly property string gtkFontString: `${mainFont} ${fontSize}`

    // Enable/disable sync (user preference)
    readonly property bool syncEnabled: Config.options?.appearance?.typography?.syncWithSystem ?? true

    // Debounce timer to avoid rapid updates
    property bool _pendingSync: false
    property bool _rerunAfterExit: false

    Timer {
        id: syncDebounce
        interval: 500
        onTriggered: {
            if (root._pendingSync && root.syncEnabled) {
                root._doSync()
            }
            root._pendingSync = false
        }
    }

    // Watch for font changes
    onMainFontChanged: _queueSync()
    onMonoFontChanged: _queueSync()
    onSizeScaleChanged: _queueSync()
    onSyncEnabledChanged: {
        if (syncEnabled) _queueSync()
    }

    function _queueSync(): void {
        if (!syncEnabled) return
        _pendingSync = true
        syncDebounce.restart()
    }

    function _doSync(): void {
        _log("[FontSyncService] Syncing font:", gtkFontString)
        if (fontSyncProc.running) {
            _rerunAfterExit = true
            return
        }
        fontSyncProc.running = true
    }

    // Manual sync function (can be called from settings UI)
    function syncNow(): void {
        _log("[FontSyncService] Manual sync triggered")
        _doSync()
    }

    Process {
        id: fontSyncProc
        running: false
        command: [
            Directories.accelPath, "sync-system-fonts-native", Directories.colorsPath,
            root.mainFont,
            root.monoFont,
            String(root.fontSize)
        ]
        onExited: (exitCode, exitStatus) => {
            if (exitCode === 0) {
                root._log("[FontSyncService] GTK/KDE fonts updated:", root.gtkFontString)
            } else {
                console.warn("[FontSyncService] System font sync failed, exit code:", exitCode)
            }
            if (root._rerunAfterExit) {
                root._rerunAfterExit = false
                Qt.callLater(() => root._doSync())
            }
        }
    }

    // Bitmap families (X11 misc .pcf, Arabic Newspaper) have no metrics Qt can measure: drawing their name in their
    // own face logs "Failed to compute left/right minimum bearings" per font, and they look broken in a picker anyway
    property var bitmapFamilies: []
    function pickableFamilies(): var {
        const bitmap = root.bitmapFamilies
        const seen = {}
        return Qt.fontFamilies().filter(family => {
            if (family.startsWith(".") || seen[family] || bitmap.includes(family)) return false
            seen[family] = true
            return true
        })
    }

    Process {
        running: true
        command: ["fc-list", ":scalable=false", "family"]
        stdout: StdioCollector {
            onStreamFinished: root.bitmapFamilies = text.split("\n").join(",").split(",").map(f => f.trim()).filter(f => f.length > 0)
        }
    }

    // Initialize on load
    Component.onCompleted: {
        lookWrite.restart()
        if (syncEnabled) {
            // Reconcile persisted desktop settings on every shell start. The old
            // implementation only synced after a value changed, leaving GTK/KDE
            // stale after upgrades, manual edits, or restored configs.
            Qt.callLater(() => {
                _log("[FontSyncService] Initialized, current font:", mainFont, "size:", fontSize)
                root._queueSync()
            })
        }
    }
}
