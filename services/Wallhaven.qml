pragma Singleton
pragma ComponentBehavior: Bound

import qs.modules.common
import qs
import qs.services
import QtQuick
import Quickshell
import Quickshell.Io
import "WallpaperSources.js" as Sources

/**
 * Wallpaper browser request owner. Wallhaven is handled natively; curated anime
 * sources reuse the existing Booru provider URL and mapping contracts. Live catalogs beside
 * MotionBGs (MoeWalls, LiveWallpapers4Free) are read in WallpaperSources.js.
 */
QtObject {
    id: root

    function _log(...args): void {
        if (Quickshell.env("QS_DEBUG") === "1") console.log(...args);
    }

    property Component wallhavenResponseComponent: BooruResponseData {}

    signal responseFinished()
    signal tagSuggestion(string query, var suggestions)

    property string failMessage: Translation.tr("That didn't work. Check your tags, page and NSFW settings.")
    property var responses: []
    readonly property int responseLimit: 20
    property int runningRequests: 0

    function _destroyResponsesLater(items) {
        const doomed = (items || []).filter(item => item !== null && item !== undefined)
        if (doomed.length === 0)
            return
        Qt.callLater(() => {
            for (let i = 0; i < doomed.length; ++i) {
                if (typeof doomed[i].destroy === "function")
                    doomed[i].destroy()
            }
        })
    }

    function _appendResponse(response) {
        const next = [...root.responses, response]
        const removed = []
        while (next.length > root.responseLimit)
            removed.push(next.shift())
        root.responses = next
        root._destroyResponsesLater(removed)
    }

    property string _lastTagSuggestionQuery: ""
    property string _lastTagSuggestionProvider: "wallhaven"
    property var _lastTagSuggestions: ([])

    readonly property var wallpaperProviderIds: ["wallhaven", "commons", "konachan", "yandere", "safebooru", "danbooru", "motionbgs", "moewalls", "lw4f", "desktophut", "sakuga", "commonsvideo"]
    // Sources whose results are video loops, in the order pickers offer them.
    readonly property var liveProviderIds: ["motionbgs", "moewalls", "lw4f", "desktophut", "sakuga", "commonsvideo"]
    readonly property var pictureProviderIds: ["wallhaven", "commons", "konachan", "yandere", "safebooru", "danbooru"]
    // What `wallhaven.sources` picks, as provider ids in catalog order; `browse` still opens any source.
    readonly property var pickedProviderIds: {
        const asked = Array.from(Config.options?.wallhaven?.sources ?? ["wallhaven", "live"]).map(id => String(id) === "live" ? "motionbgs" : String(id))
        return root.wallpaperProviderIds.filter(id => asked.includes(id))
    }
    // Settings write the picked ids back: MotionBGs as "live", the others as themselves.
    function setPicked(providerId, picked): void {
        const id = String(providerId) === "motionbgs" ? "live" : String(providerId)
        const now = root.pickedProviderIds.map(each => each === "motionbgs" ? "live" : each).filter(each => each !== id)
        Config.setNestedValue("wallhaven.sources", picked ? now.concat([id]) : now)
    }
    function isLive(providerId): bool {
        return root.liveProviderIds.includes(String(providerId))
    }

    // The wider gallery (OnlineWallpapers.qml): every source, a larger grid and a preview. Made when first asked for,
    // destroyed when it closes; one at a time.
    property var browser: null
    function openBrowser(id = "wallhaven", query = "", monitor = "", destination = ""): void {
        if (!(Config.options?.wallhaven?.enable ?? true)) return
        if (!browser) {
            const component = Qt.createComponent(Qt.resolvedUrl("../modules/shared/wallpaperSelector/OnlineWallpapers.qml"))
            if (component.status !== Component.Ready) {
                console.warn("[Wallhaven]", component.errorString())
                return
            }
            browser = component.createObject(root)
            if (!browser) return
        }
        const target = destination || Wallpapers.currentSelectionTarget()
        GlobalStates.wallpaperSelectorOpen = false
        GlobalStates.wallpaperLauncherOpen = false
        GlobalStates.coverflowSelectorOpen = false
        Wallpapers.cancelWallpaperPreview()
        browser.openSource(id === "live" ? "motionbgs" : id, query, monitor, target)
    }

    function _normalizedProvider(providerId): string {
        return root.wallpaperProviderIds.includes(providerId) ? providerId : "wallhaven"
    }

    // Wallhaven rate limiting (HTTP 429) can trigger easily when paging quickly.
    property real nowMs: Date.now()
    property real rateLimitedUntilMs: 0
    readonly property bool isRateLimited: nowMs < rateLimitedUntilMs

    readonly property bool _active: (Config.options?.wallhaven?.enable ?? true) && (GlobalStates?.sidebarLeftOpen ?? false)

    property Timer wallhavenClock: Timer {
        // Removed: nowMs is updated on-demand in handlers that need it
        interval: 500
        repeat: false
        running: false
    }

    Component.onCompleted: {
        root.nowMs = Date.now()
    }

    // Throttling
    property int minSearchIntervalMs: 1200
    property int minTagIntervalMs: 1200
    property real _nextSearchAllowedMs: 0

    function _curlGetArgs(maxTime: int): var {
        return ["curl", "-s", "--max-time", String(maxTime),
            "--retry", "2", "--retry-delay", "1", "--retry-max-time", "8"]
    }

    property Timer _pendingSearchTimer: Timer {
        interval: Math.max(0, root._nextSearchAllowedMs - root.nowMs)
        onTriggered: root._processPendingSearch()
    }
    property real _nextTagAllowedMs: 0

    // Pending search request (coalesced)
    property var pendingSearch: null

    property Timer pendingSearchTimer: Timer {
        interval: 300
        repeat: true
        running: root._active || (root.pendingSearch !== null)
        onTriggered: {
            root.nowMs = Date.now()
            if (!root.pendingSearch)
                return
            if (root.runningRequests > 0 || root.searchProcess.running)
                return
            if (root.nowMs < root._nextSearchAllowedMs)
                return

            const next = root.pendingSearch
            if (root.isRateLimited && next.provider === "wallhaven")
                return
            root.pendingSearch = null
            root.makeRequest(next.tags, next.nsfw, next.limit, next.page,
                next.category, next.generation, next.provider, next.fitProfile, next.sorting)
        }
    }

    // Tag fetch queue
    property var tagQueue: ([])
    property var wallpaperTagCache: ({})
    // What a wallpaper's own page adds to a search result: tags with their category and the uploader.
    property var wallpaperDetails: ({})
    property var _wallpaperTagCacheKeys: []
    readonly property int wallpaperTagCacheLimit: 256
    property var wallpaperTagRequests: ({})

    // Basic settings
    readonly property string apiBase: "https://wallhaven.cc/api/v1"
    readonly property string apiSearchEndpoint: apiBase + "/search"

    readonly property string catalogUserAgent: "iNiR/3.2.1 (https://github.com/snowarch/iNiR)"
    // Donmai requires an identifying agent for its media CDN too. Qt Image
    // cannot attach that header per request; share a bounded, lazy local
    // download queue across every picker instead of retrying rejected URLs.
    signal catalogImageFinished(string remote, string local)
    property var _catalogImages: ({})
    property var _catalogQueue: []
    property int _catalogRunning: 0
    property var _catalogPending: ({})
    function catalogNeedsAgent(remote): bool {
        return /^https:\/\/cdn\.donmai\.us\/[A-Za-z0-9_./-]+$/.test(String(remote ?? ""))
    }
    function catalogCachedImage(remote): string {
        return root._catalogImages[String(remote ?? "")] ?? ""
    }
    function requestCatalogImage(remote): void {
        const url = String(remote ?? "")
        if (!root.catalogNeedsAgent(url) || root._catalogImages[url] || root._catalogPending[url]) return
        root._catalogPending[url] = true
        root._catalogQueue.push(url)
        root._pumpCatalogImages()
    }
    function _pumpCatalogImages(): void {
        while (root._catalogRunning < 4 && root._catalogQueue.length > 0) {
            const url = root._catalogQueue.shift()
            const path = Directories.booruPreviews + "/donmai/" + Qt.md5(url)
            const worker = root.catalogImageWorker.createObject(root, {remote:url, targetPath:path})
            if (!worker) {
                delete root._catalogPending[url]
                root.catalogImageFinished(url, "")
                continue
            }
            ++root._catalogRunning
            worker.running = true
        }
    }
    property Component catalogImageWorker: Component {
        Process {
            id: worker
            required property string remote
            required property string targetPath
            command: ["sh", "-c",
                "out=\"$1\"; if [ -s \"$out\" ]; then exit 0; fi; mkdir -p -- \"${out%/*}\" || exit 1; tmp=\"$out.part.$$\"; trap 'rm -f -- \"$tmp\"' EXIT; curl -fsS --proto \"=https\" --connect-timeout 5 --max-time 25 --max-filesize 33554432 -A \"$2\" -o \"$tmp\" \"$3\" && [ -s \"$tmp\" ] && file -b --mime-type \"$tmp\" | grep -q \"^image/\" && mv -f -- \"$tmp\" \"$out\"",
                "catalog-image", targetPath, root.catalogUserAgent, remote]
            onExited: code => {
                const local = code === 0 ? Qt.resolvedUrl(worker.targetPath).toString() : ""
                if (local) {
                    root._catalogImages[worker.remote] = local
                    const keys = Object.keys(root._catalogImages)
                    if (keys.length > 512) delete root._catalogImages[keys[0]]
                }
                delete root._catalogPending[worker.remote]
                --root._catalogRunning
                root.catalogImageFinished(worker.remote, local)
                worker.destroy()
                Qt.callLater(root._pumpCatalogImages)
            }
        }
    }
    property string defaultUserAgent: Config.options?.networking?.userAgent || "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/123.0.0.0 Safari/537.36"

    property string tagSuggestionBase: "https://wallhaven.cc/tag/search"
    property int tagSuggestionCacheMs: 5 * 60 * 1000
    property var _tagSuggestionCache: ({})
    property var _tagSuggestionCacheKeys: []
    readonly property int tagSuggestionCacheLimit: 64
    property var currentTagRequest: null

    // Cache + queue for counts (meta.total) per tag id
    property int tagCountCacheMs: 10 * 60 * 1000
    property var _tagCountCache: ({})
    property var _tagCountCacheKeys: []
    readonly property int tagCountCacheLimit: 256
    property var _tagCountRequests: ({})
    property var _tagCountQueue: ([])

    function _boundedCacheInsert(cache, keys, key, value, limit) {
        const nextCache = Object.assign({}, cache)
        const nextKeys = (keys || []).slice()
        const existingIndex = nextKeys.indexOf(key)
        if (existingIndex >= 0)
            nextKeys.splice(existingIndex, 1)

        nextCache[key] = value
        nextKeys.push(key)
        while (nextKeys.length > limit) {
            const oldestKey = nextKeys.shift()
            delete nextCache[oldestKey]
        }
        return { cache: nextCache, keys: nextKeys }
    }

    function _storeTagSuggestion(key, value) {
        const bounded = root._boundedCacheInsert(root._tagSuggestionCache,
            root._tagSuggestionCacheKeys, key, value, root.tagSuggestionCacheLimit)
        root._tagSuggestionCache = bounded.cache
        root._tagSuggestionCacheKeys = bounded.keys
    }

    function _storeTagCount(key, value) {
        const bounded = root._boundedCacheInsert(root._tagCountCache,
            root._tagCountCacheKeys, key, value, root.tagCountCacheLimit)
        root._tagCountCache = bounded.cache
        root._tagCountCacheKeys = bounded.keys
    }

    function _storeWallpaperTags(key, value) {
        const bounded = root._boundedCacheInsert(root.wallpaperTagCache,
            root._wallpaperTagCacheKeys, key, value, root.wallpaperTagCacheLimit)
        root.wallpaperTagCache = bounded.cache
        root._wallpaperTagCacheKeys = bounded.keys
    }

    // Process for main search requests
    property var _currentSearchUrl: ""
    property var _currentSearchResponse: null
    property string _currentSearchProvider: "wallhaven"
    property var _currentSearchFitProfile: ({})
    property int _currentSearchGeneration: 0
    property int searchGeneration: 0
    property int _searchToken: 0
    property int _activeSearchToken: 0

    property Process searchProcess: Process {
        stdout: StdioCollector { id: searchStdout }
        onExited: (_exitCode, _exitStatus) => {
            root._handleSearchResponse(searchStdout.text ?? "")
        }
    }

    // Process for tag count requests
    property string _tagCountCurrentId: ""
    property Process tagCountProcess: Process {
        stdout: StdioCollector {
            onStreamFinished: {
                root._handleTagCountResponse(text)
            }
        }
    }

    // Process for tag suggestions
    property string _tagSuggestionQuery: ""
    property string _tagSuggestionProvider: "wallhaven"
    property bool _tagSuggestionPreferQuoted: true
    property Process tagSuggestionProcess: Process {
        stdout: StdioCollector {
            onStreamFinished: {
                root._handleTagSuggestionResponse(text)
            }
        }
    }

    // Process for wallpaper detail (tags)
    property string _tagDetailCurrentId: ""
    property Process tagDetailProcess: Process {
        stdout: StdioCollector {
            onStreamFinished: {
                root._handleTagDetailResponse(text)
            }
        }
    }

    property Timer _tagCountTimer: Timer {
        interval: 350
        repeat: true
        running: root._active || (root._tagCountQueue && root._tagCountQueue.length > 0)
        onTriggered: root._fetchNextTagCount()
    }

    function _detailUrl(id) {
        var url = apiBase + "/w/" + encodeURIComponent(id)
        if (apiKey && apiKey.length > 0) {
            url += "?apikey=" + encodeURIComponent(apiKey)
        }
        return url
    }

    function _decodeHtmlEntities(text) {
        if (!text)
            return ""
        return text
            .replace(/&amp;/g, "&")
            .replace(/&quot;/g, "\"")
            .replace(/&#039;/g, "'")
            .replace(/&lt;/g, "<")
            .replace(/&gt;/g, ">")
    }

    function _parseTagSuggestionsFromHtml(html) {
        const results = []
        if (!html || html.length === 0)
            return results

        const patterns = [
            new RegExp('href=["\'](?:https?:\\/\\/wallhaven\\.cc)?\\/tag\\/(\\d+)["\'][^>]*>([\\s\\S]*?)<\\/a>', 'g'),
            new RegExp('href=(?:https?:\\/\\/wallhaven\\.cc)?\\/tag\\/(\\d+)[^>]*>([\\s\\S]*?)<\\/a>', 'g')
        ]

        for (let p = 0; p < patterns.length; ++p) {
            const re = patterns[p]
            let m = null
            while ((m = re.exec(html)) !== null) {
                const id = (m[1] || "").trim()
                const rawInner = (m[2] || "")
                const innerText = rawInner.replace(/<[^>]+>/g, " ").replace(/\s+/g, " ").trim()
                const name = root._decodeHtmlEntities(innerText)
                if (!name)
                    continue
                if (results.find(x => x.id === id || x.name === name))
                    continue
                results.push({ id: id, name: name })
                if (results.length >= 10)
                    break
            }
            if (results.length > 0)
                break
        }

        return results
    }

    function _queueTagCount(id) {
        root.nowMs = Date.now()
        if (!id || id.length === 0)
            return
        const cached = root._tagCountCache[id]
        if (cached && (root.nowMs - (cached.ts || 0) < root.tagCountCacheMs))
            return
        if (root._tagCountRequests[id])
            return
        if (root._tagCountQueue.indexOf(id) !== -1)
            return
        root._tagCountQueue = [...root._tagCountQueue, id]
    }

    function _fetchNextTagCount(): void {
        root.nowMs = Date.now()
        if (root.isRateLimited)
            return
        if (root.nowMs < root._nextTagAllowedMs)
            return
        if (!root._tagCountQueue || root._tagCountQueue.length === 0)
            return
        if (root.tagCountProcess.running)
            return

        const id = root._tagCountQueue[0]
        root._tagCountQueue = root._tagCountQueue.slice(1)
        if (!id || id.length === 0)
            return
        if (root._tagCountRequests[id])
            return

        root._tagCountRequests[id] = true
        root._nextTagAllowedMs = root.nowMs + root.minTagIntervalMs
        root._tagCountCurrentId = id

        const url = root.apiSearchEndpoint + "?q=" + encodeURIComponent("id:" + id) + "&page=1&per_page=1&categories=111&purity=100&sorting=date_added&order=desc" + ((apiKey && apiKey.length > 0) ? ("&apikey=" + encodeURIComponent(apiKey)) : "")
        _log("[Wallhaven] Fetching tag count for", id)
        root.tagCountProcess.command = root._curlGetArgs(15).concat([
            "-H", "User-Agent: " + defaultUserAgent, url])
        root.tagCountProcess.running = true
    }

    function _handleTagCountResponse(text): void {
        const id = root._tagCountCurrentId
        delete root._tagCountRequests[id]
        root._tagCountCurrentId = ""

        if (!text || text.length === 0) {
            return
        }

        try {
            const payload = JSON.parse(text)
            const meta = payload.meta || {}
            const total = meta.total !== undefined ? parseInt(meta.total) : 0
            root._storeTagCount(id, { ts: root.nowMs, total: total })

            if (root._lastTagSuggestionProvider === "wallhaven"
                    && root._lastTagSuggestions && root._lastTagSuggestions.length > 0) {
                let changed = false
                const updated = root._lastTagSuggestions.map(s => {
                    if (s && s.id === id) {
                        changed = true
                        return { id: s.id, name: s.name, count: total }
                    }
                    return s
                })
                if (changed) {
                    root._lastTagSuggestions = updated
                    root.tagSuggestion(root._lastTagSuggestionQuery, updated)
                }
            }
        } catch (e) {
            console.log("[Wallhaven] Failed to parse tag count response:", e)
        }
    }

    function cancelTagSuggestions(): void {
        root._tagSuggestionQuery = ""
        root._tagSuggestionProvider = root.activeSearchProvider
        root._lastTagSuggestions = []
        if (root.tagSuggestionProcess.running)
            root.tagSuggestionProcess.running = false
    }

    function triggerTagSearch(query, preferQuoted, providerId) {
        root.nowMs = Date.now()
        const q = (query || "").trim()
        if (q.length === 0)
            return

        const requestedProvider = root._normalizedProvider(providerId ?? "wallhaven")
        if (preferQuoted === undefined)
            preferQuoted = requestedProvider === "wallhaven"

        root.cancelTagSuggestions()

        const cacheKey = requestedProvider + ":" + q
        const cached = root._tagSuggestionCache[cacheKey]
        if (cached && (root.nowMs - (cached.ts || 0) < root.tagSuggestionCacheMs)) {
            root.tagSuggestion(q, cached.items || [])
            return
        }

        let url = ""
        if (requestedProvider === "wallhaven") {
            const searchQ = preferQuoted ? ("\"" + q + "\"") : q
            url = root.tagSuggestionBase + "?q=" + encodeURIComponent(searchQ)
        } else {
            const provider = Booru.providers[requestedProvider]
            if (!provider?.tagSearchTemplate) {
                root.tagSuggestion(q, [])
                return
            }
            url = provider.tagSearchTemplate.replace("{{query}}", encodeURIComponent(q))
        }

        root._tagSuggestionQuery = q
        root._tagSuggestionProvider = requestedProvider
        root._tagSuggestionPreferQuoted = preferQuoted

        _log("[Wallhaven] Fetching", requestedProvider, "tag suggestions for", q)
        const command = root._curlGetArgs(15)
        command.push("--globoff")
        if (requestedProvider === "wallhaven")
            command.push("-H", "User-Agent: " + defaultUserAgent)
        else if (requestedProvider === "waifu.im")
            command.push("-H", "Accept-Version: v7")
        command.push(url)
        root.tagSuggestionProcess.command = command
        root.tagSuggestionProcess.running = true
    }

    function _handleTagSuggestionResponse(text): void {
        const q = root._tagSuggestionQuery
        if (q.length === 0)
            return
        const requestedProvider = root._tagSuggestionProvider
        const preferQuoted = root._tagSuggestionPreferQuoted

        if (!text || text.length === 0) {
            _log("[Wallhaven] Tag suggestion request failed: empty response")
            root.tagSuggestion(q, [])
            return
        }

        try {
            if (requestedProvider !== "wallhaven") {
                const provider = Booru.providers[requestedProvider]
                const payload = JSON.parse(text)
                const results = provider?.tagMapFunc ? provider.tagMapFunc(payload) : []
                root._storeTagSuggestion(requestedProvider + ":" + q,
                    { ts: root.nowMs, items: results })
                root._lastTagSuggestionQuery = q
                root._lastTagSuggestionProvider = requestedProvider
                root._lastTagSuggestions = results
                root.tagSuggestion(q, results)
                return
            }

            const results = root._parseTagSuggestionsFromHtml(text)
            if (results.length === 0 && preferQuoted) {
                Qt.callLater(() => root.triggerTagSearch(q, false, "wallhaven"))
                return
            }

            const enriched = results.map(s => {
                const id = s?.id ?? ""
                if (id.length === 0)
                    return s
                const cachedCount = root._tagCountCache[id]
                if (cachedCount && (root.nowMs - (cachedCount.ts || 0) < root.tagCountCacheMs))
                    return { id: s.id, name: s.name, count: cachedCount.total }
                root._queueTagCount(id)
                return s
            })

            root._storeTagSuggestion("wallhaven:" + q, { ts: root.nowMs, items: enriched })
            root._lastTagSuggestionQuery = q
            root._lastTagSuggestionProvider = "wallhaven"
            root._lastTagSuggestions = enriched
            root.tagSuggestion(q, enriched)
        } catch (e) {
            console.log("[Wallhaven] Failed to parse", requestedProvider, "tag suggestions:", e)
            root.tagSuggestion(q, [])
        }
    }

    function _applyTagsToResponses(id, tagsJoined) {
        for (let r = 0; r < responses.length; ++r) {
            const resp = responses[r]
            if (!resp || resp.provider !== "wallhaven" || !resp.images)
                continue
            let changed = false
            for (let i = 0; i < resp.images.length; ++i) {
                const img = resp.images[i]
                if (img && img.id === id) {
                    img.tags = tagsJoined
                    changed = true
                }
            }
            if (changed) {
                resp.images = [...resp.images]
            }
        }
    }

    function ensureWallpaperTags(id) {
        root.nowMs = Date.now()
        if (!id || id.length === 0)
            return
        if (wallpaperTagCache[id] !== undefined)
            return
        if (wallpaperTagRequests[id])
            return

        if (tagQueue.indexOf(id) === -1) {
            tagQueue = [...tagQueue, id]
        }
    }

    function _fetchNextTag(): void {
        root.nowMs = Date.now()
        if (root.isRateLimited)
            return
        if (root.nowMs < root._nextTagAllowedMs)
            return
        if (!tagQueue || tagQueue.length === 0)
            return
        if (root.tagDetailProcess.running)
            return

        const id = tagQueue[0]
        tagQueue = tagQueue.slice(1)

        if (!id || id.length === 0)
            return
        if (wallpaperTagCache[id] !== undefined)
            return
        if (wallpaperTagRequests[id])
            return

        wallpaperTagRequests[id] = true
        root._nextTagAllowedMs = root.nowMs + root.minTagIntervalMs
        root._tagDetailCurrentId = id

        const url = _detailUrl(id)
        _log("[Wallhaven] Fetching wallpaper tags for", id)
        root.tagDetailProcess.command = root._curlGetArgs(15).concat([
            "-H", "User-Agent: " + defaultUserAgent, url])
        root.tagDetailProcess.running = true
    }

    function _handleTagDetailResponse(text): void {
        const id = root._tagDetailCurrentId
        root._tagDetailCurrentId = ""
        delete wallpaperTagRequests[id]

        if (!text || text.length === 0) {
            root._storeWallpaperTags(id, "")
            return
        }

        try {
            var payload = JSON.parse(text)
            var data = payload.data || {}
            var tags = data.tags || []
            var joined = ""
            if (tags && tags.length > 0) {
                joined = tags.map(function(t) { return t.name; }).join(" ")
            }
            root._storeWallpaperTags(id, joined)
            _applyTagsToResponses(id, joined)
            const details = Object.assign({}, root.wallpaperDetails)
            details[id] = {
                tags: tags.map(t => ({ name: String(t.name ?? ""), category: String(t.category ?? "") })),
                uploader: String(data.uploader?.username ?? ""),
                origin: String(data.source ?? "")
            }
            root.wallpaperDetails = details
        } catch (e) {
            console.log("[Wallhaven] Failed to parse detail response:", e)
            root._storeWallpaperTags(id, "")
        }
    }

    property Timer tagQueueTimer: Timer {
        interval: 350
        repeat: true
        running: root._active || ((root.tagQueue && root.tagQueue.length > 0))
        onTriggered: root._fetchNextTag()
    }

    // Config-driven options
    property string apiKey: (Config.options?.wallhaven?.apiKey ?? "").trim()
    property int defaultLimit: Config.options?.wallhaven?.limit ?? 24
    property bool allowNsfw: Persistent.states?.booru?.allowNsfw ?? false
    property string sortingMode: "toplist"
    property string topRange: "1w"
    property string activeSearchProvider: "wallhaven"
    property var activeSearchTags: []
    property string activeSearchCategory: "111"
    property var activeFitProfile: ({ mode: "auto", width: 1920, height: 1080, ratioCode: "16x9", aspect: 16 / 9 })

    function clearResponses() {
        const previous = root.responses
        root.responses = []
        root._destroyResponsesLater(previous)
    }

    function beginSearch(): void {
        root.searchGeneration += 1
        root.pendingSearch = null
        root.clearResponses()
    }

    function addSystemMessage(message) {
        var resp = wallhavenResponseComponent.createObject(null, {
            "provider": "system",
            "tags": [],
            "page": -1,
            "images": [],
            "message": message
        })
        root._appendResponse(resp)
        responseFinished()
    }

    function _buildSearchUrl(tags, nsfw, limit, page, category, fitProfile, sortingOverride) {
        var url = apiSearchEndpoint
        var params = []

        var q = (tags || []).join(" ").trim()
        if (q.length > 0)
            params.push("q=" + encodeURIComponent(q))

        page = page || 1
        params.push("page=" + page)

        var effLimit = (limit && limit > 0) ? limit : defaultLimit
        params.push("per_page=" + effLimit)

        const requestedCategory = ["100", "010", "111"].includes(category)
            ? category : "111"
        params.push("categories=" + requestedCategory)

        const fit = fitProfile ?? root.activeFitProfile
        if (fit?.colors)
            params.push("colors=" + encodeURIComponent(String(fit.colors).replace(/^#/, "")))
        if (fit?.mode === "any" && fit?.ratios)
            params.push("ratios=" + encodeURIComponent(fit.ratios))
        if (fit?.mode !== "any") {
            if (fit?.ratioCode)
                params.push("ratios=" + encodeURIComponent(fit.ratioCode))
            if (fit?.mode !== "aspect" && fit?.width > 0 && fit?.height > 0) {
                const scale = fit.mode === "native" ? 1.0 : 0.75
                const minimumWidth = Math.max(640, Math.round(fit.width * scale))
                const minimumHeight = Math.max(480, Math.round(fit.height * scale))
                params.push("atleast=" + minimumWidth + "x" + minimumHeight)
            }
        }

        var purity = "100"
        if (nsfw && apiKey && apiKey.length > 0) {
            purity = "111"
        }
        params.push("purity=" + purity)

        // Wallhaven's toplist+query only returns the week's hot posts for the tag
        // (tiny, unpageable sets). Tag searches use the API's default relevance
        // ordering; toplist applies to tagless browsing.
        // Exclusions (`-tag`) narrow a toplist instead of turning it into a search.
        const hasTags = q.split(/\s+/).some(term => term.length > 0 && !term.startsWith("-"))
        const override = String(sortingOverride || "")
        var sorting = override.length > 0 ? override.split(":")[0] : sortingMode
        const range = override.includes(":") ? override.split(":")[1] : topRange
        if (hasTags && sorting === "toplist")
            sorting = "relevance"
        if (sorting !== "relevance")
            params.push("sorting=" + sorting)
        if (sorting === "toplist") {
            params.push("order=desc")
            if (range.length > 0)
                params.push("topRange=" + range)
        }

        if (apiKey && apiKey.length > 0) {
            params.push("apikey=" + encodeURIComponent(apiKey))
        }

        return url + "?" + params.join("&")
    }

    function _buildCommonsUrl(tags, limit, page) {
        const query = (tags || []).join(" ").trim()
        const category = 'incategory:"Featured pictures on Wikimedia Commons"'
        const search = query.length > 0 ? (category + " " + query) : category
        const effectiveLimit = Math.min(50, Math.max(1, (limit && limit > 0) ? limit : defaultLimit))
        const offset = Math.max(0, ((page || 1) - 1) * effectiveLimit)
        return "https://commons.wikimedia.org/w/api.php?action=query&format=json"
            + "&generator=search&gsrnamespace=6&gsrlimit=" + effectiveLimit
            + "&gsroffset=" + offset
            + "&gsrsearch=" + encodeURIComponent(search)
            + "&prop=imageinfo&iiprop=url%7Csize%7Cmime&iiurlwidth=720"
    }

    readonly property string motionBgsBase: "https://motionbgs.com"
    property var _motionBgsTagOf: ({})

    function _buildMotionBgsUrl(tags, page) {
        const words = (tags || []).map(tag => String(tag).trim()).filter(tag => tag.length > 0)
        const pageNumber = Math.max(1, page || 1)
        if (words.length === 1 && words[0].startsWith("tag:")) {
            const tag = encodeURIComponent(words[0].slice(4).toLowerCase().replace(/\s+/g, "-"))
            return root.motionBgsBase + "/tag:" + tag + "/" + (pageNumber > 1 ? pageNumber + "/" : "")
        }
        const query = words.join(" ")
        if (query.length === 0)
            return root.motionBgsBase + "/tag:anime/" + (pageNumber > 1 ? pageNumber + "/" : "")
        const tag = root._motionBgsTagOf[query.toLowerCase()]
        if (tag)
            return root.motionBgsBase + "/tag:" + tag + "/" + (pageNumber > 1 ? pageNumber + "/" : "")
        return root.motionBgsBase + "/search?q=" + encodeURIComponent(query) + (pageNumber > 1 ? "&page=" + pageNumber : "")
    }

    function _parseMotionBgs(html) {
        const images = []
        const seen = {}
        const anchor = /<a title="([^"]*)" href=\/([a-z0-9][a-z0-9-]*)>([\s\S]*?)<\/a>/g
        let match = null
        while ((match = anchor.exec(html || "")) !== null) {
            const body = match[3]
            const media = /\/i\/c\/\d+x\d+\/media\/(\d+)\/([^ >"]+?\.(?:jpg|jpeg|png))(?=[ >"])/.exec(body)
            if (!media || seen[media[1]])
                continue
            seen[media[1]] = true
            const id = media[1]
            const file = media[2]
            const stem = file.replace(/(\.\d+x\d+)?\.(jpg|jpeg|png)$/, "")
            const named = /<span class=ttl>([^<]*)<\/span>/.exec(body)
            const quality = (/<span class=frm>\s*([^<]*?)\s*<\/span>/.exec(body)?.[1] ?? "HD").toUpperCase()
            const title = root._decodeHtmlEntities((named?.[1] ?? match[1].replace(/ live wallpaper$/i, "")).replace(/&#0?39;/g, "'").trim())
            const is4k = quality === "4K"
            const motion = root.motionBgsBase + "/media/" + id + "/" + stem + ".960x540.mp4"
            images.push({
                "id": id,
                "slug": match[2],
                "title": title,
                "width": is4k ? 3840 : 1920,
                "height": is4k ? 2160 : 1080,
                "aspect_ratio": 16 / 9,
                "tags": title,
                "rating": "s",
                "is_nsfw": false,
                "md5": Qt.md5("motionbgs:" + id),
                "preview_url": root.motionBgsBase + "/i/c/546x308/media/" + id + "/" + file,
                "sample_url": root.motionBgsBase + "/i/c/960x540/media/" + id + "/" + file,
                "motion_url": motion,
                "file_url": root.motionBgsBase + "/dl/hd/" + id + "/",
                "file_url_4k": is4k ? root.motionBgsBase + "/dl/4k/" + id + "/" : "",
                "file_ext": "mp4",
                "quality": quality,
                "is_video": true,
                "source": root.motionBgsBase + "/" + match[2]
            })
        }
        return images
    }

    // `sorting` (optional): `toplist[:range]` (range as Wallhaven's topRange: 1d, 1w, 1M, 1y…), `date_added` or
    // `random`. On Konachan and yande.re it becomes `order:score` from that date on, or `order:random`.
    function _booruSortTags(tags, sorting) {
        const [kind, range] = String(sorting || "").split(":")
        if (tags.some(tag => String(tag).startsWith("order:"))) return tags
        if (kind === "random") return tags.concat(["order:random"])
        if (kind !== "toplist") return tags
        const out = tags.concat(["order:score"])
        const m = String(range || "").match(/^(\d+)([dwMy])$/)
        if (!m) return out
        const days = Number(m[1]) * ({ d: 1, w: 7, M: 30, y: 365 })[m[2]]
        const since = new Date(Date.now() - days * 86400000)
        return out.concat(["date:>=" + since.toISOString().slice(0, 10)])
    }
    function providerName(providerId): string {
        return ({ wallhaven: "Wallhaven", commons: "Wikimedia Commons", motionbgs: "MotionBGs" })[providerId]
            ?? (Sources.supports(providerId) ? Sources.names[providerId] : undefined)
            ?? Booru.providers[providerId]?.name ?? String(providerId)
    }

    // No answer at all: the connection, or the source is down. Never "check your tags".
    function unreachableMessage(providerId): string {
        return Network.online
            ? Translation.tr("%1 didn't answer. It may be down; try again in a while.").arg(root.providerName(providerId))
            : Network.offlineReason
    }

    function makeRequest(tags, nsfw, limit, page, category, generation, providerId, fitProfile, sorting) {
        root.nowMs = Date.now()
        if (nsfw === undefined)
            nsfw = allowNsfw

        const requestedProvider = root._normalizedProvider(providerId ?? "wallhaven")
        const requestedTags = Array.isArray(tags) ? [...tags] : []
        const requestedCategory = ["100", "010", "111"].includes(category)
            ? category : root.activeSearchCategory
        const requestedGeneration = Number.isInteger(generation)
            ? generation : root.searchGeneration
        const requestedFit = fitProfile ?? root.activeFitProfile
        root.activeSearchProvider = requestedProvider
        root.activeSearchTags = requestedTags
        if (requestedProvider === "wallhaven")
            root.activeSearchCategory = requestedCategory
        root.activeFitProfile = requestedFit

        if ((requestedProvider === "wallhaven" && root.isRateLimited)
                || runningRequests > 0 || root.searchProcess.running
                || root.nowMs < root._nextSearchAllowedMs) {
            root.pendingSearch = {
                tags: requestedTags,
                nsfw: nsfw,
                limit: limit,
                page: page,
                category: requestedCategory,
                generation: requestedGeneration,
                provider: requestedProvider,
                fitProfile: requestedFit,
                sorting: sorting
            }
            // Without an in-flight response to trigger _processPendingSearch,
            // a throttled search would stay queued forever.
            if (runningRequests <= 0)
                root._pendingSearchTimer.restart()
            return
        }

        root._nextSearchAllowedMs = root.nowMs + root.minSearchIntervalMs

        const providerLimit = requestedProvider === "wallhaven"
            ? limit : Math.max(72, limit || 0)
        const url = requestedProvider === "wallhaven"
            ? root._buildSearchUrl(requestedTags, nsfw, providerLimit, page, requestedCategory, requestedFit, sorting)
            : requestedProvider === "commons"
                ? root._buildCommonsUrl(requestedTags, providerLimit, page)
            : requestedProvider === "motionbgs"
                ? root._buildMotionBgsUrl(requestedTags, page)
            : Sources.supports(requestedProvider)
                ? Sources.uri(requestedProvider, requestedTags, page, 24)
                : Booru.constructRequestUrlForProvider(requestedProvider,
                    ["konachan", "yandere"].includes(requestedProvider) ? root._booruSortTags(requestedTags, sorting) : requestedTags,
                    nsfw, providerLimit, page || 1)
        _log("[Wallhaven] Making", requestedProvider, "request to", url)

        var newResponse = wallhavenResponseComponent.createObject(null, {
            "provider": requestedProvider,
            "tags": requestedTags,
            "page": page || 1,
            "images": [],
            "message": ""
        })

        root._searchToken += 1
        root._activeSearchToken = root._searchToken

        root._currentSearchUrl = url
        root._currentSearchResponse = newResponse
        root._currentSearchProvider = requestedProvider
        root._currentSearchFitProfile = requestedFit
        root._currentSearchGeneration = requestedGeneration
        runningRequests += 1

        const command = root._curlGetArgs(20)
        if (requestedProvider === "motionbgs")
            command.push("-L", "-w", "\n__URL__%{url_effective}\n__HTTP__%{http_code}")
        else
            command.push("-L", "-w", "\n__HTTP__%{http_code}")
        if (["safebooru", "danbooru", "sakuga", "commonsvideo"].includes(requestedProvider))
            command.push("-H", "User-Agent: " + root.catalogUserAgent)
        else if (requestedProvider === "wallhaven" || root.isLive(requestedProvider))
            command.push("-H", "User-Agent: " + defaultUserAgent)
        else if (requestedProvider === "waifu.im")
            command.push("-H", "Accept-Version: v7")
        command.push(url)
        root.searchProcess.command = command
        root.searchProcess.running = true
    }

    function _extractJsonPayload(text): string {
        const raw = String(text ?? "")
        const objStart = raw.indexOf("{")
        const arrStart = raw.indexOf("[")
        if (arrStart >= 0 && (objStart < 0 || arrStart < objStart)) {
            const arrEnd = raw.lastIndexOf("]")
            if (arrEnd > arrStart)
                return raw.substring(arrStart, arrEnd + 1)
        }
        if (objStart >= 0) {
            const objEnd = raw.lastIndexOf("}")
            if (objEnd > objStart)
                return raw.substring(objStart, objEnd + 1)
        }
        return raw.trim()
    }

    function _handleSearchResponse(text): void {
        const token = root._activeSearchToken
        runningRequests = Math.max(0, runningRequests - 1)

        var newResponse = root._currentSearchResponse
        if (!newResponse) {
            root._processPendingSearch()
            return
        }
        if (token !== root._searchToken)
            return

        if (root._currentSearchGeneration !== root.searchGeneration) {
            root._destroyResponsesLater([newResponse])
            if (root._currentSearchResponse === newResponse)
                root._currentSearchResponse = null
            root._processPendingSearch()
            return
        }

        if (!text || text.length === 0) {
            _log("[Wallhaven] Request failed: empty response")
            newResponse.message = root.unreachableMessage(root._currentSearchProvider)
            newResponse.failed = true
            root._appendResponse(newResponse)
            root.responseFinished()
            if (root._currentSearchResponse === newResponse)
                root._currentSearchResponse = null
            root._processPendingSearch()
            return
        }

        let httpStatus = 0
        let body = text
        const httpMarker = "\n__HTTP__"
        const httpIdx = text.lastIndexOf("\n__HTTP__")
        if (httpIdx >= 0) {
            body = text.substring(0, httpIdx)
            httpStatus = parseInt(text.substring(httpIdx + httpMarker.length), 10) || 0
        } else {
            const altIdx = text.lastIndexOf("__HTTP__")
            if (altIdx >= 0) {
                body = text.substring(0, altIdx).replace(/\n$/, "")
                httpStatus = parseInt(text.substring(altIdx + 8), 10) || 0
            }
        }
        if (["moewalls", "desktophut"].includes(root._currentSearchProvider)) {
            // HTML pages; nothing to cut out.
        } else if (root._currentSearchProvider !== "motionbgs") {
            body = root._extractJsonPayload(body)
        } else {
            const urlIdx = body.lastIndexOf("\n__URL__")
            if (urlIdx >= 0) {
                const landed = /\/tag:([^\/?#]+)\//.exec(body.substring(urlIdx + 8))
                const asked = (newResponse.tags ?? []).map(tag => String(tag).trim()).filter(tag => tag.length > 0).join(" ").toLowerCase()
                if (landed && asked.length > 0 && !asked.startsWith("tag:"))
                    root._motionBgsTagOf[asked] = landed[1]
                body = body.substring(0, urlIdx)
            }
        }

        if (httpStatus === 429) {
            if (root._currentSearchProvider === "wallhaven") root.rateLimitedUntilMs = Date.now() + 30000
            newResponse.message = Translation.tr("%1 rate limit reached. Wait a moment and try again.").arg(root.providerName(root._currentSearchProvider))
            newResponse.failed = true
            root._appendResponse(newResponse)
            root.responseFinished()
            root._currentSearchResponse = null
            root._processPendingSearch()
            return
        }
        // Past the last page the HTML catalogs answer 404 and WordPress's API 400.
        if (["motionbgs", "moewalls", "lw4f"].includes(root._currentSearchProvider)
                && (httpStatus === 404 || (httpStatus === 400 && root._currentSearchProvider === "lw4f"))
                && (newResponse.page || 1) > 1) {
            newResponse.message = Translation.tr("No more results for this search.")
            root._appendResponse(newResponse)
            root.responseFinished()
            root._currentSearchResponse = null
            root._processPendingSearch()
            return
        }
        if (httpStatus > 0 && httpStatus !== 200) {
            _log("[Wallhaven] HTTP", httpStatus)
            newResponse.failed = true
            if (httpStatus === 401 && root._currentSearchProvider === "wallhaven")
                newResponse.message = Translation.tr("Wallhaven rejected your API key. Check the key in settings and that your account allows NSFW.")
            else if ([502, 503, 504].includes(httpStatus))
                newResponse.message = Translation.tr("%1 is temporarily unavailable (HTTP %2).")
                    .arg(root.providerName(root._currentSearchProvider)).arg(httpStatus)
            else
                newResponse.message = Translation.tr("%1 request failed (HTTP %2).")
                    .arg(root.providerName(root._currentSearchProvider)).arg(httpStatus)
            root._appendResponse(newResponse)
            root.responseFinished()
            root._currentSearchResponse = null
            root._processPendingSearch()
            return
        }

        try {
            let images = []
            if (root._currentSearchProvider === "wallhaven") {
                var payload = JSON.parse(body)
                if (payload && payload.error) {
                    const apiError = String(payload.error)
                    newResponse.message = apiError.toLowerCase().includes("unauthor")
                        ? Translation.tr("Wallhaven rejected your API key. Check the key in settings and that your account allows NSFW.")
                        : Translation.tr("Wallhaven API error: %1").arg(apiError)
                    newResponse.failed = true
                    console.log("[Wallhaven] API error:", apiError)
                    root._appendResponse(newResponse)
                    root.responseFinished()
                    root._currentSearchResponse = null
                    root._processPendingSearch()
                    return
                }
                var list = payload.data || []
                newResponse.lastPage = Number(payload.meta?.last_page ?? 0)
                newResponse.total = Number(payload.meta?.total ?? 0)
                images = list.map(function(item) {
                    var path = item.path || ""
                    var thumbs = item.thumbs || {}
                    var preview = thumbs.small || thumbs.large || path
                    var sample = thumbs.large || path
                    var ratio = 1.0
                    if (item.ratio)
                        ratio = parseFloat(item.ratio)
                    else if (item.dimension_x && item.dimension_y)
                        ratio = item.dimension_x / item.dimension_y
                    var purity = item.purity || "sfw"
                    var isNsfw = purity !== "sfw"
                    var fileExt = path && path.indexOf(".") !== -1
                        ? path.split(".").pop() : ""
                    return {
                        "id": item.id,
                        "width": item.dimension_x,
                        "height": item.dimension_y,
                        "aspect_ratio": ratio,
                        "tags": "",
                        "rating": isNsfw ? "e" : "s",
                        "is_nsfw": isNsfw,
                        "md5": Qt.md5(path || item.id),
                        "preview_url": preview,
                        "sample_url": sample,
                        // The largest one that shows the picture's own shape: `large` is always cut to 16:9.
                        "thumb_url": ratio >= 1.5 && ratio <= 2 ? sample : thumbs.original || sample,
                        "file_url": path,
                        "file_ext": fileExt,
                        "source": item.url,
                        "page_url": item.url ?? "",
                        "origin_url": item.source ?? "",
                        "views": Number(item.views ?? 0),
                        "favorites": Number(item.favorites ?? 0),
                        "colors": Array.isArray(item.colors) ? item.colors : [],
                        "category": item.category ?? "",
                        "file_size": Number(item.file_size ?? 0),
                        "file_type": item.file_type ?? "",
                        "created_at": item.created_at ?? ""
                    }
                })
            } else if (root._currentSearchProvider === "commons") {
                const payload = JSON.parse(body)
                const pages = payload?.query?.pages ?? {}
                images = Object.keys(pages).map(key => pages[key]).map(pageData => {
                    const info = pageData?.imageinfo?.[0] ?? {}
                    const width = Number(info.width ?? 0)
                    const height = Number(info.height ?? 0)
                    const originalUrl = info.url ?? ""
                    const mime = info.mime ?? ""
                    const title = String(pageData?.title ?? "").replace(/^File:/, "")
                    return {
                        "id": String(pageData?.pageid ?? key),
                        "width": width,
                        "height": height,
                        "aspect_ratio": width > 0 && height > 0 ? width / height : 1.0,
                        "tags": title,
                        "rating": "s",
                        "is_nsfw": false,
                        "md5": Qt.md5("commons:" + String(pageData?.pageid ?? key)),
                        "preview_url": info.thumburl ?? originalUrl,
                        // Its originals run to tens of megabytes: a screen's width of it is enough to look at.
                        "sample_url": width > 1920 && /\/\d+px-/.test(info.thumburl ?? "") ? info.thumburl.replace(/\/\d+px-/, "/1920px-") : originalUrl,
                        "title": title.replace(/\.\w+$/, "").replace(/_/g, " "),
                        "file_url": originalUrl,
                        "file_ext": mime.includes("png") ? "png" : mime.includes("webp") ? "webp" : "jpg",
                        "source": info.descriptionurl ?? ("https://commons.wikimedia.org/wiki/" + encodeURIComponent(pageData?.title ?? ""))
                    }
                })
            } else if (root._currentSearchProvider === "motionbgs") {
                images = root._parseMotionBgs(body)
            } else if (Sources.supports(root._currentSearchProvider)) {
                images = Sources.parse(root._currentSearchProvider, body)
                    .map(image => Object.assign(image, { "md5": Qt.md5(image.md5) }))
            } else if (root._currentSearchProvider === "picsum") {
                const payload = JSON.parse(body)
                const fit = root._currentSearchFitProfile
                const fitToMonitor = fit?.mode !== "any" && fit?.width > 0 && fit?.height > 0
                images = (Array.isArray(payload) ? payload : []).map(item => {
                    const originalWidth = Number(item.width ?? 0)
                    const originalHeight = Number(item.height ?? 0)
                    const id = String(item.id ?? "")
                    const targetWidth = fitToMonitor ? Math.round(fit.width) : originalWidth
                    const targetHeight = fitToMonitor ? Math.round(fit.height) : originalHeight
                    const targetAspect = targetWidth > 0 && targetHeight > 0
                        ? targetWidth / targetHeight : 1.0
                    const previewWidth = 720
                    const previewHeight = Math.max(240, Math.round(previewWidth / targetAspect))
                    const fittedUrl = fitToMonitor
                        ? "https://picsum.photos/id/" + id + "/" + targetWidth + "/" + targetHeight
                        : (item.download_url ?? "")
                    return {
                        "id": id,
                        "width": targetWidth,
                        "height": targetHeight,
                        "aspect_ratio": targetAspect,
                        "tags": item.author ?? "",
                        "rating": "s",
                        "is_nsfw": false,
                        "md5": Qt.md5("picsum:" + id + ":" + targetWidth + "x" + targetHeight),
                        "preview_url": "https://picsum.photos/id/" + id + "/" + previewWidth + "/" + previewHeight,
                        "sample_url": fittedUrl,
                        "file_url": fittedUrl,
                        "file_ext": "jpg",
                        "source": item.url ?? "https://picsum.photos"
                    }
                })
            } else {
                const provider = Booru.providers[root._currentSearchProvider]
                const payload = provider?.manualParseFunc
                    ? provider.manualParseFunc(body) : JSON.parse(body)
                images = provider?.manualParseFunc
                    ? payload : (provider?.mapFunc ? provider.mapFunc(payload) : [])
            }
            images = root._filterImagesForFit(images, root._currentSearchFitProfile)
            newResponse.images = images
            if (images.length > 0)
                newResponse.message = ""
            else if ((newResponse.page || 1) > 1)
                newResponse.message = Translation.tr("No more results for this search.")
            else
                newResponse.message = Translation.tr("No wallpapers found for these tags and filters.")
        } catch (e) {
            console.log("[Wallhaven] Failed to parse response:", e)
            newResponse.message = failMessage
            newResponse.failed = true
        }

        root._appendResponse(newResponse)
        root.responseFinished()
        root._currentSearchResponse = null
        root._processPendingSearch()
    }

    function _filterImagesForFit(images, fitProfile) {
        const fit = fitProfile ?? root.activeFitProfile
        if (!Array.isArray(images) || fit?.mode === "any")
            return images ?? []

        const targetAspect = Number(fit?.aspect ?? 0)
        if (!(targetAspect > 0))
            return images

        const strictResolution = fit?.mode === "native"
        const minimumScale = strictResolution ? 1.0 : 0.70
        const minimumWidth = Math.max(0, Number(fit?.width ?? 0) * minimumScale)
        const minimumHeight = Math.max(0, Number(fit?.height ?? 0) * minimumScale)
        const aspectTolerance = root._currentSearchProvider === "commons"
            ? 0.16 : (fit?.mode === "aspect" ? 0.10 : 0.13)

        return images.filter(image => {
            const width = Number(image?.width ?? 0)
            const height = Number(image?.height ?? 0)
            const aspect = Number(image?.aspect_ratio ?? (width > 0 && height > 0 ? width / height : 0))
            if (!(aspect > 0) || Math.abs(aspect / targetAspect - 1) > aspectTolerance)
                return false
            if (fit?.mode === "aspect")
                return true
            return width >= minimumWidth && height >= minimumHeight
        })
    }

    function _processPendingSearch(): void {
        root.nowMs = Date.now()
        if (root.pendingSearch) {
            const next = root.pendingSearch
            if (root.isRateLimited && next.provider === "wallhaven")
                return
            root.pendingSearch = null
            Qt.callLater(() => root.makeRequest(next.tags, next.nsfw, next.limit,
                next.page, next.category, next.generation, next.provider, next.fitProfile, next.sorting))
        }
    }

    readonly property var wallhavenExclusions: ["-bikini", "-swimwear", "-lingerie", "-underwear", "-cleavage", "-ecchi",
        "-panties", "-ass", "-boobs", "-nude"]
    readonly property var suggestivePattern: /(^|[\s_,.-])(bikinis?|swimsuits?|swimwear|lingerie|panties|pantsu|underwear|bra|cleavage|breasts?|boobs?|nipples?|nude|naked|topless|bottomless|ecchi|thong|sideboob|underboob|see[_-]through|bunny[_ ]girl|undressing|towel|onsen|bathing|ass|butt|sexy|seductive|lewd|erotic|sensual|thigh[_-]?highs?|zettai[_ ]ryouiki|panty[_-]?hose|garters?|leotard|bunny[_ ]?girls?|(skirt|shirt|dress)[_ ]lift|open[_ ](shirt|clothes|dress)|no[_ ]?(bra|pan|panties)|skin[_ ]?tight|torn[_ ]clothes|spread[_ ]legs|bondage|fishnets?|loli|beach[_ -]babe)([\s_,.-]|$)/i
    // Tags that say it on the boards, and are ordinary words in a title elsewhere.
    readonly property var boardPattern: /(^|\s)(barefoot|feet|heels|wet|bed|bath|bathtub|shower|navel|flat_chest|bodysuit|sweat|tattoo)(\s|$)/i
    function suggestiveImage(provider: string, image): bool {
        return (["konachan", "yandere", "danbooru", "safebooru"].includes(provider) && root.boardPattern.test(String(image?.tags ?? "")))
            || Sources.unsure(provider, String(image?.title ?? "") + " " + String(image?.slug ?? ""))
            || root.suggestivePattern.test(String(image?.tags ?? "") + " " + String(image?.title ?? "") + " " + String(image?.slug ?? ""))
    }
    // What to look at in a catalog before typing anything. DesktopHut opens on the first; the others open on their best.
    function subjects(provider: string): var {
        const live = root.isLive(provider)
        const tagged = (label, word) => ({ label: label, tags: [live ? "tag:" + word.replace(/ /g, "-") : word] })
        const list = [
            tagged(Translation.tr("Landscape"), "landscape"), tagged(Translation.tr("City"), "city"),
            tagged(Translation.tr("Night"), "night")
        ]
        if (!live && provider !== "wallhaven") return list.concat([tagged(Translation.tr("Sky"), "sky")])
        const more = [
            tagged(Translation.tr("Nature"), "nature"), tagged(Translation.tr("Rain"), "rain"), tagged(Translation.tr("Forest"), "forest"),
            tagged(Translation.tr("Cyberpunk"), "cyberpunk"), tagged(Translation.tr("Pixel art"), provider === "desktophut" || !live ? "pixel art" : "pixel"),
            tagged(Translation.tr("Abstract"), "abstract")
        ]
        return provider === "desktophut" ? list.concat(more) : [tagged(Translation.tr("Anime"), "anime")].concat(list, more)
    }
    // Pages overlap when a catalog adds posts between two requests: each wallpaper shows once.
    function safeImages(provider: string, suggestive: bool): var {
        const seen = new Set()
        return (root.responses ?? []).filter(response => response && response.provider === provider)
            .reduce((all, response) => all.concat((response.images ?? []).filter(image => {
                if (!image || image.is_nsfw || !image.file_url || (!suggestive && root.suggestiveImage(provider, image)))
                    return false
                const id = String(image.id ?? image.file_url)
                if (seen.has(id))
                    return false
                seen.add(id)
                return true
            })), [])
    }

    property string fetchingKey: ""
    property real fetchProgress: 0
    signal fetched(string key, string path)
    signal fetchFailed(string key)

    function fetchPath(entry, sharp: bool): string {
        const clean = text => String(text ?? "").replace(/[^A-Za-z0-9._-]/g, "").replace(/^\.+/, "")
        const ext = clean(String(entry.ext || String(entry.file ?? "").split("?")[0].split(".").pop() || "jpg").toLowerCase()) || "jpg"
        // Loops keep MotionBGs' old names, so a download from before is still found.
        const name = entry.video === true
            ? clean(root.isLive(entry.provider) ? entry.provider : "motionbgs") + "-" + clean(entry.slug || entry.id) + (sharp ? "-4k" : "") + (ext === "webm" ? ".webm" : ".mp4")
            : clean(entry.provider + "-" + entry.id) + "." + ext
        return String(Directories.booruDownloads).replace(/\/+$/, "") + "/" + name
    }
    function fetch(entry, sharp: bool): void {
        if (!entry?.file || root.fetchingKey.length > 0)
            return
        const useSharp = sharp && entry.video === true && String(entry.file4k ?? "").length > 0
        root.fetchingKey = String(entry.key ?? "")
        root.fetchProgress = 0
        root.fetchCheck.path = root.fetchPath(entry, useSharp)
        root.fetchCheck.url = useSharp ? String(entry.file4k) : String(entry.file)
        // MoeWalls signs each download on the wallpaper's page: that page is read first, then sent as the referrer.
        root.fetchCheck.video = entry.video === true
        root.fetchCheck.page = (entry.provider === "moewalls" && /^https:\/\/moewalls\.com\//.test(String(entry.file)))
            || (entry.provider === "desktophut" && /^https:\/\/www\.desktophut\.com\/[\w-]+$/.test(String(entry.file))) ? String(entry.file) : ""
        root.fetchCheck.running = true
    }
    function _fetchDone(path: string): void {
        const key = root.fetchingKey
        root.fetchingKey = ""
        root.fetchProgress = 0
        if (path.length > 0) {
            Wallpapers.favoriteLanded(key, path)
            root.fetched(key, path)
        } else {
            root.fetchFailed(key)
        }
    }
    function _fetchStart(url: string, referer: string): void {
        const command = ["curl", "-fL", "-#", "--proto", "=https", "--max-filesize", "209715200", "--create-dirs", "-A", url.startsWith("https://cdn.donmai.us/") ? root.catalogUserAgent : root.defaultUserAgent]
        if (referer.length > 0)
            command.push("-e", referer)
        command.push("-o", root.fetchCheck.path + ".part", url)
        root.fetchGet.command = command
        root.fetchGet.running = true
    }
    property Process fetchCheck: Process {
        property string path: ""
        property string url: ""
        property string page: ""
        property bool video: false
        command: ["stat", "-c", "%s", root.fetchCheck.path]
        stdout: StdioCollector {
            onStreamFinished: {
                if (Number(text.trim()) > 0) {
                    root._fetchDone(root.fetchCheck.path)
                    return
                }
                if (root.fetchCheck.page.length > 0) {
                    root.fetchPage.command = root._curlGetArgs(20).concat(["-L", "--proto", "=https",
                        "-H", "User-Agent: " + root.defaultUserAgent, root.fetchCheck.page])
                    root.fetchPage.running = true
                    return
                }
                root._fetchStart(root.fetchCheck.url, "")
            }
        }
    }
    property Process fetchPage: Process {
        stdout: StdioCollector {
            onStreamFinished: {
                const link = root.fetchCheck.page.startsWith("https://www.desktophut.com/") ? Sources.desktopMovie(text) : Sources.moeWallsDownload(text)
                if (link.length === 0) {
                    console.warn("[Wallhaven] No download link on", root.fetchCheck.page)
                    root._fetchDone("")
                    return
                }
                root._fetchStart(link, root.fetchCheck.page)
            }
        }
    }
    property Process fetchGet: Process {
        stderr: SplitParser {
            splitMarker: "\r"
            onRead: line => {
                const found = /([0-9.]+)%\s*$/.exec(line)
                if (found) root.fetchProgress = Math.min(1, Number(found[1]) / 100)
            }
        }
        onExited: exitCode => {
            if (exitCode !== 0) {
                root.fetchClean.command = ["rm", "-f", root.fetchCheck.path + ".part"]
                root.fetchClean.running = true
                root._fetchDone("")
                return
            }
            if (root.fetchCheck.video) {
                root.fetchSniff.command = ["head", "-c", "16", root.fetchCheck.path + ".part"]
                root.fetchSniff.running = true
                return
            }
            root._fetchLand()
        }
    }
    function _fetchLand(): void {
        root.fetchLand.command = ["mv", "-f", root.fetchCheck.path + ".part", root.fetchCheck.path]
        root.fetchLand.running = true
    }
    // A catalog that loses a file answers with a page, not an error: only a real MP4 or WebM lands as a loop.
    property Process fetchSniff: Process {
        stdout: StdioCollector {
            onStreamFinished: {
                if (/ftyp/.test(text) || text.charCodeAt(0) === 0x1A) {
                    root._fetchLand()
                    return
                }
                console.warn("[Wallhaven] Download is not a video:", root.fetchCheck.url)
                root.fetchClean.command = ["rm", "-f", root.fetchCheck.path + ".part"]
                root.fetchClean.running = true
                root._fetchDone("")
            }
        }
    }
    property Process fetchLand: Process {
        onExited: exitCode => root._fetchDone(exitCode === 0 ? root.fetchCheck.path : "")
    }
    property Process fetchClean: Process {}
}
