import qs
import qs.services
import qs.services.deferred
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Qt5Compat.GraphicalEffects as GE
import Quickshell
import Quickshell.Io

MouseArea {
    id: root
    readonly property bool editorial: Appearance.editorialEverywhere
    property int columns: 4
    property real previewCellAspectRatio: 4 / 3
    property bool useDarkMode: Appearance.m3colors.darkmode
    property string _lastThumbnailSizeName: ""
    readonly property real _dpr: root.window ? root.window.devicePixelRatio : 1

    // Multi-monitor support — capture focused monitor at open time
    property string _lockedTarget: ""
    property string _capturedMonitor: ""
    readonly property bool multiMonitorActive: Config.options?.background?.multiMonitor?.enable ?? false

    readonly property string selectedMonitor: {
        if (!multiMonitorActive) return ""
        if (_lockedTarget) return _lockedTarget
        return _capturedMonitor
    }
    readonly property string currentSelectionTarget: Wallpapers.currentSelectionTarget()
    readonly property string currentSelectionPath: Wallpapers.currentWallpaperPathForTarget(currentSelectionTarget, selectedMonitor)

    // "" browses folders; a provider id browses that online source in the same grid.
    property string source: ""
    readonly property bool online: root.source.length > 0
    readonly property bool onlineEnabled: Config.options?.wallhaven?.enable ?? true
    readonly property var sourceIcons: ({ "wallhaven": "travel_explore", "commons": "photo_library", "konachan": "brush", "yandere": "brush" })
    // The sources picked in Settings (`wallhaven.sources`), plus one that `browse` opened outside them.
    readonly property var listedSources: Wallhaven.wallpaperProviderIds.filter(id => Wallhaven.pickedProviderIds.includes(id) || id === root.source)
    function sourceRows(ids: var, heading: string): var {
        if (ids.length === 0)
            return []
        return [{ icon: "", name: heading }].concat(ids.map(id => ({
            icon: Wallhaven.isLive(id) ? "motion_photos_on" : (root.sourceIcons[id] ?? "image"),
            name: Wallhaven.providerName(id), provider: id
        })))
    }
    readonly property var onlineSources: !root.onlineEnabled ? []
        : root.sourceRows(root.listedSources.filter(id => !Wallhaven.isLive(id)), Translation.tr("Online"))
            .concat(root.sourceRows(root.listedSources.filter(id => Wallhaven.isLive(id)), Translation.tr("Live")))
    // `inir wallpaperSelector browse <source>` opens the grid on that source.
    function takeRequestedSource(): void {
        const asked = GlobalStates.wallpaperSelectorSource
        if (asked.length === 0)
            return
        const provider = asked === "live" ? "motionbgs" : asked
        if (asked === "library" || asked === "favorites")
            root.source = ""
        else if (root.onlineEnabled && Wallhaven.wallpaperProviderIds.includes(provider))
            root.source = provider
        const query = GlobalStates.wallpaperSelectorQuery ?? ""
        if (root.online && query.length > 0 && !/^[~\/]/.test(query))
            filterField.text = query
        GlobalStates.wallpaperSelectorSource = ""
    }
    onSourceChanged: filterField.text = ""

    function syncDirectoryToCurrentSelection() {
        const currentPath = FileUtils.trimFileProtocol(String(root.currentSelectionPath ?? ""))
        const currentDir = FileUtils.parentDirectory(currentPath)
        if (currentDir && currentDir.length > 0)
            Wallpapers.setDirectory(currentDir)
    }

    Component.onCompleted: {
        // Read target monitor from GlobalStates (set before opening, no timing issues)
        const gsTarget = GlobalStates.wallpaperSelectorTargetMonitor ?? ""
        if (gsTarget && WallpaperListener.screenNames.includes(gsTarget)) {
            _lockedTarget = gsTarget
        } else {
            // Fallback: check Config (for settings UI "Change" button via IPC)
            const configTarget = Config.options?.wallpaperSelector?.targetMonitor ?? ""
            if (configTarget && WallpaperListener.screenNames.includes(configTarget)) {
                _lockedTarget = configTarget
            } else if (CompositorService.isNiri) {
                // Last resort: capture focused monitor (may be stale if overlay already took focus)
                _capturedMonitor = NiriService.currentOutput ?? ""
            }
        }
        Qt.callLater(() => {
            Wallpapers.searchQuery = ""
            root.syncDirectoryToCurrentSelection()
            root.updateThumbnails()
            root.takeRequestedSource()
        })
    }

    function updateThumbnails() {
        const totalImageMargin = (Appearance.sizes.wallpaperSelectorItemMargins + Appearance.sizes.wallpaperSelectorItemPadding) * 2
        let thumbnailSizeName = Images.thumbnailSizeNameForDimensions(
            Math.round((grid.cellWidth - totalImageMargin) * root._dpr),
            Math.round((grid.cellHeight - totalImageMargin) * root._dpr)
        )
        // Ensure at least "large" (256px) — "normal" (128px) is too blurry
        if (thumbnailSizeName === "normal")
            thumbnailSizeName = "large"
        root._lastThumbnailSizeName = thumbnailSizeName
        Wallpapers.generateThumbnail(thumbnailSizeName)
    }

    Connections {
        target: Wallpapers
        function onDirectoryChanged() {
            root.updateThumbnails()
        }
    }

    Connections {
        target: Wallpapers.folderModel
        function onCountChanged() {
            if (!GlobalStates.wallpaperSelectorOpen) return;
            if (!root._lastThumbnailSizeName || root._lastThumbnailSizeName.length === 0) return;
        }
    }

    function handleFilePasting(event) {
        const currentClipboardEntry = Cliphist.entries[0]
        if (/^\d+\tfile:\/\/\S+/.test(currentClipboardEntry)) {
            const url = StringUtils.cleanCliphistEntry(currentClipboardEntry);
            Wallpapers.setDirectory(FileUtils.trimFileProtocol(decodeURIComponent(url)));
            event.accepted = true;
        } else {
            event.accepted = false; // No image, let text pasting proceed
        }
    }

    function selectWallpaperPath(filePath) {
        if (filePath && filePath.length > 0) {
            const normalizedPath = FileUtils.trimFileProtocol(String(filePath))
            Wallpapers.applySelectionTarget(normalizedPath, Wallpapers.currentSelectionTarget(), root.useDarkMode, root.selectedMonitor);
            Config.setNestedValue("wallpaperSelector.selectionTarget", "main")
            Config.setNestedValue("wallpaperSelector.targetMonitor", "")
            GlobalStates.wallpaperSelectionTarget = "main";
            GlobalStates.wallpaperSelectorTargetMonitor = "";
            filterField.text = "";
            GlobalStates.wallpaperSelectorOpen = false;
        }
    }

    function openWallpaperLauncher(mode: string): void {
        const target = Wallpapers.currentSelectionTarget()
        const monitor = root.selectedMonitor
        GlobalStates.wallpaperSelectorOpen = false
        // Switching to the carousel makes it the active picker, mirroring the
        // launcher's own grid button.
        Config.setNestedValue("wallpaperSelector.style", "launcher")
        GlobalStates.wallpaperSelectionTarget = target
        Config.setNestedValue("wallpaperSelector.selectionTarget", target)
        GlobalStates.wallpaperSelectorTargetMonitor = monitor
        Config.setNestedValue("wallpaperSelector.targetMonitor", monitor)
        // Left-click follows the applied wallpaper's kind; right-click forces animated.
        GlobalStates.wallpaperLauncherMode = mode === "animated" ? "animated"
            : (WallpaperListener.isAnimatedPath(
                Wallpapers.currentWallpaperPathForTarget(target, monitor))
                ? "animated" : "static")
        GlobalStates.wallpaperLauncherOpen = true
    }

    acceptedButtons: Qt.LeftButton | Qt.BackButton | Qt.ForwardButton

    onClicked: mouse => {
        const localPos = mapToItem(wallpaperGridBackground, mouse.x, mouse.y);
        const outside = (localPos.x < 0 || localPos.x > wallpaperGridBackground.width
                || localPos.y < 0 || localPos.y > wallpaperGridBackground.height);
        if (outside) {
            GlobalStates.wallpaperSelectorOpen = false;
        } else {
            mouse.accepted = false;
        }
    }

    onPressed: event => {
        if (event.button === Qt.BackButton) {
            Wallpapers.navigateBack();
        } else if (event.button === Qt.ForwardButton) {
            Wallpapers.navigateForward();
        } else {
            event.accepted = false;
        }
    }

    Keys.onPressed: event => {
        if (event.key === Qt.Key_Escape) {
            GlobalStates.wallpaperSelectorOpen = false;
            event.accepted = true;
        } else if ((event.modifiers & Qt.ControlModifier) && event.key === Qt.Key_V) { // Intercept Ctrl+V to handle "paste to go to" in pickers
            root.handleFilePasting(event);
        } else if (event.modifiers & Qt.AltModifier && event.key === Qt.Key_Up) {
            Wallpapers.navigateUp();
            event.accepted = true;
        } else if (event.modifiers & Qt.AltModifier && event.key === Qt.Key_Left) {
            Wallpapers.navigateBack();
            event.accepted = true;
        } else if (event.modifiers & Qt.AltModifier && event.key === Qt.Key_Right) {
            Wallpapers.navigateForward();
            event.accepted = true;
        } else if (event.key === Qt.Key_Left) {
            (root.online ? onlineGridLoader.item : grid)?.moveSelection(-1);
            event.accepted = true;
        } else if (event.key === Qt.Key_Right) {
            (root.online ? onlineGridLoader.item : grid)?.moveSelection(1);
            event.accepted = true;
        } else if (event.key === Qt.Key_Up) {
            (root.online ? onlineGridLoader.item : grid)?.moveSelection(-root.columns);
            event.accepted = true;
        } else if (event.key === Qt.Key_Down) {
            (root.online ? onlineGridLoader.item : grid)?.moveSelection(root.columns);
            event.accepted = true;
        } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
            (root.online ? onlineGridLoader.item : grid)?.activateCurrent();
            event.accepted = true;
        } else if (event.key === Qt.Key_Backspace) {
            if (filterField.text.length > 0) {
                filterField.text = filterField.text.substring(0, filterField.text.length - 1);
            }
            filterField.forceActiveFocus();
            event.accepted = true;
        } else if (event.modifiers & Qt.ControlModifier && event.key === Qt.Key_L) {
            addressBar.focusBreadcrumb();
            event.accepted = true;
        } else if (event.key === Qt.Key_Slash) {
            filterField.forceActiveFocus();
            event.accepted = true;
        } else {
            if (event.text.length > 0) {
                filterField.text += event.text;
                filterField.cursorPosition = filterField.text.length;
                filterField.forceActiveFocus();
            }
            event.accepted = true;
        }
    }

    implicitHeight: mainLayout.implicitHeight
    implicitWidth: mainLayout.implicitWidth

    StyledRectangularShadow {
        target: wallpaperGridBackground
        visible: !root.editorial && !Appearance.inirEverywhere && !Appearance.zzzEverywhere
    }
    GlassBackground {
        id: wallpaperGridBackground
        anchors {
            fill: parent
            margins: Appearance.sizes.elevationMargin
        }
        focus: true
        Keys.forwardTo: [root]
        border.width: (Appearance.inirEverywhere || Appearance.auroraEverywhere) ? 1 : 1
        border.color: Appearance.zzzEverywhere ? Appearance.zzz.hairlineStrong
            : root.editorial ? Appearance.editorial.rule
            : Appearance.angelEverywhere ? Appearance.angel.colCardBorder
            : Appearance.inirEverywhere ? Appearance.inir.colBorder 
            : Appearance.auroraEverywhere ? Appearance.aurora.colTooltipBorder : Appearance.colors.colLayer0Border
        Behavior on border.color {
            enabled: Appearance.colourFades
            ColorAnimation { duration: Appearance.animation.elementMoveFast.duration; easing.type: Appearance.animation.elementMoveFast.type; easing.bezierCurve: Appearance.animation.elementMoveFast.bezierCurve }
        }
        fallbackColor: Appearance.zzzEverywhere ? Appearance.zzz.paper
            : root.editorial ? Appearance.editorial.paper
            : Appearance.colors.colLayer0
        inirColor: Appearance.inir.colLayer0
        auroraTransparency: Appearance.aurora.overlayTransparentize
        wallpaperBackdropEnabled: !root.editorial
        radius: Appearance.zzzEverywhere ? Appearance.zzz.panelRadius
            : root.editorial ? Appearance.editorial.radius
            : Appearance.angelEverywhere ? Appearance.angel.roundingLarge
            : Appearance.inirEverywhere ? Appearance.inir.roundingLarge 
            : (Appearance.rounding.screenRounding - Appearance.sizes.hyprlandGapsOut + 1)
        Behavior on radius { enabled: Appearance.animationsEnabled; NumberAnimation { duration: Appearance.animation.elementResize.duration; easing.type: Appearance.animation.elementResize.type; easing.bezierCurve: Appearance.animation.elementResize.bezierCurve } }

        property int calculatedRows: Math.ceil(grid.count / grid.columns)

        implicitWidth: gridColumnLayout.implicitWidth
        implicitHeight: gridColumnLayout.implicitHeight

        ZzzPanelBackdrop {
            anchors.fill: parent
            label: "WALLPAPER"
            index: "BROWSE"
            accentColor: Appearance.zzz.secondary
            ghostText: "WALL"
            showTicks: false
            showBurst: false
            showGrid: false
            horizontalBias: 0.16
            verticalBias: 0.01
            ghostStrength: 0.7
        }

        RowLayout {
            id: mainLayout
            anchors.fill: parent
            spacing: -4

            Rectangle {
                Layout.fillHeight: true
                Layout.margins: 4
                implicitWidth: quickDirColumnLayout.implicitWidth
                implicitHeight: quickDirColumnLayout.implicitHeight
                color: Appearance.zzzEverywhere ? Appearance.zzz.paperAlt
                    : root.editorial ? Appearance.editorial.layer(1)
                    : Appearance.angelEverywhere ? Appearance.angel.colGlassCard
                    : Appearance.inirEverywhere ? Appearance.inir.colLayer1
                    : Appearance.auroraEverywhere ? Appearance.aurora.colSubSurface : Appearance.colors.colLayer1
                radius: Appearance.zzzEverywhere ? Appearance.zzz.controlRadius
                    : root.editorial ? Appearance.editorial.radius
                    : wallpaperGridBackground.radius - Layout.margins
                border.width: (Appearance.zzzEverywhere || root.editorial) ? 1 : 0
                border.color: Appearance.zzzEverywhere ? Appearance.zzz.hairline
                    : root.editorial ? Appearance.editorial.rule
                    : "transparent"
                Behavior on radius { enabled: Appearance.animationsEnabled; NumberAnimation { duration: Appearance.animation.elementResize.duration; easing.type: Appearance.animation.elementResize.type; easing.bezierCurve: Appearance.animation.elementResize.bezierCurve } }
                Behavior on color { enabled: Appearance.colourFades; ColorAnimation { duration: Appearance.animation.elementMoveFast.duration; easing.type: Appearance.animation.elementMoveFast.type; easing.bezierCurve: Appearance.animation.elementMoveFast.bezierCurve } }
                Behavior on border.width { enabled: Appearance.animationsEnabled; NumberAnimation { duration: Appearance.animation.elementMoveFast.duration; easing.type: Appearance.animation.elementMoveFast.type; easing.bezierCurve: Appearance.animation.elementMoveFast.bezierCurve } }
                Behavior on border.color { enabled: Appearance.colourFades; ColorAnimation { duration: Appearance.animation.elementMoveFast.duration; easing.type: Appearance.animation.elementMoveFast.type; easing.bezierCurve: Appearance.animation.elementMoveFast.bezierCurve } }

                ColumnLayout {
                    id: quickDirColumnLayout
                    anchors.fill: parent
                    spacing: 0

                    RowLayout {
                        Layout.fillWidth: true
                        Layout.leftMargin: 12
                        Layout.rightMargin: 12
                        Layout.topMargin: 11
                        Layout.bottomMargin: root.editorial ? 5 : 11
                        spacing: 8

                        StyledText {
                            Layout.fillWidth: true
                            font.family: Appearance.zzzEverywhere ? Appearance.font.family.title
                                : root.editorial ? Appearance.editorial.displayFamily
                                : Appearance.font.family.main
                            font.pixelSize: Appearance.zzzEverywhere || root.editorial
                                ? Appearance.font.pixelSize.large
                                : Appearance.font.pixelSize.normal
                            font.weight: Appearance.zzzEverywhere ? Font.Black
                                : root.editorial ? Appearance.editorial.titleWeight
                                : Font.Medium
                            font.letterSpacing: root.editorial ? Appearance.editorial.titleTracking * 0.45 : 0
                            font.italic: Appearance.zzzEverywhere
                            text: Translation.tr("Pick a wallpaper")
                            color: Appearance.zzzEverywhere ? Appearance.zzz.ink
                                : root.editorial ? Appearance.editorial.ink
                                : Appearance.colors.colOnLayer1
                            Behavior on color {
                                enabled: Appearance.colourFades
                                ColorAnimation { duration: Appearance.animation.elementMoveFast.duration; easing.type: Appearance.animation.elementMoveFast.type; easing.bezierCurve: Appearance.animation.elementMoveFast.bezierCurve }
                            }
                        }

                        StyledText {
                            visible: root.editorial
                            text: String(Wallpapers.folderModel?.count ?? 0)
                            font.family: Appearance.font.family.numbers
                            font.pixelSize: Appearance.font.pixelSize.smaller
                            font.weight: Font.DemiBold
                            color: Appearance.editorial.muted
                        }
                    }

                    EditorialRule {
                        Layout.fillWidth: true
                        Layout.leftMargin: 4
                        Layout.rightMargin: 4
                        Layout.preferredHeight: root.editorial ? 2 : 0
                        inset: 8
                    }

                    ListView {
                        // Quick dirs
                        Layout.fillHeight: true
                        Layout.margins: 4
                        implicitWidth: root.editorial ? 176 : 168
                        clip: true
                        model: [
                            { icon: "home", name: "Home", path: Directories.home }, 
                            { icon: "docs", name: "Documents", path: Directories.documents }, 
                            { icon: "download", name: "Downloads", path: Directories.downloads }, 
                            { icon: "image", name: "Pictures", path: Directories.pictures }, 
                            { icon: "movie", name: "Videos", path: Directories.videos }, 
                            { icon: "", name: "---", path: "INTENTIONALLY_INVALID_DIR" }, 
                            { icon: "wallpaper", name: "Wallpapers", path: `${Directories.pictures}/Wallpapers` }, 
                            ...((Config.options?.policies?.weeb ?? 0) === 1 ? [{ icon: "favorite", name: "Homework", path: `${Directories.pictures}/homework` }] : []),
                            ...root.onlineSources
                        ]
                        delegate: RippleButton {
                            id: quickDirButton
                            required property var modelData
                            // "Online" and "Live" name the sources under them: words, not a dead button.
                            readonly property bool heading: modelData.icon.length === 0 && modelData.name !== "---"
                            anchors {
                                left: parent.left
                                right: parent.right
                            }
                            onClicked: {
                                if (quickDirButton.modelData.provider) {
                                    root.source = quickDirButton.modelData.provider
                                    return
                                }
                                root.source = ""
                                Wallpapers.setDirectory(quickDirButton.modelData.path)
                            }
                            enabled: modelData.icon.length > 0
                            toggled: modelData.provider ? root.source === modelData.provider
                                : (!root.online && modelData.path !== undefined && Wallpapers.directory === Qt.resolvedUrl(modelData.path))
                            colBackgroundToggled: Appearance.zzzEverywhere ? Appearance.zzz.sticker
                                : root.editorial ? Appearance.editorial.field
                                : Appearance.colors.colSecondaryContainer
                            colBackgroundToggledHover: Appearance.zzzEverywhere ? ColorUtils.applyAlpha(Appearance.zzz.sticker, 0.88)
                                : root.editorial ? Appearance.colors.colPrimaryContainerHover
                                : Appearance.colors.colSecondaryContainerHover
                            colRippleToggled: Appearance.zzzEverywhere ? ColorUtils.applyAlpha(Appearance.zzz.accent, 0.30) : Appearance.colors.colSecondaryContainerActive
                            buttonRadius: Appearance.zzzEverywhere ? Appearance.zzz.controlRadius
                                : root.editorial ? Appearance.rounding.small
                                : height / 2
                            implicitHeight: heading ? 30 : 38
                            opacity: heading || enabled ? 1 : 0.4

                            contentItem: RowLayout {
                                MaterialSymbol {
                                    visible: !quickDirButton.heading
                                    color: quickDirButton.toggled
                                        ? (Appearance.zzzEverywhere ? Appearance.zzz.inkOnSticker
                                            : root.editorial ? Appearance.editorial.fieldInk
                                            : Appearance.colors.colOnSecondaryContainer)
                                        : (Appearance.zzzEverywhere ? Appearance.zzz.ink
                                            : root.editorial ? Appearance.editorial.ink
                                            : Appearance.colors.colOnLayer1)
                                    iconSize: Appearance.font.pixelSize.larger
                                    text: quickDirButton.modelData.icon
                                    fill: quickDirButton.toggled ? 1 : 0
                                    animateFill: true
                                }
                                StyledText {
                                    Layout.fillWidth: true
                                    horizontalAlignment: Text.AlignLeft
                                    color: quickDirButton.toggled
                                        ? (Appearance.zzzEverywhere ? Appearance.zzz.inkOnSticker
                                            : root.editorial ? Appearance.editorial.fieldInk
                                            : Appearance.colors.colOnSecondaryContainer)
                                        : (Appearance.zzzEverywhere ? Appearance.zzz.ink
                                            : root.editorial ? Appearance.editorial.ink
                                            : Appearance.colors.colOnLayer1)
                                    text: quickDirButton.modelData.name
                                    font.pixelSize: quickDirButton.heading ? Appearance.font.pixelSize.smaller : Appearance.font.pixelSize.small
                                    elide: Text.ElideRight
                                    opacity: quickDirButton.heading ? 0.72 : 1
                                }
                            }
                        }
                    }
                }
            }

            ColumnLayout {
                id: gridColumnLayout
                Layout.fillWidth: true
                Layout.fillHeight: true

                AddressBar {
                    id: addressBar
                    visible: !root.online
                    Layout.margins: 4
                    Layout.fillWidth: true
                    Layout.fillHeight: false
                    directory: Wallpapers.effectiveDirectory
                    onNavigateToDirectory: path => {
                        Wallpapers.setDirectory(path.length == 0 ? "/" : path);
                    }
                    radius: wallpaperGridBackground.radius - Layout.margins
                }

                // Multi-monitor indicator
                Rectangle {
                    visible: Config.options?.background?.multiMonitor?.enable ?? false
                    Layout.fillWidth: true
                    Layout.margins: 4
                    Layout.topMargin: 0
                    implicitHeight: visible ? monitorIndicatorText.implicitHeight + 16 : 0
                    color: Appearance.zzzEverywhere ? Appearance.zzz.paperAlt
                        : root.editorial ? Appearance.editorial.layer(1)
                        : Appearance.inirEverywhere ? Appearance.inir.colLayer1
                        : Appearance.auroraEverywhere ? Appearance.aurora.colSubSurface
                        : Appearance.colors.colLayer1
                    radius: Appearance.zzzEverywhere ? Appearance.zzz.controlRadius
                        : root.editorial ? Appearance.rounding.small
                        : wallpaperGridBackground.radius - Layout.margins
                    border.width: Appearance.zzzEverywhere ? 1 : (root.editorial || Appearance.inirEverywhere) ? 1 : 0
                    border.color: Appearance.zzzEverywhere ? Appearance.zzz.hairline
                        : root.editorial ? Appearance.editorial.rule
                        : Appearance.inirEverywhere ? Appearance.inir.colBorder : "transparent"
                    Behavior on radius { enabled: Appearance.animationsEnabled; NumberAnimation { duration: Appearance.animation.elementResize.duration; easing.type: Appearance.animation.elementResize.type; easing.bezierCurve: Appearance.animation.elementResize.bezierCurve } }
                    Behavior on color { enabled: Appearance.colourFades; ColorAnimation { duration: Appearance.animation.elementMoveFast.duration; easing.type: Appearance.animation.elementMoveFast.type; easing.bezierCurve: Appearance.animation.elementMoveFast.bezierCurve } }
                    Behavior on border.width { enabled: Appearance.animationsEnabled; NumberAnimation { duration: Appearance.animation.elementMoveFast.duration; easing.type: Appearance.animation.elementMoveFast.type; easing.bezierCurve: Appearance.animation.elementMoveFast.bezierCurve } }
                    Behavior on border.color { enabled: Appearance.colourFades; ColorAnimation { duration: Appearance.animation.elementMoveFast.duration; easing.type: Appearance.animation.elementMoveFast.type; easing.bezierCurve: Appearance.animation.elementMoveFast.bezierCurve } }

                    RowLayout {
                        anchors.fill: parent
                        anchors.margins: Appearance.sizes.spacingSmall
                        spacing: Appearance.sizes.spacingSmall

                        MaterialSymbol {
                            text: "monitor"
                            font.pixelSize: Appearance.font.pixelSize.normal
                            color: Appearance.zzzEverywhere ? Appearance.zzz.accent
                                : root.editorial ? Appearance.editorial.accent
                                : Appearance.colors.colPrimary
                            Behavior on color {
                                enabled: Appearance.colourFades
                                ColorAnimation { duration: Appearance.animation.elementMoveFast.duration; easing.type: Appearance.animation.elementMoveFast.type; easing.bezierCurve: Appearance.animation.elementMoveFast.bezierCurve }
                            }
                        }

                        StyledText {
                            id: monitorIndicatorText
                            Layout.fillWidth: true
                            font.pixelSize: Appearance.font.pixelSize.small
                            font.weight: Font.Medium
                            text: root.selectedMonitor ?
                                Translation.tr("Configuring monitor: %1").arg(root.selectedMonitor) :
                                Translation.tr("Multi-monitor mode active")
                            color: Appearance.zzzEverywhere ? Appearance.zzz.ink
                                : root.editorial ? Appearance.editorial.muted
                                : Appearance.colors.colPrimary
                            Behavior on color {
                                enabled: Appearance.colourFades
                                ColorAnimation { duration: Appearance.animation.elementMoveFast.duration; easing.type: Appearance.animation.elementMoveFast.type; easing.bezierCurve: Appearance.animation.elementMoveFast.bezierCurve }
                            }
                        }
                    }
                }

                Item {
                    id: gridDisplayRegion
                    Layout.fillWidth: true
                    Layout.fillHeight: true

                    StyledIndeterminateProgressBar {
                        id: indeterminateProgressBar
                        visible: Wallpapers.thumbnailGenerationRunning && value == 0
                        anchors {
                            bottom: parent.top
                            left: parent.left
                            right: parent.right
                            leftMargin: 4
                            rightMargin: 4
                        }
                    }

                    StyledProgressBar {
                        visible: Wallpapers.thumbnailGenerationRunning && value > 0
                        value: Wallpapers.thumbnailGenerationProgress
                        anchors.fill: indeterminateProgressBar
                    }

                    Loader {
                        id: onlineGridLoader
                        anchors.fill: parent
                        active: root.online
                        sourceComponent: WallpaperOnlineGrid {
                            provider: root.source
                            query: filterField.text
                            columns: root.columns
                            cellAspectRatio: root.previewCellAspectRatio
                            bottomInset: extraOptions.implicitHeight
                            shown: GlobalStates.wallpaperSelectorOpen
                            onLanded: path => root.selectWallpaperPath(path)
                            onCleared: filterField.text = ""
                        }
                    }

                    GridView {
                        id: grid
                        visible: !root.online && Wallpapers.folderModel.count > 0

                        readonly property int columns: root.columns
                        readonly property int rows: Math.max(1, Math.ceil(count / columns))
                        property int currentIndex: 0

                        anchors.fill: parent
                        cellWidth: Math.floor(width / root.columns)
                        cellHeight: Math.floor(cellWidth / root.previewCellAspectRatio)
                        interactive: true
                        clip: true
                        keyNavigationWraps: true
                        boundsBehavior: Flickable.StopAtBounds
                        bottomMargin: extraOptions.implicitHeight
                        ScrollBar.vertical: StyledScrollBar {}

                        Component.onCompleted: {
                            root.updateThumbnails()
                        }

                        function moveSelection(delta) {
                            if (!grid.model || grid.model.count <= 0)
                                return
                            currentIndex = Math.max(0, Math.min(grid.model.count - 1, currentIndex + delta));
                            positionViewAtIndex(currentIndex, GridView.Contain);
                        }

                        function activateCurrent() {
                            if (!grid.model || grid.model.count <= 0)
                                return
                            const filePath = grid.model.get(currentIndex, "filePath")
                            const isDir = grid.model.get(currentIndex, "fileIsDir")
                            if (isDir) {
                                Wallpapers.setDirectory(filePath);
                            } else {
                                root.selectWallpaperPath(filePath);
                            }
                        }

                        model: Wallpapers.folderModelReady ? Wallpapers.folderModel : null
                        onModelChanged: currentIndex = 0
                        onCountChanged: currentIndex = count > 0 ? Math.min(currentIndex, count - 1) : 0
                        delegate: WallpaperDirectoryItem {
                            required property int index
                            required property string filePath
                            required property string fileName
                            required property bool fileIsDir
                            required property url fileUrl

                            // Compute once; avoids two separate Wallpapers.isCurrentWallpaperPath
                            // calls per binding re-evaluation (colBackground + colText).
                            readonly property bool _isCurrent: Wallpapers.isCurrentWallpaperPath(filePath, root.currentSelectionTarget, root.selectedMonitor)

                            fileModelData: ({
                                filePath: filePath,
                                fileName: fileName,
                                fileIsDir: fileIsDir,
                                fileUrl: fileUrl
                            })
                            width: grid.cellWidth
                            height: grid.cellHeight
                            colBackground: root.editorial
                                ? ((index === grid?.currentIndex || containsMouse) ? Appearance.editorial.field
                                    : _isCurrent ? Appearance.editorial.secondaryField
                                    : Appearance.editorial.layer(1))
                                : ((index === grid?.currentIndex || containsMouse) ? Appearance.colors.colPrimary
                                    : _isCurrent ? Appearance.colors.colSecondaryContainer
                                    : ColorUtils.transparentize(Appearance.colors.colPrimaryContainer))
                            colText: root.editorial
                                ? ((index === grid.currentIndex || containsMouse) ? Appearance.editorial.fieldInk
                                    : _isCurrent ? Appearance.editorial.secondaryFieldInk
                                    : Appearance.editorial.ink)
                                : ((index === grid.currentIndex || containsMouse) ? Appearance.colors.colOnPrimary
                                    : _isCurrent ? Appearance.colors.colOnSecondaryContainer
                                    : Appearance.colors.colOnLayer0)

                            onEntered: {
                                grid.currentIndex = index;
                            }
                            
                            onActivated: {
                                if (fileIsDir) {
                                    Wallpapers.setDirectory(filePath);
                                } else {
                                    root.selectWallpaperPath(filePath);
                                }
                            }
                        }

                        layer.enabled: true
                        layer.effect: GE.OpacityMask {
                            maskSource: Rectangle {
                                width: gridDisplayRegion.width
                                height: gridDisplayRegion.height
                                radius: wallpaperGridBackground.radius
                            }
                        }
                    }

                    Toolbar {
                        id: extraOptions
                        anchors {
                            bottom: parent.bottom
                            horizontalCenter: parent.horizontalCenter
                            bottomMargin: 8
                        }
                        
                        // Calculate screen position for aurora blur
                        screenX: {
                            const mapped = extraOptions.mapToGlobal(0, 0)
                            return mapped.x
                        }
                        screenY: {
                            const mapped = extraOptions.mapToGlobal(0, 0)
                            return mapped.y
                        }

                        IconToolbarButton {
                            implicitWidth: height
                            text: "travel_explore"
                            visible: Config.options?.wallhaven?.enable ?? true
                            onClicked: Wallhaven.openBrowser(Wallhaven.wallpaperProviderIds.includes(root.source) ? root.source : "wallhaven",
                                "", root.selectedMonitor, root.currentSelectionTarget)
                            StyledToolTip { text: Translation.tr("Online wallpapers") }
                        }
                        IconToolbarButton {
                            implicitWidth: height
                            onClicked: root.openWallpaperLauncher("")
                            altAction: () => root.openWallpaperLauncher("animated")
                            text: "wallpaper_slideshow"
                            StyledToolTip {
                                text: Translation.tr("Open wallpaper carousel\nRight-click for animated wallpapers")
                            }
                        }

                        IconToolbarButton {
                            implicitWidth: height
                            onClicked: {
                                Wallpapers.openFallbackPicker(root.useDarkMode);
                                GlobalStates.wallpaperSelectorOpen = false;
                            }
                            altAction: () => {
                                Wallpapers.openFallbackPicker(root.useDarkMode);
                                GlobalStates.wallpaperSelectorOpen = false;
                                Config.setNestedValue("wallpaperSelector.useSystemFileDialog", true)
                            }
                            text: "open_in_new"
                            StyledToolTip {
                                text: Translation.tr("Use the system file picker instead\nRight-click to make this the default behavior")
                            }
                        }

                        IconToolbarButton {
                            implicitWidth: height
                            visible: !root.online
                            onClicked: {
                                Wallpapers.randomFromCurrentFolder(root.useDarkMode);
                            }
                            text: "ifl"
                            StyledToolTip {
                                text: Translation.tr("Pick random from this folder")
                            }
                        }

                        IconToolbarButton {
                            implicitWidth: height
                            toggled: Wallpapers.glyphs
                            onClicked: Config.setNestedValue("background.effects.glyphs.enable", !Wallpapers.glyphs)
                            text: "grid_on"
                            StyledToolTip {
                                text: Translation.tr("Draw the wallpaper as glyphs")
                            }
                        }

                        IconToolbarButton {
                            implicitWidth: height
                            onClicked: {
                                root.useDarkMode = !root.useDarkMode
                                MaterialThemeLoader.setDarkMode(root.useDarkMode)
                            }
                            text: root.useDarkMode ? "dark_mode" : "light_mode"
                            StyledToolTip {
                                text: Translation.tr("Click to toggle light/dark mode\n(applied when wallpaper is chosen)")
                            }
                        }

                        ToolbarTextField {
                            id: filterField
                            placeholderText: root.online ? Translation.tr("Search %1").arg(Wallhaven.providerName(root.source))
                                : focus ? Translation.tr("Search wallpapers") : Translation.tr("Hit \"/\" to search")

                            // Style
                            clip: true
                            font.pixelSize: Appearance.font.pixelSize.small

                            // Search
                            onTextChanged: {
                                if (!root.online)
                                    Wallpapers.searchQuery = text;
                            }

                            Keys.onPressed: event => {
                                if ((event.modifiers & Qt.ControlModifier) && event.key === Qt.Key_V) { // Intercept Ctrl+V to handle "paste to go to" in pickers
                                    root.handleFilePasting(event);
                                    return;
                                }
                                else if (text.length !== 0) {
                                    // No filtering, just navigate grid
                                    if (event.key === Qt.Key_Down) {
                                        (root.online ? onlineGridLoader.item : grid)?.moveSelection(root.columns);
                                        event.accepted = true;
                                        return;
                                    }
                                    if (event.key === Qt.Key_Up) {
                                        (root.online ? onlineGridLoader.item : grid)?.moveSelection(-root.columns);
                                        event.accepted = true;
                                        return;
                                    }
                                }
                                event.accepted = false;
                            }
                        }

                        IconToolbarButton {
                            implicitWidth: height
                            onClicked: {
                                GlobalStates.wallpaperSelectorOpen = false
                                Config.setNestedValue("wallpaperSelector.style", "coverflow")
                                GlobalStates.coverflowSelectorOpen = true
                            }
                            text: "view_carousel"
                            StyledToolTip {
                                text: Translation.tr("Switch to coverflow view")
                            }
                        }

                        IconToolbarButton {
                            implicitWidth: height
                            onClicked: {
                                GlobalStates.wallpaperSelectorOpen = false;
                            }
                            text: "close"
                            StyledToolTip {
                                text: Translation.tr("Cancel wallpaper selection")
                            }
                        }
                    }
                }
            }
        }
    }

    Connections {
        target: GlobalStates
        function onWallpaperSelectorOpenChanged() {
            if (GlobalStates.wallpaperSelectorOpen) {
                Wallpapers.searchQuery = ""
                Qt.callLater(() => {
                    root.syncDirectoryToCurrentSelection()
                    root.updateThumbnails()
                    root.takeRequestedSource()
                })
                if (monitorIsFocused) {
                    filterField.forceActiveFocus();
                }
            }
        }
    }

    Connections {
        target: GlobalStates
        function onWallpaperSelectorSourceChanged() {
            if (GlobalStates.wallpaperSelectorOpen)
                root.takeRequestedSource()
        }
    }

    Connections {
        target: Wallpapers
        function onChanged() {
            GlobalStates.wallpaperSelectorOpen = false;
        }
    }
}
