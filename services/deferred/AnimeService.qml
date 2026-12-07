pragma Singleton
pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io
import qs.modules.common
import "root:"
import qs.services

/**
 * AnimeService - AniList GraphQL API
 * Provides anime schedule, seasonal anime, and top airing
 * API Docs: https://anilist.github.io/ApiV2-GraphQL-Docs/
 */
Singleton {
    id: root

    readonly property string apiUrl: "https://graphql.anilist.co"
    
    property var schedule: []
    property var seasonalAnime: []
    property var topAiring: []
    property string currentDay: Qt.locale("C").toString(new Date(), "dddd").toLowerCase()
    
    // Season selection for Seasonal tab
    property string selectedSeason: getCurrentSeason()
    property int selectedYear: new Date().getFullYear()
    readonly property var seasons: ["WINTER", "SPRING", "SUMMER", "FALL"]
    
    function getCurrentSeason(): string {
        const month = new Date().getMonth()
        return month < 3 ? "WINTER" : month < 6 ? "SPRING" : month < 9 ? "SUMMER" : "FALL"
    }
    
    function getSeasonDisplayName(season: string): string {
        const names = { "WINTER": "Winter", "SPRING": "Spring", "SUMMER": "Summer", "FALL": "Fall" }
        return names[season] ?? season
    }
    
    function nextSeason(): void {
        const idx = seasons.indexOf(selectedSeason)
        if (idx === 3) {
            selectedSeason = seasons[0]
            selectedYear++
        } else {
            selectedSeason = seasons[idx + 1]
        }
        invalidateSeasonalCache()
        fetchSeasonalAnime()
    }
    
    function prevSeason(): void {
        const idx = seasons.indexOf(selectedSeason)
        if (idx === 0) {
            selectedSeason = seasons[3]
            selectedYear--
        } else {
            selectedSeason = seasons[idx - 1]
        }
        invalidateSeasonalCache()
        fetchSeasonalAnime()
    }
    
    function invalidateTopCache(): void {
        const timestamps = _cacheTimestamps
        delete timestamps["top_airing"]
        _cacheTimestamps = timestamps
        topAiring = []
    }

    function invalidateSeasonalCache(): void {
        const timestamps = _cacheTimestamps
        delete timestamps["seasonal"]
        _cacheTimestamps = timestamps
        seasonalAnime = []
    }
    
    property bool loadingSchedule: false
    property bool loadingSeasonal: false
    property bool loadingTop: false
    property bool loading: loadingSchedule || loadingSeasonal || loadingTop
    property string lastError: ""

    // Never hand an unbounded remote cover to Qt's shared pixmap decoder.
    // One worker serves all cards/bubbles; pending and failed covers use a
    // placeholder, and successful ones are small, locally decoded PNGs.
    property var _coverSources: ({})
    property var _coverQueue: []
    property string _coverActive: ""
    function coverSource(url: string): string {
        if (!url || !url.startsWith("https://")) return ""
        if (Object.prototype.hasOwnProperty.call(root._coverSources, url))
            return root._coverSources[url]
        Qt.callLater(() => root._requestCover(url))
        return ""
    }
    function _requestCover(url: string): void {
        if (Object.prototype.hasOwnProperty.call(root._coverSources, url)
            || root._coverActive === url || root._coverQueue.includes(url)
            || root._coverQueue.length >= 64) return
        root._coverQueue.push(url)
        root._nextCover()
    }
    function _nextCover(): void {
        if (coverWorker.running || root._coverActive || !root._coverQueue.length) return
        root._coverActive = root._coverQueue.shift()
        coverWorker.command = ["bash", Directories.scriptPath + "/thumbnails/anime-cover.sh",
            root._coverActive, Directories.cachePath + "/anime-covers-v1"]
        coverWorker.running = true
    }
    Process {
        id: coverWorker
        stdout: StdioCollector { id: coverOutput }
        onExited: code => {
            const url = root._coverActive
            const path = coverOutput.text.trim()
            const sources = Object.assign({}, root._coverSources)
            sources[url] = code === 0 && path.startsWith(Directories.cachePath + "/anime-covers-v1/") && path.endsWith(".png")
                ? Qt.resolvedUrl("file://" + path).toString() : ""
            root._coverSources = sources
            root._coverActive = ""
            Qt.callLater(root._nextCover)
        }
    }

    
    property var _cacheTimestamps: ({})
    property var _scheduleCache: ({})
    readonly property int cacheValidityMs: 10 * 60 * 1000
    
    // Day to AniList weekday number (1=Monday, 7=Sunday)
    readonly property var _dayToNum: ({
        "monday": 1, "tuesday": 2, "wednesday": 3, "thursday": 4,
        "friday": 5, "saturday": 6, "sunday": 7
    })
    
    function _graphql(query, variables, callback) {
        const xhr = new XMLHttpRequest()
        xhr.onreadystatechange = function() {
            if (xhr.readyState === XMLHttpRequest.DONE) {
                let response = null
                if (xhr.responseText.length > 0) {
                    try {
                        response = JSON.parse(xhr.responseText)
                    } catch (e) {
                        if (xhr.status === 200) {
                            callback(null, "Parse error: " + e.message)
                            return
                        }
                    }
                }

                if (xhr.status === 200) {
                    if (response?.errors) {
                        callback(null, response.errors[0].message)
                    } else {
                        callback(response?.data ?? null, null)
                    }
                } else if (xhr.status === 429) {
                    root.lastError = "Rate limited, retrying..."
                    root._retryQueue.push(() => root._graphql(query, variables, callback))
                    retryTimer.restart()
                } else {
                    const apiError = response?.errors?.[0]?.message ?? response?.message ?? ""
                    callback(null, apiError.length > 0 ? apiError : "HTTP " + xhr.status)
                }
            }
        }
        xhr.open("POST", root.apiUrl)
        xhr.setRequestHeader("Content-Type", "application/json")
        xhr.setRequestHeader("Accept", "application/json")
        xhr.send(JSON.stringify({ query, variables }))
    }
    
    property var _retryQueue: []
    Timer {
        id: retryTimer
        interval: 2000
        onTriggered: {
            const queue = root._retryQueue
            root._retryQueue = []
            queue.forEach(fn => fn())
        }
    }

    // What was asked while offline, fetched again once the connection is back.
    property var _pendingOffline: ({})
    function _deferIfOffline(kind, arg): bool {
        if (Network.online) return false
        const pending = root._pendingOffline
        pending[kind] = arg ?? true
        root._pendingOffline = pending
        return true
    }
    Connections {
        target: Network
        function onOnlineChanged() {
            if (!Network.online) return
            const pending = root._pendingOffline
            root._pendingOffline = {}
            if (pending.schedule !== undefined) root.fetchSchedule(pending.schedule)
            if (pending.seasonal) root.fetchSeasonalAnime()
            if (pending.top) root.fetchTopAiring()
        }
    }

    function findCover(title: string, callback): void {
        const query = "query ($search: String) { Media(search: $search, type: ANIME) { coverImage { large } } }"
        root._graphql(query, { search: title }, (data, error) => callback(error ? "" : String(data?.Media?.coverImage?.large ?? "")))
    }

    function _isCacheValid(key) {
        const timestamp = root._cacheTimestamps[key]
        return timestamp && (Date.now() - timestamp) < root.cacheValidityMs
    }
    
    function _updateCache(key) {
        const timestamps = root._cacheTimestamps
        timestamps[key] = Date.now()
        root._cacheTimestamps = timestamps
    }
    
    function fetchSchedule(day) {
        const targetDay = day === "today" ? root.currentDay : day
        const cacheKey = "schedule_" + targetDay
        
        if (root._isCacheValid(cacheKey) && root._scheduleCache[targetDay]) {
            root.schedule = root._scheduleCache[targetDay]
            return
        }
        if (root._deferIfOffline("schedule", day)) {
            if (root._scheduleCache[targetDay]) root.schedule = root._scheduleCache[targetDay]
            return
        }
        
        root.loadingSchedule = true
        root.lastError = ""
        
        const dayNum = root._dayToNum[targetDay] ?? 1
        const isAdult = Config.options?.animeSchedule?.showNsfw ?? false
        
        // Get current airing anime that air on this day
        const query = `
            query ($day: Int, $isAdult: Boolean) {
                Page(perPage: 25) {
                    airingSchedules(airingAt_greater: 0, sort: TIME, notYetAired: false) {
                        media {
                            id
                            title { romaji english native }
                            coverImage { large medium }
                            averageScore
                            episodes
                            status
                            genres
                            studios(isMain: true) { nodes { name } }
                            source
                            format
                            season
                            seasonYear
                            nextAiringEpisode { airingAt episode }
                            siteUrl
                            isAdult
                        }
                        airingAt
                        episode
                    }
                }
            }
        `
        
        // Alternative: fetch currently airing anime and filter by broadcast day
        const scheduleQuery = `
            query ($isAdult: Boolean) {
                Page(perPage: 50) {
                    media(status: RELEASING, type: ANIME, isAdult: $isAdult, sort: POPULARITY_DESC) {
                        id
                        title { romaji english native }
                        coverImage { large medium }
                        averageScore
                        episodes
                        status
                        genres
                        studios(isMain: true) { nodes { name } }
                        source
                        format
                        season
                        seasonYear
                        nextAiringEpisode { airingAt episode }
                        siteUrl
                        isAdult
                    }
                }
            }
        `
        
        root._graphql(scheduleQuery, { isAdult }, (data, error) => {
            root.loadingSchedule = false
            if (error) {
                root.lastError = error
                return
            }
            
            const now = Date.now() / 1000
            const filtered = (data.Page?.media ?? []).filter(anime => {
                if (!anime.nextAiringEpisode) return false
                const airingDate = new Date(anime.nextAiringEpisode.airingAt * 1000)
                const airingDay = ["sunday", "monday", "tuesday", "wednesday", "thursday", "friday", "saturday"][airingDate.getDay()]
                return airingDay === targetDay
            })
            
            const normalized = filtered.map(anime => root._normalizeAnime(anime))
            root._scheduleCache[targetDay] = normalized
            root.schedule = normalized
            root._updateCache(cacheKey)
        })
    }
    
    function fetchSeasonalAnime() {
        const cacheKey = "seasonal_" + selectedSeason + "_" + selectedYear
        if (root._isCacheValid(cacheKey) && root.seasonalAnime.length > 0) return
        if (root._deferIfOffline("seasonal")) return
        
        root.loadingSeasonal = true
        root.lastError = ""
        
        const season = selectedSeason
        const year = selectedYear
        const isAdult = Config.options?.animeSchedule?.showNsfw ?? false
        
        const query = `
            query ($season: MediaSeason, $year: Int, $isAdult: Boolean) {
                Page(perPage: 25) {
                    media(season: $season, seasonYear: $year, type: ANIME, isAdult: $isAdult, sort: POPULARITY_DESC) {
                        id
                        title { romaji english native }
                        coverImage { large medium }
                        averageScore
                        episodes
                        status
                        genres
                        studios(isMain: true) { nodes { name } }
                        source
                        format
                        season
                        seasonYear
                        nextAiringEpisode { airingAt episode }
                        siteUrl
                        isAdult
                    }
                }
            }
        `
        
        root._graphql(query, { season, year, isAdult }, (data, error) => {
            root.loadingSeasonal = false
            if (error) {
                root.lastError = error
                return
            }
            root.seasonalAnime = (data.Page?.media ?? []).map(anime => root._normalizeAnime(anime))
            root._updateCache("seasonal_" + season + "_" + year)
        })
    }
    
    function fetchTopAiring() {
        const cacheKey = "top_airing"
        if (root._isCacheValid(cacheKey) && root.topAiring.length > 0) return
        if (root._deferIfOffline("top")) return
        
        root.loadingTop = true
        root.lastError = ""
        
        const isAdult = Config.options?.animeSchedule?.showNsfw ?? false
        
        const query = `
            query ($isAdult: Boolean) {
                Page(perPage: 25) {
                    media(status: RELEASING, type: ANIME, isAdult: $isAdult, sort: SCORE_DESC) {
                        id
                        title { romaji english native }
                        coverImage { large medium }
                        averageScore
                        episodes
                        status
                        genres
                        studios(isMain: true) { nodes { name } }
                        source
                        format
                        season
                        seasonYear
                        nextAiringEpisode { airingAt episode }
                        siteUrl
                        isAdult
                    }
                }
            }
        `
        
        root._graphql(query, { isAdult }, (data, error) => {
            root.loadingTop = false
            if (error) {
                root.lastError = error
                return
            }
            root.topAiring = (data.Page?.media ?? []).map(anime => root._normalizeAnime(anime))
            root._updateCache(cacheKey)
        })
    }
    
    function _normalizeAnime(anime) {
        const nextEp = anime.nextAiringEpisode
        let broadcast = ""
        if (nextEp?.airingAt) {
            const d = new Date(nextEp.airingAt * 1000)
            broadcast = Translation.locale.toString(d, "ddd hh:mm") + " (Ep " + nextEp.episode + ")"
        }
        
        return {
            id: anime.id,
            title: anime.title?.english ?? anime.title?.romaji ?? "",
            titleEnglish: anime.title?.english ?? anime.title?.romaji ?? "",
            titleRomaji: anime.title?.romaji ?? "",
            titleJapanese: anime.title?.native ?? "",
            image: anime.coverImage?.large ?? anime.coverImage?.medium ?? "",
            imageSmall: anime.coverImage?.medium ?? "",
            score: (anime.averageScore ?? 0) / 10,
            episodes: anime.episodes ?? "?",
            status: anime.status ?? "",
            airing: anime.status === "RELEASING",
            genres: anime.genres ?? [],
            studios: (anime.studios?.nodes ?? []).map(s => s.name),
            source: anime.source ?? "",
            type: anime.format ?? "TV",
            season: anime.season ?? "",
            year: anime.seasonYear ?? "",
            broadcast,
            airingAt: Number(nextEp?.airingAt ?? 0),
            nextEpisode: Number(nextEp?.episode ?? 0),
            url: anime.siteUrl ?? ("https://anilist.co/anime/" + anime.id)
        }
    }
    
    function refresh() {
        root._cacheTimestamps = {}
        root._scheduleCache = {}
        root.fetchSchedule("today")
    }
    
    function getDayName(day) {
        const days = {
            "monday": "Monday", "tuesday": "Tuesday", "wednesday": "Wednesday",
            "thursday": "Thursday", "friday": "Friday", "saturday": "Saturday", "sunday": "Sunday"
        }
        return days[day] ?? day
    }
    
    function formatBroadcast(broadcast) {
        return broadcast ?? ""
    }
    
    Component.onCompleted: {
        if (Config.options?.animeSchedule?.enable) {
            Qt.callLater(() => root.fetchSchedule("today"))
        }
    }
}
