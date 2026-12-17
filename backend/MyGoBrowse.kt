package com.metrolist.desktop

import androidx.compose.ui.unit.dp
import com.metrolist.desktop.state.content.HomeState
import com.metrolist.shared.generated.resources.*
import com.metrolist.shared.model.AlbumItem
import com.metrolist.shared.model.ArtistItem
import com.metrolist.shared.model.BrowseItem
import com.metrolist.shared.model.Chip
import com.metrolist.shared.model.EpisodeItem
import com.metrolist.shared.model.PlaylistItem
import com.metrolist.shared.model.PodcastItem
import com.metrolist.shared.model.SearchFilter
import com.metrolist.shared.model.SongItem
import com.metrolist.shared.model.YTItem
import com.metrolist.shared.model.filterEpisodeSearchResults
import com.metrolist.shared.model.isPodcastBrowseId
import com.metrolist.shared.model.isPodcast
import com.metrolist.shared.model.filterPodcastChips
import com.metrolist.shared.model.toSongItem
import com.metrolist.shared.settings.BlockedContent
import com.metrolist.shared.state.GlobalYouTube
import com.metrolist.shared.state.GlobalYouTubeRepository
import com.metrolist.shared.ui.screens.HomeContentText
import com.metrolist.shared.ui.screens.HomeShelfBuilder
import com.metrolist.shared.viewmodels.HomeViewModel
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.atomic.AtomicLong
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.withContext
import kotlinx.coroutines.withTimeoutOrNull
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.add
import kotlinx.serialization.json.buildJsonArray
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.put
import org.jetbrains.compose.resources.getString

internal class MyGoBrowse(private val library: List<SongItem>) {
    private sealed interface Target {
        data class Album(val id: String, val title: String, val art: String) : Target
        data class Artist(val id: String, val title: String, val art: String) : Target
        data class Remote(val id: String, val title: String, val art: String) : Target
        data class Browse(
            val browseId: String,
            val params: String?,
            val title: String?,
            val isPodcast: Boolean,
        ) : Target
    }

    private val nextToken = AtomicLong(0L)
    private val targets = ConcurrentHashMap<String, Target>()
    private val browseTokens = ConcurrentHashMap<Triple<String, String?, Boolean>, String>()
    private var cachedHomeText: HomeContentText? = null

    private val searchFilters = listOf(
        SearchFilter.SONG,
        SearchFilter.ALBUM,
        SearchFilter.ARTIST,
        SearchFilter.FEATURED_PLAYLIST,
        SearchFilter.COMMUNITY_PLAYLIST,
        SearchFilter.VIDEO,
        SearchFilter.PROFILE,
    )

    suspend fun load(mode: String, value: String): Pair<List<SongItem>, JsonObject> =
        when (mode) {
            "home" -> loadHome(value)
            "search" -> loadSearch(value)
            "album" -> loadAlbum(value)
            "artist" -> loadArtist(value)
            "remote" -> loadRemotePlaylist(value)
            "browse" -> loadBrowse(value)
            else -> throw IllegalArgumentException("Unsupported browse mode: $mode")
        }

    private suspend fun homeText(): HomeContentText =
        cachedHomeText ?: HomeContentText(
            moodsAndGenres = getString(Res.string.mood_and_genres),
            speedDial = getString(Res.string.speed_dial),
            newReleases = getString(Res.string.new_releases),
            similarTo = getString(Res.string.similar_to),
            podcastsForYou = getString(Res.string.podcasts_for_you),
            charts = getString(Res.string.most_viewed_videos),
            albumCharts = getString(Res.string.albums),
            editorialPlaylists = getString(Res.string.filter_featured_playlists),
            recapPlaylists = getString(Res.string.recap),
            shuffle = getString(Res.string.shuffle),
            playAll = getString(Res.string.play),
            keepListening = getString(Res.string.keep_listening),
            quickPicks = getString(Res.string.quick_picks),
            forgottenFavorites = getString(Res.string.forgotten_favorites),
            loading = getString(Res.string.loading),
            tryAgain = getString(Res.string.retry),
            homeUnavailable = getString(Res.string.home_unavailable),
        ).also { cachedHomeText = it }

    private suspend fun searchFilterLabels(): List<String> = listOf(
        getString(Res.string.songs),
        getString(Res.string.albums),
        getString(Res.string.artists),
        getString(Res.string.playlists),
        getString(Res.string.filter_community_playlists),
        getString(Res.string.filter_videos),
        getString(Res.string.profiles),
    )

