package com.metrolist.desktop

import com.metrolist.shared.model.AlbumItem
import com.metrolist.shared.model.ArtistItem
import com.metrolist.shared.model.PlaylistItem
import com.metrolist.shared.model.SongItem
import com.metrolist.shared.model.YTItem
import com.metrolist.shared.model.isPodcast
import com.metrolist.shared.state.GlobalYouTubeRepository
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.add
import kotlinx.serialization.json.buildJsonArray
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.put

/**
 * Text suggestions plus recommended media cards for the search overlay. Songs are handed to
 * [remember] on the caller's context so later commands can resolve them by ID.
 */
internal suspend fun flutterSuggestions(query: String, remember: (SongItem) -> Unit): JsonObject {
    val result = withContext(Dispatchers.IO) { GlobalYouTubeRepository.instance.getSearchSuggestions(query) }
    val cards = result?.recommendedItems.orEmpty()
        .filterNot { it.isPodcast }
        .mapNotNull { suggestionCard(it, remember) }
        .take(6)
    return buildJsonObject {
        put("suggestions", buildJsonArray { result?.queries.orEmpty().distinct().take(10).forEach { add(it) } })
        put("recommendations", buildJsonArray { cards.forEach { add(it) } })
    }
}

private fun suggestionCard(item: YTItem, remember: (SongItem) -> Unit): JsonObject? {
    val (kind, subtitle, art) = when (item) {
        is SongItem -> {
            remember(item)
            Triple("song", item.artists.joinToString(", ") { it.name }, item.thumbnail)
        }
        is AlbumItem -> Triple(
            "album",
            listOfNotNull(item.artists.joinToString(", ") { it.name }, item.year)
                .filter { it.isNotBlank() }.joinToString(" • "),
            item.thumbnail,
        )
        is ArtistItem -> Triple(
            "artist",
            item.subscribers?.takeIf { it.isNotBlank() } ?: item.monthlyListeners,
            item.thumbnail ?: item.banner,
        )
        is PlaylistItem -> Triple(
            "playlist",
            item.author,
            item.customThumbnail ?: item.thumbnail ?: item.artworkThumbnails.firstOrNull(),
        )
        else -> return null
    }
    return buildJsonObject {
        put("id", item.id)
        put("title", item.title)
        put("artist", subtitle.orEmpty())
        put("art", art.orEmpty())
        put("kind", kind)
        put("key", -1)
    }
}
