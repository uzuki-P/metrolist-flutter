package com.metrolist.desktop

import com.metrolist.desktop.history.HistoryRepository
import com.metrolist.shared.db.MusicDatabase
import com.metrolist.shared.db.entities.SpeedDialItem
import com.metrolist.shared.generated.resources.Res
import com.metrolist.shared.generated.resources.history
import com.metrolist.shared.model.BuiltinPlaylist
import com.metrolist.shared.model.speedDialItemId
import com.metrolist.shared.db.HistoryStatisticsSnapshot
import com.metrolist.shared.model.AlbumTiny
import com.metrolist.shared.model.ArtistTiny
import com.metrolist.shared.model.HistorySortMode
import com.metrolist.shared.model.SortDirection
import com.metrolist.shared.model.SongItem
import kotlinx.serialization.json.*
import org.jetbrains.compose.resources.getString
import org.koin.core.context.GlobalContext

private fun database() = GlobalContext.get().get<MusicDatabase>()

private suspend fun isHistoryPinned() =
    database().speedDialDao().getAllOnce()
        .any { speedDialItemId(it.id) == speedDialItemId(BuiltinPlaylist.HISTORY.id) }

/** The history page's "details" object, which drives the header's Speed Dial action. */
internal suspend fun historyDetails() = buildJsonObject { put("pinned", isHistoryPinned()) }

internal suspend fun historyRows(limit: Int, payload: String) = with(Json.parseToJsonElement(payload).jsonObject) {
    HistoryRepository.getHistoryPage(
        limit = limit,
        offset = 0,
        query = get("query")?.jsonPrimitive?.content.orEmpty(),
        sortMode = when (get("sort")?.jsonPrimitive?.content) {
            "artist" -> HistorySortMode.ARTIST
            "title" -> HistorySortMode.TITLE
            "listening" -> HistorySortMode.PLAY_TIME
            else -> HistorySortMode.DATE_LISTENED
        },
        direction = if (get("asc")?.jsonPrimitive?.booleanOrNull == true) SortDirection.ASCENDING else SortDirection.DESCENDING,
    )
}

internal suspend fun changeHistory(action: String, payload: String): Boolean {
    val data = Json.parseToJsonElement(payload).jsonObject
    val ids = data.getValue("ids").jsonArray.map { it.jsonPrimitive.long }.toSet()
    when (action) {
        "sync" -> return HistoryRepository.syncFromYouTubeHistory()
        "pin", "unpin" -> {
            val dao = database().speedDialDao()
            val playlist = BuiltinPlaylist.HISTORY.playlist(getString(Res.string.history))
            if (action == "pin") dao.pin(SpeedDialItem.fromYTItem(playlist)) else dao.unpin(playlist.id)
            // pin() ignores requests past the Speed Dial limit.
            return isHistoryPinned() == (action == "pin")
        }
        "edit" -> {
            val title = data.getValue("title").jsonPrimitive.content.trim()
            val artist = data.getValue("artist").jsonPrimitive.content.trim()
            require(title.isNotEmpty() && artist.isNotEmpty())
            val album = data.getValue("album").jsonPrimitive.content.trim()
            HistoryRepository.updateHistoryEntry(ids.single(), title, artist, album.ifEmpty { null })
        }
        "delete" -> {
            require(ids.isNotEmpty())
            HistoryRepository.deleteHistoryEntries(ids, data["remote"]?.jsonPrimitive?.booleanOrNull == true)
        }
        else -> return false
    }
    return true
}

internal fun statisticsPage(
    period: String,
    snap: HistoryStatisticsSnapshot,
    known: Map<String, SongItem>,
): Pair<List<SongItem>, JsonObject> {
    val byId = snap.songItems.associateBy { it.id }
    val ranked = snap.songs
    val playable = ranked.filterNot { it.songId.startsWith("lastfm:") }
    val keys = playable.mapIndexed { i, song -> song.songId to i }.toMap()
    val mapped = playable.map { g ->
        byId[g.songId] ?: known[g.songId] ?: SongItem(
            id = g.songId,
            title = g.title,
            artists = listOf(ArtistTiny(id = null, name = g.artists)),
            album = g.album?.let { AlbumTiny(id = g.albumId.orEmpty(), name = it) },
            duration = g.duration,
            thumbnail = g.thumbnailUrl,
        )
    }
    val data = buildJsonObject {
        put("stats", buildJsonObject {
            put("period", period)
            for ((name, buckets) in listOf("daily" to snap.daily, "hourly" to snap.hourly)) {
                put(name, buildJsonArray {
                    buckets.forEach { bucket ->
                        add(buildJsonObject {
                            put("label", bucket.bucket)
                            put("plays", bucket.playCount)
                        })
                    }
                })
            }
            put("plays", snap.totals.playCount)
            put("timeMs", snap.totals.playTimeMs)
            put("trackCount", snap.songs.size)
            put("albumCount", snap.albums.size)
            put("artistCount", snap.artists.size)
            put("songs", buildJsonArray {
                ranked.forEach { g ->
                    add(buildJsonObject {
                        put("key", keys[g.songId] ?: -1)
                        put("id", g.songId)
                        put("title", g.title)
                        put("artist", g.artists)
                        put("art", g.thumbnailUrl.orEmpty())
                        put("playCount", g.playCount)
                        put("playTimeMs", g.playTimeMs)
                    })
                }
            })
            put("albums", buildJsonArray {
                snap.albums.forEach { a ->
                    add(buildJsonObject {
                        put("id", a.id.orEmpty())
                        put("title", a.name)
                        put("artist", a.artists)
                        put("art", a.thumbnailUrl.orEmpty())
                        put("playCount", a.playCount)
                    })
                }
            })
            put("artists", buildJsonArray {
                snap.artists.forEach { a ->
                    add(buildJsonObject {
                        put("id", a.id.orEmpty())
                        put("title", a.name)
                        put("art", a.thumbnailUrl?.takeIf { it.isNotBlank() }
                            ?: snap.songs.firstOrNull { it.artists.contains(a.name) }?.thumbnailUrl.orEmpty())
                        put("playCount", a.playCount)
                    })
                }
            })
        })
    }
    return mapped to data
}