    private suspend fun awaitHomeReady(
        expectedChip: Chip?,
        expectChipMatch: Boolean,
        timeoutMs: Long = 15_000L,
    ): HomeViewModel.HomeUiState {
        // Touch HomeState off Main on first access so its lazy initialization does not block the EDT.
        withContext(Dispatchers.IO) { HomeState.uiState }
        withTimeoutOrNull(timeoutMs) {
            while (true) {
                val state = withContext(Dispatchers.Main) { HomeState.uiState }
                val chipMatches = !expectChipMatch || state.selectedChip == expectedChip
                val busy =
                    state.isRestoringCache ||
                        state.isLoading ||
                        state.isRefreshing ||
                        state.isContentLoading ||
                        (expectedChip == null && state.isAllContentPending)
                if (chipMatches && !busy) break
                delay(50L)
            }
        }
        return withContext(Dispatchers.Main) { HomeState.uiState }
    }

    private suspend fun loadHomeContinuation(initial: HomeViewModel.HomeUiState): HomeViewModel.HomeUiState {
        val beforeToken = initial.continuation ?: return initial
        withContext(Dispatchers.Main) { HomeState.loadMoreSections() }
        withTimeoutOrNull(8_000L) {
            var sawLoading = false
            delay(60L)
            while (true) {
                val current = withContext(Dispatchers.Main) { HomeState.uiState }
                if (current.isLoadingMore) sawLoading = true
                if (current.continuation != beforeToken || current.loadMoreError) {
                    if (!current.isLoadingMore) break
                } else if (sawLoading && !current.isLoadingMore) {
                    break
                }
                delay(50L)
            }
        }
        return withContext(Dispatchers.Main) { HomeState.uiState }
    }

    suspend fun loadHome(value: String, more: Boolean = false): Pair<List<SongItem>, JsonObject> {
        val requestedChip = value.trim().toIntOrNull() ?: -1
        var state = awaitHomeReady(expectedChip = null, expectChipMatch = false)

        if (requestedChip < 0) {
            if (state.selectedChip != null) {
                withContext(Dispatchers.Main) { HomeState.toggleChip(null) }
                state = awaitHomeReady(expectedChip = null, expectChipMatch = true)
            }
        } else {
            val targetChip = state.chips.filterPodcastChips(true).getOrNull(requestedChip)
            if (targetChip != null && state.selectedChip != targetChip) {
                withContext(Dispatchers.Main) { HomeState.toggleChip(targetChip) }
                state = awaitHomeReady(expectedChip = targetChip, expectChipMatch = true)
            }
        }

        if (state.continuation != null && (more || state.data.orEmpty().size < 6)) {
            val token = state.continuation
            state = loadHomeContinuation(state)
            if (more && state.continuation == token) error("Home continuation stalled")
        }

        if (state.error != null && state.hasNoHomeContent() && library.isEmpty()) {
            throw IllegalStateException("Home load failed")
        }

        val text = homeText()
        val builtShelves = HomeShelfBuilder.build(state, text, 1200.dp)
        val actions = mutableListOf<Pair<String, String>>()
        val shelves = buildList {
            if (state.selectedChip == null && builtShelves.none { it.key == "speed_dial" } && library.isNotEmpty()) {
                add(text.speedDial to library.take(12))
                actions.add("LOCAL" to "")
            }
            for (shelf in builtShelves) {
                if (shelf.items.isNotEmpty()) {
                    add(shelf.title to shelf.items)
                    val action = shelf.headerAction.name
                    val target = when (action) {
                        "BROWSE" -> shelf.browseId?.takeIf { it.isNotBlank() && !it.isPodcastBrowseId() }?.let {
                            registerBrowse(it, shelf.params, shelf.title, false)
                        }.orEmpty()
                        "LIBRARY" -> if (shelf.browseId?.startsWith("FEmusic_library") == true) "albums" else ""
                        else -> ""
                    }
                    actions.add(action to target)
                }
            }
        }

        val selectedIndex =
            state.selectedChip?.let { selected ->
                state.chips.filterPodcastChips(true).indexOfFirst { it == selected }
            } ?: -1

        return buildPage(
            title = getString(Res.string.home),
            hasMore = state.continuation != null,
            subtitle = state.selectedChip?.title.orEmpty(),
            chips = state.chips.filterPodcastChips(true).map { it.title },
            selected = selectedIndex,
            shelves = shelves,
            actions = actions,
            styles = builtShelves.associate { it.title to it.style.name } + (text.speedDial to "SPEED_DIAL"),
        )
    }

