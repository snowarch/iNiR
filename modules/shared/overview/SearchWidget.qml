import qs
import qs.services
import qs.services.deferred
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import qs.modules.common.pill
import Qt5Compat.GraphicalEffects
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Io

Item { // Wrapper
    id: root
    readonly property string xdgConfigHome: Directories.config
    property string searchingText: ""
    // A plain launcher: every app under the field from the start, in a list that keeps its size whatever is typed.
    readonly property bool listed: (Config.options?.overview?.appList ?? false) && !(Config.options?.overview?.dashboard?.enable ?? false)
    readonly property real listRow: Math.round(44 * Appearance.fontSizeScale)
    property bool showResults: searchingText != "" || root.listed
    property bool panelVisible: true
    property bool applicationDragActive: false
    property real availableHeight: root.QsWindow?.window?.height ?? (root.QsWindow?.window?.screen?.height ?? 1080)
    readonly property bool zzzEverywhere: Appearance.zzzEverywhere
    // Island: the search surface wears the Ricelin gradient card; the glass
    // fill, wallpaper backdrop and per-style borders step aside. zzz keeps its
    // own plate doctrine.
    // Explicit island opt-in outranks the zzz chrome (same rule as the islands
    // bar, dock and sidebars).
    readonly property bool islandStyle: (Config.options?.search?.style ?? "default") === "island"
    readonly property bool actionMode: searchingText.startsWith(root.prefixAction)
    readonly property string actionQuery: actionMode ? StringUtils.cleanPrefix(searchingText, root.prefixAction) : ""
    implicitWidth: searchWidgetContent.implicitWidth + Appearance.sizes.elevationMargin * 2
    implicitHeight: searchWidgetContent.implicitHeight + Appearance.sizes.elevationMargin * 2

    readonly property var searchPrefixes: Config.options?.search?.prefix ?? {}
    readonly property string prefixAction: searchPrefixes.action ?? "/"
    readonly property string prefixApp: searchPrefixes.app ?? ">"
    readonly property string prefixClipboard: searchPrefixes.clipboard ?? ";"
    readonly property string prefixEmojis: searchPrefixes.emojis ?? ":"
    readonly property string prefixMath: searchPrefixes.math ?? "="
    readonly property string prefixShellCommand: searchPrefixes.shellCommand ?? "$"
    readonly property string prefixWebSearch: searchPrefixes.webSearch ?? "?"

    property string mathResult: ""
    property string debouncedSearchText: ""
    property var cachedResults: []
    readonly property real resultsAvailableHeight: Math.max(
        180,
        availableHeight
            - searchBar.implicitHeight
            - searchBar.verticalPadding * 2
            - Appearance.sizes.elevationMargin * 2
            - 24
    )

    property bool clipboardWorkSafetyActive: {
        const enabled = Config.options?.workSafety?.enable?.clipboard ?? false;
        const keywords = Config.options?.workSafety?.triggerCondition?.networkNameKeywords ?? [];
        const sensitiveNetwork = (StringUtils.stringListContainsSubstring(Network.networkName.toLowerCase(), keywords))
        return enabled && sensitiveNetwork;
    }

    // All actions are now centralized in GlobalActions service.
    property var searchActions: GlobalActions.searchActions

    function focusAppResultCurrentOrFirst() {
        if (!appResults.visible || appResults.count <= 0)
            return

        const targetIndex = appResults.currentIndex >= 0 ? Math.min(appResults.currentIndex, appResults.count - 1) : 0
        appResults.currentIndex = targetIndex
    }

    function stepAppResultSelection(step) {
        if (!appResults.visible || appResults.count <= 0)
            return false

        const baseIndex = appResults.currentIndex >= 0 ? appResults.currentIndex : (step > 0 ? -1 : 0)
        const targetIndex = Math.max(0, Math.min(baseIndex + step, appResults.count - 1))
        if (targetIndex !== appResults.currentIndex)
            Audio.playEvent("navigate")
        appResults.currentIndex = targetIndex
        return true
    }

    function executeAppResultCurrentOrFirst() {
        if (!appResults.visible || appResults.count <= 0)
            return
        const targetIndex = appResults.currentIndex >= 0 ? Math.min(appResults.currentIndex, appResults.count - 1) : 0
        const result = root.cachedResults[targetIndex]
        if (!result || typeof result.execute !== "function")
            return
        const execute = result.execute
        Audio.playEvent("select")
        GlobalStates.closeOverview()
        execute()
    }

    function activateExactComponent(): bool {
        if (!appResults.visible || appResults.count <= 0)
            return false
        const result = root.cachedResults[Math.max(0, appResults.currentIndex)]
        const query = StringUtils.cleanPrefix(root.searchingText, root.prefixApp).trim().toLowerCase()
        // Space remains text in ordinary queries; an exact installed component name is a launch shortcut.
        if (!result?.componentId || query !== String(result.name).trim().toLowerCase())
            return false
        root.executeAppResultCurrentOrFirst()
        return true
    }

    function focusFirstItem() {
        if (actionLoader.item?.visible) {
            actionLoader.item.focusFirstItem()
        } else if (appResults.visible && appResults.count > 0) {
            appResults.currentIndex = 0
            root.focusAppResultCurrentOrFirst()
        }
    }

    function focusSearchInput() {
        searchBar.forceFocus();
    }

    function disableExpandAnimation() {
        searchBar.animateWidth = false;
    }

    function cancelSearch() {
        searchBar.searchInput.text = "";
        root.searchingText = "";
        searchBar.animateWidth = true;
    }

    function setSearchingText(text) {
        searchBar.searchInput.text = text;
        searchBar.searchInput.cursorPosition = searchBar.searchInput.text.length;
        root.searchingText = text;
    }

    function containsUnsafeLink(entry) {
        if (entry == undefined) return false;
        const unsafeKeywords = Config.options?.workSafety?.triggerCondition?.linkKeywords ?? [];
        return StringUtils.stringListContainsSubstring(entry.toLowerCase(), unsafeKeywords);
    }

    onPanelVisibleChanged: if (root.panelVisible) root.beginList()
    onListedChanged: root.beginList()
    Component.onCompleted: if (root.panelVisible) root.beginList()
    function beginList(): void {
        if (root.debouncedSearchText.length > 0) return
        root.updateSearchResults()
        appResults.currentIndex = root.listed ? 0 : -1
        root.listFromTop()
    }
    function listFromTop(): void {
        appResults.positionViewAtBeginning()
        appResults.contentY = appResults.originY - appResults.topMargin
    }

    // One row for each app: some systems carry the same one twice (a package and its Flatpak).
    function appRows(entries): var {
        const seen = new Set()
        const rows = []
        for (const entry of entries) {
            const nameKey = (entry?.name ?? "").trim().toLowerCase()
            if (nameKey.length === 0 || seen.has(nameKey)) continue
            seen.add(nameKey)

            const desktopId = String(entry.id ?? "").trim().replace(/\.desktop$/i, "")
            const componentId = desktopId.startsWith("inir-plugin-") ? desktopId.slice("inir-plugin-".length) : ""
            const component = componentId && Plugins.components.includes(componentId) && Plugins.wornWith(componentId, Plugins.active)
            rows.push({
                key: `app_${entry.name}`,
                desktopEntryId: desktopId,
                componentId: component ? componentId : "",
                name: entry.name,
                clickActionName: Translation.tr("Launch"),
                type: Translation.tr("App"),
                comment: entry.comment ?? "",
                icon: entry.icon,
                execute: component ? () => ShellExec.ipc(componentId, "toggle") : () => AppSearch.launchEntry(entry),
            })
        }
        return rows
    }

    function updateSearchResults(): void {
        const text = root.debouncedSearchText;
        
        if (text === "") {
            root.cachedResults = root.listed ? root.appRows(AppSearch.byUse.filter(entry => !entry.noDisplay)) : [];
            return;
        }

        // Action mode is handled entirely by ActionModeView
        if (text.startsWith(root.prefixAction)) {
            root.cachedResults = [];
            return;
        }

        // Clipboard search
        if (text.startsWith(root.prefixClipboard)) {
            const searchString = StringUtils.cleanPrefix(text, root.prefixClipboard);
            root.cachedResults = Cliphist.fuzzyQuery(searchString).map((entry, index, array) => {
                const mightBlurImage = Cliphist.entryIsImage(entry) && root.clipboardWorkSafetyActive;
                let shouldBlurImage = mightBlurImage;
                if (mightBlurImage) {
                    shouldBlurImage = shouldBlurImage && (containsUnsafeLink(array[index - 1]) || containsUnsafeLink(array[index + 1]));
                }
                const type = `#${entry.match(/^\s*(\S+)/)?.[1] || ""}`
                return {
                    key: type,
                    cliphistRawString: entry,
                    name: StringUtils.cleanCliphistEntry(entry),
                    clickActionName: "",
                    type: type,
                    execute: () => { Cliphist.copy(entry) },
                    actions: [
                        { name: "Copy", materialIcon: "content_copy", execute: () => { Cliphist.copy(entry); } },
                        { name: "Delete", materialIcon: "delete", execute: () => { Cliphist.deleteEntry(entry); } }
                    ],
                    blurImage: shouldBlurImage,
                    blurImageText: Translation.tr("Work safety")
                };
            }).filter(Boolean);
            return;
        }
        
        // Emoji search
        if (text.startsWith(root.prefixEmojis)) {
            const searchString = StringUtils.cleanPrefix(text, root.prefixEmojis);
            root.cachedResults = Emojis.fuzzyQuery(searchString).map(entry => {
                const emoji = entry.match(/^\s*(\S+)/)?.[1] || ""
                return {
                    key: emoji,
                    cliphistRawString: entry,
                    bigText: emoji,
                    name: entry.replace(/^\s*\S+\s+/, ""),
                    clickActionName: "",
                    type: "Emoji",
                    execute: () => { Quickshell.clipboardText = entry.match(/^\s*(\S+)/)?.[1]; }
                };
            }).filter(Boolean);
            return;
        }

        // Default search

        // Use stable keys for non-app results to prevent unnecessary re-renders
        const mathResultObject = {
            key: "__math_result__",
            name: root.mathResult,
            clickActionName: Translation.tr("Copy"),
            type: Translation.tr("Math result"),
            fontType: "monospace",
            materialSymbol: 'calculate',
            execute: () => { Quickshell.clipboardText = root.mathResult; }
        };

        const appQuery = StringUtils.cleanPrefix(text, root.prefixApp)
        const appResultObjects = root.appRows(AppSearch.fuzzyQuery(appQuery))

        const commandResultObject = {
            key: "__run_command__",
            name: StringUtils.cleanPrefix(text, root.prefixShellCommand).replace("file://", ""),
            clickActionName: Translation.tr("Run"),
            type: Translation.tr("Run command"),
            fontType: "monospace",
            materialSymbol: 'terminal',
            execute: () => {
                let cleanedCommand = text.replace("file://", "");
                cleanedCommand = StringUtils.cleanPrefix(cleanedCommand, root.prefixShellCommand);
                if (cleanedCommand.startsWith(root.prefixShellCommand)) {
                    cleanedCommand = cleanedCommand.slice(root.prefixShellCommand.length);
                }
                cleanedCommand = cleanedCommand.trim();
                if (!cleanedCommand.length) return;
                const term = String(Config.options?.apps?.terminal ?? "ghostty").trim() || "ghostty";
                const quotedCommand = `'${StringUtils.shellSingleQuoteEscape(cleanedCommand)}'`;
                if (term.indexOf("ghostty") !== -1) {
                    ShellExec.execCmd(`${term} -e sh -lc ${quotedCommand}`);
                } else {
                    ShellExec.execCmd(`${term} bash -lc ${quotedCommand}`);
                }
            }
        };

        const webSearchResultObject = {
            key: "__web_search__",
            name: StringUtils.cleanPrefix(text, root.prefixWebSearch),
            clickActionName: Translation.tr("Search"),
            type: Translation.tr("Search the web"),
            materialSymbol: 'travel_explore',
            execute: () => {
                let query = StringUtils.cleanPrefix(text, root.prefixWebSearch);
                let url = (Config.options?.search?.engineBaseUrl ?? "https://www.google.com/search?q=") + query;
                for (let site of (Config.options?.search?.excludedSites ?? ["quora.com", "facebook.com"])) {
                    url += ` -site:${site}`;
                }
                Qt.openUrlExternally(url);
            }
        };
        
        const launcherActionObjects = root.searchActions.map(action => {
            const actionString = `${root.prefixAction}${action.action}`;
            if (actionString.startsWith(text) || text.startsWith(actionString)) {
                return {
                    key: `Action ${actionString}`,
                    name: text.startsWith(actionString) ? text : actionString,
                    clickActionName: Translation.tr("Run"),
                    type: Translation.tr("Action"),
                    materialSymbol: 'settings_suggest',
                    execute: () => { action.execute(text.split(" ").slice(1).join(" ")); }
                };
            }
            return null;
        }).filter(Boolean);

        let result = [];
        const startsWithNumber = /^\d/.test(text);
        const startsWithMathPrefix = root.prefixMath.length > 0 && text.startsWith(root.prefixMath);
        const startsWithShellCommandPrefix = text.startsWith(root.prefixShellCommand);
        const startsWithWebSearchPrefix = text.startsWith(root.prefixWebSearch);
        
        if (root.mathResult && (startsWithNumber || startsWithMathPrefix)) {
            result.push(mathResultObject);
        } else if (startsWithShellCommandPrefix) {
            result.push(commandResultObject);
        } else if (startsWithWebSearchPrefix) {
            result.push(webSearchResultObject);
        }

        result = result.concat(appResultObjects);
        result = result.concat(launcherActionObjects);

        if (root.searchPrefixes.showDefaultActionsWithoutPrefix ?? true) {
            if (!startsWithShellCommandPrefix) result.push(commandResultObject);
            if (root.mathResult && !startsWithNumber && !startsWithMathPrefix) result.push(mathResultObject);
            if (!startsWithWebSearchPrefix) result.push(webSearchResultObject);
        }

        root.cachedResults = result;
    }

    Timer {
        id: searchDebounceTimer
        interval: 60
        onTriggered: {
            root.debouncedSearchText = root.searchingText;
            root.updateSearchResults();
            // Another list: its first row is the one Enter opens, and the one marked.
            if (appResults.count > 0) appResults.currentIndex = 0;
            root.listFromTop();
            // Only input schedules a calculation. Its output also updates the results.
            if (StringUtils.launcherExpression(root.debouncedSearchText, root.searchPrefixes))
                nonAppResultsTimer.restart();
        }
    }

    onSearchingTextChanged: {
        nonAppResultsTimer.stop()
        mathProcess.running = false
        root.mathResult = ""
        searchDebounceTimer.restart();
    }

    Timer {
        id: nonAppResultsTimer
        interval: (Config.options?.search?.nonAppResultDelay ?? 30)
        onTriggered: {
            const expr = StringUtils.launcherExpression(root.debouncedSearchText, root.searchPrefixes)
            if (expr)
                mathProcess.calculateExpression(expr)
        }
    }

    Process {
        id: mathProcess
        property string query: ""
        function calculateExpression(expression) {
            query = root.debouncedSearchText;
            mathProcess.command = StringUtils.sumCommand(expression);
            mathProcess.running = true;
        }
        stdout: SplitParser {
            onRead: data => {
                if (mathProcess.query !== root.searchingText) return
                root.mathResult = data;
                root.updateSearchResults();
            }
        }
    }

    Keys.onPressed: event => {
        // Prevent Esc and Backspace from registering
        if (event.key === Qt.Key_Escape)
            return;

        // Handle Backspace: focus and delete character if not focused
        if (event.key === Qt.Key_Backspace) {
            if (!searchBar.searchInput.activeFocus) {
                root.focusSearchInput();
                if (event.modifiers & Qt.ControlModifier) {
                    // Delete word before cursor
                    let text = searchBar.searchInput.text;
                    let pos = searchBar.searchInput.cursorPosition;
                    if (pos > 0) {
                        // Find the start of the previous word
                        let left = text.slice(0, pos);
                        let match = left.match(/(\s*\S+)\s*$/);
                        let deleteLen = match ? match[0].length : 1;
                        searchBar.searchInput.text = text.slice(0, pos - deleteLen) + text.slice(pos);
                        searchBar.searchInput.cursorPosition = pos - deleteLen;
                    }
                } else {
                    // Delete character before cursor if any
                    if (searchBar.searchInput.cursorPosition > 0) {
                        searchBar.searchInput.text = searchBar.searchInput.text.slice(0, searchBar.searchInput.cursorPosition - 1) + searchBar.searchInput.text.slice(searchBar.searchInput.cursorPosition);
                        searchBar.searchInput.cursorPosition -= 1;
                    }
                }
                // Always move cursor to end after programmatic edit
                searchBar.searchInput.cursorPosition = searchBar.searchInput.text.length;
                event.accepted = true;
            }
            // If already focused, let TextField handle it
            return;
        }

        // Only handle visible printable characters (ignore control chars, arrows, etc.)
        if (event.text && event.text.length === 1 && event.key !== Qt.Key_Enter && event.key !== Qt.Key_Return && event.key !== Qt.Key_Delete && event.text.charCodeAt(0) >= 0x20) // ignore control chars like Backspace, Tab, etc.
        {
            if (!searchBar.searchInput.activeFocus) {
                root.focusSearchInput();
                // Insert the character at the cursor position
                searchBar.searchInput.text = searchBar.searchInput.text.slice(0, searchBar.searchInput.cursorPosition) + event.text + searchBar.searchInput.text.slice(searchBar.searchInput.cursorPosition);
                searchBar.searchInput.cursorPosition += 1;
                event.accepted = true;
            }
        }
    }

    StyledRectangularShadow {
        target: searchWidgetContent
        visible: !root.islandStyle
    }

    IslandPanel {
        anchors.fill: searchWidgetContent
        visible: root.islandStyle
        radius: searchWidgetContent.radius
        glassEnabled: true
        screen: root.QsWindow?.window?.screen ?? null
    }

    GlassBackground { // Background
        id: searchWidgetContent
        anchors {
            top: parent.top
            horizontalCenter: parent.horizontalCenter
            topMargin: Appearance.sizes.elevationMargin
        }
        clip: true
        implicitWidth: columnLayout.implicitWidth
        implicitHeight: columnLayout.implicitHeight
        radius: root.islandStyle
            ? (root.showResults ? (Appearance.island?.radius ?? 18)
                : searchBar.height / 2 + searchBar.verticalPadding)
            : root.zzzEverywhere ? Appearance.zzz.panelRadius
            : Appearance.regaliaEverywhere
                ? (root.showResults ? Appearance.regalia.panelRadius : Appearance.regalia.roundLarge)
                : searchBar.height / 2 + searchBar.verticalPadding
        // Collapsed zzz search: let ZzzGraphicPlate own the (chamfered/rounded) fill so
        // the GlassBackground's rounded rect doesn't escape behind it. Results surface
        // still needs the paper fill (its backdrop is decoration only).
        fallbackColor: root.islandStyle || Appearance.regaliaEverywhere ? "transparent"
            : root.zzzEverywhere ? (root.showResults ? Appearance.zzz.paper : "transparent") : Appearance.colors.colBackgroundSurfaceContainer
        inirColor: root.islandStyle ? "transparent" : Appearance.inir.colLayer1
        auroraTransparency: Appearance.aurora.popupTransparentize
        wallpaperBackdropEnabled: root.panelVisible && !root.zzzEverywhere
            && !Appearance.regaliaEverywhere && !root.islandStyle
        // Collapsed ZZZ search keeps its integrated plate border, while the
        // expanded results surface uses the shared panel backdrop + real border.
        border.width: root.islandStyle || Appearance.regaliaEverywhere ? 0
            : root.zzzEverywhere
            ? (root.showResults ? Appearance.zzz.borderThick : 0)
            : auroraEverywhere || inirEverywhere ? 1 : 0
        border.color: root.zzzEverywhere ? Appearance.zzz.hairline
            : Appearance.angelEverywhere ? Appearance.angel.colCardBorder
            : inirEverywhere ? Appearance.inir.colBorder : Appearance.colors.colLayer0Border
        Behavior on radius {
            enabled: Appearance.animationsEnabled
            NumberAnimation { duration: Appearance.animation.elementMoveFast.duration; easing.type: Appearance.animation.elementMoveFast.type; easing.bezierCurve: Appearance.animation.elementMoveFast.bezierCurve }
        }
        Behavior on border.color {
            enabled: Appearance.colourFades
            ColorAnimation { duration: Appearance.animation.elementMoveFast.duration; easing.type: Appearance.animation.elementMoveFast.type; easing.bezierCurve: Appearance.animation.elementMoveFast.bezierCurve }
        }

        Loader {
            anchors.fill: parent
            active: Appearance.regaliaEverywhere && !root.islandStyle
            visible: active
            sourceComponent: RegaliaPlate {
                fillColor: root.showResults ? Appearance.regalia.bg1 : Appearance.regalia.barSurfaceFloating
                radius: searchWidgetContent.radius
                inset: root.showResults ? Appearance.regalia.surfaceInset : Appearance.regalia.controlInset
                elevated: true
                glassEnabled: true
            }
        }


        // Collapsed search: a CLEAN plate (just the left category accent bar). The
        // search field is a small control — no ghost text, tape or frame labels.
        Loader {
            anchors.fill: parent
            active: root.zzzEverywhere && !root.showResults && !root.islandStyle
            visible: active
            sourceComponent: ZzzGraphicPlate {
                accentColor: Appearance.zzz.accent
            }
        }

        // Expanded results: a large surface, so a restrained backdrop is welcome —
        // a faint ghost mark only, no ticks/burst noise.
        Loader {
            anchors.fill: parent
            active: root.zzzEverywhere && root.showResults && !root.islandStyle
            visible: active
            sourceComponent: ZzzPanelBackdrop {
                label: "RESULTS"
                index: "RX"
                ghostText: "RESULT"
                accentColor: Appearance.zzz.accent
                showTicks: false
                showBurst: false
                showGrid: false
                horizontalBias: 0.1
                verticalBias: 0.04
                ghostWidthFactor: 0.8
                ghostStrength: 0.7
            }
        }

        Behavior on implicitHeight {
            id: searchHeightBehavior
            enabled: GlobalStates.overviewOpen && root.showResults && Appearance.animationsEnabled
            NumberAnimation {
                duration: Appearance.animation.elementResize.duration
                easing.type: Appearance.animation.elementResize.type
                easing.bezierCurve: Appearance.animation.elementResize.bezierCurve
            }
        }

        ColumnLayout {
            id: columnLayout
            anchors {
                top: parent.top
                horizontalCenter: parent.horizontalCenter
            }
            spacing: 0

            // clip: true
            layer.enabled: true
            layer.effect: OpacityMask {
                maskSource: Rectangle {
                    width: searchWidgetContent.width
                    height: searchWidgetContent.height
                    radius: searchWidgetContent.radius
                }
            }

            SearchBar {
                id: searchBar
                actionModeView: actionLoader.item
                property real verticalPadding: 4
                Layout.fillWidth: true
                Layout.leftMargin: root.zzzEverywhere ? 18 : 10
                Layout.rightMargin: root.zzzEverywhere ? 14 : 4
                Layout.topMargin: root.zzzEverywhere ? 10 : verticalPadding
                Layout.bottomMargin: root.zzzEverywhere ? 10 : verticalPadding
                searchingText: root.searchingText
                wide: root.listed
                activateExactComponent: () => root.activateExactComponent()
                onSearchingTextChanged: if (searchingText !== root.searchingText) root.searchingText = searchingText
            }

            Rectangle {
                // Separator
                visible: root.showResults && !root.actionMode
                Layout.fillWidth: true
                height: 1
                color: root.zzzEverywhere ? Appearance.zzz.hairline
                    : Appearance.regaliaEverywhere ? Appearance.regalia.separator
                    : Appearance.colors.colOutlineVariant
                Behavior on color { enabled: Appearance.colourFades; ColorAnimation { duration: Appearance.animation.elementMoveFast.duration; easing.type: Appearance.animation.elementMoveFast.type; easing.bezierCurve: Appearance.animation.elementMoveFast.bezierCurve } }
            }

            // ── Action Mode View (replaces normal results when in / mode) ──
            Loader {
                id: actionLoader
                Layout.fillWidth: true
                active: root.actionMode && root.showResults
                visible: active
                sourceComponent: ActionModeView {
                    query: root.actionQuery
                    availableHeight: root.resultsAvailableHeight
                    onActionExecuted: GlobalStates.overviewOpen = false
                    onReturnToSearch: root.focusSearchInput()
                }
            }

            ListView { // App results
                id: appResults
                visible: root.showResults && !root.actionMode
                Layout.fillWidth: true
                implicitHeight: {
                    if (!root.listed) return Math.min(root.resultsAvailableHeight, appResults.contentHeight + topMargin + bottomMargin)
                    const step = root.listRow + spacing
                    // It ends on a whole row: the next one's frame (ZZZ) starts right after the space between two.
                    const end = root.zzzEverywhere ? spacing : bottomMargin
                    return Math.max(4, Math.min(10, Math.floor((root.resultsAvailableHeight - topMargin - end) / step))) * step - spacing + topMargin + end
                }
                clip: true
                topMargin: root.zzzEverywhere ? 12 : 10
                bottomMargin: root.zzzEverywhere ? 14 : 10
                spacing: root.zzzEverywhere ? 6 : 2
                KeyNavigation.up: searchBar
                ListCursor { id: cursor; view: appResults; duration: Appearance.animationsEnabled ? 100 : 0 }

                // One cursor for the keys and the pointer, which takes it once it moves: resting where the list opens
                // or scrolls by marks nothing.
                property point restedAt: Qt.point(-1, -1)
                HoverHandler {
                    id: hand
                    onHoveredChanged: if (!hovered) appResults.restedAt = Qt.point(-1, -1)
                    onPointChanged: {
                        // Worked out before the new place is written: a point read from a property follows the property.
                        const at = hand.point.position, first = appResults.restedAt.x < 0
                        const moved = Math.abs(at.x - appResults.restedAt.x) + Math.abs(at.y - appResults.restedAt.y) >= 1
                        appResults.restedAt = Qt.point(at.x, at.y)
                        if (first || !moved) return
                        const here = appResults.contentItem.mapFromItem(appResults, at.x, at.y)
                        const row = appResults.indexAt(here.x, here.y)
                        if (row >= 0) cursor.point(() => appResults.currentIndex = row)
                    }
                }

                function focusCurrentOrFirst() {
                    root.focusAppResultCurrentOrFirst()
                }

                function stepSelection(step) {
                    return root.stepAppResultSelection(step)
                }

                function activateCurrentOrFirst() {
                    root.executeAppResultCurrentOrFirst()
                }

                onActiveFocusChanged: {
                    if (activeFocus && count > 0) {
                        if (currentIndex < 0)
                            currentIndex = 0;
                    }
                }

                Keys.onPressed: event => {
                    if (event.key === Qt.Key_Down) {
                        stepSelection(1)
                        event.accepted = true
                    } else if ((event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) && currentIndex >= 0) {
                        activateCurrentOrFirst()
                        event.accepted = true
                    } else if (event.key === Qt.Key_Up) {
                        if (currentIndex > 0) {
                            stepSelection(-1)
                        } else {
                            root.focusSearchInput()
                        }
                        event.accepted = true
                    }
                }

                Connections {
                    target: root
                    function onSearchingTextChanged() {
                        if (appResults.count > 0)
                            appResults.currentIndex = 0;
                    }
                }

                model: ScriptModel {
                    id: model
                    objectProp: "key"
                    values: root.cachedResults
                }

                delegate: SearchItem {
                    // The selectable item for each search result
                    required property var modelData
                    anchors.left: parent?.left
                    anchors.right: parent?.right
                    entry: modelData
                    height: root.listed ? Math.max(root.listRow, tight ? 0 : implicitHeight) : implicitHeight
                    tight: root.listed && String(modelData?.desktopEntryId ?? "").length > 0
                    onApplicationDragChanged: active => root.applicationDragActive = active
                    upTarget: searchBar.searchInput
                    query: StringUtils.cleanOnePrefix(root.debouncedSearchText, [
                        root.prefixAction,
                        root.prefixApp,
                        root.prefixClipboard,
                        root.prefixEmojis,
                        root.prefixMath,
                        root.prefixShellCommand,
                        root.prefixWebSearch
                    ])

                    Keys.onPressed: event => {
                        if (event.key === Qt.Key_Tab) {
                            if (model.values.length === 0)
                                return;
                            const tabbedText = entry.name;
                            root.setSearchingText(tabbedText);
                            event.accepted = true;
                            root.focusSearchInput();
                        }
                    }
                }
            }
        }
    }
}
