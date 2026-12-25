pragma ComponentBehavior: Bound

import QtQuick
import Qt.labs.folderlistmodel
import qs
import qs.services
import qs.modules.common
import qs.modules.shared.background.widgets
import qs.modules.shared.background.widgets.cards

AbstractBackgroundWidget {
    id: root
    configEntryName: "wallCards"
    widgetSurfaceEnabled: root.widgetDesign !== "original"
    visible: opacity > 0
    resizeMinWidth: 150
    resizeMinHeight: 150
    implicitWidth: footprintWidth
    implicitHeight: footprintHeight

    readonly property string show: String(root._readConfigKey("show") ?? "all")
    readonly property string monitor: (Config.options?.background?.multiMonitor?.enable ?? false) ? root.outputName : ""
    property var entries: []
    // The picture on screen leads, and its folder supplies the rest. Read once per folder, so wearing
    // another card does not shuffle the deck under the pointer.
    readonly property string worn: String(Wallpapers.currentWallpaperPathForTarget("main", root.monitor) ?? "").replace(/^file:\/\//, "")
    readonly property string home: worn.slice(0, worn.lastIndexOf("/"))

    function entry(path: string): var {
        const file = path.split("/").pop()
        return { path: path, name: file.replace(/\.[^.]+$/, ""),
            picture: "file://" + path.split("/").map(encodeURIComponent).join("/") }
    }
    // Kept first, then the folder the picker is in. Stills only: a video has no cheap preview here.
    function rebuild(): void {
        const seen = {}
        const found = []
        const add = path => {
            if (!path || seen[path] || !/\.(png|jpe?g|webp|avif|bmp)$/i.test(path)) return
            seen[path] = true
            found.push(root.entry(path))
        }
        add(root.worn)
        for (const saved of Wallpapers.favorites) add(String(saved.path ?? ""))
        if (root.show === "all")
            for (let i = 0; i < folder.count && found.length < 40; ++i) add(String(folder.get(i, "filePath")))
        root.entries = found
    }
    onShowChanged: rebuild()
    Component.onCompleted: rebuild()
    Connections { target: Wallpapers; function onFavoritesChanged(): void { root.rebuild() } }

    FolderListModel {
        id: folder
        folder: root.home.length ? "file://" + root.home.split("/").map(encodeURIComponent).join("/") : Wallpapers.directory
        showDirs: false
        sortField: FolderListModel.Time
        nameFilters: ["*.png", "*.jpg", "*.jpeg", "*.webp", "*.avif", "*.bmp"]
        caseSensitive: false
        onStatusChanged: if (status === FolderListModel.Ready) root.rebuild()
        onCountChanged: root.rebuild()
    }

    DeckFrame {
        id: frame
        widget: root

        Item {
            anchors.centerIn: parent
            anchors.verticalCenterOffset: Math.round(frame.topInset / 2)
            width: fan.implicitWidth
            height: fan.implicitHeight
            Loader {
                anchors.horizontalCenter: parent.horizontalCenter
                active: root.entries.length === 0
                sourceComponent: EmptyCard {
                    surface: frame
                    rounding: fan.rounding
                    music: false
                    size: fan.size
                    unit: fan.unit
                }
            }
            FanDeck {
                id: fan
                anchors.fill: parent
                surface: frame
                entries: root.entries
                glyph: "wallpaper"
                size: root.sizeClass || "large"
                unit: frame.unit
                animate: root.animationsActive
                sideCards: root._readConfigKey("sideCards") ?? true
                rounding: Number(root._readConfigKey("rounding") ?? 26)
                card: Component {
                    WallCard {
                        monitor: root.monitor
                        onShuffle: fan.go(fan.current + 1 + Math.floor(Math.random() * Math.max(1, fan.entries.length - 1)))
                    }
                }
            }
        }
    }
}