    private data class SearchCursor(val query: String, val index: Int, val items: List<YTItem>, val next: String)
    private var cursor: SearchCursor? = null

    suspend fun moreSearch(): Pair<List<SongItem>, JsonObject> {
        val current = checkNotNull(cursor)
        return loadSearch("${current.index} ${current.query}", current)
    }

    private suspend fun loadSearch(value: String, previous: SearchCursor? = null): Pair<List<SongItem>, JsonObject> {
        if (previous == null) cursor = null
        val labels = searchFilterLabels()
        val trimmed = value.trim()
        val firstToken = trimmed.substringBefore(' ')
        val parsedIndex = firstToken.toIntOrNull()
        val (rawIndex, query) =
            if (parsedIndex != null && trimmed.contains(' ')) {
                parsedIndex to trimmed.substringAfter(' ').trim()
            } else if (parsedIndex != null) {
                parsedIndex to ""
            } else {
                -1 to trimmed
            }
        val selected = if (rawIndex in searchFilters.indices) rawIndex else -1
        if (query.isBlank()) {
            return buildPage(
                title = getString(Res.string.search_online),
                chips = labels,
                selected = selected,
            )
        }

        val repository = GlobalYouTubeRepository.instance
        if (selected < 0) {
            val summaryPage = withContext(Dispatchers.IO) { repository.getSearchSummary(query) }
            val shelves =
                summaryPage.summaries.mapNotNull { summary ->
                    val filtered = BlockedContent.filterItems(summary.items)
                    if (filtered.isEmpty()) null else summary.title to filtered
                }
            if (summaryPage.onlineSearchFailed && shelves.isEmpty()) {
                throw IllegalStateException("Search failed")
            }
            return buildPage(
                title = query,
                chips = labels,
                selected = -1,
                shelves = shelves,
            )
        }

        val filter = searchFilters[selected]
        val resultPage = withContext(Dispatchers.IO) { repository.searchFiltered(query, filter, continuation = previous?.next) }
        val batch = BlockedContent.filterItems(resultPage.items.filterEpisodeSearchResults(filter))
        if (resultPage.onlineSearchFailed && batch.isEmpty()) {
            throw IllegalStateException("Search failed")
        }
        val items = previous?.items.orEmpty() + batch
        cursor = resultPage.continuation?.takeIf { it.isNotBlank() && it != previous?.next }
            ?.let { SearchCursor(query, selected, items, it) }
        val shelves = if (items.isEmpty()) emptyList() else listOf(labels[selected] to items)
        return buildPage(
            title = query,
            subtitle = labels[selected],
            hasMore = cursor != null,
            chips = labels,
            selected = selected,
            shelves = shelves,
        )
    }

    private suspend fun loadAlbum(value: String): Pair<List<SongItem>, JsonObject> {
        val token = value.trim()
        val hint = targets[token] as? Target.Album
        val albumId = hint?.id ?: token
        val repository = GlobalYouTubeRepository.instance
        val page =
            withContext(Dispatchers.IO) {
                repository.getAlbum(albumId, loadAllPages = true, applyContentFilters = true)
            } ?: throw IllegalStateException("Album not found")

        val playable = page.songs.filterNot { it.isUnavailable }
        val details = albumDetails(page)
        val result = headerOnlyPage(
            songs = playable,
            title = page.album.title.ifBlank { hint?.title.orEmpty() },
            subtitle = albumSubtitle(page.album),
            art = page.album.thumbnail?.takeIf { it.isNotBlank() } ?: hint?.art.orEmpty(),
        )
        return result.first to JsonObject(result.second + ("details" to details))
    }

    private suspend fun loadArtist(value: String): Pair<List<SongItem>, JsonObject> {
        val token = value.trim()
        val hint = targets[token] as? Target.Artist
        val artistId = hint?.id ?: token
        val repository = GlobalYouTubeRepository.instance
        val result = withContext(Dispatchers.IO) { repository.getArtist(artistId) }
        val filteredSections = BlockedContent.filterItemSections(result.sections)
        val header = filteredSections["header"]?.firstOrNull() as? ArtistItem
        val shelves =
            filteredSections.entries.mapNotNull { (title, items) ->
                if (title == "header" || items.isEmpty()) null else title to items
            }
        val subtitle =
            listOfNotNull(
                header?.monthlyListeners?.takeIf { it.isNotBlank() },
                header?.subscribers?.takeIf { it.isNotBlank() },
            ).distinct().joinToString(" • ").ifBlank { header?.description.orEmpty() }

        val data = buildPage(
            title = header?.title?.ifBlank { null } ?: hint?.title.orEmpty(),
            subtitle = subtitle,
            actions = shelves.map { (title, _) ->
                val section = result.sectionBrowseIds[title]
                val id = section?.first
                if (id.isNullOrBlank()) "LOCAL" to ""
                else "BROWSE" to registerBrowse(id, section.second, title, false)
            },
            art = (header?.thumbnail ?: header?.banner)?.takeIf { it.isNotBlank() } ?: hint?.art.orEmpty(),
            shelves = shelves,
        )
        if (header == null) return data
        return data.first to JsonObject(data.second + ("details" to artistDetails(header)))
    }

