import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtQuick.Window
import Qt5Compat.GraphicalEffects as GE

// The online side of the grid picker (Material and Waffle): one source's results in the picker's own grid.
// Pictures and loops download into the booru folder, then apply like a file from a folder.
Item {
    id: root

    required property string provider
    property string query: ""
    property int columns: 4
    property real cellAspectRatio: 4 / 3
    property real bottomInset: 0
    property bool shown: true
    readonly property bool editorial: Appearance.editorialEverywhere

    signal landed(string path)
    signal cleared()    // a subject was picked: the words typed go

    // Subjects to look at with nothing typed; the first is what the catalog has on top.
    readonly property var subjects: root.provider === "desktophut" ? Wallhaven.subjects(root.provider)
        : [{ label: Translation.tr("Top"), tags: [] }].concat(Wallhaven.subjects(root.provider))
    property int subject: 0
    function look(at: int): void {
        root.subject = at
        if (root.query.length > 0) root.cleared()
        searchDelay.stop()
        root.search(1, true)
    }

    readonly property bool live: Wallhaven.isLive(root.provider)
    readonly property var responses: (Wallhaven.responses ?? []).filter(response => response && response.provider === root.provider)
    readonly property var images: Wallhaven.safeImages(root.provider, false)
    onImagesChanged: root._syncImageModel()
    ListModel { id: imageModel }
    function _syncImageModel(): void {
        const list = root.images ?? []
        const cur = imageModel.count
        let prefixMatches = list.length >= cur
        for (let i = 0; prefixMatches && i < cur; ++i) {
            if (String(list[i]?.id ?? "") !== imageModel.get(i).itemId)
                prefixMatches = false
        }
        if (!prefixMatches)
            imageModel.clear()
        for (let i = imageModel.count; i < list.length; ++i)
            imageModel.append({ itemId: String(list[i]?.id ?? "") })
    }
    readonly property int page: root.responses.reduce((top, response) => Math.max(top, Number(response.page) || 1), 0)
    readonly property int lastPage: root.responses.reduce((top, response) => Math.max(top, Number(response.lastPage) || 0), 0)
    readonly property bool exhausted: (root.lastPage > 0 && root.page >= root.lastPage)
        || root.responses.some(response => Number(response.page) > 1 && (response.images ?? []).length === 0)
    readonly property bool searching: Wallhaven.runningRequests > 0
    readonly property var said: {
        const told = root.responses.filter(response => response.message)
        return told.length > 0 ? told[told.length - 1] : null
    }
    readonly property string busyKey: Wallhaven.fetchingKey
    property var waiting: null

    function keyOf(image: var): string { return root.provider + ":" + String(image?.id ?? "") }

    function search(page: int, replace: bool): void {
        if (!root.shown || !Network.online)
            return
        const words = root.query.trim()
        const tags = words.length === 0 ? (root.subjects[root.subject]?.tags ?? []) : root.live ? [words] : words.split(/\s+/)
        const asked = root.provider === "wallhaven" ? tags.concat(Wallhaven.wallhavenExclusions) : tags
        if (replace) {
            Wallhaven.beginSearch()
            grid.currentIndex = 0
            grid.positionViewAtBeginning()
        }
        const width = Screen.width > 0 ? Screen.width : 1920
        const height = Screen.height > 0 ? Screen.height : 1080
        const fit = root.live ? { mode: "any" } : { mode: "auto", width: width, height: height, ratioCode: "", aspect: width / height }
        Wallhaven.makeRequest(asked, false, root.live ? 36 : (Config.options?.wallhaven?.limit ?? 24), page, "111", undefined,
            root.provider, fit, root.live ? undefined : "toplist:1M")
    }
    function more(): void {
        if (!root.searching && root.page > 0 && !root.exhausted)
            root.search(root.page + 1, false)
    }
    function take(index: int): void {
        const image = root.images[index]
        if (!image || root.busyKey.length > 0)
            return
        grid.currentIndex = index
        root.waiting = {
            key: root.keyOf(image), provider: root.provider, id: String(image.id ?? ""), video: image.is_video === true,
            ext: String(image.file_ext ?? image.file_type ?? "").replace(/^image\//, ""), slug: String(image.slug ?? ""),
            file: String(image.file_url ?? ""), file4k: String(image.file_url_4k ?? "")
        }
        Wallhaven.fetch(root.waiting, true)
    }
    function moveSelection(delta: int): void {
        if (root.images.length === 0)
            return
        grid.currentIndex = Math.max(0, Math.min(root.images.length - 1, grid.currentIndex + delta))
        grid.positionViewAtIndex(grid.currentIndex, GridView.Contain)
        if (grid.currentIndex >= root.images.length - root.columns * 2)
            root.more()
    }
    function activateCurrent(): void { root.take(grid.currentIndex) }

    onProviderChanged: { root.subject = 0; root.search(1, true) }
    onQueryChanged: searchDelay.restart()
    onShownChanged: if (root.shown) root.search(1, true)
    Component.onCompleted: {
        root._syncImageModel()
        if (root.shown) root.search(1, true)
    }
    Timer { id: searchDelay; interval: 450; onTriggered: root.search(1, true) }

    Connections {
        target: Wallhaven
        // A short page, or one the filter thinned, leaves nothing to scroll: the next one comes by itself.
        function onResponseFinished(): void {
            if (root.shown && root.images.length < 60 && root.page < 6) Qt.callLater(root.more)
        }
        function onFetched(key: string, path: string): void {
            if (root.waiting && key === root.waiting.key) {
                root.waiting = null
                root.landed(path)
            }
        }
        function onFetchFailed(key: string): void {
            if (root.waiting && key === root.waiting.key)
                root.waiting = null
        }
    }

    StyledIndeterminateProgressBar {
        visible: root.searching && root.images.length > 0
        anchors { bottom: parent.top; left: parent.left; right: parent.right; leftMargin: 4; rightMargin: 4 }
    }

    ListView {
        id: subjectRow
        anchors { left: parent.left; right: parent.right; top: parent.top; margins: 8 }
        height: 32
        orientation: ListView.Horizontal
        spacing: 4
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        model: root.subjects
        delegate: RippleButton {
            id: chip
            required property var modelData
            required property int index
            toggled: root.query.trim().length === 0 && root.subject === chip.index
            implicitHeight: 32
            implicitWidth: Math.ceil(chipLabel.implicitWidth) + 24
            buttonRadius: Appearance.zzzEverywhere ? Appearance.zzz.controlRadius : root.editorial ? Appearance.rounding.small : height / 2
            colBackgroundToggled: Appearance.zzzEverywhere ? Appearance.zzz.sticker : root.editorial ? Appearance.editorial.field : Appearance.colors.colSecondaryContainer
            colBackgroundToggledHover: root.editorial ? Appearance.colors.colPrimaryContainerHover : Appearance.colors.colSecondaryContainerHover
            Accessible.name: chip.modelData.label
            onClicked: root.look(chip.index)
            contentItem: StyledText {
                id: chipLabel
                text: chip.modelData.label
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
                font.pixelSize: Appearance.font.pixelSize.small
                color: chip.toggled ? (Appearance.zzzEverywhere ? Appearance.zzz.inkOnSticker : root.editorial ? Appearance.editorial.fieldInk : Appearance.colors.colOnSecondaryContainer)
                    : Appearance.zzzEverywhere ? Appearance.zzz.ink : root.editorial ? Appearance.editorial.ink : Appearance.colors.colOnLayer1
            }
        }
    }

    GridView {
        id: grid
        anchors { fill: parent; topMargin: 44 }
        visible: root.images.length > 0
        model: imageModel
        cellWidth: Math.floor(width / root.columns)
        cellHeight: Math.floor(cellWidth / root.cellAspectRatio)
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        bottomMargin: root.bottomInset
        cacheBuffer: cellHeight * 2
        ScrollBar.vertical: StyledScrollBar {}
        onAtYEndChanged: if (atYEnd) root.more()

        delegate: MouseArea {
            id: tile
            required property int index
            readonly property var modelData: root.images[index] ?? ({})
            readonly property bool marked: index === grid.currentIndex || containsMouse
            readonly property bool busy: root.busyKey === root.keyOf(modelData)
            width: grid.cellWidth
            height: grid.cellHeight
            hoverEnabled: true
            onEntered: grid.currentIndex = tile.index
            onClicked: root.take(tile.index)

            Rectangle {
                id: card
                anchors.fill: parent
                anchors.margins: Appearance.sizes.wallpaperSelectorItemMargins
                radius: Appearance.zzzEverywhere ? Appearance.zzz.controlRadius : Appearance.rounding.normal
                color: root.editorial
                    ? (tile.marked ? Appearance.editorial.field : Appearance.editorial.layer(1))
                    : (tile.marked ? Appearance.colors.colPrimary : ColorUtils.transparentize(Appearance.colors.colPrimaryContainer))
                Behavior on color {
                    enabled: Appearance.colourFades
                    animation: ColorAnimation { duration: Appearance.animation.elementMoveFast.duration; easing.type: Appearance.animation.elementMoveFast.type; easing.bezierCurve: Appearance.animation.elementMoveFast.bezierCurve }
                }

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: Appearance.sizes.wallpaperSelectorItemPadding
                    spacing: 4

                    Item {
                        id: frame
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        layer.enabled: Appearance.effectsEnabled
                        layer.effect: GE.OpacityMask {
                            maskSource: Rectangle {
                                width: frame.width
                                height: frame.height
                                radius: Appearance.zzzEverywhere ? Appearance.zzz.cornerRadius : Appearance.rounding.small
                            }
                        }

                        StyledImage {
                            anchors.fill: parent
                            CatalogImageSource { id: catalogThumb; remote: String(tile.modelData.preview_url ?? "") }
                            source: catalogThumb.resolved
                            fallbacks: [String(tile.modelData.sample_url ?? "")].filter(url => url.length > 0 && !Wallhaven.catalogNeedsAgent(url))
                            fillMode: Image.PreserveAspectCrop
                            sourceSize.width: Math.round(frame.width * Screen.devicePixelRatio)
                            sourceSize.height: Math.round(frame.height * Screen.devicePixelRatio)
                            cache: true
                        }

                        // A download in progress fills the picture from the left.
                        Rectangle {
                            visible: tile.busy
                            anchors { left: parent.left; top: parent.top; bottom: parent.bottom }
                            width: parent.width * Math.max(0.04, Wallhaven.fetchProgress)
                            color: ColorUtils.transparentize(Appearance.colors.colPrimary, 0.55)
                        }
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        Layout.leftMargin: 8
                        Layout.rightMargin: 8
                        spacing: 6
                        StyledText {
                            Layout.fillWidth: true
                            horizontalAlignment: Text.AlignHCenter
                            elide: Text.ElideRight
                            font.pixelSize: Appearance.font.pixelSize.smaller
                            color: root.editorial ? (tile.marked ? Appearance.editorial.fieldInk : Appearance.editorial.ink)
                                : (tile.marked ? Appearance.colors.colOnPrimary : Appearance.colors.colOnLayer0)
                            text: tile.busy
                                ? Translation.tr("Downloading… %1%").arg(Math.round(Wallhaven.fetchProgress * 100))
                                : String(tile.modelData.title ?? "").length > 0
                                    ? String(tile.modelData.title) + (root.live ? " · " + String(tile.modelData.quality ?? "HD") : "")
                                    : "%1 × %2".arg(tile.modelData.width ?? 0).arg(tile.modelData.height ?? 0)
                        }
                    }
                }
            }
        }
    }

    // Every state has words: loading, nothing found, a failure and no connection.
    PagePlaceholder {
        shown: root.images.length === 0
        icon: !Network.online ? "wifi_off"
            : root.searching ? "travel_explore"
            : root.said?.failed === true ? "error"
            : "image_search"
        title: !Network.online ? Translation.tr("You're offline")
            : root.searching ? Translation.tr("Looking on %1…").arg(Wallhaven.providerName(root.provider))
            : root.said?.failed === true ? Translation.tr("%1 didn't work").arg(Wallhaven.providerName(root.provider))
            : Translation.tr("Nothing here yet")
        description: !Network.online ? String(Network.offlineReason ?? "")
            : root.searching ? ""
            : String(root.said?.message ?? Translation.tr("Type to search %1.").arg(Wallhaven.providerName(root.provider)))
    }
}
