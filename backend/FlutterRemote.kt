package com.metrolist.desktop

import com.metrolist.shared.api.PlaylistPage
import com.metrolist.shared.db.MusicDatabase
import com.metrolist.shared.db.cacheRemotePlaylist
import com.metrolist.shared.db.withDatabaseTransaction
import com.metrolist.shared.model.PlaylistItem
import com.metrolist.shared.model.SongItem
import com.metrolist.shared.model.canEdit
import com.metrolist.shared.model.isEditablePlaylistId
import com.metrolist.shared.playlist.LibraryDeletionTracker
import com.metrolist.shared.settings.BlockedContent
import com.metrolist.shared.settings.Settings
import com.metrolist.shared.state.GlobalInnerTube
import com.metrolist.shared.state.GlobalYouTubeRepository
import kotlinx.coroutines.flow.first

internal object FlutterRemote {
    // The filtered browse page is only a UI hint. Never use it to replace stored membership.
    fun editableId(page: PlaylistPage): String? {
        val header = page.sections["header"]?.firstOrNull() as? PlaylistItem ?: return null
        if (page.isOffline || page.hasMore || header.isLocal || !header.canEdit ||
            !GlobalYouTubeRepository.instance.canManagePlaylists() || LibraryDeletionTracker.isDeleted(header)
        ) return null
        return header.id.removePrefix("VL")
    }

    suspend fun openForEdit(database: MusicDatabase, remoteId: String): String {
        val id = remoteId.removePrefix("VL")
        val repository = GlobalYouTubeRepository.instance
        require(id.isEditablePlaylistId() && !id.startsWith("VL") && repository.canManagePlaylists())
        val session = GlobalInnerTube.instance.sessionSnapshot()
        val dao = database.dao()
        val before = dao.findPlaylistEntity(id)
        require(before == null || (!before.isLocal && before.browseId?.removePrefix("VL") == id))
        val key = before?.id ?: id
        val mappings = dao.playlistSongs(key).first().map { it.map }
        val initial = repository.getPlaylistPageData(id, applyContentFilters = false)
        require(!initial.isOffline)
        val page = repository.completePlaylistPage(initial, applyContentFilters = false)
        require(editableId(page) == id)
        val header = page.sections.getValue("header").first() as PlaylistItem
        val tokens = mutableSetOf<String>()
        check(page.songs.all { song ->
            val token = song.playlistSetVideoId
            !token.isNullOrBlank() && tokens.add(token)
        }) { "Incomplete playlist occurrence IDs" }

        return database.withDatabaseTransaction {
            // Avoid overwriting edits or a deletion that landed during pagination.
            check(dao.findPlaylistEntity(id) == before && dao.findPlaylistEntity(key) == before)
            check(dao.playlistSongs(key).first().map { it.map } == mappings)
            check(session == GlobalInnerTube.instance.sessionSnapshot())
            database.cacheRemotePlaylist(key, header, page.songs)
            val stored = checkNotNull(dao.findPlaylistEntity(key))
            check(stored.id == key && !stored.isLocal && stored.isEditable && stored.browseId == id)
            check(!LibraryDeletionTracker.isDeleted(header) && !LibraryDeletionTracker.isDeleted("playlist:$key"))
            check(session == GlobalInnerTube.instance.sessionSnapshot())
            stored.id
        }
    }

    suspend fun suggestions(database: MusicDatabase, storedId: String): List<SongItem> {
        val repository = GlobalYouTubeRepository.instance
        if (Settings.shared.hidePlaylistRecommendations || !repository.canManagePlaylists()) return emptyList()
        val dao = database.dao()
        val entity = dao.findPlaylistEntity(storedId) ?: return emptyList()
        val remoteId = entity.browseId?.removePrefix("VL") ?: return emptyList()
        if (entity.id != storedId || entity.isLocal || !entity.isEditable || !remoteId.isEditablePlaylistId()) {
            return emptyList()
        }
        val session = GlobalInnerTube.instance.sessionSnapshot()
        val songs = repository.getPlaylistSuggestions(remoteId)?.songs ?: return emptyList()
        val excluded = dao.playlistSongs(storedId).first().mapTo(mutableSetOf()) { it.map.songId }
        if (Settings.shared.hidePlaylistRecommendations || session != GlobalInnerTube.instance.sessionSnapshot()) {
            return emptyList()
        }
        return BlockedContent.filterSongs(songs).filter { !it.isUnavailable && excluded.add(it.id) }
    }
}