    private suspend fun loadRemotePlaylist(value: String): Pair<List<SongItem>, JsonObject> {
        val token = value.trim()
        val hint = targets[token] as? Target.Remote
        val playlistId = hint?.id ?: token
        val repository = GlobalYouTubeRepository.instance
        val page =
            withContext(Dispatchers.IO) {
                val initial = repository.getPlaylistPageData(playlistId, applyContentFilters = true)
                if (initial.hasMore) repository.completePlaylistPage(initial, applyContentFilters = true) else initial
            }
        val header = page.sections["header"]?.firstOrNull() as? PlaylistItem
        val playable = page.songs.filterNot { it.isUnavailable }
        val result = headerOnlyPage(
            songs = playable,
            title = header?.title?.ifBlank { null } ?: hint?.title.orEmpty(),
            subtitle = header?.let(::playlistSubtitle).orEmpty(),
            description = header?.description.orEmpty(),
            art =
                (header?.customThumbnail ?: header?.thumbnail ?: header?.artworkThumbnails?.firstOrNull())
                    ?.takeIf { it.isNotBlank() }
                    ?: hint?.art.orEmpty(),
        )
        val editable = FlutterRemote.editableId(page)
        if (editable == null && (header == null || playlistId.removePrefix("VL") == "LM")) return result
        val saved = if (editable == null) withContext(Dispatchers.IO) {
            val dao = org.koin.core.context.GlobalContext.get().get<com.metrolist.shared.db.MusicDatabase>().dao()
            (dao.findPlaylistEntity(playlistId) ?: dao.findPlaylistEntity(playlistId.removePrefix("VL")))?.bookmarkedAt != null
        } else false
        return result.first to buildJsonObject {
            result.second.forEach { (key, value) -> put(key, value) }
            put("details", buildJsonObject {
                if (editable != null) put("editableRemoteId", editable)
                else {
                    put("id", playlistId)
                    put("saved", saved)
                    put("count", playable.size)
                    put("playParams", header?.playEndpointParams.orEmpty())
                    put("radioParams", header?.radioEndpointParams.orEmpty())
                }
            })
        }
    }

    private suspend fun loadBrowse(value: String): Pair<List<SongItem>, JsonObject> {
        val token = value.trim()
        val target =
            (targets[token] as? Target.Browse)
                ?: Target.Browse(
                    browseId = token,
                    params = null,
                    title = null,
                    isPodcast = token.isPodcastBrowseId(),
                )
        val repository = GlobalYouTubeRepository.instance
        if (target.isPodcast) {
            val podcastPage =
                try {
                    withContext(Dispatchers.IO) { repository.getPodcast(target.browseId) }
                } catch (cancelled: CancellationException) {
                    throw cancelled
                } catch (_: Exception) {
                    null
                }
            if (podcastPage != null) {
                val subtitle =
                    listOfNotNull(
                        podcastPage.podcast.author?.takeIf { it.isNotBlank() },
                        podcastPage.podcast.episodeCount?.takeIf { it.isNotBlank() },
                    ).joinToString(" • ")
                val episodes = BlockedContent.filterItems(podcastPage.episodes)
                val shelves = if (episodes.isEmpty()) emptyList() else listOf(podcastPage.podcast.title to episodes)
                return buildPage(
                    title = podcastPage.podcast.title.ifBlank { target.title.orEmpty() },
                    subtitle = subtitle,
                    art = podcastPage.podcast.thumbnail.orEmpty(),
                    shelves = shelves,
                )
            }
        }

        val page =
            withContext(Dispatchers.IO) {
                repository.getBrowsePageData(target.browseId, target.params, target.title, loadAllPages = false)
            }
        val personal = GlobalYouTube.innerTube.useLoginForBrowse ||
            target.browseId.startsWith("FEmusic_library") ||
            target.browseId.startsWith("FEmusic_moods_and_genres") ||
            target.browseId in setOf("VLSE", "VLRDPN")
        val initial = BrowseCursor(page.title ?: target.title.orEmpty(), page.sections, page.continuation, personal)
        browseCursor = initial
        return if (initial.sections.isEmpty() && !initial.next.isNullOrBlank()) moreBrowse() else browsePage(initial)
    }

