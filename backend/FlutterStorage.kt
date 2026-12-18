package com.metrolist.desktop

import coil3.PlatformContext
import com.metrolist.desktop.storage.DownloadManager
import com.metrolist.desktop.storage.SongCacheManager
import com.metrolist.desktop.utils.DesktopImageLoader
import com.metrolist.shared.settings.BlockedContent
import com.metrolist.shared.settings.Settings
import com.metrolist.shared.storage.DesktopAnimatedArtworkCache
import com.metrolist.shared.storage.ResizableImageDiskCache
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import kotlinx.serialization.json.*
import java.io.File

// Cache management and blocked content, backed by the same engine objects as v14's StorageSettings screen.

private fun imageCache() = DesktopImageLoader.create(PlatformContext.INSTANCE).diskCache as? ResizableImageDiskCache

private fun mb(value: Long) = value * 1024L * 1024L

private fun fileSize(path: String?) = path?.let { File(it).length() } ?: 0L

private suspend fun storageOverview(): JsonObject = withContext(Dispatchers.IO) {
    val directory = DownloadManager.getDownloadDir()
    buildJsonObject {
        put("success", true)
        put("downloadBytes", DownloadManager.downloadedFiles.value.sumOf { fileSize(it.audioFilePath) + fileSize(it.thumbnailFilePath) })
        put("songBytes", SongCacheManager.getCacheSizeBytes())
        put("imageBytes", imageCache()?.size ?: 0L)
        put("animatedBytes", DesktopAnimatedArtworkCache.get().sizeBytes())
        put("songLimitMb", SongCacheManager.getMaxCacheSizeMB())
        put("imageLimitMb", Settings.shared.maxImageCacheSize)
        put("animatedLimitMb", Settings.shared.animatedArtworkCacheSize)
        put("capacityBytes", directory.totalSpace)
        put("directory", directory.absolutePath)
        put("blockedArtists", buildJsonArray {
            BlockedContent.artists().forEach {
                add(buildJsonObject {
                    put("id", it.id)
                    put("name", it.name)
                    put("art", it.thumbnail.orEmpty())
                })
            }
        })
        put("blockedSongs", buildJsonArray {
            BlockedContent.songs().forEach {
                add(buildJsonObject {
                    put("id", it.id)
                    put("title", it.title)
                    put("artist", it.artistNames.joinToString(", "))
                    put("art", it.thumbnail.orEmpty())
                })
            }
        })
    }
}

private suspend fun clearTarget(target: String): Boolean = withContext(Dispatchers.IO) {
    when (target) {
        "downloads" -> DownloadManager.clearAllDownloads()
        "songs" -> SongCacheManager.clearCache()
        "images" -> DesktopImageLoader.clearCache()
        "animated" -> DesktopAnimatedArtworkCache.get().clear()
        else -> return@withContext false
    }
    true
}

private suspend fun setLimit(target: String, megabytes: Long): Boolean = withContext(Dispatchers.IO) {
    // Unlimited (-1) is only valid for the song cache, as in v14.
    if (megabytes !in 0L..16384L && !(target == "songs" && megabytes == -1L)) return@withContext false
    when (target) {
        "songs" -> SongCacheManager.setMaxCacheSizeMB(megabytes)
        "images" -> {
            imageCache()?.resize(mb(megabytes))
            Settings.shared.maxImageCacheSize = megabytes.toInt()
        }
        "animated" -> {
            DesktopAnimatedArtworkCache.get().resize(mb(megabytes))
            Settings.shared.animatedArtworkCacheSize = megabytes.toInt()
        }
        else -> return@withContext false
    }
    true
}

private fun JsonObject.text(key: String) = get(key)?.jsonPrimitive?.contentOrNull.orEmpty()

/** Entry point for the Flutter storage page. `data` is raw JSON; every reply carries `success`. */
suspend fun storageAction(action: String, data: String): JsonObject {
    val failed = buildJsonObject { put("success", false) }
    return try {
        val body = data.takeIf { it.isNotBlank() }?.let { Json.parseToJsonElement(it).jsonObject } ?: JsonObject(emptyMap())
        val ok = when (action) {
            "overview" -> return storageOverview()
            "clear" -> clearTarget(body.text("target"))
            "setLimit" -> setLimit(body.text("target"), body["mb"]?.jsonPrimitive?.longOrNull ?: return failed)
            "unblockArtist" -> body.text("id").isNotBlank().also { if (it) BlockedContent.unblockArtist(body.text("id")) }
            "unblockSong" -> body.text("id").isNotBlank().also { if (it) BlockedContent.unblockSong(body.text("id")) }
            "unblockAllArtists" -> true.also { BlockedContent.artists().map { it.id }.forEach(BlockedContent::unblockArtist) }
            "unblockAllSongs" -> true.also { BlockedContent.songs().map { it.id }.forEach(BlockedContent::unblockSong) }
            else -> false
        }
        if (ok) storageOverview() else failed
    } catch (cancelled: CancellationException) {
        throw cancelled
    } catch (_: Exception) {
        failed
    }
}
