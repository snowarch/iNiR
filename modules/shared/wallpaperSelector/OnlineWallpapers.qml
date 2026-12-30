pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Effects
import QtMultimedia
import Quickshell
import Quickshell.Wayland
import Quickshell.Widgets
import qs
import qs.modules.common.widgets
import qs.modules.common.glyph
import QtQuick.Layouts
import QtQuick.Controls.Basic as C
import qs.services
import qs.modules.common
import qs.modules.shared.background.edit as Edit

// The wider gallery behind every family's picker: all online sources, a larger grid and a preview, in the active
// family's face (FamilyStyle). The pickers list only the sources chosen in Settings; this one lists them all.
// Same request queue, safety rules and atomic download as the pickers (Wallhaven).
PanelWindow {
    id: win
    screen: GlobalStates.focusedScreen ?? Quickshell.screens[0]
    anchors { top: true; bottom: true; left: true; right: true }
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "quickshell:wallpaper-gallery"
    WlrLayershell.keyboardFocus: PolkitService.active ? WlrKeyboardFocus.None : WlrKeyboardFocus.Exclusive
    color: "transparent"
    visible: !GlobalStates.screenLocked
    onVisibleChanged: if (GlobalStates.screenLocked) dismiss()
    function dismiss() {
        if (Wallhaven.browser !== win) return
        waiting = ""
        Wallhaven.browser = null
        win.destroy()
    }
    readonly property real d: FamilyStyle.density
    readonly property int gap: Math.round(12*d)
    readonly property bool compact: width < 1060*d
    readonly property color accent: FamilyStyle.accent
    readonly property color ink: FamilyStyle.text
    property bool enlarged: false
    property bool sharp: true
    property int fit: 0
    readonly property var kinds: [Translation.tr("Any size"), "16∶9", "HD+", "4K"]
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
        space: Translation.tr("Space"),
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
        pixel: Translation.tr("Pixel art")
    })
    function matches(item) {
        const w = Number(item.width || 0), h = Number(item.height || 0)
        if (!fit) return true
        if (fit === 1) return w && h && Math.abs(w/h-16/9) < 0.04
        return !!item.file_url_4k || (fit === 2 ? w >= 1920 && h >= 1080 : w >= 3840 && h >= 2160)
    }
    function chooseSource(id) {
        if (waiting) return
        provider = id
        fit = 0
        search(1)
    }
    function togglePreview() {
        if (!selected) return
        enlarged = !enlarged
        grid.forceActiveFocus()
    }
    readonly property string movie: selected?.motion_url || (selected?.is_video && selected?.file_size <= 24000000 ? selected.file_url : "")
    readonly property var providers: Wallhaven.wallpaperProviderIds
    property string provider: "wallhaven"
    property string monitorName: ""
    property string target: "main"
    property string query: ""
    property string warning: ""
    property string waiting: ""
    property int page: 1
    readonly property bool busy: Wallhaven.runningRequests > 0 || !!Wallhaven.pendingSearch
    readonly property var results: Wallhaven.safeImages(provider, false)
    readonly property var images: results.filter(item => matches(item))
    onImagesChanged: win._syncImageModel()
    ListModel { id: imageModel }
    function _syncImageModel(): void {
        const list = win.images ?? []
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
    Component.onCompleted: win._syncImageModel()
    readonly property var replies: Wallhaven.responses.filter(r => r && r.provider === provider)
    readonly property var last: replies[replies.length - 1] ?? null
    // A page the filter thinned brings the next one by itself.
    Connections {
        target: Wallhaven
        function onResponseFinished(): void {
            Qt.callLater(() => { if (Wallhaven.browser === win && !win.busy && win.results.length > 0 && win.results.length < 24 && win.page < 6 && (win.last?.images ?? []).length > 0) win.search(win.page + 1) })
        }
    }
    readonly property var selected: images[grid.currentIndex] ?? null
    function openSource(id, words, output, destination) {
        if (waiting) return
        fit = 0
        monitorName = output
        target = destination
        provider = providers.includes(id) ? id : "wallhaven"
        input.text = words
        search(1)
        input.forceActiveFocus()
    }
    function search(number) {
        if (waiting) return
        if (number === 1) {
            enlarged = false
            query = input.text.trim()
            Wallhaven.beginSearch()
            grid.positionViewAtBeginning()
            grid.currentIndex = 0
        }
        warning = ""
        page = number
        const words = query ? (Wallhaven.isLive(provider) ? [query] : query.split(/\s+/)) : []
        const tags = provider === "wallhaven" ? words.concat(Wallhaven.wallhavenExclusions) : words
        Wallhaven.makeRequest(tags,false,24,page,"111",undefined,provider,{mode:"any"})
    }
    function download() {
        const item = selected
        if (!item || Wallhaven.fetchingKey || waiting) return
        enlarged = false
        warning = ""
        waiting = provider + ":" + item.id
        Wallhaven.fetch({key:waiting, provider:provider, id:item.id, video:item.is_video === true, slug:item.slug,
            file:item.file_url, file4k:item.file_url_4k, ext:item.file_ext},sharp)
    }
    Connections {
        target: Wallhaven
        function onFetched(key, path) {
            if (!win.visible || !win.waiting || key !== win.waiting) return
            win.waiting = ""
            Wallpapers.select(path, Appearance.m3colors.darkmode, win.monitorName, win.target)
            win.dismiss()
        }
        function onFetchFailed(key) {
            if (key !== win.waiting) return
            win.waiting = ""
            win.warning = Translation.tr("Download failed")
        }
    }
    Shortcut { sequence: "Escape"; onActivated: win.enlarged ? win.togglePreview() : win.dismiss() }
    Shortcut { sequence: "Ctrl+F"; onActivated: { input.forceActiveFocus(); input.selectAll() } }
    Shortcut { sequence: "Ctrl+Tab"; onActivated: win.chooseSource(win.providers[(win.providers.indexOf(win.provider)+1)%win.providers.length]) }

    component Label: Text {
        textFormat: Text.PlainText
        elide: Text.ElideRight
        color: win.ink
        font.family: FamilyStyle.fontMain
        font.pixelSize: FamilyStyle.typeLabel
        verticalAlignment: Text.AlignVCenter
    }
    component Button: SheetButton {
        id: button
        activeFocusOnTab: true
        Keys.onSpacePressed: button.clicked(null)
        Keys.onReturnPressed: button.clicked(null)
        Rectangle {
            anchors.fill: parent
            color: "transparent"
            border.width: button.activeFocus ? 1 : 0
            border.color: win.accent
            radius: button.label.length > 0 ? height / 2 : FamilyStyle.radiusRow
        }
    }
    // One catalog group: its name, then a row per source. The chosen one wears the family's tint, the others stay
    // plain words until pointed at.
    component Sources: ColumnLayout {
        id: section
        required property bool live
        spacing: Math.round(2*win.d)
        Label {
            Layout.leftMargin: win.gap
            Layout.bottomMargin: Math.round(4*win.d)
            text: section.live ? Translation.tr("Live wallpapers") : Translation.tr("Pictures")
            color: FamilyStyle.textSecondary
            font.pixelSize: FamilyStyle.typeMeta
            font.weight: FamilyStyle.weight(Font.DemiBold)
        }
        Repeater {
            model: section.live ? Wallhaven.liveProviderIds : Wallhaven.pictureProviderIds
            delegate: MouseArea {
                id: source
                required property string modelData
                readonly property bool selected: modelData === win.provider
                Layout.fillWidth: true
                implicitHeight: Math.round(36*win.d)
                enabled: !win.waiting
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                activeFocusOnTab: true
                Accessible.role: Accessible.RadioButton
                Accessible.checked: selected
                Accessible.name: Wallhaven.providerName(modelData)
                onClicked: win.chooseSource(modelData)
                Keys.onReturnPressed: win.chooseSource(modelData)
                Keys.onSpacePressed: win.chooseSource(modelData)
                Rectangle {
                    anchors.fill: parent
                    radius: FamilyStyle.radiusRow
                    color: source.selected ? FamilyStyle.tintFill(win.accent)
                        : source.containsMouse ? FamilyStyle.fillHover : "transparent"
                    border.width: source.activeFocus ? 1 : 0
                    border.color: win.accent
                    Behavior on color { enabled: FamilyStyle.motionEnabled; ColorAnimation { duration: FamilyStyle.feedbackDuration } }
                    MaterialSymbol {
                        id: mark
                        anchors.left: parent.left
                        anchors.leftMargin: win.gap
                        anchors.verticalCenter: parent.verticalCenter
                        text: Wallhaven.isLive(source.modelData) ? "motion_photos_on" : "image"
                        fill: source.selected ? 1 : 0
                        iconSize: Math.round(18*win.d)
                        color: source.selected ? win.accent : FamilyStyle.textSecondary
                    }
                    Label {
                        anchors.left: mark.right
                        anchors.leftMargin: Math.round(10*win.d)
                        anchors.right: picked.left
                        anchors.rightMargin: Math.round(6*win.d)
                        anchors.verticalCenter: parent.verticalCenter
                        text: Wallhaven.providerName(source.modelData)
                        color: source.selected ? FamilyStyle.textStrong : win.ink
                        font.weight: source.selected ? FamilyStyle.weight(Font.DemiBold) : Font.Normal
                    }
                    // Sources the quick picker also lists carry a quiet dot: what is chosen in Settings.
                    Rectangle {
                        id: picked
                        anchors.right: parent.right
                        anchors.rightMargin: win.gap
                        anchors.verticalCenter: parent.verticalCenter
                        width: Math.round(5*win.d)
                        height: width
                        radius: width/2
                        color: FamilyStyle.textTertiary
                        visible: Wallhaven.pickedProviderIds.includes(source.modelData)
                    }
                }
            }
        }
    }
    ShellSheet {
        anchors.fill: parent
        cardWidth: Math.min(win.width*0.91, 1420*win.d)
        cardHeight: Math.min(win.height*0.9, 930*win.d)
        onDismissed: win.dismiss()
        RowLayout {
            anchors.fill: parent
            anchors.margins: Math.round(22*win.d)
            spacing: Math.round(22*win.d)
            Flickable {
                visible: !win.compact
                Layout.preferredWidth: Math.round(220*win.d)
                Layout.fillHeight: true
                boundsBehavior: Flickable.StopAtBounds
                contentHeight: nav.implicitHeight
                contentWidth: width
                clip: true
                ColumnLayout {
                    id: nav
                    width: parent.width
                    spacing: Math.round(20*win.d)
                    ColumnLayout {
                        Layout.fillWidth: true
                        Layout.leftMargin: win.gap
                        Layout.topMargin: Math.round(4*win.d)
                        spacing: Math.round(4*win.d)
                        Text {
                            Layout.fillWidth: true
                            text: Translation.tr("Online wallpapers")
                            textFormat: Text.PlainText
                            wrapMode: Text.WordWrap
                            color: FamilyStyle.textStrong
                            font.family: FamilyStyle.fontTitle
                            font.pixelSize: FamilyStyle.typeTitle
                            font.weight: FamilyStyle.weight(Font.DemiBold)
                        }
                        Text {
                            Layout.fillWidth: true
                            text: Translation.tr("Every catalog. A dot marks the ones your picker lists.")
                            textFormat: Text.PlainText
                            wrapMode: Text.WordWrap
                            color: FamilyStyle.textSecondary
                            font.family: FamilyStyle.fontMain
                            font.pixelSize: FamilyStyle.typeMeta
                        }
                    }
                    Sources { live: false; Layout.fillWidth: true }
                    Sources { live: true; Layout.fillWidth: true }
                }
            }
            ColumnLayout {
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                Layout.fillHeight: true
                spacing: win.gap
                RowLayout {
                    Layout.fillWidth: true
                    spacing: Math.round(8*win.d)
                    Button {
                        visible: win.compact
                        label: Wallhaven.providerName(win.provider)
                        onClicked: win.chooseSource(win.providers[(win.providers.indexOf(win.provider)+1)%win.providers.length])
                    }
                    SheetField {
                        id: input
                        Layout.fillWidth: true
                        Layout.minimumWidth: 40
                        enabled: !win.waiting
                        placeholderText: Translation.tr("Search %1").arg(Wallhaven.providerName(win.provider))
                        onAccepted: win.search(1)
                        Keys.onDownPressed: grid.forceActiveFocus()
                    }
                    Button { glyph: "search"; tip: Translation.tr("Search"); enabled: !win.waiting; onClicked: win.search(1) }
                    Button { glyph: "close"; tip: Translation.tr("Close"); onClicked: win.dismiss() }
                }
                RowLayout {
                    Layout.fillWidth: true
                    spacing: Math.round(8*win.d)
                    Repeater {
                        model: win.shortcuts.slice(0,Math.max(0,Math.floor((grid.width-165)/Math.max(104,104*win.d))))
                        delegate: Button {
                            required property string modelData
                            label: win.words[modelData] ?? modelData
                            toggled: modelData === win.query
                            enabled: !win.waiting
                            onClicked: { input.text = toggled ? "" : modelData; win.search(1) }
                        }
                    }
                    Item { Layout.fillWidth: true }
                    Button {
                        label: win.kinds[win.fit]
                        toggled: win.fit > 0
                        tip: Translation.tr("Resolution")
                        enabled: !win.waiting
                        onClicked: { win.enlarged = false; win.fit = (win.fit+1)%win.kinds.length; grid.positionViewAtBeginning(); grid.currentIndex = 0 }
                    }
                }
                Item {
                    Layout.fillHeight: true
                    Layout.fillWidth: true
                    GridView {
                        id: grid
                        anchors.fill: parent
                        clip: true
                        opacity: win.enlarged ? 0 : 1
                        enabled: !win.waiting
                        cellWidth: width/Math.max(2,Math.floor(width/(252*win.d)))
                        cellHeight: Math.round(cellWidth*0.6)
                        model: imageModel
                        keyNavigationEnabled: true
                        boundsBehavior: Flickable.StopAtBounds
                        Keys.onReturnPressed: win.download()
                        Keys.onEnterPressed: win.download()
                        Keys.onSpacePressed: win.togglePreview()
                        onCountChanged: if (count && (currentIndex < 0 || currentIndex >= count)) currentIndex = 0
                        C.ScrollBar.vertical: C.ScrollBar {}
                        // Rows leave by fading at an end with more past it, never on a hard cut.
                        layer.enabled: gridEdge.active
                        layer.effect: MultiEffect {
                            maskEnabled: true
                            maskSource: gridEdge.mask
                            maskThresholdMin: 0.5
                            maskSpreadAtMin: 1
                        }
                        // Pictures sit straight on the sheet: no frame around them, the chosen one wears the accent.
                        delegate: Item {
                            id: tile
                            required property int index
                            readonly property var modelData: win.images[index] ?? ({})
                            readonly property bool current: GridView.isCurrentItem
                            width: grid.cellWidth
                            height: grid.cellHeight
                            ClippingRectangle {
                                id: plate
                                anchors.fill: parent
                                anchors.margins: Math.round(5*win.d)
                                radius: FamilyStyle.radiusTile
                                color: FamilyStyle.fillQuiet
                                StyledImage {
                                    id: picture
                                    anchors.fill: parent
                                    CatalogImageSource { id: catalogThumb; remote: String(tile.modelData.preview_url ?? "") }
                                    source: catalogThumb.resolved
                                    fallbacks: tile.modelData.sample_url && !Wallhaven.catalogNeedsAgent(tile.modelData.sample_url) ? [tile.modelData.sample_url] : []
                                    asynchronous: true
                                    fillMode: Image.PreserveAspectCrop
                                    sourceSize.width: 540
                                    opacity: status === Image.Ready ? 1 : 0
                                    scale: hit.containsMouse ? 1.035 : 1
                                    Behavior on scale { enabled: FamilyStyle.motionEnabled; NumberAnimation { duration: FamilyStyle.feedbackDuration } }
                                    Behavior on opacity { enabled: FamilyStyle.motionEnabled; NumberAnimation { duration: FamilyStyle.revealDuration } }
                                }
                                Rectangle {
                                    anchors.fill: parent
                                    visible: tile.current || hit.containsMouse || tile.modelData.is_video === true
                                    gradient: Gradient {
                                        GradientStop { position: 0.5; color: "transparent" }
                                        GradientStop { position: 1; color: FamilyStyle.scrim }
                                    }
                                }
                                RowLayout {
                                    anchors.left: parent.left
                                    anchors.right: parent.right
                                    anchors.bottom: parent.bottom
                                    anchors.margins: Math.round(10*win.d)
                                    spacing: Math.round(6*win.d)
                                    MaterialSymbol {
                                        visible: tile.modelData.is_video === true
                                        text: "play_circle"
                                        fill: 1
                                        color: FamilyStyle.onMedia
                                        iconSize: Math.round(18*win.d)
                                    }
                                    Label {
                                        Layout.fillWidth: true
                                        color: FamilyStyle.onMedia
                                        font.pixelSize: FamilyStyle.typeMeta
                                        visible: tile.current || hit.containsMouse
                                        text: tile.modelData.title || (tile.modelData.width ? tile.modelData.width+" × "+tile.modelData.height : "")
                                    }
                                }
                            }
                            Rectangle {
                                anchors.fill: plate
                                anchors.margins: -Math.round(3*win.d)
                                radius: FamilyStyle.radiusTile + Math.round(3*win.d)
                                color: "transparent"
                                border.width: tile.current ? 2 : 0
                                border.color: win.accent
                            }
                            MouseArea {
                                id: hit
                                anchors.fill: plate
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                Accessible.role: Accessible.Button
                                Accessible.name: tile.modelData.title || Wallhaven.providerName(win.provider)+" "+tile.modelData.id
                                onClicked: { grid.forceActiveFocus(); if (tile.current) win.togglePreview(); else grid.currentIndex = tile.index }
                                onDoubleClicked: { grid.currentIndex = tile.index; win.enlarged = true }
                            }
                        }
                    }
                    Edit.ScrollEdgeFade {
                        id: gridEdge
                        anchors.fill: grid
                        flick: grid
                        blurs: false
                        reach: Math.round(48*win.d)
                    }
                    // Empty, loading and failed: the source lit as a glyph, one line, and the way back.
                    ColumnLayout {
                        anchors.centerIn: parent
                        width: Math.min(parent.width, Math.round(360*win.d))
                        visible: !grid.count
                        spacing: win.gap
                        LitGlyph {
                            Layout.alignment: Qt.AlignHCenter
                            Layout.preferredWidth: Math.round(132*win.d)
                            Layout.preferredHeight: Math.round(132*win.d)
                            glyph: win.busy ? "travel_explore" : win.last?.failed ? "cloud_off" : "image_search"
                            ground: "transparent"
                            paper: FamilyStyle.light
                            tint: win.accent
                            warmth: FamilyStyle.secondaryAccent
                            surface: "settings"
                            compact: true
                        }
                        Label {
                            Layout.fillWidth: true
                            horizontalAlignment: Text.AlignHCenter
                            wrapMode: Text.WordWrap
                            elide: Text.ElideNone
                            color: FamilyStyle.textSecondary
                            text: win.busy ? Translation.tr("Loading…") : win.last?.message || Translation.tr("No results")
                        }
                        Button {
                            Layout.alignment: Qt.AlignHCenter
                            visible: !win.busy && !!win.last?.failed
                            label: Translation.tr("Retry")
                            onClicked: win.search(win.page)
                        }
                    }
                    Loader {
                        anchors.fill: parent
                        active: win.enlarged && !!win.selected
                        sourceComponent: ClippingRectangle {
                            radius: FamilyStyle.radiusCard
                            color: "transparent"
                            Image {
                                anchors.fill: parent
                                CatalogImageSource { id: catalogFull; remote: win.selected?.sample_url || win.selected?.preview_url || "" }
                                source: catalogFull.resolved
                                fillMode: Image.PreserveAspectFit
                                sourceSize.width: 1600
                                asynchronous: true
                            }
                            Loader {
                                anchors.fill: parent
                                active: win.movie.length > 0 && FamilyStyle.motionEnabled
                                sourceComponent: Video {
                                    source: win.movie
                                    muted: true
                                    loops: MediaPlayer.Infinite
                                    fillMode: VideoOutput.PreserveAspectFit
                                    autoPlay: true
                                }
                            }
                            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: win.togglePreview() }
                        }
                    }
                }
                RowLayout {
                    Layout.fillWidth: true
                    spacing: Math.round(8*win.d)
                    Button {
                        glyph: win.enlarged ? "grid_view" : "open_in_full"
                        tip: Translation.tr("Preview")
                        enabled: !!win.selected
                        onClicked: win.togglePreview()
                    }
                    ColumnLayout {
                        Layout.fillWidth: true
                        Layout.minimumWidth: 0
                        spacing: 0
                        Label {
                            id: heading
                            Layout.fillWidth: true
                            text: win.warning || win.selected?.title || win.selected?.author || Wallhaven.providerName(win.provider)
                            color: win.warning ? FamilyStyle.danger : FamilyStyle.textStrong
                            font.weight: FamilyStyle.weight(Font.DemiBold)
                        }
                        Label {
                            Layout.fillWidth: true
                            visible: text.length > 0
                            text: [heading.text !== Wallhaven.providerName(win.provider) ? Wallhaven.providerName(win.provider) : "",
                                win.selected?.width && !win.selected?.file_url_4k ? win.selected.width+" × "+win.selected.height : "",
                                win.selected?.is_video ? Translation.tr("Live wallpaper") : ""].filter(t => t).join(" · ")
                            color: FamilyStyle.textSecondary
                            font.pixelSize: FamilyStyle.typeMeta
                        }
                    }
                    Button {
                        visible: !!win.selected?.file_url_4k
                        label: win.sharp ? "4K" : "HD"
                        tip: Translation.tr("Resolution")
                        enabled: !win.waiting
                        onClicked: win.sharp = !win.sharp
                    }
                    Button {
                        glyph: "open_in_new"
                        tip: Translation.tr("Source")
                        visible: /^https:\/\//.test(String(win.selected?.page_url ?? win.selected?.source ?? ""))
                        onClicked: Qt.openUrlExternally(win.selected.page_url || win.selected.source)
                    }
                    Button {
                        label: win.last?.failed ? Translation.tr("Retry") : Translation.tr("More")
                        enabled: !win.busy && !win.waiting && (win.last?.failed || ((win.last?.images?.length ?? 0) > 0 && (!win.last.lastPage || win.page < win.last.lastPage)))
                        onClicked: win.search(win.last?.failed ? win.page : win.page + 1)
                    }
                    Button {
                        label: win.waiting ? Math.round(100*Wallhaven.fetchProgress) + "%" : Translation.tr("Download and apply")
                        strong: true
                        enabled: !!win.selected && !Wallhaven.fetchingKey && !win.waiting
                        onClicked: win.download()
                    }
                }
            }
        }
    }
}