    private data class BrowseCursor(
        val title: String,
        val sections: List<com.metrolist.shared.model.HomeSection>,
        val next: String?,
        val personal: Boolean,
    )
    private var browseCursor: BrowseCursor? = null

    suspend fun moreBrowse(): Pair<List<SongItem>, JsonObject> {
        val current = checkNotNull(browseCursor)
        val token = checkNotNull(current.next)
        val (extra, next) = withContext(Dispatchers.IO) {
            GlobalYouTubeRepository.instance.getHomeSectionsContinuation(token, isPersonal = current.personal, loadAllPages = false)
        }
        val updated = current.copy(sections = current.sections + extra, next = next?.takeUnless { it == token })
        return browsePage(updated).also { browseCursor = updated }
    }

    private fun browsePage(state: BrowseCursor): Pair<List<SongItem>, JsonObject> {
        val sections = BlockedContent.filterSections(state.sections).filter { it.items.isNotEmpty() }
        return buildPage(
            title = state.title,
            shelves = sections.map { it.title.ifBlank { state.title } to it.items },
            actions = sections.map { section ->
                val id = section.browseId
                if (id.isNullOrBlank()) "LOCAL" to ""
                else "BROWSE" to registerBrowse(id, section.params, section.title, false)
            },
            hasMore = !state.next.isNullOrBlank(),
        )
    }

    private fun registerTarget(rawId: String, target: Target): String {
        val clean = rawId.trim()
        val key =
            if (clean.isNotEmpty() && clean.none(Char::isWhitespace)) {
                clean
            } else {
                "t${nextToken.incrementAndGet()}"
            }
        targets[key] = target
        return key
    }

    private fun registerBrowse(
        browseId: String,
        params: String?,
        title: String?,
        isPodcast: Boolean,
    ): String {
        val cleanId = browseId.trim()
        val spec = Triple(cleanId, params, isPodcast)
        val existing = browseTokens[spec]
        if (existing != null) {
            if (!title.isNullOrBlank()) {
                targets[existing] = Target.Browse(cleanId, params, title, isPodcast)
            }
            return existing
        }
        val key =
            if (params == null && cleanId.isNotEmpty() && cleanId.none(Char::isWhitespace)) {
                cleanId
            } else {
                "b${nextToken.incrementAndGet()}"
            }
        browseTokens[spec] = key
        targets[key] = Target.Browse(cleanId, params, title, isPodcast)
        return key
    }

    private fun headerOnlyPage(
        songs: List<SongItem>,
        title: String,
        description: String = "",
        subtitle: String = "",
        art: String = "",
    ): Pair<List<SongItem>, JsonObject> =
        songs to buildJsonObject {
            put("description", description)
            put("title", title)
            put("subtitle", subtitle)
            put("art", art)
            put("chips", buildJsonArray {})
            put("selected", -1)
            put("shelves", buildJsonArray {})
        }

    private fun buildPage(
        title: String,
        subtitle: String = "",
        art: String = "",
        chips: List<String> = emptyList(),
        selected: Int = -1,
        shelves: List<Pair<String, List<YTItem>>> = emptyList(),
        styles: Map<String, String> = emptyMap(),
        actions: List<Pair<String, String>> = emptyList(),
        hasMore: Boolean = false,
    ): Pair<List<SongItem>, JsonObject> {
        val songs = mutableListOf<SongItem>()
        val shelvesJson = buildJsonArray {
            for ((index, shelf) in shelves.withIndex()) {
                val (shelfTitle, items) = shelf
                val cards = buildJsonArray {
                    for (item in items) {
                        if (!item.isPodcast) add(itemCard(item, songs))
                    }
                }
                if (cards.isNotEmpty()) {
                    add(
                        buildJsonObject {
                            put("title", shelfTitle)
                            actions.getOrNull(index)?.let { (action, destination) ->
                                put("action", action)
                                put("destination", destination)
                            }
                            put("style", styles[shelfTitle].orEmpty())
                            put("items", cards)
                        },
                    )
                }
            }
        }
        val page = buildJsonObject {
            put("title", title)
            put("subtitle", subtitle)
            put("art", art)
            put("chips", buildJsonArray { chips.forEach { add(it) } })
            put("selected", selected)
            put("shelves", shelvesJson)
            put("hasMore", hasMore)
        }
        return songs to page
    }

