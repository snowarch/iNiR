pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Wayland
import qs
import qs.modules.common.widgets
import qs.services
import qs.modules.common

// The wider gallery behind every family's picker: all online sources, a mosaic, and the chosen wallpaper large, down to
// how it would look on this screen. This holds what it does; the family draws it (its part `onlineWallpapers`, an item
// with a `host`, focusField() and focusPictures()), Material's face otherwise. The pickers list only the sources chosen
// in Settings; this one lists them all. Same request queue, safety rules and atomic download as the pickers (Wallhaven).
PanelWindow {
    id: win
    screen: GlobalStates.focusedScreen ?? Quickshell.screens[0]
    anchors { top: true; bottom: true; left: true; right: true }
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "quickshell:wallpaper-gallery"
    WlrLayershell.keyboardFocus: PolkitService.active ? WlrKeyboardFocus.None : WlrKeyboardFocus.Exclusive
    BackgroundEffect.blurRegion: CompositorService.blurRegions && !win.enlarged ? face.item?.blurRegion ?? null : null
    color: "transparent"
    visible: !GlobalStates.screenLocked
    onVisibleChanged: if (GlobalStates.screenLocked) dismiss()
    function dismiss(): void {
        if (Wallhaven.browser !== win) return
        waiting = ""
        Wallhaven.browser = null
        win.destroy()
    }
    readonly property real d: FamilyStyle.density
    property bool enlarged: false
    property bool sharp: true
    property int fit: 0
    readonly property var fits: [Translation.tr("All"), "16∶9", "HD+", "4K"].map((label, at) => ({ value: at, label: label }))
    // A few words people search each catalog for, in its own vocabulary.
    readonly property var shortcuts: ({
        wallhaven: ["landscape", "minimal", "space", "city", "anime"],
        commons: ["aurora", "mountains", "ocean", "forest"],
        konachan: ["scenery", "sky", "night", "sunset"],
        yandere: ["scenery", "sky", "night", "sunset"],
        motionbgs: ["rain", "city", "nature", "anime"],
        moewalls: ["rain", "night", "lofi", "pixel"],
        lw4f: ["ocean", "forest", "space", "rain"],
        danbooru: ["scenery", "landscape", "sky"],
        safebooru: ["scenery", "landscape", "sky"],
        desktophut: ["nature", "city", "rain", "forest"],
        sakuga: ["background_animation", "effects", "scenery"],
        commonsvideo: ["aurora", "ocean", "forest"]
    })[provider] ?? []
    readonly property var words: ({
        landscape: Translation.tr("Landscape"),
        minimal: Translation.tr("Minimal"),
        space: Translation.tr("Outer space"),
        city: Translation.tr("City"),
        anime: Translation.tr("Anime"),
        aurora: Translation.tr("Aurora"),
        mountains: Translation.tr("Mountains"),
        ocean: Translation.tr("Ocean"),
        forest: Translation.tr("Forest"),
        scenery: Translation.tr("Scenery"),
        sky: Translation.tr("Sky"),
        night: Translation.tr("Night"),
        sunset: Translation.tr("Sunset"),
        rain: Translation.tr("Rain"),
        nature: Translation.tr("Nature"),
        lofi: Translation.tr("Lofi"),
        pixel: Translation.tr("Pixel art"),
        effects: Translation.tr("Effects"),
        background_animation: Translation.tr("Animation")
    })
    readonly property var ideas: win.shortcuts.map(word => ({ value: word, label: win.words[word] ?? word }))
    function matches(item: var): bool {
        const w = Number(item.width || 0), h = Number(item.height || 0)
        if (!fit) return true
        if (fit === 1) return w > 0 && h > 0 && Math.abs(w / h - 16 / 9) < 0.04
        return !!item.file_url_4k || (fit === 2 ? w >= 1920 && h >= 1080 : w >= 3840 && h >= 2160)
    }

    readonly property var providers: Wallhaven.wallpaperProviderIds
    readonly property var sources: win.providers.map(id => ({ value: id, label: Wallhaven.providerName(id), live: Wallhaven.isLive(id),
        picked: Wallhaven.pickedProviderIds.includes(id) }))
    property string provider: "wallhaven"
    readonly property bool live: Wallhaven.isLive(win.provider)
    readonly property string sourceName: Wallhaven.providerName(win.provider)
    property string monitorName: ""
    property string target: "main"
    // What stands in the field, and what was last searched.
    property string typed: ""
    property string query: ""
    property string warning: ""
    property string waiting: ""
    property int page: 1
    property int index: 0
    readonly property bool busy: Wallhaven.runningRequests > 0 || !!Wallhaven.pendingSearch
    readonly property var results: Wallhaven.safeImages(provider, false)
    readonly property var images: results.filter(item => matches(item))
    readonly property var replies: Wallhaven.responses.filter(r => r && r.provider === provider)
    readonly property var last: replies[replies.length - 1] ?? null
    readonly property bool failed: win.last?.failed ?? false
    readonly property bool hasMore: !win.failed && (win.last?.images?.length ?? 0) > 0 && (!win.last.lastPage || win.page < win.last.lastPage)
    readonly property string emptyText: win.busy ? Translation.tr("Loading…") : win.last?.message || Translation.tr("No results")
    readonly property string emptyGlyph: win.busy ? "travel_explore" : win.failed ? "cloud_off" : "image_search"

    readonly property var selected: images[win.index] ?? null
    onImagesChanged: if (win.index >= win.images.length) win.index = Math.max(0, win.images.length - 1)
    // Wallhaven names nothing: the tag that says most does, once its page is read.
    readonly property var tags: win.provider === "wallhaven" && win.selected
        ? (Wallhaven.wallpaperDetails[win.selected.id]?.tags ?? []).map(tag => tag.name).filter(name => name.length > 0) : []
    readonly property string title: win.selected?.title || (win.tags[0] ? win.tags[0].charAt(0).toUpperCase() + win.tags[0].slice(1) : "")
        || win.selected?.author || win.sourceName
    readonly property var facts: win.selected ? [
        win.title !== win.sourceName ? win.sourceName : "",
        win.selected.width && !win.selected.file_url_4k ? win.selected.width + " × " + win.selected.height : "",
        win.selected.is_video ? Translation.tr("Live wallpaper") : "",
        Number(win.selected.file_size) > 0 ? (win.selected.file_size / 1e6).toFixed(1) + " MB" : ""
    ].filter(fact => fact.length > 0) : []
    readonly property string pageUrl: [win.selected?.page_url, win.selected?.source].map(url => String(url ?? "")).find(url => /^https:\/\//.test(url)) ?? ""
    readonly property bool canApply: !!win.selected && !Wallhaven.fetchingKey && !win.waiting
    readonly property real progress: win.waiting ? Wallhaven.fetchProgress : 0
    readonly property string applyText: win.waiting ? Math.round(100 * Wallhaven.fetchProgress) + "%" : Translation.tr("Download and apply")
    onSelectedChanged: naming.restart()
    Timer { id: naming; interval: 400; onTriggered: if (win.provider === "wallhaven" && win.selected) Wallhaven.ensureWallpaperTags(String(win.selected.id)) }

    // A page the filter thinned brings the next one by itself.
    Connections {
        target: Wallhaven
        function onResponseFinished(): void {
            Qt.callLater(() => { if (Wallhaven.browser === win && win.results.length > 0 && win.results.length < 24 && win.page < 6) win.more() })
        }
    }
    function openSource(id: string, words: string, output: string, destination: string): void {
        if (waiting) return
        fit = 0
        monitorName = output
        target = destination
        provider = providers.includes(id) ? id : "wallhaven"
        look(words)
        face.item?.focusField()
    }
    function chooseSource(id: string): void {
        if (waiting) return
        provider = id
        fit = 0
        search(1)
    }
    function nextSource(by: int): void { win.chooseSource(win.providers[(win.providers.indexOf(win.provider) + by + win.providers.length) % win.providers.length]) }
    function look(words: string): void {
        if (waiting) return
        win.typed = words
        search(1)
    }
    function setFit(at: int): void {
        if (waiting) return
        win.fit = at
        win.index = 0
        face.item?.toStart()
    }
    function search(number: int): void {
        if (waiting) return
        if (number === 1) {
            enlarged = false
            query = win.typed.trim()
            Wallhaven.beginSearch()
            win.index = 0
            face.item?.toStart()
        }
        warning = ""
        page = number
        const words = query ? (Wallhaven.isLive(provider) ? [query] : query.split(/\s+/)) : []
        const tags = provider === "wallhaven" ? words.concat(Wallhaven.wallhavenExclusions) : words
        Wallhaven.makeRequest(tags, false, 24, page, "111", undefined, provider, { mode: "any" })
    }
    function more(): void { if (!win.busy && win.hasMore) win.search(win.page + 1) }
    function retry(): void { win.search(win.page) }
    function openPage(): void { if (win.pageUrl.length > 0) Qt.openUrlExternally(win.pageUrl) }
    function togglePreview(): void {
        if (!selected) return
        enlarged = !enlarged
        face.item?.focusPictures()
    }
    function download(): void {
        const item = selected
        if (!win.canApply) return
        warning = ""
        waiting = provider + ":" + item.id
        Wallhaven.fetch({ key: waiting, provider: provider, id: item.id, video: item.is_video === true, slug: item.slug,
            file: item.file_url, file4k: item.file_url_4k, ext: item.file_ext }, sharp)
    }
    Connections {
        target: Wallhaven
        function onFetched(key: string, path: string): void {
            if (!win.visible || !win.waiting || key !== win.waiting) return
            win.waiting = ""
            Wallpapers.select(path, Appearance.m3colors.darkmode, win.monitorName, win.target)
            win.dismiss()
        }
        function onFetchFailed(key: string): void {
            if (key !== win.waiting) return
            win.waiting = ""
            win.warning = Translation.tr("Download failed")
        }
    }
    Shortcut { sequence: "Escape"; onActivated: win.enlarged ? win.togglePreview() : win.dismiss() }
    Shortcut { sequence: "Ctrl+F"; onActivated: { win.enlarged = false; face.item?.focusField() } }
    Shortcut { sequence: "Ctrl+Tab"; onActivated: win.nextSource(1) }
    Shortcut { sequence: "Ctrl+Shift+Tab"; onActivated: win.nextSource(-1) }

    // The face belongs to the family that was worn when it opened.
    Connections { target: Plugins; function onActiveChanged(): void { win.dismiss() } }

    property real shown: 0
    Behavior on shown { NumberAnimation { duration: FamilyStyle.emergeDuration; easing.type: Easing.OutCubic } }
    Component.onCompleted: { win.shown = 1; GlobalStates.pickersUp++ }
    Component.onDestruction: GlobalStates.pickersUp--

    Rectangle {
        anchors.fill: parent
        color: FamilyStyle.scrim
        opacity: 0.4 * win.shown
    }
    MouseArea { anchors.fill: parent; onClicked: win.dismiss() }
    Item {
        anchors.centerIn: parent
        // By place and not by transform: the compositor's blur follows the item's own geometry.
        anchors.verticalCenterOffset: Math.round((1 - win.shown) * 24 * win.d)
        width: Math.round(Math.min(win.width - 96, win.width * 0.91, 1480 * win.d))
        height: Math.round(Math.min(win.height - 96, 930 * win.d))
        opacity: win.shown
        // Presses on the sheet are its own.
        MouseArea { anchors.fill: parent }
        Loader {
            id: face
            anchors.fill: parent
            focus: true
            Keys.onPressed: event => {
                if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) win.download()
                else if (event.key === Qt.Key_Space) win.togglePreview()
                else return
                event.accepted = true
            }
            Component.onCompleted: {
                const own = Plugins.part(Plugins.active, "onlineWallpapers")
                setSource(own.length > 0 ? own : Qt.resolvedUrl("OnlineWallpapersContent.qml"), { host: win })
            }
        }
    }

    // As it would stand on this screen, edge to edge. The arrows go on choosing.
    Loader {
        id: whole
        anchors.fill: parent
        property real shown: win.enlarged ? 1 : 0
        Behavior on shown { enabled: FamilyStyle.motionEnabled; NumberAnimation { duration: FamilyStyle.revealDuration * 2; easing.type: Easing.OutCubic } }
        active: whole.shown > 0
        opacity: whole.shown
        sourceComponent: Rectangle {
            color: "black"
            CatalogPicture {
                anchors.fill: parent
                entry: win.selected
                playing: win.enlarged
                full: true
                // As the desktop keeps it.
                keep: 0.5
            }
            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: if (win.enlarged) win.togglePreview() }
            Rectangle {
                anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: Math.round(28 * win.d) }
                width: Math.min(parent.width - 48, Math.round(720 * win.d))
                height: Math.round(64 * win.d)
                radius: FamilyStyle.concentric(FamilyStyle.radiusSheet, 0, FamilyStyle.radiusCard)
                color: FamilyStyle.bodySurface
                border.width: 1
                border.color: FamilyStyle.border
                MouseArea { anchors.fill: parent }
                Column {
                    anchors { left: parent.left; right: keys.left; verticalCenter: parent.verticalCenter; leftMargin: Math.round(20 * win.d); rightMargin: Math.round(12 * win.d) }
                    spacing: Math.round(2 * win.d)
                    StyledText {
                        width: parent.width
                        text: win.warning || win.title
                        textFormat: Text.PlainText
                        elide: Text.ElideRight
                        color: win.warning ? FamilyStyle.danger : FamilyStyle.textStrong
                        font.family: FamilyStyle.fontTitle
                        font.pixelSize: FamilyStyle.typeLabel
                        font.weight: FamilyStyle.weight(Font.DemiBold)
                    }
                    StyledText {
                        width: parent.width
                        visible: text.length > 0
                        text: win.facts.join(" · ")
                        textFormat: Text.PlainText
                        elide: Text.ElideRight
                        color: FamilyStyle.textSecondary
                        font.family: FamilyStyle.fontMain
                        font.pixelSize: FamilyStyle.typeMeta
                    }
                }
                Row {
                    id: keys
                    anchors { right: parent.right; rightMargin: Math.round(14 * win.d); verticalCenter: parent.verticalCenter }
                    spacing: Math.round(6 * win.d)
                    SheetButton {
                        visible: !!win.selected?.file_url_4k
                        label: win.sharp ? "4K" : "HD"
                        tip: Translation.tr("Resolution")
                        onClicked: win.sharp = !win.sharp
                    }
                    SheetButton { glyph: "close_fullscreen"; tip: Translation.tr("Close"); onClicked: win.togglePreview() }
                    SheetButton { label: win.applyText; strong: true; enabled: win.canApply; onClicked: win.download() }
                }
            }
        }
    }
}
