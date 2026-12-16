package com.metrolist.desktop

import com.metrolist.desktop.state.playback.PlayerState
import com.metrolist.shared.db.MusicDatabase
import com.metrolist.shared.db.entities.SpeedDialItem
import com.metrolist.shared.model.SongItem
import com.metrolist.shared.model.editSongMetadata
import com.metrolist.shared.model.resetSongMetadata
import com.metrolist.shared.model.speedDialItemId
import com.metrolist.shared.settings.BlockedContent
import com.metrolist.shared.state.SongLibraryState
import com.metrolist.shared.state.SongLikeState
import com.metrolist.shared.state.SongMetadataState
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.withContext
import kotlinx.coroutines.withTimeoutOrNull
import kotlinx.serialization.json.*
import org.koin.core.context.GlobalContext

private fun database() = GlobalContext.get().get<MusicDatabase>()

private fun SongItem.menuArtist() = artists.firstOrNull { !it.id.isNullOrBlank() }

private suspend fun isPinned(id: String) =
    database().speedDialDao().getAllOnce().any { speedDialItemId(it.id) == speedDialItemId(id) }

// The displayed values: stored custom metadata wins over whatever the caller's list still holds.
private suspend fun displayed(song: SongItem): Triple<String, String, Boolean> {
    val current = SongMetadataState.apply(song)
    val custom = database().dao().songCustomMetadata(song.id)
    val title = custom?.customTitle?.takeIf(String::isNotBlank) ?: current.canonicalTitle ?: current.title
    val artist = custom?.customArtist?.takeIf(String::isNotBlank)
        ?: (current.canonicalArtists ?: current.artists).firstOrNull()?.name.orEmpty()
    return Triple(title, artist, custom?.customTitle != null || custom?.customArtist != null)
}

suspend fun flutterSongState(song: SongItem): JsonObject {
    val pinned = withContext(Dispatchers.IO) { isPinned(song.id) }
    val (title, artist, customized) = withContext(Dispatchers.IO) { displayed(song) }
    val blockable = song.menuArtist()
    return buildJsonObject {
        put("pinned", pinned)
        put("canLibrary", SongLibraryState.canToggle(song))
        put("inLibrary", SongLibraryState.isInLibrary(song))
        put("disliked", SongLikeState.isDisliked(song.id))
        put("artistId", blockable?.id.orEmpty())
        put("artistBlocked", BlockedContent.isArtistBlocked(blockable?.id))
        put("title", title)
        put("artist", artist)
        put("customized", customized)
    }
}

/** Actions name the wanted end state, so a stale or repeated request never flips it back. */
suspend fun flutterSongAction(song: SongItem, action: String, payload: String): Boolean =
    try {
        when (action) {
            "pin", "unpin" -> withContext(Dispatchers.IO) {
                val dao = database().speedDialDao()
                if (action == "pin") dao.pin(SpeedDialItem.fromYTItem(song)) else dao.unpin(song.id)
                // pin() ignores requests past the Speed Dial limit.
                isPinned(song.id) == (action == "pin")
            }
            "addLibrary", "removeLibrary" -> {
                val wanted = action == "addLibrary"
                if (!SongLibraryState.canToggle(song)) {
                    false
                } else if (SongLibraryState.isInLibrary(song) == wanted) {
                    true
                } else {
                    SongLibraryState.toggle(song)
                    // toggle() is fire and forget; success shows up as the new membership.
                    withTimeoutOrNull(15_000) {
                        while (SongLibraryState.isInLibrary(song) != wanted) delay(100)
                        true
                    } == true
                }
            }
            "dislike", "undislike" -> withContext(Dispatchers.Main) {
                val wanted = action == "dislike"
                if (SongLikeState.isDisliked(song.id) != wanted) PlayerState.toggleDislike(song)
                SongLikeState.isDisliked(song.id) == wanted
            }
            "blockArtist", "unblockArtist" -> withContext(Dispatchers.Main) {
                val artist = song.menuArtist()
                if (artist == null) {
                    false
                } else {
                    if (action == "blockArtist") PlayerState.blockArtist(artist)
                    else BlockedContent.unblockArtist(artist.id.orEmpty())
                    true
                }
            }
            "edit" -> withContext(Dispatchers.IO) {
                val data = Json.parseToJsonElement(payload).jsonObject
                val title = data["title"]?.jsonPrimitive?.content?.trim().orEmpty()
                val artist = data["artist"]?.jsonPrimitive?.content?.trim().orEmpty()
                if (title.isEmpty() || artist.isEmpty()) {
                    false
                } else {
                    val (oldTitle, oldArtist) = displayed(song)
                    editSongMetadata(
                        database(),
                        song,
                        title.takeUnless { it == oldTitle.trim() },
                        artist.takeUnless { it == oldArtist.trim() },
                    )
                    true
                }
            }
            "resetMetadata" -> withContext(Dispatchers.IO) {
                resetSongMetadata(database(), song.id)
                true
            }
            else -> false
        }
    } catch (cancelled: CancellationException) {
        throw cancelled
    } catch (_: Exception) {
        false
    }