    private fun itemCard(item: YTItem, songs: MutableList<SongItem>): JsonObject =
        when (item) {
            is SongItem -> {
                val key = songs.size
                songs.add(item)
                cardJson(
                    id = singleLineId(item.id),
                    title = item.title,
                    artist = songArtist(item),
                    art = item.thumbnail.orEmpty(),
                    kind = "song",
                    key = key,
                )
            }

            is EpisodeItem -> {
                val song = item.toSongItem()
                val key = songs.size
                songs.add(song)
                cardJson(
                    id = singleLineId(song.id),
                    title = item.title,
                    artist = item.author?.name?.takeIf { it.isNotBlank() } ?: item.subtitle.orEmpty(),
                    art = item.thumbnail.orEmpty(),
                    kind = "song",
                    key = key,
                )
            }

            is AlbumItem -> {
                val art = item.thumbnail.orEmpty()
                val cardId = registerTarget(item.id, Target.Album(item.id, item.title, art))
                cardJson(
                    id = cardId,
                    title = item.title,
                    artist = albumSubtitle(item),
                    art = art,
                    kind = "album",
                    key = -1,
                )
            }

            is ArtistItem -> {
                val art = (item.thumbnail ?: item.banner).orEmpty()
                val cardId = registerTarget(item.id, Target.Artist(item.id, item.title, art))
                cardJson(
                    id = cardId,
                    title = item.title,
                    artist = artistSubtitle(item),
                    art = art,
                    kind = "artist",
                    key = -1,
                )
            }

            is PlaylistItem -> {
                val art = (item.customThumbnail ?: item.thumbnail ?: item.artworkThumbnails.firstOrNull()).orEmpty()
                val cardId = registerTarget(item.id, Target.Remote(item.id, item.title, art))
                cardJson(
                    id = cardId,
                    title = item.title,
                    artist = playlistSubtitle(item),
                    art = art,
                    kind = "playlist",
                    key = -1,
                )
            }

            is BrowseItem -> {
                val cardId = registerBrowse(item.id, item.params, item.title, isPodcast = item.id.isPodcastBrowseId())
                cardJson(
                    id = cardId,
                    title = item.title,
                    artist = item.subtitle.orEmpty(),
                    art = item.thumbnail.orEmpty(),
                    kind = "browse",
                    key = -1,
                )
            }

            is PodcastItem -> {
                val cardId = registerBrowse(item.id, params = null, title = item.title, isPodcast = true)
                val artist =
                    listOfNotNull(
                        item.author?.takeIf { it.isNotBlank() },
                        item.episodeCount?.takeIf { it.isNotBlank() },
                    ).joinToString(" • ")
                cardJson(
                    id = cardId,
                    title = item.title,
                    artist = artist,
                    art = item.thumbnail.orEmpty(),
                    kind = "browse",
                    key = -1,
                )
            }
        }

    private fun cardJson(
        id: String,
        title: String,
        artist: String,
        art: String,
        kind: String,
        key: Int,
    ): JsonObject =
        buildJsonObject {
            put("id", id)
            put("title", title)
            put("artist", artist)
            put("art", art)
            put("kind", kind)
            put("key", key)
        }

    private fun singleLineId(raw: String): String =
        raw.trim().replace(Regex("\\s+"), "_")

    private fun songArtist(song: SongItem): String =
        song.artists.joinToString(", ") { it.name }.ifBlank { song.album?.name.orEmpty() }

    private fun albumSubtitle(album: AlbumItem): String =
        listOfNotNull(
            album.artists.joinToString(", ") { it.name }.takeIf { it.isNotBlank() },
            album.year?.takeIf { it.isNotBlank() },
        ).joinToString(" • ")

    private fun artistSubtitle(artist: ArtistItem): String =
        artist.subscribers?.takeIf { it.isNotBlank() }
            ?: artist.monthlyListeners?.takeIf { it.isNotBlank() }.orEmpty()

    private fun playlistSubtitle(playlist: PlaylistItem): String =
        listOfNotNull(
            playlist.author?.takeIf { it.isNotBlank() },
            playlist.songCount?.takeIf { it.isNotBlank() } ?: playlist.subtitle?.takeIf { it.isNotBlank() },
        ).distinct().joinToString(" • ")
}
