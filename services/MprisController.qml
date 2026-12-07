pragma Singleton
pragma ComponentBehavior: Bound

import QtQml.Models
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Mpris
import Quickshell.Services.Pipewire
import qs
import qs.modules.common
import qs.modules.common.functions

Singleton {
	id: root;
	
	// Raw filtered players - updated imperatively to avoid constant re-evaluation
	property list<MprisPlayer> players: []
	// Display players with YtMusic duplicate filtering - USE THIS IN UI WIDGETS.
	// Kept imperative as well: metadata changes can re-evaluate duplicate
	// filtering without changing player identity, and a fresh array here makes
	// Repeater-based popups destroy/recreate delegates mid-track transition.
	property list<MprisPlayer> displayPlayers: []
	readonly property list<MprisPlayer> selectablePlayers: (displayPlayers?.length ?? 0) > 0 ? displayPlayers : players
	
	// Quickshell reads Position from D-Bus only on a track or playback change or a Seeked signal and
	// extrapolates in between. Browsers skip Seeked for some in-page seeks, so the shown time drifts
	// until the next track. While a player plays, its real Position is read every few seconds: qs-rs
	// takes it as the position itself (syncPosition); on Quickshell (aarch64) busctl reads it and a drift
	// past 1.5 s becomes an offset that positionOf() applies. Nothing is ever seeked.
	property var positionOffsets: ({})
	function positionOf(player): real {
		if (!player) return 0
		const offset = Number(root.positionOffsets[player.dbusName ?? ""] ?? 0)
		const length = root.lengthOf(player)
		const at = Number(player.position ?? 0) + offset
		return Math.max(0, length > 0 ? Math.min(length, at) : at)
	}
	// Without mpris:length Quickshell's length() returns the position (lengthSupported false). After a
	// seek Firefox republishes Metadata without it until the page sends it again, so a 25 minute video
	// "lasted" as long as the point you jumped to. The last real length of the same track stands in;
	// with none, the length is unknown (0), never the position.
	property var knownLengths: ({})
	function _rememberLength(player): void {
		if (!player || !player.lengthSupported || Number(player.length ?? 0) <= 0) return
		const name = player.dbusName ?? ""
		const entry = { title: root.titleOf(player), length: Number(player.length) }
		const known = root.knownLengths[name]
		if (known && known.title === entry.title && known.length === entry.length) return
		const next = Object.assign({}, root.knownLengths)
		next[name] = entry
		root.knownLengths = next
	}
	function lengthOf(player): real {
		if (!player || root.isLive(player)) return 0
		if (player.lengthSupported) return Number(player.length ?? 0)
		const known = root.knownLengths[player.dbusName ?? ""]
		return known && known.title === root.titleOf(player) ? known.length : 0
	}

	// A live stream (a radio through mpv, a live video) has no end, yet its player publishes a length that grows with
	// the position (mpv: what it has buffered), so a timeline drawn from it slides back and forth. A length that grew
	// twice under the same stream is live until it falls (another file) or the stream changes; it then has no length.
	property var liveNames: ({})
	property var _lengthTrail: ({})
	function isLive(player): bool { return !!player && root.liveNames[player.dbusName ?? ""] === true }
	function _noteLength(player): void {
		const name = player?.dbusName ?? ""
		if (!name.length) return
		const key = String(player.metadata?.["xesam:url"] ?? "") || String(player.trackTitle ?? "")
		const length = player.lengthSupported ? Number(player.length ?? 0) : 0
		const was = root._lengthTrail[name]
		const grew = !was || was.key !== key || length < was.length - 1 || length <= 0 ? 0
			: length > was.length + 0.5 ? was.grew + 1 : was.grew
		root._lengthTrail[name] = { key: key, length: length, grew: grew }
		const live = grew >= 2
		if (live === root.isLive(player)) return
		const next = Object.assign({}, root.liveNames)
		if (live) next[name] = true
		else delete next[name]
		root.liveNames = next
	}

	// YouTube plays the thumbnail a pointer rests on, and that preview sets the page's media session: the browser then
	// publishes the preview's title, artist and art while its URL, length and position stay the page video's. A
	// /watch?v=ID page has one title, so for such a page the first title (or the one the tab itself shows) is held, and
	// another title under the same ID is a preview. Every surface reads a track through titleOf/artistOf/artUrlOf.
	property var pageTracks: ({})
	function _pageVideoId(player): string {
		if (!player || !root._isBrowserPlayer(player)) return ""
		const url = String(player.metadata?.["xesam:url"] ?? "")
		return root._isYoutubeUrl(url) && !/music\.youtube\.com/i.test(url) ? root._extractYoutubeVideoId(url) : ""
	}
	function _tabShows(title: string): bool {
		const wanted = root._normTitle(title)
		if (!wanted.length || !CompositorService.isNiri) return false
		for (const win of (NiriService.windows ?? [])) {
			const shown = root._normTitle(win?.title)
			if (shown.includes(wanted + " - youtube")) return true
		}
		return false
	}
	function _notePageTrack(player): void {
		const name = player?.dbusName ?? ""
		if (!name.length) return
		const id = root._pageVideoId(player)
		const entry = root.pageTracks[name]
		const title = String(player.trackTitle ?? "")
		// Home, search or a channel page plays no full video but the miniplayer (the page's own title) or previews.
		if (!id.length && entry && root._onYoutubeBrowsePage(player)) return
		if (!id.length || !title.length) {
			if (entry && !id.length) {
				const next = Object.assign({}, root.pageTracks)
				delete next[name]
				root.pageTracks = next
			}
			return
		}
		const same = entry && entry.id === id && entry.title === title
		const artist = String(player.trackArtist ?? "")
		const art = String(player.trackArtUrl ?? "")
		if (same && entry.artist === artist && entry.art === art) return
		// Same page, another title, and the tab does not show it: a hover preview. The page's own track stands.
		if (entry && entry.id === id && !same && !root._tabShows(title)) return
		const next = Object.assign({}, root.pageTracks)
		// First seen mid-preview (the shell started while a thumbnail played): the one YouTube tab on screen names the
		// page's video; its art is the video's own thumbnail and its artist unknown until the page speaks again.
		const tab = !entry || entry.id !== id ? root._youtubeTabTitle() : ""
		const shown = root._tabShows(title)
		// `sure`: the tab confirmed it. Unsure (no window list yet at startup) is checked again when the windows arrive.
		next[name] = tab.length && !shown ? { id: id, title: tab, artist: "", art: "", sure: true }
			: { id: id, title: title, artist: artist, art: art, sure: shown || (entry?.sure ?? false) && entry.id === id }
		root.pageTracks = next
	}
	function _confirmPageTracks(): void {
		for (const player of Mpris.players.values) {
			const name = player?.dbusName ?? ""
			const entry = root.pageTracks[name]
			if (!entry || entry.sure) continue
			if (root._tabShows(entry.title)) {
				const next = Object.assign({}, root.pageTracks)
				next[name] = Object.assign({}, entry, { sure: true })
				root.pageTracks = next
				continue
			}
			const tab = root._youtubeTabTitle()
			if (!tab.length || root._pageVideoId(player) !== entry.id) continue
			const own = root._tabShows(player.trackTitle)
			const next = Object.assign({}, root.pageTracks)
			next[name] = own ? { id: entry.id, title: String(player.trackTitle ?? ""), artist: String(player.trackArtist ?? ""), art: String(player.trackArtUrl ?? ""), sure: true }
				: { id: entry.id, title: tab, artist: "", art: "", sure: true }
			root.pageTracks = next
		}
	}
	function _youtubeTabTitle(): string {
		if (!CompositorService.isNiri) return ""
		const found = []
		for (const win of (NiriService.windows ?? [])) {
			const raw = String(win?.title ?? "")
			const at = raw.lastIndexOf(" - YouTube")
			if (at > 0) found.push(raw.slice(0, at).trim())
		}
		return found.length === 1 ? found[0] : ""
	}
	function _onYoutubeBrowsePage(player): bool {
		const url = String(player?.metadata?.["xesam:url"] ?? "")
		return root._isBrowserPlayer(player) && root._isYoutubeUrl(url) && !/music\.youtube\.com/i.test(url)
			&& root._extractYoutubeVideoId(url) === ""
	}
	function _heldTrack(player): var {
		const entry = root.pageTracks[player?.dbusName ?? ""]
		if (!entry || entry.title === String(player.trackTitle ?? "")) return null
		const id = root._pageVideoId(player)
		return id === entry.id || (id === "" && root._onYoutubeBrowsePage(player)) ? entry : null
	}
	function titleOf(player): string {
		if (!player) return ""
		const held = root._heldTrack(player)
		return held ? held.title : String(player.trackTitle ?? "")
	}
	function artistOf(player): string {
		if (!player) return ""
		const held = root._heldTrack(player)
		return held ? held.artist : String(player.trackArtist ?? "")
	}
	// A browser hands over YouTube's small thumbnail (Firefox: 336x188), which blurs on any cover larger than a chip.
	// The page video's own 1280x720 is asked for once per video and, where it exists, is that track's art everywhere.
	property var largeArt: ({})
	property var _largeArtAsked: ({})
	function _askLargeArt(id: string): void {
		if (root._largeArtAsked[id]) return
		root._largeArtAsked[id] = true
		const url = `https://i.ytimg.com/vi/${id}/hq720.jpg`
		const xhr = new XMLHttpRequest()
		xhr.onreadystatechange = () => {
			if (xhr.readyState !== XMLHttpRequest.DONE) return
			if (xhr.status !== 200) {
				// Offline is asked again on the next track change; a video with no large picture is not.
				if (xhr.status === 0) delete root._largeArtAsked[id]
				return
			}
			const known = Object.keys(root.largeArt).length < 64 ? Object.assign({}, root.largeArt) : {}
			known[id] = url
			root.largeArt = known
		}
		xhr.open("HEAD", url)
		xhr.send()
	}
	function artUrlOf(player): string {
		if (!player) return ""
		const video = root._pageVideoId(player)
		if (video.length > 0) {
			const large = root.largeArt[video] ?? ""
			if (large.length > 0) return large
			Qt.callLater(root._askLargeArt, video)
		}
		const held = root._heldTrack(player)
		return held ? held.art : String(player.trackArtUrl ?? "")
	}
	Connections {
		target: CompositorService.isNiri ? NiriService : null
		// A tab title that arrives after its metadata settles which title the page really plays.
		function onWindowsChanged(): void {
			root._confirmPageTracks()
			for (const player of Mpris.players.values)
				if (root._heldTrack(player) && root._tabShows(player.trackTitle)) root._notePageTrack(player)
		}
	}
	// A seek sets Quickshell's position itself; an offset measured before it would be added on top.
	function clearPositionOffset(player): void { root._setPositionOffset(player?.dbusName ?? "", 0) }
	function seek(player, seconds: real): void {
		if (!player) return
		root.clearPositionOffset(player)
		player.position = Math.max(0, seconds)
	}
	function _setPositionOffset(name: string, offset: real): void {
		if (Number(root.positionOffsets[name] ?? 0) === offset) return
		const next = Object.assign({}, root.positionOffsets)
		if (offset === 0) delete next[name]
		else next[name] = offset
		root.positionOffsets = next
	}
	Timer {
		interval: 3000
		repeat: true
		running: (root.activePlayer?.isPlaying ?? false) && !(root.activePlayer?.dbusName ?? "").includes("inir")
		onTriggered: {
			if (!root.activePlayer) return
			// qs-rs reads Position itself (one D-Bus Get, no process); busctl is for Quickshell.
			if (SystemInfo.runtimeHas(["mpris-sync-position"])) { root.activePlayer.syncPosition(); return }
			if (positionProbe.running) return
			positionProbe.player = root.activePlayer
			positionProbe.running = true
		}
	}
	// Quickshell re-reads Position itself on these, so an offset from before would now be wrong.
	Connections {
		target: root.activePlayer
		function onPlaybackStateChanged(): void { root._setPositionOffset(root.activePlayer?.dbusName ?? "", 0) }
		function onPostTrackChanged(): void { root._setPositionOffset(root.activePlayer?.dbusName ?? "", 0); root._noteLength(root.activePlayer) }
		function onLengthChanged(): void { root._noteLength(root.activePlayer); root._rememberLength(root.activePlayer) }
		function onLengthSupportedChanged(): void { root._rememberLength(root.activePlayer) }
	}
	Process {
		id: positionProbe
		property var player: null
		command: ["busctl", "--user", "get-property", positionProbe.player?.dbusName ?? "",
			"/org/mpris/MediaPlayer2", "org.mpris.MediaPlayer2.Player", "Position"]
		stdout: StdioCollector {
			onStreamFinished: {
				const player = positionProbe.player
				const match = /^x\s+(-?\d+)/.exec(text.trim())
				if (!player || !match) return
				const real = Number(match[1]) / 1000000
				const shown = Number(player.position ?? 0)
				const name = player.dbusName ?? ""
				// A page that stops publishing (an ad, a lost media session) reports 0 and no length
				// while it plays: that is not a position to correct toward.
				if (!player.lengthSupported || (real === 0 && shown > 2)) { root._setPositionOffset(name, 0); return }
				root._setPositionOffset(name, Math.abs(real - shown) > 1.5 ? real - shown : 0)
			}
		}
	}

	// Debounce timer for _rebuildPlayerList to coalesce rapid signal bursts
	Timer {
		id: _rebuildDebounce
		interval: 50
		repeat: false
		onTriggered: root._doRebuildPlayerList(false)
	}

	Timer {
		id: _emptyListGraceTimer
		interval: 1800
		repeat: false
		onTriggered: root._doRebuildPlayerList(true)
	}

	// Schedule a debounced rebuild
	function _rebuildPlayerList(): void {
		_rebuildDebounce.restart();
	}

	// Actual rebuild logic (called by debounce timer)
	function _doRebuildPlayerList(forceEmpty: bool): void {
		let newList = [];
		for (const player of Mpris.players.values) {
			if (isRealPlayer(player)) {
				newList.push(player);
			}
		}
		const allowEmpty = forceEmpty === true;
		if (!allowEmpty && newList.length === 0 && (displayPlayers?.length ?? 0) > 0) {
			_emptyListGraceTimer.restart();
			return;
		}
		if (newList.length > 0)
			_emptyListGraceTimer.stop();
		// Only reassign on real membership/order changes: a fresh array with the
		// same players cascades into displayPlayers and makes every Repeater-based
		// player UI destroy and recreate its delegates (visible flash on track
		// change, since title changes schedule rebuilds).
		if (!_samePlayerOrder(newList, players)) players = newList;

		const nextDisplayPlayers = _filterYtMusicDuplicates(newList);
		if (!_samePlayerOrder(nextDisplayPlayers, displayPlayers)) displayPlayers = nextDisplayPlayers;

		// Keep trackedPlayer consistent with filtered list
		if (trackedPlayer && !players.includes(trackedPlayer)) {
			_manualPlayerSelection = false;
			trackedPlayer = players[0] ?? null;
		}
	}

	function _samePlayerOrder(a, b): bool {
		if ((a?.length ?? 0) !== (b?.length ?? 0)) return false;
		for (let i = 0; i < a.length; i++) {
			if (a[i] !== b[i]) return false;
		}
		return true;
	}
	
	property MprisPlayer trackedPlayer: null;
	property bool _manualPlayerSelection: false;
	property var _streamMetadataById: ({})
	readonly property bool _nativeStreamMetadata: SystemInfo.runtimeHas(["pipewire-node-state"])
	property bool _streamMetadataPending: false
	function _streamMeta(node): var {
		if (!node) return undefined
		if (!root._nativeStreamMetadata) return root._streamMetadataById[Number(node.id ?? 0)]
		const props = node.properties ?? {}
		return { appName: props["application.name"] ?? "", appId: props["application.id"] ?? "",
			binary: props["application.process.binary"] ?? "", nodeName: props["node.name"] ?? "",
			mediaName: props["media.name"] ?? "", state: node.state ?? "" }
	}
	function _refreshStreamMetadata(): void {
		if (root._nativeStreamMetadata) return
		if ((Audio.outputAppNodes ?? []).length === 0) {
			root._streamMetadataPending = false
			_streamMetadataRefresh.stop()
			if (Object.keys(root._streamMetadataById).length > 0) root._streamMetadataById = ({})
			return
		}
		if (_streamMetadataProc.running) {
			root._streamMetadataPending = true
			return
		}
		root._streamMetadataPending = false
		_streamMetadataRefresh.restart()
	}

	Timer {
		id: _streamMetadataRefresh
		interval: 120
		repeat: false
		onTriggered: {
			if (root._nativeStreamMetadata || (Audio.outputAppNodes ?? []).length === 0) return
			if (_streamMetadataProc.running) root._streamMetadataPending = true
			else _streamMetadataProc.running = true
		}
	}

	Process {
		id: _streamMetadataProc
		command: ["pw-dump"]
		stdout: StdioCollector { id: _streamMetadataCollector }
		onExited: (exitCode, _exitStatus) => {
			if (root._streamMetadataPending) Qt.callLater(root._refreshStreamMetadata)
			if ((Audio.outputAppNodes ?? []).length === 0) return
			if (exitCode !== 0) return
			try {
				const data = JSON.parse(_streamMetadataCollector.text ?? "[]")
				const liveIds = new Set((Audio.outputAppNodes ?? []).map(node => Number(node.id)))
				const next = {}
				for (const item of data) {
					if (item?.type !== "PipeWire:Interface:Node") continue
					const props = item?.info?.props ?? {}
					if (props["media.class"] !== "Stream/Output/Audio") continue
					const id = Number(item?.id ?? 0)
					if (!Number.isFinite(id) || id <= 0 || !liveIds.has(id)) continue
					next[id] = {
						appName: props["application.name"] ?? "",
						appId: props["application.id"] ?? "",
						binary: props["application.process.binary"] ?? "",
						nodeName: props["node.name"] ?? "",
						mediaName: props["media.name"] ?? "",
						state: item?.info?.state ?? ""
					}
				}
				if (JSON.stringify(next) !== JSON.stringify(root._streamMetadataById)) root._streamMetadataById = next
			} catch (e) {
				console.warn("[MprisController] Failed to parse PipeWire stream metadata:", e)
			}
		}
	}

	Connections {
		target: Audio
		function onOutputAppNodesChanged(): void { root._refreshStreamMetadata() }
	}
	
	// Reactive counter that forces re-evaluation when any player's state changes
	property int _playbackStateVersion: 0
	
	// Grace period tracking - keeps players visible during track transitions
	property var _playerGrace: ({})  // dbusName -> timestamp
	
	// Prioritize manual selection, then playing players over paused ones
	// Uses _playbackStateVersion to force activePlayer re-evaluation on state changes
	property MprisPlayer activePlayer: {
		// Touch version to create dependency
		const _ = _playbackStateVersion;
		const visiblePlayers = displayPlayers ?? [];
		// Only consider tracked if it survived display filtering
		const trackedVisible = visiblePlayers.includes(trackedPlayer) ? trackedPlayer : null;
		if (trackedVisible && (_manualPlayerSelection || trackedVisible.playbackState === MprisPlaybackState.Playing)) return trackedVisible;
		// Prefer the same deduped/art-capable player set used by popup surfaces
		for (let i = 0; i < visiblePlayers.length; i++) {
			if (visiblePlayers[i]?.playbackState === MprisPlaybackState.Playing) return visiblePlayers[i];
		}
		if (trackedVisible) return trackedVisible;
		if (visiblePlayers.length > 0) return visiblePlayers[0];

		// Raw fallback only for transient gaps while filtered players rebuild
		const trackedRaw = players.includes(trackedPlayer) ? trackedPlayer : null;
		if (trackedRaw && (_manualPlayerSelection || trackedRaw.playbackState === MprisPlaybackState.Playing)) return trackedRaw;
		for (let i = 0; i < players.length; i++) {
			if (players[i]?.playbackState === MprisPlaybackState.Playing) return players[i];
		}
		if (trackedRaw) return trackedRaw;
		return players[0] ?? null;
	}

	readonly property bool isYtMusicActive: {
		if (!(Config.options?.ytmusic?.enable ?? false)) return false;
		if (activePlayer) return _isYtMusicMpv(activePlayer);
		// Fallback only during transient gaps where activePlayer is momentarily null
		// while YtMusic is still playing/initializing.
		if (!YtMusic.currentVideoId) return false;
		return !!YtMusic.mpvPlayer || !!YtMusic.isPlaying;
	}
	
	property bool hasPlasmaIntegration: false
	property bool hasWtype: false
	Process {
		id: plasmaIntegrationCheckProc
		running: false
		command: ["bash", "-c", "command -v plasma-browser-integration-host >/dev/null; plasma=$?; command -v wtype >/dev/null; wtype=$?; exit $((plasma + wtype * 10))"]
		onExited: (exitCode) => {
			root.hasPlasmaIntegration = (exitCode % 10) === 0;
			root.hasWtype = Math.floor(exitCode / 10) === 0;
		}
	}

	Timer {
		id: plasmaCheckDefer
		interval: 1200
		repeat: false
		onTriggered: plasmaIntegrationCheckProc.running = true
	}

	Component.onCompleted: {
		root._refreshStreamMetadata()
		plasmaCheckDefer.start()
	}

	Connections {
		target: Config
		function onReadyChanged() {
			if (Config.ready) plasmaCheckDefer.start()
		}
	}
	
	// Check if player is in grace period (recently had valid metadata)
	function _isInGracePeriod(player): bool {
		const name = player?.dbusName ?? "";
		if (!name) return false;
		const graceTime = _playerGrace[name];
		if (!graceTime) return false;
		return (Date.now() - graceTime) < 2000; // 2 second grace period
	}
	
	// Update grace period for a player with valid metadata
	function _updateGrace(player): void {
		const name = player?.dbusName ?? "";
		if (!name) return;
		if (player.trackTitle || player.isPlaying) {
			let nextGrace = Object.assign({}, _playerGrace);
			nextGrace[name] = Date.now();
			_playerGrace = nextGrace;
		}
	}
	
	// Cache for mpv instance check to avoid repeated iteration
	property var _mpvInstanceCache: ({ hasMpvInstance: false, hasMpvBase: false })
	
	Connections {
		target: Config
		function onConfigChanged() {
			root._updateMpvCache();
			root._rebuildPlayerList();
		}
	}
	
	onHasPlasmaIntegrationChanged: {
		root._updateMpvCache();
		root._rebuildPlayerList();
	}
	
	Connections {
		target: YtMusic
		function onMpvPlayerChanged() {
			root._updateMpvCache();
			root._rebuildPlayerList();
		}
		function onCurrentVideoIdChanged() {
			root._rebuildPlayerList();
		}
		function onCurrentTitleChanged() {
			root._rebuildPlayerList();
		}
	}
	
	function _updateMpvCache(): void {
		let hasMpvInstance = false;
		let hasMpvBase = false;
		for (const p of Mpris.players.values) {
			const name = p?.dbusName ?? "";
			if (name.startsWith("org.mpris.MediaPlayer2.mpv.instance")) hasMpvInstance = true;
			if (name === "org.mpris.MediaPlayer2.mpv") hasMpvBase = true;
		}
		_mpvInstanceCache = { hasMpvInstance, hasMpvBase };
	}

	// Check if a URL belongs to a known streaming/media site (not just YouTube)
	function _isStreamingSite(url): bool {
		if (!url) return false;
		const u = url.toLowerCase();
		// Video platforms
		if (u.includes("youtube.com") || u.includes("youtu.be")) return true;
		if (u.includes("music.youtube.com")) return true;
		if (u.includes("twitch.tv")) return true;
		if (u.includes("vimeo.com")) return true;
		if (u.includes("dailymotion.com")) return true;
		if (u.includes("crunchyroll.com")) return true;
		if (u.includes("netflix.com")) return true;
		if (u.includes("disneyplus.com")) return true;
		if (u.includes("hbomax.com") || u.includes("max.com")) return true;
		if (u.includes("primevideo.com") || u.includes("amazon.com/gp/video")) return true;
		if (u.includes("hulu.com")) return true;
		if (u.includes("peacocktv.com")) return true;
		if (u.includes("bilibili.com")) return true;
		if (u.includes("niconico.jp") || u.includes("nicovideo.jp")) return true;
		// Audio/music platforms
		if (u.includes("soundcloud.com")) return true;
		if (u.includes("bandcamp.com")) return true;
		if (u.includes("deezer.com")) return true;
		if (u.includes("tidal.com")) return true;
		if (u.includes("music.apple.com")) return true;
		if (u.includes("pandora.com")) return true;
		if (u.includes("mixcloud.com")) return true;
		// Podcasts
		if (u.includes("podcasts.google.com")) return true;
		if (u.includes("open.spotify.com")) return true;
		if (u.includes("podcasts.apple.com")) return true;
		return false;
	}

	function _isYoutubeUrl(url): bool {
		const value = (url ?? "").toString().toLowerCase();
		return value.includes("youtube.com") || value.includes("youtu.be");
	}

	function _extractYoutubeVideoId(url): string {
		const value = (url ?? "").toString();
		if (!value) return "";
		let match = value.match(/[?&]v=([A-Za-z0-9_-]{11})/);
		if (match?.[1]) return match[1];
		match = value.match(/youtu\.be\/([A-Za-z0-9_-]{11})/);
		if (match?.[1]) return match[1];
		match = value.match(/youtube\.com\/(?:shorts|live)\/([A-Za-z0-9_-]{11})/);
		return match?.[1] ?? "";
	}

	function isRealPlayer(player) {
		if (!Config.options?.media?.filterDuplicatePlayers) return true;
		const name = player?.dbusName ?? "";
		if (!name) return false;
		
		const ytMusicEnabled = Config.options?.ytmusic?.enable ?? false;
		if (!ytMusicEnabled && _isYtMusicMpvRaw(player)) return false;

		// Explicitly drop X/Twitter media noise early (url/title/album)
		const rawUrl = player?.metadata?.["xesam:url"] ?? "";
		const lowerUrl = rawUrl.toLowerCase();
		const lowerTitle = (player?.trackTitle ?? "").toLowerCase();
		const lowerAlbum = (player?.trackAlbum ?? "").toLowerCase();
		// YouTube hover previews inherit the browser MPRIS service, but their
		// page URL has no playable video id. Reject them before the streaming
		// branches below can accept isPlaying/length as sufficient evidence.
		if (root._isBrowserPlayer(player) && root._isYoutubeUrl(rawUrl)
				&& root._extractYoutubeVideoId(rawUrl).length === 0) {
			return false;
		}
		if (lowerUrl.includes("x.com") || lowerUrl.includes("twitter.com") ||
			lowerTitle.includes("x.com") || lowerTitle.includes("twitter.com") ||
			lowerAlbum.includes("x.com") || lowerAlbum.includes("twitter.com")) {
			return false;
		}
		// Additional heuristic: browser titles like "... on X: ..." or "... / X" (no url present)
		const isBrowserPlayerName = name.includes("firefox") || name.includes("chrome") || name.includes("chromium") ||
			name.includes("brave") || name.includes("vivaldi") || name.includes("opera");
		if (isBrowserPlayerName) {
			if (lowerTitle.includes(" on x:") || lowerTitle.includes(" / x")) {
				return false;
			}
		}
		
		// mpv handling - prefer YtMusic.mpvPlayer when available
		if (name === "org.mpris.MediaPlayer2.mpv" || name.startsWith("org.mpris.MediaPlayer2.mpv.instance")) {
			if (YtMusic.mpvPlayer) return player === YtMusic.mpvPlayer;
			// Use cached values instead of iterating
			if (name === "org.mpris.MediaPlayer2.mpv" && _mpvInstanceCache.hasMpvInstance) return false;
			// Drop ghost mpv.instance entries when base mpv exists
			if (name.startsWith("org.mpris.MediaPlayer2.mpv.instance")) {
				const hasAnyMeta = !!(player.trackTitle || player.trackArtist || (player.metadata?.["xesam:url"] ?? ""));
				if (_mpvInstanceCache.hasMpvBase && !player.isPlaying && !hasAnyMeta) return false;
			}
		}
		
		// Filter playerctld proxy
		if (name.startsWith('org.mpris.MediaPlayer2.playerctld')) return false;
		
		// Handle plasma-browser-integration (KDE Plasma)
		// Accept browsers playing real media content (YouTube, streaming sites, long-form audio/video)
		if (hasPlasmaIntegration) {
			const isBrowser = name.startsWith('org.mpris.MediaPlayer2.firefox') ||
				name.startsWith('org.mpris.MediaPlayer2.chromium') ||
				name.startsWith('org.mpris.MediaPlayer2.chrome');
			if (isBrowser) {
				const trackUrl = player.metadata?.["xesam:url"] ?? "";
				const hasProgress = (player.position ?? 0) > 0 || (player.length ?? 0) > 0;
				if (!player.isPlaying && !hasProgress) return false;
				// Accept known streaming sites
				if (_isStreamingSite(trackUrl)) return true;
				// Accept any browser media with sufficient length (> 30s = real content)
				if ((player.length ?? 0) >= 30) return true;
				// Accept if actively playing — live streams/TV (Twitch, etc.) never
				// report position/length, so isPlaying alone is the reliable signal.
				// The guard above already dropped the true noise case (not playing
				// and no progress), so this can't let hover-preview junk through.
				if (player.isPlaying) return true;
				// Otherwise filter (likely noise)
				return false;
			}
		}
		// plasma-browser-integration publishes its own name
		if (name === 'org.mpris.MediaPlayer2.plasma-browser-integration') {
			const trackUrl = player.metadata?.["xesam:url"] ?? "";
			const hasProgress = (player.position ?? 0) > 0 || (player.length ?? 0) > 0;
			if (!player.isPlaying && !hasProgress) return false;

			// KDE can leave a generic paused bridge (for example "(1) YouTube")
			// beside Chromium's real, actively playing MPRIS object. Keeping both
			// creates a duplicate media card and an extra effects tree. Drop only
			// that generic bridge while another browser player is actually playing.
			const genericTitle = root._normTitle(player.trackTitle)
				.replace(/^\(\d+\)\s*/, "")
			const genericBridge = genericTitle === "youtube"
				|| genericTitle === "chromium"
				|| genericTitle === "google chrome"
				|| genericTitle === "firefox"
			if (!player.isPlaying && genericBridge && root._hasOtherPlayingBrowserPlayer(player))
				return false;

			// During a YouTube thumbnail preview Plasma can publish the preview
			// title while retaining the current video's URL and clearing its art.
			// The native browser provider still carries the coherent title for that
			// same URL, so prefer it until Plasma finishes the metadata handoff.
			if (!(player.trackArtUrl ?? "").length
					&& root._hasConflictingBrowserPeer(player))
				return false;

			if (_isStreamingSite(trackUrl)) return true;
			if ((player.length ?? 0) >= 30) return true;
			// Live streams/TV never report position/length — isPlaying is enough
			// once the noise guard above has already run.
			if (player.isPlaying) return true;
			return false;
		}
		
		// Filter duplicate MPD instances
		if (name.endsWith('.mpd') && !name.endsWith('MediaPlayer2.mpd')) return false;
		
		// Track transition handling - keep player visible during metadata changes
		const isPlaying = player.playbackState === MprisPlaybackState.Playing;
		const hasTitle = player.trackTitle && player.trackTitle.length > 0;
		
		if (!hasTitle) {
			// Keep if playing (track loading)
			if (isPlaying) {
				_updateGrace(player);
				return true;
			}
			// Keep if in grace period (recently had valid metadata)
			if (_isInGracePeriod(player)) return true;
			// Otherwise filter out
			return false;
		}
		
		// Update grace period for valid players
		_updateGrace(player);
		
		// Enhanced GIF/short media detection
		const trackUrl = player.metadata?.["xesam:url"] ?? "";
		const mimeType = player.metadata?.["xesam:mimeType"] ?? "";
		const trackLength = player.length ?? 0;
		
		// Filter very short media (< 5 seconds) - likely GIFs or ads. Never mpv: a live stream through it (a radio)
		// starts with the length of what it has buffered, and nothing asks again once it has grown.
		const isMpv = name.startsWith("org.mpris.MediaPlayer2.mpv");
		if (trackLength > 0 && trackLength < 5 && !isMpv) return false;
		// Block explicit image/gif mime types even if length unknown
		const mimeLower = mimeType.toLowerCase();
		if (mimeLower.includes("image/gif") || mimeLower.includes("image/webp")) return false;
		
		// Filter known GIF/image hosting patterns
		if (trackUrl) {
			const urlLower = trackUrl.toLowerCase();
			// Explicit extensions
			if (urlLower.match(/\.(gif|gifv|webp)(\?|#|$)/)) return false;
			// Common GIF/image hosts
			if (urlLower.includes("giphy.com")) return false;
			if (urlLower.includes("x.com")) return false;
			if (urlLower.includes("tenor.com")) return false;
			if (urlLower.includes("imgur.com") && (urlLower.endsWith(".gif") || urlLower.endsWith(".gifv"))) return false;
			if (urlLower.includes("gfycat.com")) return false;
			if (urlLower.includes("redgifs.com")) return false;
			// Twitter/X embedded media (often auto-playing videos)
			if (urlLower.includes("video.twimg.com") && trackLength < 30) return false;
			if (urlLower.includes("pbs.twimg.com")) return false;
		}
		
		// Filter browser players with very short content (likely embedded videos/GIFs)
		const isBrowserPlayer = name.includes("firefox") || name.includes("chrome") || name.includes("chromium") || 
		                        name.includes("brave") || name.includes("vivaldi") || name.includes("opera");
		if (isBrowserPlayer && trackLength > 0 && trackLength < 15 && !trackUrl.includes("youtube.com") && !trackUrl.includes("youtu.be")) {
			return false;
		}
		// Ignore YouTube hover cards with zero progress (no playback yet)
		if (isBrowserPlayer && root._isYoutubeUrl(trackUrl)) {
			if (root._extractYoutubeVideoId(trackUrl).length === 0) return false;
			if (!player.isPlaying) {
				const hasProgress = (player.position ?? 0) > 0 || (player.length ?? 0) > 0;
				if (!hasProgress) return false;
			}
		}
		
		return true;
	}
	
	signal trackChanged(reverse: bool);

	property bool __reverse: false;

	property var activeTrack;

	function _isYtMusicMpvRaw(player): bool {
		if (!player) return false;
		if (YtMusic.mpvPlayer && player === YtMusic.mpvPlayer) return true;
		const id = (player.identity ?? "").toLowerCase();
		const entry = (player.desktopEntry ?? "").toLowerCase();
		const isMpv = (id === "mpv" || id.includes("mpv") || entry === "mpv" || entry.includes("mpv"));
		if (!isMpv) return false;
		const trackUrl = player.metadata?.["xesam:url"] ?? "";
		if (trackUrl.includes("youtube.com") || trackUrl.includes("youtu.be")) return true;
		// Fallback: match by title when YtMusic is active
		if (YtMusic.currentVideoId || YtMusic.currentTitle) {
			const ytTitle = _normTitle(YtMusic.currentTitle);
			const pTitle = _normTitle(player.trackTitle);
			if (ytTitle && pTitle && (pTitle.includes(ytTitle) || ytTitle.includes(pTitle))) return true;
		}
		return false;
	}

	function _isYtMusicMpv(player): bool {
		if (!(Config.options?.ytmusic?.enable ?? false)) return false;
		return _isYtMusicMpvRaw(player);
	}
	
	function _normTitle(s): string {
		return (s ?? "").toLowerCase().replace(/[\t\r\n|•·]+/g, " ").replace(/\s+/g, " ").trim();
	}

	// What played last, if a tap can bring it back: its player app. A browser's video closed with its tab, so it is not
	// offered (Now Playing at rest showed a closed video that a tap could not reopen, his 10-30).
	function lastPlayedApp(): var {
		const id = String(Persistent.states.lastPlayed.entry ?? "");
		if (id.length === 0 || /firefox|zen|chrom|brave|vivaldi|opera|edge|librewolf|floorp|browser/i.test(id)) return null;
		return AppSearch.lookupDesktopEntry(id);
	}
	function resumeLast(): bool { return AppSearch.launchEntry(root.lastPlayedApp()); }

	function _isBrowserPlayer(player): bool {
		if (!player) return false;
		const name = (player.dbusName ?? "").toLowerCase();
		const identity = (player.identity ?? "").toLowerCase();
		const entry = (player.desktopEntry ?? "").toLowerCase();
		return name.includes("plasma-browser-integration") || name.includes("firefox") ||
			name.includes("chrome") || name.includes("chromium") || name.includes("brave") ||
			name.includes("vivaldi") || name.includes("opera") || identity.includes("firefox") ||
			identity.includes("zen") || entry.includes("zen") || entry.includes("firefox");
	}

	function _hasOtherPlayingBrowserPlayer(excludedPlayer): bool {
		for (const candidate of Mpris.players.values) {
			if (candidate !== excludedPlayer && candidate?.isPlaying && root._isBrowserPlayer(candidate))
				return true;
		}
		return false;
	}

	function _hasConflictingBrowserPeer(player): bool {
		const url = (player?.metadata?.["xesam:url"] ?? "").toString();
		const title = root._normTitle(root.titleOf(player))
			.replace(/\s+-\s+youtube$/, "");
		if (!url.length || !title.length) return false;

		for (const candidate of Mpris.players.values) {
			if (candidate === player || !root._isBrowserPlayer(candidate)) continue;
			const candidateUrl = (candidate?.metadata?.["xesam:url"] ?? "").toString();
			if (candidateUrl !== url) continue;
			const candidateTitle = root._normTitle(root.titleOf(candidate))
				.replace(/\s+-\s+youtube$/, "");
			if (candidateTitle.length > 0 && !title.includes(candidateTitle)
					&& !candidateTitle.includes(title))
				return true;
		}
		return false;
	}

	function _isBrowserYoutubePlayer(player): bool {
		if (!player) return false;
		const url = (player.metadata?.["xesam:url"] ?? "").toLowerCase();
		const title = (player.trackTitle ?? "").toLowerCase();
		return root._isBrowserPlayer(player)
			&& (url.includes("youtube.com") || url.includes("youtu.be") || title.includes("youtube"));
	}

	function _matchingBrowserWindow(player) {
		if (!CompositorService.isNiri || !player)
			return null;

		const playerTitle = root._normTitle(root.titleOf(player)).replace(/\s+-\s+youtube$/, "");
		const wins = NiriService.windows ?? [];
		let bestWindow = null;
		let bestScore = 0;
		for (let i = 0; i < wins.length; i++) {
			const win = wins[i];
			const appId = (win.app_id ?? "").toLowerCase();
			const winTitle = root._normTitle(win.title);
			let score = 0;
			if (appId.includes("zen") || appId.includes("firefox") || appId.includes("brave") ||
				appId.includes("chrome") || appId.includes("chromium") || appId.includes("vivaldi") ||
				appId.includes("opera") || appId.includes("librewolf") || appId.includes("floorp") ||
				appId.includes("waterfox"))
				score += 2;
			if (playerTitle.length > 0 && winTitle.length > 0 && (winTitle.includes(playerTitle) || playerTitle.includes(winTitle)))
				score += 5;
			if (winTitle.includes("youtube"))
				score += 2;
			if (win.is_focused)
				score += 1;
			if (score > bestScore) {
				bestScore = score;
				bestWindow = win;
			}
		}
		return bestScore >= 5 ? bestWindow : null;
	}

	function _canUseBrowserNavigationFallback(player): bool {
		return root.hasWtype && !GlobalStates.screenLocked && CompositorService.isNiri && root._isBrowserYoutubePlayer(player) && root._matchingBrowserWindow(player) !== null;
	}

	function _navigateBrowserYoutube(player, direction: string): void {
		const win = root._matchingBrowserWindow(player);
		if (!win)
			return;

		if (browserNavProcess.running)
			return;
		// The key only reaches a focused browser, so the person is taken there for a moment and brought back: to the
		// window they had, or, from the desktop or an empty workspace (no window focused), to that workspace.
		const restoreWindow = NiriService.activeWindow;
		root._browserNavRestore = {
			window: restoreWindow && restoreWindow.id !== win.id ? restoreWindow.id : null,
			workspace: NiriService.focusedWorkspaceId
		};
		// Niri focuses it in the same breath as the key; elsewhere the shell's own socket focuses it first.
		const viaNiri = CompositorService.niriNative;
		if (!viaNiri)
			NiriService.focusWindow(win.id);
		browserNavProcess.command = ["bash", "-c", `
			command -v wtype >/dev/null 2>&1 || exit 0
			if [ "$3" = niri ]; then niri msg action focus-window --id "$1" >/dev/null 2>&1 || exit 0; fi
			sleep 0.08
			wtype -M shift -k "$2" >/dev/null 2>&1 || true
			sleep 0.05
		`, "_", String(win.id), direction === "previous" ? "p" : "n", viaNiri ? "niri" : "socket"];
		browserNavProcess.running = true;
	}

	property var _browserNavRestore: null
	Process {
		id: browserNavProcess
		onExited: {
			const back = root._browserNavRestore;
			root._browserNavRestore = null;
			if (back?.window !== null && back?.window !== undefined)
				NiriService.focusWindow(back.window);
			else if (String(back?.workspace ?? "").length > 0)
				NiriService.switchToWorkspaceById(Number(back.workspace));
		}
	}

	function canGoPreviousForPlayer(player): bool {
		if (_isYtMusicMpv(player) && YtMusic.currentVideoId)
			return YtMusic.canGoPrevious;
		return (player?.canGoPrevious ?? false) || root._canUseBrowserNavigationFallback(player);
	}

	function canGoNextForPlayer(player): bool {
		if (_isYtMusicMpv(player) && YtMusic.currentVideoId)
			return YtMusic.canGoNext;
		return (player?.canGoNext ?? false) || root._canUseBrowserNavigationFallback(player);
	}

	function _showUserMediaAction(action: string): void {
		if (GlobalStates.userMediaFeedback)
			GlobalStates.showMediaAction(action);
	}

	function previousForPlayer(player, showFeedback = true): bool {
		let accepted = false;
		if (_isYtMusicMpv(player) && YtMusic.currentVideoId && YtMusic.canGoPrevious) {
			YtMusic.playPrevious();
			accepted = true;
		} else if (player?.canGoPrevious ?? false) {
			player.previous();
			accepted = true;
		} else if (root._canUseBrowserNavigationFallback(player)) {
			root._navigateBrowserYoutube(player, "previous");
			accepted = true;
		}
		if (accepted && showFeedback)
			root._showUserMediaAction("previous");
		return accepted;
	}

	function nextForPlayer(player, showFeedback = true): bool {
		let accepted = false;
		if (_isYtMusicMpv(player) && YtMusic.currentVideoId && YtMusic.canGoNext) {
			YtMusic.playNext();
			accepted = true;
		} else if (player?.canGoNext ?? false) {
			player.next();
			accepted = true;
		} else if (root._canUseBrowserNavigationFallback(player)) {
			root._navigateBrowserYoutube(player, "next");
			accepted = true;
		}
		if (accepted && showFeedback)
			root._showUserMediaAction("next");
		return accepted;
	}
	
	// Check if player is related to YtMusic (for duplicate filtering)
	function _isYtMusicRelated(player): bool {
		if (!player) return false;
		if (!(Config.options?.ytmusic?.enable ?? false)) return false;
		if (_isYtMusicMpv(player)) return true;
		// Only consider browser YouTube players as YtMusic-related if titles match closely
		if (!YtMusic.currentVideoId && !YtMusic.currentTitle) return false;
		const trackUrl = player.metadata?.["xesam:url"] ?? "";
		const isYouTube = trackUrl.includes("youtube.com") || trackUrl.includes("youtu.be");
		if (!isYouTube) return false;
		// Check if titles match (same video playing in browser and YtMusic)
		const ytTitle = _normTitle(YtMusic.currentTitle);
		const pTitle = _normTitle(player.trackTitle);
		if (!ytTitle || !pTitle) return false;
		// Consider related if titles are very similar (one contains the other)
		return pTitle.includes(ytTitle) || ytTitle.includes(pTitle);
	}
	
	// Filter YtMusic duplicates - keep only one YtMusic-related player
	function _filterYtMusicDuplicates(playerList) {
		if (!playerList || playerList.length === 0) return [];
		
		let nonYtMusic = [];
		let ytMusic = [];
		
		for (const p of playerList) {
			if (_isYtMusicRelated(p)) {
				ytMusic.push(p);
			} else {
				nonYtMusic.push(p);
			}
		}
		
		// If multiple YtMusic players, keep only the preferred one
		if (ytMusic.length > 1) {
			// Prefer YtMusic.mpvPlayer, then first playing, then first with art
			let chosen = ytMusic.find(p => YtMusic.mpvPlayer && p === YtMusic.mpvPlayer);
			if (!chosen) chosen = ytMusic.find(p => p.isPlaying);
			if (!chosen) chosen = ytMusic.find(p => p.trackArtUrl);
			if (!chosen) chosen = ytMusic[0];
			ytMusic = [chosen];
		}
		
		// Filter title/position duplicates from non-YtMusic players
		let filtered = [];
		let used = new Set();
		
		const allPlayers = [...ytMusic, ...nonYtMusic].filter(player => player);
		for (let i = 0; i < allPlayers.length; i++) {
			if (used.has(i)) continue;
			const p1 = allPlayers[i];
			if (!p1) continue;
			let group = [i];
			
			for (let j = i + 1; j < allPlayers.length; j++) {
				if (used.has(j)) continue;
				const p2 = allPlayers[j];
				if (!p2) continue;
				
				// Title similarity check
				const titleMatch = p1.trackTitle && p2.trackTitle &&
					(p1.trackTitle.includes(p2.trackTitle) || p2.trackTitle.includes(p1.trackTitle));

				// Position/length similarity (same content, different players)
				const posMatch = p1.length > 0 && p2.length > 0 &&
					Math.abs(p1.position - p2.position) <= 3 &&
					Math.abs(p1.length - p2.length) <= 3;

				// Same source URL (e.g. a browser's native MPRIS player and
				// plasma-browser-integration both registering the same Twitch/
				// live-TV tab under different titles and no shared duration).
				const url1 = p1.metadata?.["xesam:url"] ?? "";
				const url2 = p2.metadata?.["xesam:url"] ?? "";
				const urlMatch = url1.length > 0 && url1 === url2;

				if (titleMatch || posMatch || urlMatch) {
					group.push(j);
				}
			}
			
			// Choose player with cover art, or first one
			let chosenIdx = group.find(idx => allPlayers[idx].trackArtUrl?.length > 0);
			if (chosenIdx === undefined) chosenIdx = group[0];
			filtered.push(allPlayers[chosenIdx]);
			group.forEach(idx => used.add(idx));
		}

		return filtered;
	}

	Instantiator {
		model: Mpris.players;

		Connections {
			required property MprisPlayer modelData;
			target: modelData;

			Component.onCompleted: {
				root._notePageTrack(modelData);
				// Only track if it's a real player
				if (!root._manualPlayerSelection && isRealPlayer(modelData) && (root.trackedPlayer == null || modelData.isPlaying)) {
					root.trackedPlayer = modelData;
				}
				// Rebuild player list when new player is added
				root._updateMpvCache();
				root._rebuildPlayerList();
			}
			Component.onDestruction: {
				if (root.trackedPlayer === modelData) {
					root.trackedPlayer = null;
					root._manualPlayerSelection = false;
				}
				if (!root._manualPlayerSelection && (root.trackedPlayer == null || !root.trackedPlayer.isPlaying)) {
					for (const player of Mpris.players.values) {
						if (player.isPlaying) {
							root.trackedPlayer = player;
							break;
						}
					}
					if (root.trackedPlayer == null && Mpris.players.values.length != 0) {
						root.trackedPlayer = Mpris.players.values[0];
					}
				}
				// Rebuild player list when player is removed (deferred to avoid accessing destroyed object)
				Qt.callLater(() => {
					root._updateMpvCache();
					root._rebuildPlayerList();
				});
			}

			function onPlaybackStateChanged() {
				// Increment version to force activePlayer re-evaluation
				root._playbackStateVersion++;
				root._refreshStreamMetadata();
				// Update tracked player if this one started playing
				if (modelData.playbackState === MprisPlaybackState.Playing && root.trackedPlayer !== modelData && isRealPlayer(modelData)) {
					root.trackedPlayer = modelData;
					root._manualPlayerSelection = false;
				}
				// Rebuild on playback state change (affects filtering)
				root._rebuildPlayerList();
			}
			
			// Rebuild when track title changes (affects isRealPlayer filter)
			function onTrackTitleChanged() {
				root._notePageTrack(modelData);
				root._rebuildPlayerList();
			}
			function onMetadataChanged() { root._notePageTrack(modelData) }

			function onTrackArtUrlChanged() {
				root._rebuildPlayerList();
			}
		}
	}

	Connections {
		target: activePlayer

		function onPostTrackChanged() {
			root.updateTrack();
		}

		function onTrackTitleChanged() {
			root.updateTrack();
			root._refreshStreamMetadata();
		}

		function onTrackArtistChanged() {
			root.updateTrack();
		}

		function onTrackAlbumChanged() {
			root.updateTrack();
		}

		function onTrackArtUrlChanged() {
			if ((root.activePlayer?.uniqueId ?? 0) === (root.activeTrack?.uniqueId ?? 0)
				&& root.artUrlOf(root.activePlayer) !== (root.activeTrack?.artUrl ?? "")) {
				const r = root.__reverse;
				root.updateTrack();
				root.__reverse = r;
			}
		}
	}

	onActivePlayerChanged: { this.updateTrack(); root._rememberLength(root.activePlayer) }

	function updateTrack() {
		this.activeTrack = {
			uniqueId: this.activePlayer?.uniqueId ?? 0,
			artUrl: root.artUrlOf(this.activePlayer),
			title: root.titleOf(this.activePlayer) || Translation.tr("Unknown Title"),
			artist: root.artistOf(this.activePlayer) || Translation.tr("Unknown Artist"),
			album: this.activePlayer?.trackAlbum || Translation.tr("Unknown Album"),
		};

		this.trackChanged(__reverse);
		this.__reverse = false;
	}

	property bool isPlaying: this.activePlayer && this.activePlayer.isPlaying;
	property bool canTogglePlaying: this.activePlayer?.canTogglePlaying ?? false;
	function togglePlaying(): void {
		if (root.isYtMusicActive && YtMusic.currentVideoId) {
			YtMusic.togglePlaying();
		} else if (this.canTogglePlaying) {
			this.activePlayer.togglePlaying();
		}
	}

	property bool canGoPrevious: (root.isYtMusicActive && YtMusic.currentVideoId)
		? YtMusic.canGoPrevious
		: root.canGoPreviousForPlayer(this.activePlayer);
	function previous(): bool {
		let accepted = false;
		if (root.isYtMusicActive && YtMusic.currentVideoId && YtMusic.canGoPrevious) {
			this.__reverse = true;
			YtMusic.playPrevious();
			accepted = true;
		} else if (root.canGoPreviousForPlayer(this.activePlayer)) {
			this.__reverse = true;
			accepted = root.previousForPlayer(this.activePlayer, false);
		}
		if (accepted)
			root._showUserMediaAction("previous");
		return accepted;
	}

	property bool canGoNext: (root.isYtMusicActive && YtMusic.currentVideoId)
		? YtMusic.canGoNext
		: root.canGoNextForPlayer(this.activePlayer);
	function next(): bool {
		let accepted = false;
		if (root.isYtMusicActive && YtMusic.currentVideoId && YtMusic.canGoNext) {
			this.__reverse = false;
			YtMusic.playNext();
			accepted = true;
		} else if (root.canGoNextForPlayer(this.activePlayer)) {
			this.__reverse = false;
			accepted = root.nextForPlayer(this.activePlayer, false);
		}
		if (accepted)
			root._showUserMediaAction("next");
		return accepted;
	}

	function _volumeKey(value): string {
		return String(value ?? "").toLowerCase().replace(/[^a-z0-9]+/g, "");
	}

	function _volumeTokens(value): var {
		return String(value ?? "").toLowerCase().split(/[^a-z0-9]+/g)
			.filter(token => token.length >= 3);
	}

	// Returns {identity, total}. `identity` is the real name/title overlap
	// between player and PipeWire stream node; `total` adds a running/idle
	// state bonus used only as a tiebreaker among identity-matched candidates.
	// The state bonus MUST NOT contribute to the match threshold on its own:
	// otherwise every running stream matches the only running MPRIS player
	// (e.g. a browser tab) and the mixer labels every app with that player's
	// desktop entry name.
	function _streamMatchScore(player: MprisPlayer, node): var {
		if (!player || !node) return {identity: 0, total: 0};
		const props = node.properties ?? {};
		const meta = root._streamMeta(node) ?? {};
		const mediaName = String(meta.mediaName ?? props["media.name"] ?? "");
		const title = String(player.trackTitle ?? "");
		const titleKey = root._volumeKey(title);
		const mediaKey = root._volumeKey(mediaName);
		let identity = 0;
		if (titleKey.length >= 4 && mediaKey.length >= 4) {
			if (titleKey === mediaKey) identity += 120;
			else if (titleKey.includes(mediaKey) || mediaKey.includes(titleKey)) identity += 80;
		}

		const playerValues = [
			player.identity,
			player.desktopEntry,
			String(player.dbusName ?? "").replace(/^org\.mpris\.MediaPlayer2\./, "")
		];
		const nodeValues = [
			meta.appName,
			meta.appId,
			meta.binary,
			meta.nodeName,
			node.name,
			node.description,
			node.nickname,
			props["application.name"],
			props["application.id"],
			props["application.process.binary"],
			props["node.name"]
		];
		for (const pv of playerValues) {
			const pk = root._volumeKey(pv);
			if (!pk) continue;
			const pt = root._volumeTokens(pv);
			let candidateScore = 0;
			for (const nv of nodeValues) {
				const nk = root._volumeKey(nv);
				if (!nk) continue;
				if (pk === nk) candidateScore = Math.max(candidateScore, 60);
				else if (pk.length >= 4 && nk.length >= 4 && (pk.includes(nk) || nk.includes(pk)))
					candidateScore = Math.max(candidateScore, 45);
				const nt = root._volumeTokens(nv);
				let overlap = 0;
				for (const token of pt) if (nt.includes(token)) overlap++;
				if (overlap > 0) candidateScore = Math.max(candidateScore, overlap * 12);
			}
			identity += candidateScore;
		}
		const stateBonus = meta.state === "running" ? 20 : (meta.state === "idle" ? -20 : 0);
		return {identity: identity, total: identity + stateBonus};
	}

	function _streamIsBound(node): bool {
		return !!(node && node.ready !== false && node.audio);
	}

	function streamNodeForPlayer(player: MprisPlayer): var {
		if (!player) return null;
		let best = null;
		let bestTotal = 0;
		for (const node of Audio.outputAppNodes ?? []) {
			if (!root._streamIsBound(node)) continue;
			const s = root._streamMatchScore(player, node);
			if (s.identity < 12) continue;
			if (best === null || s.total > bestTotal
					|| (s.total === bestTotal && root._streamIsMoreAudible(node, best))) {
				if (s.total > bestTotal) bestTotal = s.total;
				best = node;
			}
		}
		return best;
	}

	function _streamIsMoreAudible(candidate, current): bool {
		const cBound = root._streamIsBound(candidate);
		const curBound = root._streamIsBound(current);
		if (cBound !== curBound)
			return cBound;
		const cMeta = root._streamMeta(candidate) ?? {};
		const curMeta = root._streamMeta(current) ?? {};
		const cRunning = cMeta.state === "running";
		const curRunning = curMeta.state === "running";
		if (cRunning !== curRunning)
			return cRunning;
		const candidateVolume = Number(candidate?.audio?.volume ?? 0);
		const currentVolume = Number(current?.audio?.volume ?? 0);
		if (Math.abs(candidateVolume - currentVolume) > 0.01)
			return candidateVolume > currentVolume;
		return Boolean(current?.audio?.muted) && !Boolean(candidate?.audio?.muted);
	}

	function _streamAppKey(node): string {
		const props = node?.properties ?? {};
		const meta = root._streamMeta(node) ?? {};
		const key = root._volumeKey(meta.binary || props["application.process.binary"]
			|| meta.appId || props["application.id"]
			|| meta.appName || props["application.name"]
			|| node?.name || "");
		return key.length > 0 ? key : String(node?.id ?? "");
	}

	function streamIsActive(node): bool {
		if (!root._streamIsBound(node)) return false;
		const meta = root._streamMeta(node);
		return !meta || (root._nativeStreamMetadata && !meta.state) || meta.state === "running";
	}

	readonly property var mixerAppNodes: {
		const nodes = (Audio.outputAppNodes ?? []).filter(node => root._streamIsBound(node));
		const byKey = ({});
		const order = [];
		for (const node of nodes) {
			const key = root._streamAppKey(node);
			if (!byKey[key]) {
				byKey[key] = node;
				order.push(key);
			} else if (root._streamIsMoreAudible(node, byKey[key])) {
				byKey[key] = node;
			}
		}
		return order.map(key => byKey[key]);
	}

	function playerForStreamNode(node): MprisPlayer {
		if (!node) return null;
		let best = null;
		let bestTotal = 0;
		for (const player of root.displayPlayers ?? []) {
			const s = root._streamMatchScore(player, node);
			if (s.identity >= 12 && (best === null || s.total > bestTotal)) {
				bestTotal = s.total;
				best = player;
			}
		}
		return best;
	}

	function _serviceNameFromUrl(value): string {
		const match = String(value ?? "").trim().match(/^[a-z][a-z0-9+.-]*:\/\/([^\/:?#]+)/i);
		if (!match?.[1]) return "";
		const labels = match[1].toLowerCase().replace(/^www\./, "").split(".").filter(Boolean);
		if (labels.length < 2) return "";
		let stem = labels[labels.length - 2];
		if (["co", "com", "net", "org"].includes(stem) && labels.length >= 3)
			stem = labels[labels.length - 3];
		return stem.split(/[-_]+/).filter(Boolean)
			.map(part => part.charAt(0).toUpperCase() + part.slice(1)).join(" ");
	}

	function _cleanDisplayName(value): string {
		return String(value ?? "").replace(/\s+/g, " ").trim()
			.replace(/\s+\((?:v?\d)[^)]*\)\s*$/i, "");
	}

	function _genericBrowserName(value): bool {
		const key = root._volumeKey(value);
		return ["chromium", "googlechrome", "chrome", "firefox", "zen", "brave", "vivaldi", "opera", "librewolf", "floorp", "waterfox"].includes(key);
	}

	function _desktopEntryForHint(value): var {
		const hint = root._cleanDisplayName(value);
		if (!hint.length) return null;
		const direct = AppSearch.lookupDesktopEntry(hint);
		if (direct) return direct;
		const hintKey = root._volumeKey(hint);
		const hintTokens = root._volumeTokens(hint);
		let best = null;
		let bestScore = 0;
		for (const entry of DesktopEntries.applications.values ?? []) {
			if (!entry || entry.noDisplay) continue;
			const command = Array.from(entry.command ?? []);
			const values = [entry.id, entry.name, entry.genericName, entry.startupClass, command.length > 0 ? command[0] : ""];
			let score = 0;
			for (const candidate of values) {
				const candidateKey = root._volumeKey(candidate);
				if (!candidateKey) continue;
				if (candidateKey === hintKey) score = Math.max(score, 100);
				else if (hintKey.length >= 5 && candidateKey.length >= 5
						&& (hintKey.includes(candidateKey) || candidateKey.includes(hintKey)))
					score = Math.max(score, 60);
				const candidateTokens = root._volumeTokens(candidate);
				let overlap = 0;
				for (const token of hintTokens) {
					if (candidateTokens.includes(token)
							|| candidateTokens.some(other => token.length >= 4 && other.length >= 4
								&& (token.includes(other) || other.includes(token))))
						overlap++;
				}
				score = Math.max(score, overlap * 18);
			}
			if (score > bestScore) {
				bestScore = score;
				best = entry;
			}
		}
		return bestScore >= 36 ? best : null;
	}

	function playerDisplayName(player): string {
		if (!player) return "";
		if (root._isBrowserPlayer(player)) {
			const service = root._serviceNameFromUrl(player.metadata?.["xesam:url"] ?? "");
			if (service.length > 0) return service;
		}
		const entryId = String(player.desktopEntry ?? "").trim();
		const entry = entryId.length > 0 ? root._desktopEntryForHint(entryId) : null;
		if (entry?.name) return root._cleanDisplayName(entry.name);
		const identity = root._cleanDisplayName(player.identity);
		if (identity.length > 0) {
			const identityEntry = root._desktopEntryForHint(identity);
			if (identityEntry?.name) return root._cleanDisplayName(identityEntry.name);
			return identity;
		}
		const tail = String(player.dbusName ?? "").replace(/^org\.mpris\.MediaPlayer2\./, "").split(".").pop() ?? "";
		return tail.length > 0 ? tail.charAt(0).toUpperCase() + tail.slice(1) : "";
	}

	function streamDesktopEntry(node): var {
		if (!node) return null;
		const props = node.properties ?? {};
		const binary = root._cleanDisplayName(props["application.process.binary"]);
		if (binary.length > 0 && !root._genericBrowserName(binary)) {
			const binaryEntry = root._desktopEntryForHint(binary);
			if (binaryEntry) return binaryEntry;
		}
		const player = root.playerForStreamNode(node);
		if (player) {
			const playerHints = [player.desktopEntry, player.identity];
			for (const hint of playerHints) {
				const entry = root._desktopEntryForHint(hint);
				if (entry) return entry;
			}
		}
		const ids = [props["application.id"], binary, props["application.name"]];
		for (const id of ids) {
			const entry = root._desktopEntryForHint(id);
			if (entry) return entry;
		}
		return null;
	}

	function streamDisplayName(node): string {
		if (!node) return "";
		const entry = root.streamDesktopEntry(node);
		if (entry?.name) return root._cleanDisplayName(entry.name);
		const player = root.playerForStreamNode(node);
		if (player) {
			const playerName = root.playerDisplayName(player);
			if (playerName.length > 0 && !root._genericBrowserName(playerName)) return playerName;
		}
		const props = node.properties ?? {};
		return root._cleanDisplayName(props["application.name"] || node.description || node.name || Translation.tr("Unknown"));
	}

	// What a stream says beyond its app: the media name, unless it repeats the app ("Firefox • Firefox") or is a
	// placeholder a toolkit sets for every stream ("AudioStream", "Playback").
	function streamDetail(node): string {
		const media = String(node?.properties?.["media.name"] ?? "").trim();
		if (media.length === 0) return "";
		const app = root.streamDisplayName(node).toLowerCase();
		const lower = media.toLowerCase();
		if (app.length > 0 && (lower.includes(app) || app.includes(lower))) return "";
		if (/^(audio ?stream|playback|capture|record(ing)?|(rec|play) ?stream|output|input|alsa (playback|capture)|webrtc voiceengine|simple directmedia layer)$/i.test(media)) return "";
		return media;
	}

	function streamIconName(node): string {
		return root._streamIcon(node) || "application-x-executable";
	}

	// What a mixer row draws for a stream: AppSearch.iconSource, so an entry whose icon the theme lacks falls to the
	// stream's own hints and then to the fallback, never to an empty or checkerboard square.
	function streamIconSource(node, fallback): string {
		return node ? AppSearch.iconSource([root._streamIcon(node)], fallback) : "";
	}

	function _streamIcon(node): string {
		const entry = root.streamDesktopEntry(node);
		const declared = String(entry?.icon ?? "");
		if (declared.startsWith("/") || AppSearch.iconExists(declared)) return declared;
		const props = node?.properties ?? {};
		const hints = [props["application.icon-name"], entry?.id, props["application.id"], props["application.process.binary"], props["node.name"]];
		for (const hint of hints) {
			const icon = AppSearch.guessIcon(String(hint ?? ""));
			if (AppSearch.iconExists(icon)) return icon;
		}
		return "";
	}

	function compactStreamDisplayName(node, maxChars: int): string {
		const value = root.streamDisplayName(node);
		const limit = Math.max(8, maxChars);
		return value.length > limit ? value.slice(0, limit - 1).replace(/\s+$/, "") + "…" : value;
	}

	readonly property var activePlayerStreamNode: root.streamNodeForPlayer(root.activePlayer)
	readonly property real volume: {
		if (root.isYtMusicActive && YtMusic.currentVideoId)
			return YtMusic.getVolume();
		const node = root.activePlayerStreamNode;
		if (root._streamIsBound(node)) {
			const nodeVolume = node.audio.volume;
			if (nodeVolume !== undefined && nodeVolume !== null)
				return Math.max(0, Math.min(1, nodeVolume));
		}
		if (root.activePlayer && root.activePlayer.volumeSupported && root.activePlayer.canControl)
			return Math.max(0, Math.min(1, root.activePlayer.volume));
		return 0;
	}
	readonly property bool canChangeVolume: (root.isYtMusicActive && YtMusic.currentVideoId)
		|| root._streamIsBound(root.activePlayerStreamNode)
		|| !!(root.activePlayer && root.activePlayer.volumeSupported && root.activePlayer.canControl);

	function getVolume(): real {
		return root.volume;
	}

	function setVolume(vol: real): void {
		const clamped = Math.max(0, Math.min(1, vol));
		if (root.isYtMusicActive && YtMusic.currentVideoId) {
			YtMusic.setVolume(clamped);
			return;
		}
		const node = root.activePlayerStreamNode;
		if (root._streamIsBound(node)) {
			node.audio.volume = clamped;
			const nodeId = Number(node.id ?? 0);
			if (Number.isFinite(nodeId) && nodeId > 0)
				Quickshell.execDetached(["wpctl", "set-volume", String(nodeId), String(clamped)]);
			return;
		}
		root._refreshStreamMetadata();
		if (root.activePlayer && root.activePlayer.volumeSupported && root.activePlayer.canControl)
			root.activePlayer.volume = clamped;
	}

	property bool loopSupported: this.activePlayer && this.activePlayer.loopSupported && this.activePlayer.canControl;
	property var loopState: this.activePlayer?.loopState ?? MprisLoopState.None;
	function setLoopState(loopState: var): void {
		if (this.loopSupported) {
			this.activePlayer.loopState = loopState;
		}
	}

	property bool shuffleSupported: this.activePlayer && this.activePlayer.shuffleSupported && this.activePlayer.canControl;
	property bool hasShuffle: this.activePlayer?.shuffle ?? false;
	function setShuffle(shuffle: bool): void {
		if (this.shuffleSupported) {
			this.activePlayer.shuffle = shuffle;
		}
	}

	function stepPlayer(step: int): bool {
		const list = selectablePlayers;
		if (list.length < 2 || step === 0) return false;
		const i = Math.max(0, list.indexOf(activePlayer));
		const target = list[((i + step) % list.length + list.length) % list.length];
		if (!target || target === activePlayer) return false;
		__reverse = step < 0;
		trackedPlayer = target;
		_manualPlayerSelection = true;
		return true;
	}

	function setActivePlayer(player: MprisPlayer): void {
		const filtered = selectablePlayers;
		let targetPlayer = player;
		if (!targetPlayer || !filtered.includes(targetPlayer)) {
			targetPlayer = filtered[0] ?? null;
		}

		if (targetPlayer && this.activePlayer) {
			this.__reverse = filtered.indexOf(targetPlayer) < filtered.indexOf(this.activePlayer);
		} else {
			this.__reverse = false;
		}

		this.trackedPlayer = targetPlayer;
		this._manualPlayerSelection = targetPlayer !== null;
	}

	// Sanitize art URL to prevent invalid URLs from breaking image loading
	function sanitizeArtUrl(url): string {
		if (!url) return "";
		const urlStr = url.toString();
		// Filter out data URIs that are too large (can cause crashes)
		if (urlStr.startsWith("data:") && urlStr.length > 100000) return "";
		return urlStr;
	}

	// A cover offered for a stream by what plays it (a hub radio offers its station's logo): keyed by xesam:url,
	// used only while the player itself publishes no art.
	property var offeredCovers: ({})
	function offerCover(url: string, art: string): void {
		if (!url.length || (root.offeredCovers[url] ?? "") === art) return
		const next = Object.keys(root.offeredCovers).length < 32 ? Object.assign({}, root.offeredCovers) : {}
		if (art.length > 0) next[url] = art
		else delete next[url]
		root.offeredCovers = next
	}

	// Streaming sites (Twitch, live TV, etc.) rarely publish mpris:artUrl —
	// fall back to the site's favicon, same fetch-and-cache service already
	// used for AI chat source chips (Favicon.qml).
	function faviconArtUrl(player): string {
		const trackUrl = player?.metadata?.["xesam:url"] ?? "";
		if (!trackUrl) return "";
		const domain = StringUtils.getDomain(trackUrl);
		// A bare address or a host with a port (a stream server) has no site, and so no icon worth a cover.
		if (!domain || /:\d+$/.test(domain) || /^[\d.]+$/.test(domain) || domain.indexOf(".") < 0) return "";
		return `https://www.google.com/s2/favicons?domain=${domain}&sz=128`;
	}

	// Preferred art source for a player: real MPRIS art if present, else a
	// favicon fallback derived from the track's site URL.
	function effectiveArtUrl(player): string {
		const direct = root.artUrlOf(player);
		if (direct.length > 0) return direct;
		const offered = root.offeredCovers[String(player?.metadata?.["xesam:url"] ?? "")] ?? "";
		if (offered.length > 0) return offered;
		// A player the family itself runs can know its cover better (iRiS's anime: verb `media.cover`).
		const familyCover = GlobalStates.familyVerb("media", "cover")?.(player) ?? "";
		if (familyCover.length > 0) return familyCover;
		const videoId = root._extractYoutubeVideoId(
			player?.metadata?.["xesam:url"] ?? "");
		if (videoId.length > 0)
			return `https://i.ytimg.com/vi/${videoId}/hqdefault.jpg`;
		return root.faviconArtUrl(player);
	}

	/// Media player control. Automatically detects and uses YtMusic controls when active, otherwise uses the active
	/// MPRIS player.
	///
	/// ```kdl
	/// Ctrl+Mod+Space { spawn "inir" "mpris" "playPause"; }
	/// Mod+Alt+N { spawn "inir" "mpris" "next"; }
	/// Mod+Alt+P { spawn "inir" "mpris" "previous"; }
	/// ```
	IpcHandler {
		target: "mpris"

		/// Pause all players
		function pauseAll(): void {
			for (const player of Mpris.players.values) {
				if (player.canPause) player.pause();
			}
		}

		/// Toggle play/pause (uses YtMusic if active)
		function playPause(): void {
			const wasPlaying = root.isPlaying
			if (root.isYtMusicActive && YtMusic.currentVideoId) {
				YtMusic.togglePlaying();
			} else {
				root.togglePlaying();
			}
			if (GlobalStates.userMediaFeedback) {
				GlobalStates.showMediaAction(wasPlaying ? "pause" : "play");
			}
		}
		/// Previous track (uses YtMusic if active)
		function previous(): void {
			root.previous();
		}
		/// Next track (uses YtMusic if active)
		function next(): void {
			root.next();
		}
		/// Hand the controls to another player: `next`, `prev`, or part of its name (`spotify`, `firefox`)
		function select(which: string): string {
			const list = root.selectablePlayers;
			if (list.length === 0) return "no players";
			const key = (which ?? "").toLowerCase();
			if (key === "next" || key === "prev") {
				root.stepPlayer(key === "next" ? 1 : -1);
				return root.activePlayer?.dbusName ?? "";
			}
			const target = list.find(p => (p.dbusName ?? "").toLowerCase().includes(key) || (p.identity ?? "").toLowerCase().includes(key)) ?? null;
			if (!target) return `no player matches "${which}"`;
			root.setActivePlayer(target);
			return root.activePlayer?.dbusName ?? "";
		}
	}
}
