package com.metrolist.desktop

import com.metrolist.desktop.history.HistoryRepository
import com.metrolist.desktop.state.playback.PlayerState
import com.metrolist.desktop.storage.DownloadManager
import com.metrolist.shared.settings.BlockedContent
import com.metrolist.shared.settings.Settings
import com.metrolist.shared.api.PlaylistSongAlreadyPresentException
import com.metrolist.shared.api.YouTubeRepository
import com.metrolist.shared.db.MusicDatabase
import com.metrolist.shared.db.entities.Song
import com.metrolist.shared.model.AlbumPage
import com.metrolist.shared.model.ArtistItem
import com.metrolist.shared.model.ArtistTiny
import com.metrolist.shared.model.SongItem
import com.metrolist.shared.playlist.addSongToStoredPlaylist
import com.metrolist.shared.playlist.removeStoredPlaylistCover
import com.metrolist.shared.playlist.setStoredPlaylistCover
import com.metrolist.shared.state.AlbumLikeState
import com.metrolist.shared.state.GlobalYouTubeRepository
import com.metrolist.shared.state.resolveArtistSubscribed
import com.metrolist.shared.state.setArtistSubscribed
import java.io.File
import java.util.UUID
import javax.imageio.ImageIO
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.withContext
import kotlinx.serialization.json.*
import org.koin.core.context.GlobalContext

internal suspend fun albumDetails(page: AlbumPage) = buildJsonObject {
    put("id", page.album.id)
    put("saved", AlbumLikeState.albumLiked(page.album.id).first())
    put("artists", buildJsonArray {
        page.album.artists.forEach { artist ->
            if (!artist.id.isNullOrBlank()) add(buildJsonObject {
                put("id", artist.id)
                put("title", artist.name)
            })
        }
    })
    put("versions", buildJsonArray {
        page.otherVersions.filter { it.id != page.album.id }.forEach { version ->
            add(buildJsonObject {
                put("id", version.id)
                put("title", version.title)
                put("art", version.thumbnail.orEmpty())
                put("year", version.year?.toString().orEmpty())
            })
        }
    })
    put("about", page.description.orEmpty())
}

internal suspend fun artistDetails(artist: ArtistItem) = buildJsonObject {
    val db = GlobalContext.get().get<MusicDatabase>()
    put("id", artist.id)
    put("saved", db.resolveArtistSubscribed(GlobalYouTubeRepository.instance, artist.id, artist.isSubscribed))
    put("about", artist.description.orEmpty())
    put("photos", buildJsonArray {
        listOfNotNull(artist.thumbnail, artist.banner).filter { it.isNotBlank() }.distinct().forEach { add(JsonPrimitive(it)) }
    })
}

internal suspend fun saveCollection(db: MusicDatabase, mode: String, page: JsonObject, desired: Boolean): Boolean {
    val details = page.getValue("details").jsonObject
    val id = details.getValue("id").jsonPrimitive.content
    val repository = GlobalYouTubeRepository.instance
    return when (mode) {
        "artist" -> db.setArtistSubscribed(repository, id, page.getValue("title").jsonPrimitive.content,
            desired, page["art"]?.jsonPrimitive?.content)
        "album" -> {
            if (AlbumLikeState.albumLiked(id).first() == desired) return true
            val album = repository.getAlbum(id, loadAllPages = true) ?: return false
            val saved = CompletableDeferred<Boolean>()
            AlbumLikeState.toggleAlbumLike(album.album, album.songs) { result ->
                saved.complete(result.getOrNull() == desired)
            }
            val success = saved.await()
            if (success && desired && Settings.shared.autoDownloadSavedCollections) {
                DownloadManager.downloadAll(BlockedContent.filterSongs(album.songs))
            }
            success
        }
        else -> false
    }
}

// Copy the image into the portable profile. Never send a caller-supplied filesystem path to the renderer.
private fun coverSource(path: String): Any {
    if (!path.startsWith("https://")) {
        return File(path).also { require(it.isFile && it.length() in 1..25_000_000L) }
    }
    val uri = java.net.URI(path)
    require(uri.userInfo == null && uri.port in setOf(-1, 443))
    require(listOf(".ytimg.com", ".googleusercontent.com", ".ggpht.com").any { uri.host.lowercase().endsWith(it) })
    val connection = uri.toURL().openConnection() as java.net.HttpURLConnection
    try {
        connection.instanceFollowRedirects = false
        connection.connectTimeout = 5000
        connection.readTimeout = 10000
        require(connection.responseCode == 200)
        val bytes = connection.inputStream.use { it.readNBytes(8_000_001) }
        require(bytes.size in 1..8_000_000)
        return bytes.inputStream()
    } finally {
        connection.disconnect()
    }
}

