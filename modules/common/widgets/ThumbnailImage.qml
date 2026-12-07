import QtQuick
import Quickshell
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import qs.services

/**
 * Thumbnail image backed by the shared, batched Freedesktop cache validator.
 * See Freedesktop's spec: https://specifications.freedesktop.org/thumbnail-spec/thumbnail-spec-latest.html
 */
StyledImage {
    id: root

    property bool generateThumbnail: true
    required property string sourcePath
    property string thumbnailSizeName: Images.thumbnailSizeNameForDimensions(sourceSize.width, sourceSize.height)
    property bool isVideo: Images.isValidVideoByName(sourcePath)
    // Videos use iNiR's own still (Wallpapers.videoFramePath): the shared freedesktop cache may hold a film-strip frame.
    property bool cleanVideoStill: false
    readonly property bool _ownsStill: root.cleanVideoStill && root.isVideo
    property bool thumbnailAvailable: false
    property string resolvedThumbnailSource: ""
    // The thumbnail path this tile asked Wallpapers about and is waiting to hear back on.
    property string _pendingCheck: ""
    // A thumbnail that exists but will not decode is made again once, then left alone.
    property bool _repairTried: false
    property string thumbnailPath: {
        if (sourcePath.length === 0) return ""
        if (root._ownsStill) return Wallpapers.videoFramePath(sourcePath)

        return FileUtils.fileUrl(Wallpapers.getExpectedThumbnailPath(sourcePath, thumbnailSizeName))
    }
    property string _cacheRevision: ""
    readonly property int sourceRevision: Wallpapers.fileRevisions[FileUtils.trimFileProtocol(root.sourcePath)] ?? 0
    onSourceRevisionChanged: reloadDelay.restart()
    Timer { id: reloadDelay; interval: 0; onTriggered: root.reloadThumbnail() }
    source: resolvedThumbnailSource.length && _cacheRevision.length
        ? FileUtils.fileUrl(FileUtils.trimFileProtocol(resolvedThumbnailSource)) + "#inir-" + _cacheRevision
        : resolvedThumbnailSource

    asynchronous: true
    smooth: true
    mipmap: false

    // Gated on Ready, not on painted: a reused tile must not show the picture it held before while the new one decodes.
    opacity: status === Image.Ready ? 1 : 0
    Behavior on opacity {
        enabled: Appearance.animationsEnabled
        animation: NumberAnimation {
            duration: Appearance.calcEffectiveDuration(Appearance.animation.elementMoveFast.duration)
            easing.type: Appearance.animation.elementMoveFast.type
            easing.bezierCurve: Appearance.animation.elementMoveFast.bezierCurve
        }
    }

    // Queue thumbnail generation through Wallpapers' serial queue instead of
    // spawning a per-item magick/ffmpeg process.  This avoids a thundering herd
    // when opening a directory with many uncached thumbnails.
    function _ensureThumbnail() {
        if (!root.generateThumbnail) return
        if (!root.sourcePath || root.sourcePath.length === 0) return
        if (root._ownsStill) { Wallpapers.ensureVideoThumbnail(FileUtils.trimFileProtocol(root.sourcePath)); return }
        if (Wallpapers.thumbnailBatchCovers(root.sourcePath, root.thumbnailSizeName)) return
        Wallpapers.ensureThumbnailForPath(root.sourcePath, root.thumbnailSizeName)
    }

    function _repairThumbnail() {
        root._repairTried = true
        Wallpapers.forgetThumbnail(root.thumbnailPath)
        root._clearResolvedThumbnail()
        if (!root.generateThumbnail) return
        if (root._ownsStill) Wallpapers.ensureVideoFirstFrame(FileUtils.trimFileProtocol(root.sourcePath), true)
        else Wallpapers.ensureThumbnailForPath(root.sourcePath, root.thumbnailSizeName, true)
    }

    function _clearResolvedThumbnail() {
        root.thumbnailAvailable = false
        root.resolvedThumbnailSource = ""
        root._cacheRevision = ""
    }

    function reloadThumbnail() {
        if (!root.sourcePath || root.sourcePath.length === 0 || !root.thumbnailPath || root.thumbnailPath.length === 0) {
            root._pendingCheck = ""
            root._clearResolvedThumbnail()
            return
        }

        const normalizedThumbnailPath = FileUtils.trimFileProtocol(root.thumbnailPath)
        if (FileUtils.trimFileProtocol(root.resolvedThumbnailSource) !== normalizedThumbnailPath)
            root._clearResolvedThumbnail()
        root._pendingCheck = normalizedThumbnailPath
        Wallpapers.requestThumbnailCheck(normalizedThumbnailPath, FileUtils.trimFileProtocol(root.sourcePath))
    }

    onStatusChanged: {
        if (status === Image.Ready) {
            Wallpapers.rememberThumbnail(root.resolvedThumbnailSource)
        } else if (status === Image.Error && root.resolvedThumbnailSource.length > 0) {
            if (root._repairTried) {
                Wallpapers.forgetThumbnail(root.thumbnailPath)
                root._clearResolvedThumbnail()
            } else {
                root._repairThumbnail()
            }
        }
    }

    onSourcePathChanged: root._repairTried = false

    // Resolved off thumbnailPath itself: a handler on sourcePath runs before that binding follows, and a reused tile
    // showed the thumbnail of the picture it held before.
    onThumbnailPathChanged: root.reloadThumbnail()

    onSourceSizeChanged: {
        if (root.status === Image.Ready) return
        root.reloadThumbnail()
    }

    Connections {
        target: Wallpapers
        function onThumbnailGenerated(directory) {
            if (!root.sourcePath || root.sourcePath.length === 0) return
            if (FileUtils.parentDirectory(root.sourcePath) !== directory) return
            root.reloadThumbnail()
        }
        function onThumbnailGeneratedFile(filePath) {
            if (!root.sourcePath || root.sourcePath.length === 0) return
            if (Qt.resolvedUrl(root.sourcePath) !== Qt.resolvedUrl(filePath)) return
            root.reloadThumbnail()
        }
        function onThumbnailRefreshRequested(): void {
            if (root.visible && root.sourcePath.length > 0 && root._pendingCheck.length === 0
                && (!root._ownsStill || Wallpapers._thumbnailMediaCacheSupported))
                root.reloadThumbnail()
        }
        function onThumbnailsChecked(found) {
            const checked = root._pendingCheck
            if (checked.length === 0 || found[checked] === undefined) return
            root._pendingCheck = ""
            if (checked !== FileUtils.trimFileProtocol(root.thumbnailPath)) {
                root.reloadThumbnail()
                return
            }
            if (found[checked]) {
                // With an older accelerator the JPEG existence result does
                // not prove source identity; let the shared still helper check it.
                if (root._ownsStill && !Wallpapers._thumbnailMediaCacheSupported
                    && !Wallpapers.getVideoFirstFramePath(FileUtils.trimFileProtocol(root.sourcePath))) {
                    root._ensureThumbnail()
                    return
                }
                root.thumbnailAvailable = true
                root._cacheRevision = typeof found[checked] === "string" ? found[checked]
                    : "legacy-" + (root._ownsStill ? Wallpapers.stillRevision(root.sourcePath) : root.sourceRevision)
                root.resolvedThumbnailSource = root.thumbnailPath
            } else {
                root._clearResolvedThumbnail()
                root._ensureThumbnail()
            }
        }
    }
}
