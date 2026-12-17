package com.metrolist.desktop

import com.metrolist.desktop.storage.DownloadManager
import com.metrolist.shared.settings.BlockedContent
import com.metrolist.shared.settings.Settings
import com.metrolist.shared.db.MusicDatabase
import com.metrolist.shared.model.AlbumPage
import com.metrolist.shared.model.ArtistItem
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
import kotlinx.coroutines.flow.first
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
internal suspend fun changePlaylistCover(db: MusicDatabase, id: String, path: String): Boolean {
    val repository = GlobalYouTubeRepository.instance
    val previous = db.dao().findPlaylistEntity(id)?.customThumbnailUrl
    val root = File(File(requireNotNull(System.getenv("APPIMAGE"))).parentFile, "covers")
    val ok = if (path.isEmpty()) {
        removeStoredPlaylistCover(db, repository, id, removeFromYouTube = false).isSuccess
    } else {
        val source = File(path)
        require(source.isFile && source.length() in 1..25_000_000L)
        ImageIO.createImageInputStream(source).use { input ->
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