internal suspend fun changePlaylistCover(db: MusicDatabase, id: String, path: String): Boolean {
    val repository = GlobalYouTubeRepository.instance
    val previous = db.dao().findPlaylistEntity(id)?.customThumbnailUrl
    val root = File(File(requireNotNull(System.getenv("APPIMAGE"))).parentFile, "covers")
    val ok = if (path.isEmpty()) {
        removeStoredPlaylistCover(db, repository, id, removeFromYouTube = false).isSuccess
    } else {
        ImageIO.createImageInputStream(coverSource(path)).use { input ->
            val reader = ImageIO.getImageReaders(input).next()
            try {
                reader.input = input
                require(reader.getWidth(0).toLong() * reader.getHeight(0) <= 32_000_000L)
                val image = reader.read(0)
                root.mkdirs()
                val file = File(root, "${UUID.randomUUID()}.png")
                check(ImageIO.write(image, "png", file))
                setStoredPlaylistCover(db, repository, id, file.absolutePath).isSuccess.also {
                    if (!it) file.delete()
                }
            } finally {
                reader.dispose()
            }
        }
    }
    if (ok && previous != null) {
        val old = File(previous)
        if (old.parentFile == root && old.name.matches(Regex("[a-f0-9-]{36}[.]png"))) old.delete()
    }
    return ok
}

internal suspend fun libraryCollections(db: MusicDatabase, mode: String): JsonObject {
    val dao = db.dao()
    val cards = buildJsonArray {
        if (mode != "library_artists") {
            dao.albumsByNameAsc(includeBookmarked = true).first().forEach { album ->
                add(buildJsonObject {
                    put("kind", "album")
                    put("id", album.id)
                    put("title", album.title)
                    put("artist", album.artists.joinToString { it.name })
                    put("art", album.thumbnailUrl.orEmpty())
                    put("key", -1)
                })
            }
        }
        if (mode != "library_albums") {
            dao.artistsByNameAsc(includeBookmarked = true).first().forEach { artist ->
                add(buildJsonObject {
                    put("kind", "artist")
                    put("id", artist.id)
                    put("title", artist.title)
                    put("artist", "${artist.songCount} songs")
                    put("art", artist.thumbnailUrl.orEmpty())
                    put("key", -1)
                })
            }
        }
    }
    return buildJsonObject {
        put("shelves", buildJsonArray {
            add(buildJsonObject {
                put("style", "CAROUSEL")
                put("title", "")
                put("items", cards)
            })
        })
    }
}

/**
 * For each stored playlist, album and artist: whether one of its songs matches the query,
 * and how often its songs were played. Keys are "type:id", as the library cards use them.
 */
internal suspend fun libraryIndex(db: MusicDatabase, payload: String): JsonObject = withContext(Dispatchers.IO) {
    val query = Json.parseToJsonElement(payload).jsonObject["query"]?.jsonPrimitive?.content?.trim().orEmpty()
    val dao = db.dao()
    val played = HistoryRepository.getMostPlayed(Int.MAX_VALUE).associate { it.songId to it.playCount.toLong() }
    val matches = mutableListOf<String>()
    val plays = mutableMapOf<String, Long>()
    fun Song.matches() = listOfNotNull(song.title, song.customTitle, song.customArtist)
        .plus(artists.map { it.name })
        .any { it.contains(query, ignoreCase = true) }
    fun index(key: String, songs: List<Song>) {
        if (query.isNotEmpty() && songs.any { it.matches() }) matches += key
        val count = songs.distinctBy { it.song.id }.sumOf { played[it.song.id] ?: 0L }
        if (count > 0) plays[key] = count
    }
    dao.allPlaylists().first().forEach { playlist ->
        index("playlist:${playlist.id}", dao.playlistSongs(playlist.id).first().filter { it.songs.isNotEmpty() }.map { it.song })
    }
    dao.albumsByNameAsc(includeBookmarked = true).first().forEach { album ->
        index("album:${album.id}", dao.storedAlbumSongs(album.id).first())
    }
    dao.artistsByNameAsc(includeBookmarked = true).first().forEach { artist ->
        index("artist:${artist.id}", dao.artistSongsByNameAsc(artist.id).first())
    }
    buildJsonObject {
        put("matches", buildJsonArray { matches.forEach { add(JsonPrimitive(it)) } })
        put("plays", buildJsonObject { plays.forEach { (key, count) -> put(key, count) } })
    }
}

/** Songs already in the playlist are skipped. The add finishes even if the user leaves the page. */
internal suspend fun addCollectionToPlaylist(
    db: MusicDatabase,
    repository: YouTubeRepository,
    playlistId: String,
    songs: List<SongItem>,
) = withContext(Dispatchers.IO) {
    var failure: Throwable? = null
    songs.distinctBy { it.id }.forEach { song ->
        addSongToStoredPlaylist(db, repository, playlistId, song).exceptionOrNull()
            ?.takeUnless { it is PlaylistSongAlreadyPresentException }
            ?.let { failure = it }
    }
    failure?.let { throw it }
}

internal suspend fun setCollectionArtistBlocked(id: String, blocked: Boolean, payload: String): JsonObject {
    val data = Json.parseToJsonElement(payload).jsonObject
    fun field(name: String) = data[name]?.jsonPrimitive?.content.orEmpty()
    withContext(Dispatchers.Main) {
        if (blocked) {
            PlayerState.blockArtist(ArtistTiny(id = id, name = field("name"), thumbnail = field("art").ifBlank { null }))
        } else {
            BlockedContent.unblockArtist(id)
        }
    }
    return buildJsonObject { put("success", true) }
}
