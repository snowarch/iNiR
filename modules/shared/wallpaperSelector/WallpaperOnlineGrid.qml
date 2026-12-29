import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import QtQuick
import QtQuick.Window

// The online side of the grid picker (Material and Waffle): one source's results in the picker's own grid.
// Pictures and loops download into the booru folder, then apply like a file from a folder.
Item {
    id: root

    required property string provider
    property string query: ""
    property int columns: 4
    property real bottomInset: 0
    property bool shown: true
    readonly property bool editorial: Appearance.editorialEverywhere

    signal landed(string path)
    signal cleared()    // a subject was picked: the words typed go

    // Subjects to look at with nothing typed; the first is what the catalog has on top.
    readonly property var subjects: root.provider === "desktophut" ? Wallhaven.subjects(root.provider)
        : [{ label: Translation.tr("Top"), tags: [] }].concat(Wallhaven.subjects(root.provider))
    property int subject: 0
    property int marked: 0
    function look(at: int): void {
        root.subject = at
        if (root.query.length > 0) root.cleared()
        searchDelay.stop()
        root.search(1, true)
    }

    readonly property bool live: Wallhaven.isLive(root.provider)
    readonly property var responses: (Wallhaven.responses ?? []).filter(response => response && response.provider === root.provider)
    readonly property var images: Wallhaven.safeImages(root.provider, false)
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
            root.marked = 0
            grid.toStart()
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
        root.marked = index
        root.waiting = {
            key: root.keyOf(image), provider: root.provider, id: String(image.id ?? ""), video: image.is_video === true,
            ext: String(image.file_ext ?? image.file_type ?? "").replace(/^image\//, ""), slug: String(image.slug ?? ""),
            file: String(image.file_url ?? ""), file4k: String(image.file_url_4k ?? "")
        }
        Wallhaven.fetch(root.waiting, true)
    }
    // One step along the row, or a row's worth of them to the picture above or below.
    function moveSelection(delta: int): void { grid.go(Math.abs(delta) > 1 ? grid.beside(Math.sign(delta)) : root.marked + delta) }
    function activateCurrent(): void { root.take(root.marked) }

    onProviderChanged: { root.subject = 0; root.search(1, true) }
    onQueryChanged: searchDelay.restart()
    onShownChanged: if (root.shown) root.search(1, true)
    Component.onCompleted: if (root.shown) root.search(1, true)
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

    CatalogMosaic {
        id: grid
        anchors { fill: parent; topMargin: 48; leftMargin: 8; rightMargin: 8 }
        quick: true
        images: root.images
        current: root.marked
        loading: root.searching && Network.online
        rowHeight: Math.round(width / Math.max(1, root.columns) * 0.62)
        gap: 6
        tail: root.bottomInset
        radius: Appearance.zzzEverywhere ? Appearance.zzz.cornerRadius : Appearance.rounding.small
        chosenRadius: Appearance.zzzEverywhere ? Appearance.zzz.cornerRadius : Appearance.rounding.normal
        inset: 7
        onPicked: index => root.marked = index
        onOpened: index => root.take(index)
        onEnded: root.more()
        mark: Item {
            id: wear
            readonly property var tile: parent?.tile ?? null
            Rectangle {
                anchors.fill: parent
                radius: Appearance.zzzEverywhere ? Appearance.zzz.controlRadius : Appearance.rounding.normal
                color: "transparent"
                border.width: 3
                border.color: root.editorial ? Appearance.editorial.field : Appearance.colors.colPrimary
                opacity: wear.tile?.drawn ?? 0
            }
            // A download in progress fills the picture from the left and says how far it is.
            Loader {
                anchors { fill: parent; margins: grid.inset }
                active: root.busyKey.length > 0 && root.busyKey === root.keyOf(wear.tile?.entry)
                sourceComponent: Item {
                    clip: true
                    Rectangle {
                        height: parent.height
                        width: parent.width * Math.max(0.04, Wallhaven.fetchProgress)
                        color: ColorUtils.transparentize(Appearance.colors.colPrimary, 0.45)
                    }
                    StyledText {
                        anchors.centerIn: parent
                        text: Math.round(Wallhaven.fetchProgress * 100) + "%"
                        font.pixelSize: Appearance.font.pixelSize.larger
                        color: "white"
                    }
                }
            }
        }
    }

    // Every state has words: loading, nothing found, a failure and no connection.
    PagePlaceholder {
        shown: root.images.length === 0 && !grid.ghostly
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
