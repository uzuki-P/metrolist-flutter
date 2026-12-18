package com.metrolist.desktop

import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.snapshots.Snapshot
import androidx.compose.ui.window.awaitApplication
import com.metrolist.desktop.floating.FloatingLyricsWindow
import com.metrolist.desktop.auth.readWindowsLoginHelperOutput
import com.metrolist.desktop.history.HistoryRepository
import com.metrolist.desktop.backup.DesktopBackupRestoreManager
import com.metrolist.shared.api.lastfm.LastFmHistoryCache
import com.metrolist.desktop.state.auth.AuthState
import com.metrolist.desktop.state.playback.LyricsState
import com.metrolist.desktop.state.playback.PlayerState
import com.metrolist.desktop.utils.SystemMediaManager
import com.metrolist.shared.api.lyrics.LyricsUtils
import com.metrolist.shared.db.MusicDatabase
import com.metrolist.shared.db.refreshUploadedSongs
import com.metrolist.shared.db.entities.PlaylistEntity
import com.metrolist.shared.db.entities.PlaylistSongMap
import com.metrolist.shared.db.upsertHistorySong
import com.metrolist.shared.db.withDatabaseTransaction
import com.metrolist.shared.playlist.moveSongInStoredPlaylist
import com.metrolist.shared.playlist.addSongToStoredPlaylist
import com.metrolist.shared.playlist.removeSongsFromStoredPlaylist
import com.metrolist.shared.db.entities.toSongItem
import com.metrolist.shared.model.AlbumTiny
import com.metrolist.shared.model.ArtistTiny
import com.metrolist.shared.generated.resources.*
import com.metrolist.desktop.storage.DownloadManager
import com.metrolist.desktop.storage.DownloadState
import com.metrolist.shared.auth.hasSupportedYouTubeAuthCookie
import com.metrolist.shared.auth.AuthManager
import com.metrolist.shared.auth.YouTubeSessionState
import com.metrolist.shared.settings.PortableSettings
import java.util.zip.ZipFile
import com.metrolist.shared.model.refetchSongMetadata
import com.metrolist.shared.model.SongItem
import com.metrolist.shared.settings.Settings
import com.metrolist.shared.playback.SleepTimerDefaults
import com.metrolist.shared.settings.desktopDefaultOpenTab
import com.metrolist.shared.state.GlobalYouTubeRepository
import com.metrolist.shared.state.SongLikeState
import java.io.File
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.awaitCancellation
import kotlinx.coroutines.channels.Channel
import kotlinx.coroutines.delay
import kotlinx.coroutines.ensureActive
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.isActive
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import kotlinx.serialization.json.*
import org.jetbrains.compose.resources.getString
import org.koin.core.context.GlobalContext

private fun SongItem.summary(key: Long = -1, listeningMs: Long = 0) =
    com.metrolist.shared.state.SongMetadataState.apply(this).renderSummary(key, listeningMs)

private fun SongItem.renderSummary(key: Long, listeningMs: Long) =
    buildJsonObject {
        put("id", id)
        put("key", key)
        put("liked", SongLikeState.isLiked(id))
        put("cannotDownload", !DownloadManager.isDownloadableSong(this@renderSummary))
        put("art", thumbnail.orEmpty())
        put("album", album?.name.orEmpty())
        put("albumId", album?.id.orEmpty())
        put("artistId", artists.firstNotNullOfOrNull { it.id?.takeIf(String::isNotBlank) }.orEmpty())
        if (artists.size > 1) put("artistLinks", buildJsonObject {
            artists.forEach { artist -> artist.id?.takeIf(String::isNotBlank)?.let { put(it, artist.name) } }
        })
        put("seconds", duration ?: 0L)
        year?.let { put("year", it) }
        trackNumber?.let { put("trackNumber", it) }
        (playlistAddedOrder?.toLong() ?: libraryAddedAt)?.let { put("addedAt", it) }
        if (listeningMs > 0) put("listeningMs", listeningMs)
        put("title", title)
        put("artist", artists.joinToString { it.name })
    }

// The UI supplies only the chosen path. Credentials stay inside the Kotlin process.
private suspend fun restoreAccount(path: String) {
    val fields = withContext(Dispatchers.IO) {
        ZipFile(path).use { zip ->
            val entry = requireNotNull(zip.getEntry("settings.json"))
            require(entry.size in 1L..(32L * 1024 * 1024))
            val data = zip.getInputStream(entry).bufferedReader().use { it.readText() }
            Json { ignoreUnknownKeys = true }.decodeFromString(PortableSettings.serializer(), data)
                .entries.associate { it.key to it.value }
        }
    }
    val cookie = fields["innerTubeCookie"].orEmpty()
    require(hasSupportedYouTubeAuthCookie(cookie))
    require(AuthManager().validateAndSaveCredentials(cookie, fields["visitorData"].orEmpty(), fields["dataSyncId"].orEmpty(), fields["innerTubeAuthUser"].orEmpty()))
    YouTubeSessionState.dismissExpiredSessionNotice()
    AuthState.loadSession()
}

private fun updateSleepTimer(arg: String) {
    if (arg == "cancel") {
        PlayerState.clearSleepTimer()
        return
    }
    if (PlayerState.isListenTogetherGuest()) return
    val fields = arg.split(' ')
    if (fields.size != 4) return
    val (action, duration, fading, finishing) = fields
    val minutes = duration.toIntOrNull()?.takeIf { it in 0..1439 } ?: return
    val fade = fading.toBooleanStrictOrNull() ?: return
    val finish = finishing.toBooleanStrictOrNull() ?: return
    when (action) {
        "default" -> if (minutes > 0) Settings.shared.sleepTimerDefaults = SleepTimerDefaults(minutes, finish, fade)
        "start" -> {
            val end = minutes == 0
            if (end && (PlayerState.currentTrack == null || PlayerState.isLiveStream)) return
            PlayerState.startSleepTimer(minutes * 60_000L, end, fade, finish && !end && !PlayerState.isLiveStream)
        }
    }
}

private fun sleepTimerSnapshot() = buildJsonObject {
    val defaults = Settings.shared.sleepTimerDefaults
    put("active", PlayerState.sleepTimerEnabled)
    put("remainingMs", PlayerState.sleepTimerTimeLeftMs.value)
    put("endOfSong", PlayerState.sleepTimerStopAfterCurrentSong)
    put("finish", PlayerState.sleepTimerFinishCurrentSong)
    put("fade", PlayerState.sleepTimerFadeOut)
    put("live", PlayerState.isLiveStream)
    put("guest", PlayerState.isListenTogetherGuest())
    put("defaultMinutes", defaults.durationMinutes)
    put("defaultFade", defaults.fadeOut)
    put("defaultFinish", defaults.finishCurrentSong)
}

