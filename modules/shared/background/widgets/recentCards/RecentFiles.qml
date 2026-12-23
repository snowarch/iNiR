import QtCore
import QtQuick
import Qt.labs.folderlistmodel

// The newest files of the screenshots and downloads folders, newest first. The models watch the folders.
Item {
    id: root
    property string show: "all"
    property string shotsFolder: ""
    property string downloadsFolder: ""
    property var files: []
    readonly property var imageTypes: ["png", "jpg", "jpeg", "webp", "gif", "bmp", "svg", "avif"]

    function url(path: string, fallback: string): string {
        return path.length ? "file://" + path.split("/").map(encodeURIComponent).join("/") : fallback
    }
    function rebuild(): void {
        const found = []
        for (const model of [shots, downloads]) {
            let taken = 0
            for (let i = 0; i < model.count && taken < 12; i++) {
                const path = String(model.get(i, "filePath"))
                const suffix = String(model.get(i, "fileSuffix")).toLowerCase()
                const image = imageTypes.includes(suffix)
                if (["part", "crdownload", "tmp"].includes(suffix) || (show === "images" && !image) || (show === "files" && image)) continue
                if (found.some(f => f.path === path)) continue
                found.push({ path: path, name: String(model.get(i, "fileName")), suffix: suffix, image: image,
                    time: model.get(i, "fileModified").getTime(), size: Number(model.get(i, "fileSize")) })
                taken++
            }
        }
        files = found.sort((a, b) => b.time - a.time).slice(0, 12)
    }
    onShowChanged: Qt.callLater(rebuild)

    component Folder: FolderListModel {
        showDirs: false
        sortField: FolderListModel.Time
        onCountChanged: Qt.callLater(root.rebuild)
        onStatusChanged: Qt.callLater(root.rebuild)
        onFolderChanged: Qt.callLater(root.rebuild)
    }
    Folder { id: shots; folder: root.url(root.shotsFolder, String(StandardPaths.writableLocation(StandardPaths.PicturesLocation)) + "/Screenshots") }
    Folder { id: downloads; folder: root.url(root.downloadsFolder, String(StandardPaths.writableLocation(StandardPaths.DownloadLocation))) }
}