// The child owns the window. Only display metadata and transport commands cross the pipes.
internal suspend fun runMyGoPlayer(executable: String) = withContext(Dispatchers.Main) {
    val labels = buildJsonObject {
        put("startupTab", Settings.shared.desktopDefaultOpenTab())
        put("desktopSettings", true)
        put("history", getString(Res.string.history))
        put("statistics", getString(Res.string.statistics))
        put("settings", getString(Res.string.settings))
        put("recent_searches", getString(Res.string.recent_searches))
        put("search_music", getString(Res.string.search_music))
        put("refresh", getString(Res.string.refresh))
        put("artists", getString(Res.string.artists))
        put("albums", getString(Res.string.albums))
        put("tracks", getString(Res.string.tracks))
        put("new_playlist", getString(Res.string.new_playlist))
        put("lyrics_auto_scroll", getString(Res.string.lyrics_auto_scroll))
        put("delete", getString(Res.string.delete))
        put("remove", getString(Res.string.remove))
        put("rename", getString(Res.string.rename))
        put("more_options", getString(Res.string.more_options))
        put("expand_sidebar", getString(Res.string.expand_sidebar))
        put("today", getString(Res.string.today))
        put("yesterday", getString(Res.string.yesterday))
        put("this_week", getString(Res.string.this_week))
        put("last_week", getString(Res.string.last_week))
        put("theme_mode", getString(Res.string.theme_mode))
        put("about", getString(Res.string.about))
        put("settings_playback", getString(Res.string.settings_playback))
        put("liked", getString(Res.string.liked))
        put("speed_dial", getString(Res.string.speed_dial))
        put("enginePid", ProcessHandle.current().pid())
        put("playlists", getString(Res.string.playlists))
        put("library", getString(Res.string.library))
        put("shuffle", getString(Res.string.shuffle))
        put("repeat", getString(Res.string.repeat))
        put("volume", getString(Res.string.volume))
        put("home", getString(Res.string.home))
        put("queue", getString(Res.string.queue))
        put("lyrics", getString(Res.string.lyrics))
        put("lyrics_not_found", getString(Res.string.lyrics_not_found))
        put("sign_in", getString(Res.string.sign_in))
        put("logout", getString(Res.string.logout))
        put("auto_load_more", getString(Res.string.auto_load_more))
        put("add_to_queue", getString(Res.string.add_to_queue))
        put("remove_from_queue", getString(Res.string.remove_from_queue))
        put("tray_show_window", getString(Res.string.tray_show_window))
        put("tray_quit_metrolist", getString(Res.string.tray_quit_metrolist))
        put("artist_play_all", getString(Res.string.artist_play_all))
        put("top_playlist_empty", getString(Res.string.top_playlist_empty))
        put("repeat_mode_all", getString(Res.string.repeat_mode_all))
        put("repeat_mode_one", getString(Res.string.repeat_mode_one))
        put("repeat_mode_off", getString(Res.string.repeat_mode_off))
        put("liked_songs", getString(Res.string.liked_songs))
        put("clear_search", getString(Res.string.clear_search))
        put("cancel", getString(Res.string.cancel))
        put("action_like", getString(Res.string.action_like))
        put("unlike", getString(Res.string.unlike))
        put("close", getString(Res.string.close))
        put("downloads", getString(Res.string.downloads))
        put("action_download", getString(Res.string.action_download))
        put("downloaded", getString(Res.string.downloaded))
        put("remove_download", getString(Res.string.remove_download))
        put("downloading", getString(Res.string.downloading))
        put("download_cancel_all", getString(Res.string.download_cancel_all))
        put("download_cancel_all_confirmation", getString(Res.string.download_cancel_all_confirmation))
        put("queued", getString(Res.string.queued))
        put("retry", getString(Res.string.retry))
        put("back", getString(Res.string.back))
        put("play_next", getString(Res.string.play_next))
        put("lock_queue", getString(Res.string.lock_queue))
        put("unlock_queue", getString(Res.string.unlock_queue))
        put("move_up", getString(Res.string.move_up))
        put("move_down", getString(Res.string.move_down))
        put("channel_switch_sign_in_again", getString(Res.string.channel_switch_sign_in_again))
        put("youtube_session_expired_message", getString(Res.string.youtube_session_expired_message))
        put("account", getString(Res.string.account))
        put("search", getString(Res.string.search_online))
        put("search_songs", getString(Res.string.search_songs))
        put("play", getString(Res.string.play))
        put("pause", getString(Res.string.pause))
        put("next", getString(Res.string.next))
        put("previous", getString(Res.string.previous))
        put("now_playing", getString(Res.string.now_playing))
        put("loading", getString(Res.string.loading))
        put("search_no_results", getString(Res.string.search_no_results))
        put("songs", getString(Res.string.songs))
        put("error_unknown", getString(Res.string.error_unknown))
    }
    val child = ProcessBuilder(executable).redirectError(ProcessBuilder.Redirect.DISCARD).start()
    val output = Channel<String>(8)
    output.send(labels.toString())
    val writer = launch(Dispatchers.IO) {
        try {
            child.outputStream.bufferedWriter(Charsets.UTF_8).use { stream ->
                for (line in output) {
                    stream.write(line)
                    stream.newLine()
                    stream.flush()
                }
            }
        } catch (_: java.io.IOException) {
            // Quitting from the tray can close the pipe during a progress update.
            child.destroy()
        }
    }
    // Without a Compose window there is no recomposer to deliver snapshot notifications.
    val writes = Channel<Unit>(Channel.CONFLATED)
    val observer = Snapshot.registerGlobalWriteObserver { writes.trySend(Unit) }
    val notifier = launch { for (write in writes) Snapshot.sendApplyNotifications() }
    val windows = System.getProperty("os.name").startsWith("Windows")
    if (windows) {
        SystemMediaManager.onRaise = { output.trySend("""{"raise":true}""") }
        SystemMediaManager.onQuit = { child.destroy() }
        val _ = runCatching { SystemMediaManager.initialize() }
    }
    val database = GlobalContext.get().get<MusicDatabase>()
    val dao = database.dao()
    val library = withContext(Dispatchers.IO) { dao.allSongs().first().map { it.toSongItem() } }
    var playlists = withContext(Dispatchers.IO) { dao.allPlaylists().first() }
    suspend fun publishPlaylists() {
        playlists = withContext(Dispatchers.IO) { dao.allPlaylists().first() }
        val playlistData = withContext(Dispatchers.IO) {
            buildJsonArray {
                playlists.forEach { p ->
                    val count = dao.localPlaylistSongCount(p.id)
                    add(buildJsonObject {
                        put("id", p.id)
                        put("title", p.name)
                        put("count", count)
                        put("editable", p.isEditable)
                        put("art", p.customThumbnailUrl ?: p.thumbnailUrl ?: dao.playlistPreviewThumbnails(p.id).firstOrNull().orEmpty())
                    })
                }
            }
        }
        output.send(buildJsonObject { put("playlists", playlistData) }.toString())
    }
    publishPlaylists()
    val browse = MyGoBrowse(withContext(Dispatchers.IO) {
        dao.mostPlayedSongs(0L, limit = 12).first().map { it.toSongItem() }
    })
    var page: JsonObject? = null
    var songs = library
    val known = library.associateBy { it.id }.toMutableMap()
    var downloads = emptyList<SongItem>()
    var verifiedAccount = ""
    var validation: Job? = null
    var accountStatus = if (System.getenv("METROLIST_RESTORE_SESSION") == "1") "missing" else ""
    fun validateAccount() {
        validation?.cancel()
        verifiedAccount = ""
        if (!AuthState.isSignedIn) return
        accountStatus = "checking"
        validation = launch {
            try {
                val info = GlobalYouTubeRepository.instance.getAccountInfo()
                ensureActive()
                verifiedAccount = info?.name?.takeUnless { it == "Unknown" }.orEmpty()
            } catch (cancelled: CancellationException) {
                throw cancelled
            } catch (_: Exception) {
                verifiedAccount = ""
            } finally {
                if (isActive) accountStatus = when {
                    !AuthState.isSignedIn -> "expired"
                    verifiedAccount.isEmpty() -> "unverified"
                    else -> "verified"
                }
            }
        }
    }
    validateAccount()
    var request = 0
    var mode = "library"
    var activePlaylistId: String? = null
    var sideSheet = ""
    var candidateJob: Job? = null
    var candidates: List<SongItem> = emptyList()
    var candidateId = -1
    var suggestions: Job? = null
    var collection: Job? = null
    var search: Job? = null
    var archiveJob: Job? = null
    var login: Job? = null
    var listening = emptyMap<String, Long>()
    fun results() = buildJsonObject {
        put("request", request)
        page?.let { put("page", it) }
        put("results", buildJsonArray { songs.forEachIndexed { i, song -> add(song.summary(i.toLong(), listening[song.id] ?: 0L)) } })
    }.toString()
    output.send(results())
    val settingsWindow = FlutterSettings(database) { output.trySend(it) }
    var settingsReady = false
    var playerWindows: Job? = null
    var undoRemoval: com.metrolist.shared.playback.QueueRemoval? = null
    var removalId = 0L
    val recovery = FlutterRecovery(this)
    val updates = launch {
        var previous = ""
        var lastStates: Any? = null
        var lastProgress: Any? = null
        var lastFiles: Any? = null
        var lastTitles: Any? = null
        var snapshotRequest = -1
        var lastQueue: Any? = null
        var lastLikes: Set<String>? = null
        var lastTimer: JsonObject? = null
        var lastLyrics: Any? = null
        var requestedLyrics: String? = null
        while (isActive) {
            if (snapshotRequest != request) {
                snapshotRequest = request
                lastQueue = null
                lastLyrics = null
            }
            val states = DownloadManager.downloadStates.value
            val progress = DownloadManager.downloadProgress.value
            val files = DownloadManager.downloadedFiles.value
            val titles = DownloadManager.downloadTitles.value
            if (states !== lastStates || files !== lastFiles || titles !== lastTitles) {
                lastStates = states
                lastFiles = files
                lastTitles = titles
                downloads = files.filter { states[it.songId] == DownloadState.DOWNLOADED }
                    .sortedByDescending { it.downloadDate }.map { file ->
                        known[file.songId] ?: file.toSongItem().copy(thumbnail = file.thumbnailUrl)
                    }
                val sizes = withContext(Dispatchers.IO) {
                    downloads.associate { song -> song.id to (DownloadManager.getLocalAudioPath(song.id)?.let { java.io.File(it).length() } ?: 0L) }
                }
                output.send(buildJsonObject {
                    put("downloads", buildJsonArray {
                        states.forEach { (id, state) ->
                            if (state != DownloadState.DOWNLOADED && state != DownloadState.NOT_DOWNLOADED) {
                                add(buildJsonObject {
                                    put("id", id)
                                    put("title", titles[id] ?: known[id]?.title ?: id)
                                    put("state", state.name)
                                })
                            }
                        }
                        downloads.forEachIndexed { i, song ->
                            add(JsonObject(song.summary(i.toLong()) + mapOf("state" to JsonPrimitive("DOWNLOADED"), "bytes" to JsonPrimitive(sizes[song.id] ?: 0L))))
                        }
                    })
                }.toString())
            }
            if (progress !== lastProgress) {
                lastProgress = progress
                output.send(buildJsonObject {
                    put("progress", buildJsonObject { progress.forEach { (id, fraction) -> put(id, (fraction * 100).toInt()) } })
                }.toString())
            }
            val queue = PlayerState.queue.state.value
            recovery.observeFailure()
            val track = PlayerState.currentTrack
            val wantQueue = mode == "queue" || sideSheet == "queue"
            val likes = SongLikeState.likedSongIds.value
            if (wantQueue && (lastQueue !== queue.entries || lastLikes !== likes)) {
                lastLikes = likes
                lastQueue = queue.entries
                output.send(buildJsonObject {
                    if (mode == "queue") {
                        put("request", request)
                        put("results", buildJsonArray { queue.entries.forEach { add(it.song.summary(it.key)) } })
                    }
                    put("queue", buildJsonArray { queue.entries.forEach { add(it.song.summary(it.key)) } })
                }.toString())
            } else if (!wantQueue) lastQueue = null
            val wantLyrics = mode == "now_playing" || mode == "lyrics" || sideSheet == "lyrics"
            if (wantLyrics) {
                if (track != null && requestedLyrics != track.id) {
                    requestedLyrics = track.id
                    if (LyricsState.currentLyricsSongId != track.id) LyricsState.fetchLyrics(track)
                }
                val entries = LyricsState.currentLyricsEntries
                val offset = LyricsUtils.combinedLyricsOffsetMs(LyricsState.currentLyricsOffsetMs, Settings.shared.globalLyricsOffsetMs)
                val signature = Triple(track?.id to offset, entries, Triple(LyricsState.isLyricsLoading, Settings.shared.lyricsShowTranslations, Settings.shared.lyricsRomanizationEnabled))
                if (lastLyrics != signature) {
                    lastLyrics = signature
                    val linesJson = buildJsonArray {
                        if (track != null && LyricsState.currentLyricsSongId == track.id) {
                            entries.forEach {
                                add(buildJsonObject {
                                    put("time", if (it.time < 0) -1L else (it.time - offset).coerceAtLeast(0))
                                    put("text", it.text)
                                    val secondary = listOfNotNull(
                                        it.romanizedText.takeIf { Settings.shared.lyricsRomanizationEnabled },
                                        it.translatedText.takeIf { Settings.shared.lyricsShowTranslations },
                                    ).filter { value -> value.isNotBlank() && value != it.text }.distinct()
                                    if (secondary.isNotEmpty()) put("translation", secondary.joinToString("\n"))
                                    it.words?.takeIf { words -> words.any { word -> !word.isLineTimed } }?.let { words ->
                                        put("words", buildJsonArray {
                                            words.forEach { word ->
                                                add(buildJsonObject {
                                                    put("text", word.text)
                                                    put("time", (word.startTime * 1000).toLong() - offset)
                                                    put("end", (word.endTime * 1000).toLong() - offset)
                                                })
                                            }
                                        })
                                    }
                                })
                            }
                        }
                    }
                    output.send(buildJsonObject {
                        if (mode == "lyrics") {
                            put("request", request)
                            put("lines", linesJson)
                        }
                        put("waiting", LyricsState.isLyricsLoading)
                        put("sheetLines", linesJson)
                    }.toString())
                }
            } else {
                lastLyrics = null
                requestedLyrics = null
            }
            val timer = sleepTimerSnapshot()
            if (lastTimer != timer) {
                output.send(buildJsonObject { put("sleepTimer", timer) }.toString())
                lastTimer = timer
            }
            if (settingsReady) settingsWindow.publish()
            val showWindows = Settings.shared.floatingLyricsEnabled || PlayerState.showMiniplayer
            if (showWindows && playerWindows == null) {
                playerWindows = launch {
                    awaitApplication {
                        // Keep the composition observing playback when both windows are hidden.
                        LaunchedEffect(Unit) { awaitCancellation() }
                        FloatingLyricsWindow()
                        com.metrolist.desktop.ui.components.MiniplayerWindow()
                    }
                }
            } else if (!showWindows && playerWindows != null) {
                playerWindows?.cancel()
                playerWindows = null
            }
            val state = buildJsonObject {
                track?.let { put("track", it.summary(queue.entries.getOrNull(queue.currentIndex)?.key ?: -1)) }
                put("liked", track != null && SongLikeState.isLiked(track.id))
                put("playing", PlayerState.isPlaying || recovery.waitingForSeek)
                put("loading", PlayerState.isPlaybackLoading)
                put("downloadPlayback", PlayerState.player.currentPlaybackResource.value?.let {
                    it.videoId == track?.id && it.profileId == "downloaded-audio"
                } == true)
                put("surprisePinned", Settings.shared.speedDialSurprisePinned)
                put("reconnecting", PlayerState.isReconnecting)
                // The cached position updates only once per second without a visible Compose window.
                put("position", PlayerState.player.currentPlaybackPositionMs())
                put("duration", PlayerState.player.duration.value)
                put("volume", PlayerState.volume)
                put("shuffle", PlayerState.shuffleEnabled)
                put("repeat", PlayerState.repeatMode.name)
                put("queueLocked", Settings.shared.isQueueLocked)
                put("autoplay", Settings.shared.autoLoadMore)
                if (YouTubeSessionState.showExpiredSessionNotice.value || (!AuthState.isSignedIn && accountStatus == "verified")) {
                    accountStatus = "expired"
                    verifiedAccount = ""
                }
                put("account", verifiedAccount)
                put("authStatus", accountStatus)
                put("signedIn", AuthState.isSignedIn && accountStatus != "expired")
                put("signing", login?.isActive == true)
                if (PlayerState.showPlayerError) put("error", PlayerState.playerErrorMessage)
            }.toString()
            if (previous != state) output.send(state)
            previous = state
            delay(if (PlayerState.isPlaying) 250L else 400L)
        }
    }
    try {
        child.inputStream.bufferedReader(Charsets.UTF_8).use { reader ->
            while (true) {
                val line = withContext(Dispatchers.IO) { reader.readLine() } ?: break
                val arg = line.substringAfter(' ', "").trim()
                val command = line.substringBefore(' ')
                when (command) {
                    "settings" -> {
                        if (arg == "playlistImport") com.metrolist.desktop.state.app.UiState.openPlaylistImportRequested = true
                        settingsWindow.show(if (arg == "playlistImport") "desktop" else arg)
                        if (arg == "logs") com.metrolist.desktop.state.app.UiState.showLogViewer = true
                    }
                    "preference" -> settingsWindow.update(arg)
                    "backupFile", "restoreFile" -> if (archiveJob?.isActive != true) {
                        archiveJob = launch {
                            val result = withContext(Dispatchers.IO) {
                                val file = File(arg)
                                if (command == "backupFile") DesktopBackupRestoreManager.backup(file)
                                else DesktopBackupRestoreManager.stageRestoreAndRestart(file)
                            }
                            output.send(buildJsonObject {
                                put("archiveSuccess", result.isSuccess)
                            }.toString())
                        }
                    }
                    "preferencesReady" -> settingsReady = true
                    "onboarding" -> showFlutterOnboarding { output.trySend("""{"requestLogin":true}""") }
                    "surprisePin" -> arg.toBooleanStrictOrNull()?.let { Settings.shared.speedDialSurprisePinned = it }
                    "miniplayer" -> PlayerState.showMiniplayer = !PlayerState.showMiniplayer
                    "translateLyrics" -> if (arg == PlayerState.currentTrack?.id && Settings.shared.lyricsAiTranslationEnabled) {
                        LyricsState.setManualLyricsTranslation(!LyricsState.manualAiTranslationEnabled)
                    }
                    "lyricsTools" -> showFlutterLyricsTools(arg)
                    "shareLyrics" -> {
                        val payload = runCatching { Json.parseToJsonElement(arg).jsonObject }.getOrNull() ?: continue
                        if (payload["id"]?.jsonPrimitive?.content == PlayerState.currentTrack?.id) {
                            payload["text"]?.jsonPrimitive?.content?.takeIf { it.isNotBlank() }?.let { shareFlutterLyrics(it) }
                        }
                    }
                    "media" -> {
                        val parts = arg.split(' ', limit = 4)
                        if (parts.size < 3) continue
                        val serial = parts[0].toIntOrNull() ?: continue
                        val id = parts[1]
                        val action = parts[2]
                        val originalPage = page
                        val originalMode = mode
                        val song = songs.firstOrNull { it.id == id } ?: downloads.firstOrNull { it.id == id }
                            ?: PlayerState.currentTrack?.takeIf { it.id == id } ?: PlayerState.queue.state.value.entries.find { it.song.id == id }?.song ?: known[id]
                        launch {
                            val reply = try {
                                when (action) {
                                    "editHistory", "deleteHistory", "syncHistory", "pinHistory", "unpinHistory" -> {
                                        val ok = withContext(Dispatchers.IO) {
                                            changeHistory(action.removeSuffix("History"), parts[3])
                                        }
                                        buildJsonObject { put("success", ok) }
                                    }
                                    "storage" -> {
                                        val request = Json.parseToJsonElement(parts[3]).jsonObject
                                        storageAction(request.getValue("action").jsonPrimitive.content, request.getValue("data").toString())
                                    }
                                    "libraryIndex" -> libraryIndex(database, parts[3])
                                    "blockArtistCard", "unblockArtistCard" -> setCollectionArtistBlocked(id, action == "blockArtistCard", parts[3])
                                    "newPlaylist" -> {
                                        val name = Json.parseToJsonElement(parts[3]).jsonObject["name"]?.jsonPrimitive?.content?.trim()
                                        require(!name.isNullOrEmpty())
                                        val created = PlaylistEntity(name = name, isLocal = true, isEditable = true)
                                        withContext(Dispatchers.IO) { dao.insert(created) }
                                        publishPlaylists()
                                        buildJsonObject { put("stored", created.id) }
                                    }
                                    "format" -> withContext(Dispatchers.IO) {
                                        val live = PlayerState.player.currentPlaybackResource.value?.takeIf { it.videoId == id }
                                        val format = dao.format(id).first()
                                        val size = DownloadManager.getLocalAudioPath(id)?.let { java.io.File(it).length() }
                                        buildJsonObject {
                                            (live?.mimeType ?: format?.mimeType)?.let { put("mime", it) }
                                            (live?.codecs ?: format?.codecs)?.let { put("codec", it) }
                                            put("bitrate", live?.bitrate ?: format?.bitrate ?: 0)
                                            put("sampleRate", live?.sampleRate ?: format?.sampleRate ?: 0)
                                            put("itag", live?.itag ?: format?.itag ?: 0)
                                            put("bytes", size ?: live?.contentLengthBytes ?: format?.contentLength ?: 0L)
                                        }
                                    }
                                    "openEditable" -> {
                                        require(originalMode == "remote" && originalPage?.get("details")?.jsonObject?.get("editableRemoteId")?.jsonPrimitive?.content == id)
                                        val stored = withContext(Dispatchers.IO) { FlutterRemote.openForEdit(database, id) }
                                        publishPlaylists()
                                        buildJsonObject { put("stored", stored) }
                                    }
                                    "recommendations" -> {
                                        require(originalMode == "playlist" && activePlaylistId == id)
                                        val items = withContext(Dispatchers.IO) { FlutterRemote.suggestions(database, id) }
                                        if (activePlaylistId == id) items.forEach { known[it.id] = it }
                                        buildJsonObject { put("choices", buildJsonArray { items.forEach { add(it.summary()) } }) }
                                    }
                                    "save", "unsave" -> {
                                        require(originalPage?.get("details")?.jsonObject?.get("id")?.jsonPrimitive?.content == id)
                                        val ok = withContext(Dispatchers.IO) {
                                            if (originalMode == "remote") {
                                                val details = requireNotNull(originalPage)["details"]!!.jsonObject
                                                val item = com.metrolist.shared.model.PlaylistItem(
                                                    id, originalPage["title"]!!.jsonPrimitive.content, originalPage["art"]?.jsonPrimitive?.content,
                                                    playEndpointParams = details["playParams"]?.jsonPrimitive?.content?.ifBlank { null },
                                                    radioEndpointParams = details["radioParams"]?.jsonPrimitive?.content?.ifBlank { null },
                                                )
                                                com.metrolist.shared.playlist.setStoredPlaylistBookmarked(
                                                    database, GlobalYouTubeRepository.instance, id, item, action == "save", details["count"]?.jsonPrimitive?.intOrNull
                                                ).isSuccess
                                            } else saveCollection(database, originalMode, requireNotNull(originalPage), action == "save")
                                        }
                                        buildJsonObject { put("success", ok) }
                                    }
                                    "refetch" -> {
                                        val refreshed = withContext(Dispatchers.IO) {
                                            refetchSongMetadata(database, org.koin.core.context.GlobalContext.get().get(), requireNotNull(song))
                                        }
                                        if (refreshed != null) {
                                            known[id] = refreshed
                                            com.metrolist.desktop.state.content.HomeState.updateFlutterMetadata(refreshed)
                                        }
                                        buildJsonObject { put("success", refreshed != null) }
                                    }
                                    "state" -> flutterSongState(requireNotNull(song))
                                    else -> {
                                        val ok = flutterSongAction(requireNotNull(song), action, parts.getOrNull(3).orEmpty())
                                        buildJsonObject { put("success", ok) }
                                    }
                                }
                            } catch (cancelled: CancellationException) {
                                throw cancelled
                            } catch (_: Exception) { buildJsonObject { put("success", false) } }
                            output.send(JsonObject(reply + ("mediaId" to JsonPrimitive(serial))).toString())
                        }
                    }
                    "suggestionPlay" -> known[arg]?.let {
                        PlayerState.showPlayerError = false
                        PlayerState.playTrack(it, listOf(it), startIndex = 0, startPlayingOverride = true)
                    }
                    "suggest" -> {
                        val id = arg.substringBefore(' ').toIntOrNull() ?: continue
                        val query = arg.substringAfter(' ', "").trim()
                        suggestions?.cancel()
                        suggestions = launch {
                            val data = try {
                                flutterSuggestions(query) { known[it.id] = it }
                            } catch (cancelled: CancellationException) {
                                throw cancelled
                            } catch (_: Exception) { buildJsonObject {} }
                            ensureActive()
                            output.send(JsonObject(data + ("suggestionId" to JsonPrimitive(id))).toString())
                        }
                    }
                    "homeMore", "searchMore", "browseMore" -> {
                        if (arg.toIntOrNull() != request || mode + "More" != command || search?.isActive == true) continue
                        search = launch {
                            try {
                                val (tracks, data) = if (mode == "home") {
                                    browse.loadHome(page?.get("selected")?.jsonPrimitive?.content.orEmpty(), more = true)
                                } else if (mode == "browse") browse.moreBrowse() else browse.moreSearch()
                                ensureActive()
                                songs = tracks
                                page = data
                                output.send(results())
                            } catch (cancelled: CancellationException) {
                                throw cancelled
                            } catch (_: Exception) {
                                output.send(buildJsonObject { put("failed", true); put("request", request) }.toString())
                            }
                        }
                    }
                    "collection" -> {
                        val args = arg.split(' ', limit = 4)
                        if (args.size != 4 || args[0].toIntOrNull() != request) continue
                        val action = args[1]
                        val kind = args[2]
                        val id = args[3]
                        collection?.cancel()
                        collection = launch {
                            try {
                                val tracks = when (kind) {
                                    "shelf" -> id.split(',').map { songs[it.toInt()] }
                                    "mix" -> withContext(Dispatchers.IO) { GlobalYouTubeRepository.instance.startArtistRadio(id) }
                                    "album", "remote", "artist" -> browse.load(kind, id).first
                                    "liked" -> SongLikeState.likedSongsForDisplay
                                    "downloads" -> downloads
                                    else -> emptyList()
                                }.filterNot { it.isUnavailable }
                                ensureActive()
                                require(tracks.isNotEmpty())
                                when (action.substringBefore(':')) {
                                    "add" -> withContext(kotlinx.coroutines.NonCancellable) {
                                        try {
                                            addCollectionToPlaylist(database, GlobalYouTubeRepository.instance, action.substringAfter(':'), tracks)
                                        } finally {
                                            publishPlaylists()
                                        }
                                    }
                                    "play" -> {
                                        val start = action.substringAfter(':', "0").toInt()
                                        PlayerState.showPlayerError = false
                                        PlayerState.playTrack(tracks[start], tracks, startIndex = start, startPlayingOverride = true)
                                    }
                                    "shuffle" -> PlayerState.shuffleQueue(tracks)
                                    "next" -> PlayerState.playNext(tracks)
                                    "queue" -> PlayerState.addToQueue(tracks)
                                    "download" -> DownloadManager.downloadAll(tracks.filter { DownloadManager.isDownloadableSong(it) }.distinctBy { it.id })
                                    "removeDownload" -> tracks.distinctBy { it.id }.forEach { DownloadManager.deleteDownload(it.id) }
                                }
                            } catch (cancelled: CancellationException) {
                                throw cancelled
                            } catch (_: Exception) {
                                ensureActive()
                                output.send(buildJsonObject { put("collectionError", action.substringBefore(':')); put("request", request) }.toString())
                            }
                        }
                    }
                    "view" -> {
                        candidateJob?.cancel()
                        candidates = emptyList()
                        candidateId = -1
                        suggestions?.cancel()
                        collection?.cancel()
                        search?.cancel()
                        request = arg.substringBefore(' ').toInt()
                        val route = arg.substringAfter(' ')
                        mode = route.substringBefore(' ')
                        val value = route.substringAfter(' ', "")
                        activePlaylistId = if (mode == "playlist") playlists.getOrNull(value.toIntOrNull() ?: -1)?.id else null
                        page = null
                        songs = emptyList()
                        if (mode in setOf("queue", "lyrics", "playlists", "now_playing", "downloads")) continue
                        search = launch {
                            try {
                                var loadedPage: JsonObject? = null
                                var enrichStats: (suspend () -> Pair<List<SongItem>, JsonObject>?)? = null
                                val loaded = when (mode) {
                                    "liked" -> withContext(Dispatchers.IO) {
                                        SongLikeState.likedSongsForDisplay.ifEmpty {
                                            dao.likedSongsByRowIdAsc().first().asReversed().map { it.toSongItem() }
                                        }
                                    }
                                    "history" -> withContext(Dispatchers.IO) {
                                        val limit = value.substringBefore(' ').toIntOrNull()?.coerceIn(200, Int.MAX_VALUE - 1) ?: 200
                                        val rows = historyRows(limit + 1, value.substringAfter(' ', "{}"))
                                        val entries = rows.take(limit)
                                        val mapped = entries.map { e ->
                                            known[e.songId] ?: SongItem(
                                                id = e.songId,
                                                title = e.title,
                                                artists = listOf(ArtistTiny(id = null, name = e.artists)),
                                                album = e.album?.let { AlbumTiny(id = "", name = it) },
                                                duration = e.duration?.toLong(),
                                                thumbnail = e.thumbnailUrl,
                                            )
                                        }
                                        loadedPage = buildJsonObject {
                                            put("historyMore", rows.size > limit)
                                            put("details", historyDetails())
                                            put("history", buildJsonArray {
                                                entries.forEachIndexed { idx, e ->
                                                    add(buildJsonObject {
                                                        put("key", idx.toLong())
                                                        put("id", e.songId)
                                                        put("eventId", e.id)
                                                        put("remote", !e.remoteFeedbackToken.isNullOrBlank())
                                                        put("title", e.title)
                                                        put("artist", e.artists)
                                                        put("album", e.album.orEmpty())
                                                        put("art", e.thumbnailUrl.orEmpty())
                                                        put("playedAt", e.playedAt)
                                                        put("seconds", e.duration ?: 0L)
                                                    })
                                                }
                                            })
                                        }
                                        mapped
                                    }
                                    "stats" -> withContext(Dispatchers.IO) {
                                        val period = value.ifBlank { "week" }
                                        val range = period.split(' ')
                                        val custom = range.first() == "range"
                                        val now = if (custom) range[2].toLong() else System.currentTimeMillis()
                                        val day = 86_400_000L
                                        val sinceMs = when (period) {
                                            "week" -> now - 7 * day
                                            "month" -> now - 30 * day
                                            "3months" -> now - 90 * day
                                            "6months" -> now - 180 * day
                                            "year" -> now - 365 * day
                                            else -> if (custom) range[1].toLong() else 0L
                                        }
                                        val snapshot = HistoryRepository.getStatisticsSnapshot(sinceMs, now)
                                        val local = statisticsPage(period, snapshot, known)
                                        loadedPage = local.second
                                        enrichStats = {
                                            val listens = LastFmHistoryCache.listens(sinceMs, now)
                                            if (listens.isEmpty()) null else {
                                                val merged = HistoryRepository.getStatisticsSnapshot(sinceMs, now, listens)
                                                statisticsPage(period, merged, known)
                                            }
                                        }
                                        local.first
                                    }
                                    "top100" -> withContext(Dispatchers.IO) {
                                        HistoryRepository.getMostPlayed(100).map { stat ->
                                            known[stat.songId] ?: SongItem(
                                                id = stat.songId,
                                                title = stat.title,
                                                artists = stat.artists.split(", ").map { ArtistTiny(id = null, name = it) },
                                                thumbnail = stat.thumbnailUrl,
                                                album = null,
                                            )
                                        }
                                    }
                                    "cached" -> com.metrolist.desktop.storage.SongCacheManager.getCachedSongs()
                                        .map { known[it.songId] ?: it.toSongItem() }
                                    "uploaded" -> withContext(Dispatchers.IO) {
                                        val stored = dao.uploadedSongsByNameAsc().first().map { it.toSongItem() }
                                        if (!AuthState.isSignedIn) stored else try {
                                            database.refreshUploadedSongs(GlobalYouTubeRepository.instance)
                                        } catch (cancelled: CancellationException) {
                                            throw cancelled
                                        } catch (_: Exception) { stored }
                                    }
                                    "library" -> withContext(Dispatchers.IO) {
                                        dao.songsByRowIdAsc().first().map { it.toSongItem() }
                                    }
                                    "library_all", "library_albums", "library_artists" -> {
                                        loadedPage = libraryCollections(database, mode)
                                        emptyList()
                                    }
                                    "home", "search", "album", "artist", "remote", "browse" -> {
                                        val (tracks, data) = browse.load(mode, value)
                                        ensureActive()
                                        loadedPage = data
                                        tracks
                                    }
                                    "playlist" -> withContext(Dispatchers.IO) {
                                        dao.playlistSongs(playlists[value.toInt()].id).first()
                                            .filter { it.songs.isNotEmpty() }.map { it.toSongItem() }
                                    }
                                    else -> library
                                }
                                ensureActive()
                                if (mode in setOf("top100", "cached", "uploaded")) {
                                    loadedPage = buildJsonObject {
                                        put("title", when (mode) {
                                            "top100" -> "My Top 100"
                                            "cached" -> "Cached"
                                            else -> "Uploaded"
                                        })
                                        put("subtitle", "${loaded.size} songs")
                                        put("art", loaded.firstOrNull()?.thumbnail.orEmpty())
                                    }
                                }
                                if (mode == "playlist") {
                                    val p = playlists[value.toInt()]
                                    loadedPage = buildJsonObject {
                                        put("title", p.name)
                                        put("description", p.description.orEmpty())
                                        put("subtitle", "${loaded.size} ${getString(Res.string.songs)}")
                                        put("art", p.customThumbnailUrl ?: p.thumbnailUrl ?: loaded.firstOrNull()?.thumbnail.orEmpty())
                                    }
                                }
                                ensureActive()
                                listening = if (mode in setOf("album", "playlist", "remote", "top100", "cached", "uploaded"))
                                    com.metrolist.shared.state.SongMetadataState.listeningTimesSnapshot(true) else emptyMap()
                                ensureActive()
                                page = loadedPage
                                songs = loaded
                                output.send(results())
                                val enrich = enrichStats ?: return@launch
                                val merged = try {
                                    withContext(Dispatchers.IO) { enrich() }
                                } catch (cancelled: CancellationException) {
                                    throw cancelled
                                } catch (_: Exception) {
                                    null
                                } ?: return@launch
                                ensureActive()
                                songs = merged.first
                                page = merged.second
                                output.send(results())
                            } catch (cancelled: CancellationException) {
                                throw cancelled
                            } catch (_: Exception) {
                                ensureActive()
                                output.send(buildJsonObject { put("failed", true); put("request", request) }.toString())
                            }
                        }
                    }
                    "login", "logout", "restore" -> if ((windows || command != "login") && login?.isActive != true) {
                        login = launch {
                            try {
                                if (command == "restore") {
                                    restoreAccount(arg)
                                    validateAccount()
                                } else if (command == "logout") {
                                    validation?.cancel()
                                    verifiedAccount = ""
                                    accountStatus = ""
                                    AuthState.signOut()?.let { throw it }
                                    YouTubeSessionState.dismissExpiredSessionNotice()
                                } else {
                                    val root = File(System.getProperty("compose.application.resources.dir") ?: "app/resources")
                                    val helper = File(root, "windows/metro-wv2-helper.exe").takeIf { it.isFile }
                                        ?: File(root, "metro-wv2-helper.exe")
                                    val result = readWindowsLoginHelperOutput(ProcessBuilder(helper.absolutePath))
                                    if (result.isBlank()) return@launch
                                    val json = Json.parseToJsonElement(result).jsonObject
                                    fun field(name: String) = json[name]?.jsonPrimitive?.content.orEmpty()
                                    require(field("cookie").isNotBlank())
                                    require(AuthManager().validateAndSaveCredentials(field("cookie"), field("visitorData"), field("dataSyncId"), field("authUser")))
                                    YouTubeSessionState.dismissExpiredSessionNotice()
                                    AuthState.loadSession()
                                    validateAccount()
                                }
                            } catch (cancelled: CancellationException) {
                                throw cancelled
                            } catch (_: Exception) {
                                output.send("""{"authFailed":true}""")
                            }
                        }
                    }
                    "validate" -> validateAccount()
                    "downloadAll" -> if (arg.toIntOrNull() == request) {
                        val batch = songs.filter { DownloadManager.isDownloadableSong(it) }.distinctBy { it.id }
                        batch.forEach { known[it.id] = it }
                        DownloadManager.downloadAll(batch)
                    }
                    "queueDownload" -> {
                        val key = arg.toLongOrNull() ?: continue
                        val target = PlayerState.queue.state.value.entries.find { it.key == key }?.song ?: continue
                        known[target.id] = target
                        DownloadManager.download(target)
                    }
                    "download" -> {
                        val key = arg.substringAfter(' ').toLongOrNull() ?: continue
                        if (arg.substringBefore(' ').toIntOrNull() != request) continue
                        val target = when {
                            key == -1L -> PlayerState.currentTrack
                            mode == "queue" -> PlayerState.queue.state.value.entries.find { it.key == key }?.song
                            else -> songs.getOrNull(key.toInt())
                        } ?: continue
                        known[target.id] = target
                        DownloadManager.download(target)
                    }
                    "deleteDownload" -> DownloadManager.deleteDownload(arg)
                    "retryDownload" -> DownloadManager.retryFailedDownload(arg)
                    "stopDownloads" -> DownloadManager.stopActiveDownloads()
                    "playDownload" -> {
                        val index = downloads.indexOfFirst { it.id == arg }
                        if (index >= 0) PlayerState.playTrack(downloads[index], downloads, startIndex = index, startPlayingOverride = true)
                    }
                    "createPlaylist" -> if (arg.isNotBlank()) {
                        launch {
                            runCatching {
                                withContext(Dispatchers.IO) {
                                    dao.insert(PlaylistEntity(name = arg.trim(), isEditable = true))
                                }
                                publishPlaylists()
                            }
                        }
                    }
                    "renamePlaylist" -> {
                        val idx = arg.substringBefore(' ').toIntOrNull()
                        val newName = arg.substringAfter(' ', "").trim()
                        if (idx != null && newName.isNotBlank() && idx in playlists.indices) {
                            launch {
                                runCatching {
                                    val p = playlists[idx]
                                    withContext(Dispatchers.IO) { dao.update(p.copy(name = newName)) }
                                    publishPlaylists()
                                }
                            }
                        }
                    }
                    "deletePlaylist" -> {
                        val idx = arg.toIntOrNull()
                        if (idx != null && idx in playlists.indices) {
                            launch {
                                runCatching {
                                    val p = playlists[idx]
                                    withContext(Dispatchers.IO) { dao.deletePlaylistById(p.id) }
                                    publishPlaylists()
                                }
                            }
                        }
                    }
                    "playlistCandidates" -> {
                        val args = arg.split(' ', limit = 3)
                        if (args.size < 2 || args[0].toIntOrNull() != request || mode != "playlist") continue
                        val id = args[1].toIntOrNull() ?: continue
                        val query = args.getOrNull(2).orEmpty()
                        candidateJob?.cancel()
                        candidateJob = launch {
                            val choices = try {
                                withContext(Dispatchers.IO) {
                                    val tracks = if (query.isBlank()) library else {
                                        GlobalYouTubeRepository.instance.searchFiltered(query, com.metrolist.shared.model.SearchFilter.SONG)
                                            .items.filterIsInstance<SongItem>()
                                    }
                                    tracks.asSequence().filterNot { it.isUnavailable }
                                        .distinctBy { it.id }.take(30).toList()
                                }
                            } catch (cancelled: CancellationException) {
                                throw cancelled
                            } catch (_: Exception) { emptyList() }
                            ensureActive()
                            candidates = choices
                            candidateId = id
                            output.send(buildJsonObject {
                                put("candidateId", id)
                                put("choices", buildJsonArray { choices.forEachIndexed { i, song -> add(song.summary(i.toLong())) } })
                            }.toString())
                        }
                    }
                    "playlistEdit", "playlistInsert" -> {
                        val args = arg.split(' ', limit = 3)
                        if (args.size != 3 || args[0].toIntOrNull() != request || args[1] != activePlaylistId) continue
                        val playlist = playlists.firstOrNull { it.id == activePlaylistId && it.isEditable } ?: continue
                        val data = runCatching { Json.parseToJsonElement(args[2]).jsonObject }.getOrNull() ?: continue
                        val cover = data["cover"]?.jsonPrimitive?.content
                        if (cover != null && cover.startsWith("https://") && songs.none { it.thumbnail == cover }) continue
                        val inserted = if (command == "playlistInsert") {
                            val songId = data["song"]?.jsonPrimitive?.content ?: continue
                            if (data["recommended"]?.jsonPrimitive?.booleanOrNull == true) {
                                known[songId]?.takeUnless { song -> songs.any { it.id == song.id } } ?: continue
                            } else {
                                if (candidateId != data["candidate"]?.jsonPrimitive?.intOrNull) continue
                                candidates.firstOrNull { it.id == songId } ?: continue
                            }
                        } else null
                        val originalRequest = request
                        launch {
                            val repository = GlobalYouTubeRepository.instance
                            val success = withContext(Dispatchers.IO) {
                                if (inserted != null) {
                                    addSongToStoredPlaylist(database, repository, playlist.id, inserted, allowDuplicate = data["allowDuplicate"]?.jsonPrimitive?.booleanOrNull == true).isSuccess
                                } else {
                                    val name = data["name"]?.jsonPrimitive?.content?.trim().orEmpty()
                                    val description = data["description"]?.jsonPrimitive?.content.orEmpty()
                                    val unchanged = name == playlist.name && description == playlist.description.orEmpty()
                                    val edited = unchanged || (name.isNotEmpty() && com.metrolist.shared.playlist.updateStoredPlaylist(
                                        database, repository, playlist.id, playlist.name, playlist.description, name, description
                                    ).isSuccess)
                                    edited && (cover == null || try {
                                        changePlaylistCover(database, playlist.id, cover)
                                    } catch (cancelled: CancellationException) {
                                        throw cancelled
                                    } catch (_: Exception) { false })
                                }
                            }
                            publishPlaylists()
                            output.send(buildJsonObject {
                                put("playlistChanged", playlist.id)
                                put("success", success)
                                put("request", originalRequest)
                            }.toString())
                        }
                    }
                    "playlistBatch" -> {
                        val args = arg.split(' ', limit = 4)
                        if (args.size != 4 || args[0].toIntOrNull() != request) continue
                        val originalRequest = request
                        val playlist = playlists.firstOrNull { it.id == args[2] && it.isEditable } ?: continue
                        val remove = args[1] == "remove"
                        if (remove && (mode != "playlist" || activePlaylistId != playlist.id)) continue
                        val indices = args[3].split(',').mapNotNull { it.toIntOrNull() }.distinct()
                        if (indices.isEmpty() || indices.any { it !in songs.indices }) continue
                        val selected = indices.map { songs[it] }
                        launch {
                            val success = withContext(Dispatchers.IO) {
                                val repository = GlobalYouTubeRepository.instance
                                if (remove) {
                                    // Retain the original mapping and set-video IDs for repeated tracks.
                                    val rows = dao.playlistSongs(playlist.id).first().filter { it.songs.isNotEmpty() }
                                    val sameRows = indices.zip(selected).all { (i, song) ->
                                        val row = rows.getOrNull(i)?.map
                                        row != null && row.id == song.playlistLocalMappingId && row.songId == song.id &&
                                            (playlist.browseId == null || row.setVideoId != null || rows.count { it.map.songId == song.id } == 1)
                                    }
                                    sameRows && removeSongsFromStoredPlaylist(database, repository, playlist.id, selected).isSuccess
                                } else {
                                    selected.distinctBy { it.id }.all {
                                        addSongToStoredPlaylist(database, repository, playlist.id, it).isSuccess
                                    }
                                }
                            }
                            publishPlaylists()
                            output.send(buildJsonObject {
                                put("playlistChanged", playlist.id)
                                put("success", success)
                                put("request", originalRequest)
                                put("removed", remove)
                            }.toString())
                        }
                    }
                    "playlistMove" -> {
                        val parts = arg.split(' ', limit = 4)
                        if (mode != "playlist" || parts.size != 4 || parts[0].toIntOrNull() != request) continue
                        if (parts[3] != activePlaylistId) continue
                        if (Settings.shared.playlistEditLock) {
                            output.send(buildJsonObject {
                                put("request", request)
                                put("playlistChanged", parts[3])
                                put("success", false)
                                put("moved", true)
                            }.toString())
                            continue
                        }
                        val from = parts[1].toIntOrNull() ?: continue
                        val to = parts[2].toIntOrNull() ?: continue
                        val playlist = playlists.firstOrNull { it.id == parts[3] && it.isEditable } ?: continue
                        val originalRequest = request
                        val expected = songs.map { it.id }
                        launch {
                            val success = withContext(Dispatchers.IO) {
                                val rows = dao.playlistSongs(playlist.id).first().filter { it.songs.isNotEmpty() }
                                if (from !in rows.indices || to !in rows.indices ||
                                    rows.map { it.toSongItem().id } != expected) return@withContext false
                                // The engine moves a mapping before its successor, including duplicate songs.
                                val successor = rows.getOrNull(if (from < to) to + 1 else to)
                                moveSongInStoredPlaylist(
                                    database, GlobalYouTubeRepository.instance, playlist.id,
                                    rows[from].map.id, successor?.map?.id,
                                ).isSuccess
                            }
                            output.send(buildJsonObject {
                                put("playlistChanged", playlist.id)
                                put("success", success)
                                put("request", originalRequest)
                                put("moved", true)
                            }.toString())
                        }
                    }
                    "playlistPlay", "playlistShuffle", "playlistNext", "playlistQueue", "playlistDownload", "playlistRemoveDownloads" -> {
                        val playlist = playlists.firstOrNull { it.id == arg } ?: continue
                        launch {
                            val tracks = withContext(Dispatchers.IO) {
                                dao.playlistSongs(playlist.id).first().filter { it.songs.isNotEmpty() }.map { it.toSongItem() }
                            }
                            if (tracks.isNotEmpty()) {
                                when (command) {
                                    "playlistNext" -> PlayerState.playNext(tracks)
                                    "playlistQueue" -> PlayerState.addToQueue(tracks)
                                    "playlistDownload" -> DownloadManager.downloadAll(tracks.filter { DownloadManager.isDownloadableSong(it) }.distinctBy { it.id })
                                    "playlistRemoveDownloads" -> tracks.distinctBy { it.id }.forEach { DownloadManager.deleteDownload(it.id) }
                                    "playlistShuffle" -> PlayerState.shuffleQueue(tracks)
                                    else -> PlayerState.playTrack(tracks.first(), tracks, startIndex = 0, startPlayingOverride = true)
                                }
                            }
                        }
                    }
                    "songAction" -> {
                        val parts = arg.split(' ', limit = 4)
                        if (parts.size < 3 || parts[0].toIntOrNull() != request) continue
                        val source = if (mode == "downloads") downloads else songs
                        val song = source.firstOrNull { it.id == parts[1] } ?: PlayerState.currentTrack?.takeIf { it.id == parts[1] }
                            ?: PlayerState.queue.state.value.entries.find { it.song.id == parts[1] }?.song
                            ?: known[parts[1]] ?: continue
                        when (parts[2]) {
                            "like" -> {
                                PlayerState.toggleLike(song)
                                if (mode == "liked") songs = SongLikeState.likedSongsForDisplay
                                if (mode != "downloads") output.send(results())
                            }
                            "radio" -> PlayerState.playSongRadio(song)
                            "next" -> PlayerState.playNext(song)
                            "queue" -> PlayerState.addToQueue(song)
                            "add", "remove" -> {
                                val playlist = playlists.firstOrNull { it.id == parts.getOrNull(3) && it.isEditable } ?: continue
                                val remove = parts[2] == "remove"
                                val originalRequest = request
                                launch {
                                    val result = withContext(Dispatchers.IO) {
                                        val repository = GlobalYouTubeRepository.instance
                                        if (remove) removeSongsFromStoredPlaylist(database, repository, playlist.id, listOf(song))
                                        else addSongToStoredPlaylist(database, repository, playlist.id, song)
                                    }
                                    if (result.isSuccess) publishPlaylists()
                                    output.send(buildJsonObject {
                                        put("playlistChanged", playlist.id)
                                        put("success", result.isSuccess)
                                        put("request", originalRequest)
                                        put("removed", remove)
                                    }.toString())
                                }
                            }
                        }
                    }
                    "sheet" -> {
                        sideSheet = if (arg == "queue" || arg == "lyrics") arg else ""
                    }
                    "queuePlay" -> arg.toLongOrNull()?.let { PlayerState.playQueueOccurrence(it, true) }
                    "video" -> FlutterVideo.toggle()
                    "queueClear" -> if (!Settings.shared.isQueueLocked) {
                        val snapshot = PlayerState.queue.snapshots.value
                        PlayerState.removeQueueItems(PlayerState.queue.state.value.entries.indices.toSet(), snapshot)
                    }
                    "queueSave" -> if (arg.isNotBlank()) {
                        val entries = PlayerState.queue.state.value.entries.toList()
                        if (entries.isEmpty()) continue
                        launch {
                            val saved = runCatching {
                                withContext(Dispatchers.IO) {
                                    database.withDatabaseTransaction {
                                        val entity = PlaylistEntity(name = arg.trim(), isLocal = true, isEditable = true)
                                        dao.insert(entity)
                                        entries.forEachIndexed { index, entry ->
                                            dao.upsertHistorySong(entry.song)
                                            dao.insert(PlaylistSongMap(playlistId = entity.id, songId = entry.song.id, position = index))
                                        }
                                    }
                                }
                            }.isSuccess
                            if (saved) publishPlaylists()
                            output.send(buildJsonObject { put("queueSaved", saved) }.toString())
                        }
                    }
                    "queueRemove" -> if (!Settings.shared.isQueueLocked) {
                        val snapshot = PlayerState.queue.snapshots.value
                        val keys = arg.split(',').map { it.toLongOrNull() }.toSet()
                        val entries = PlayerState.queue.state.value.entries
                        val indices = entries.indices.filterTo(mutableSetOf()) { entries[it].key in keys }
                        if (indices.size != keys.size) continue
                        undoRemoval = PlayerState.removeQueueItems(indices, snapshot) ?: continue
                        removalId++
                        output.send(buildJsonObject { put("queueRemoved", removalId) }.toString())
                    }
                    "queueUndo" -> if (!Settings.shared.isQueueLocked && arg.toLongOrNull() == removalId) {
                        val removal = undoRemoval ?: continue
                        undoRemoval = null
                        PlayerState.restoreQueueItems(removal)
                    }
                    "queueAddToPlaylist" -> {
                        val playlist = playlists.firstOrNull { it.id == arg.substringBefore(' ') && it.isEditable } ?: continue
                        val keys = arg.substringAfter(' ').split(',').map { it.toLongOrNull() }.toSet()
                        val selected = PlayerState.queue.state.value.entries.filter { it.key in keys }
                        if (selected.size != keys.size) continue
                        val originalRequest = request
                        launch {
                            val success = withContext(Dispatchers.IO) {
                                val repository = GlobalYouTubeRepository.instance
                                selected.distinctBy { it.song.id }.all {
                                    addSongToStoredPlaylist(database, repository, playlist.id, it.song).isSuccess
                                }
                            }
                            publishPlaylists()
                            output.send(buildJsonObject {
                                put("playlistChanged", playlist.id)
                                put("success", success)
                                put("request", originalRequest)
                                put("removed", false)
                            }.toString())
                        }
                    }
                    "queueLock" -> Settings.shared.isQueueLocked = arg == "true"
                    "move" -> if (!Settings.shared.isQueueLocked) {
                        val from = arg.substringBefore(' ').toLongOrNull() ?: continue
                        val to = arg.substringAfter(' ').toLongOrNull() ?: continue
                        PlayerState.moveQueueItem(from, to)
                    }
                    "shuffleAll" -> if (arg.toIntOrNull() == request && songs.isNotEmpty()) PlayerState.shuffleQueue(songs)
                    "play", "add", "playNext", "remove" -> {
                        if (arg.substringBefore(' ').toIntOrNull() != request) continue
                        val key = arg.substringAfter(' ').toLongOrNull() ?: continue
                        if (mode == "queue") {
                            if (command == "remove" && !Settings.shared.isQueueLocked) PlayerState.removeQueueOccurrence(key)
                            if (command == "play") PlayerState.playQueueOccurrence(key, true)
                        } else songs.getOrNull(key.toInt())?.let {
                            if (command == "add") PlayerState.addToQueue(it)
                            if (command == "playNext") PlayerState.playNext(it)
                            if (command == "play") {
                                PlayerState.showPlayerError = false
                                PlayerState.playTrack(it, songs, startIndex = key.toInt(), startPlayingOverride = true)
                            }
                        }
                    }
                    "like" -> PlayerState.currentTrack?.let {
                        PlayerState.toggleLike(it)
                        if (mode == "liked") {
                            songs = SongLikeState.likedSongsForDisplay
                            output.send(results())
                        }
                    }
                    "shuffle" -> PlayerState.toggleShuffle()
                    "repeat" -> PlayerState.cycleRepeatMode()
                    "autoplay" -> Settings.shared.autoLoadMore = !Settings.shared.autoLoadMore
                    "volume" -> arg.toFloatOrNull()?.let { PlayerState.setVolumeLevel(it) }
                    "sleepTimer" -> updateSleepTimer(arg)
                    "toggle" -> if (recovery.waitingForSeek) PlayerState.pause() else PlayerState.togglePlay()
                    "next" -> PlayerState.skipNext()
                    "previous" -> PlayerState.skipPrevious()
                    "seek" -> arg.toLongOrNull()?.let { recovery.seek(it) }
                }
            }
        }
    } finally {
        recovery.close()
        playerWindows?.cancel()
        FlutterVideo.close()
        settingsWindow.close()
        closeFlutterFirstRunWindows()
        observer.dispose()
        notifier.cancel()
        search?.cancel()
        candidateJob?.cancel()
        suggestions?.cancel()
        collection?.cancel()
        login?.cancel()
        validation?.cancel()
        updates.cancel()
        writer.cancel()
        child.destroy()
    }
}
