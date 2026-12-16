import 'package:flutter/material.dart';
import 'package:metrolist_flutter/models/models.dart';
import 'package:metrolist_flutter/services/backend_ipc.dart';

/// Built-in playlists that open like a saved playlist, by route.
const automaticPlaylistRoutes = {'top100', 'cached', 'uploaded'};

/// Key that keeps a detail page's sort across restarts, or null when unknown.
String? detailSortKey(MetrolistController ctrl) {
  final route = ctrl.route;
  if (route.startsWith('album ') ||
      route.startsWith('remote ') ||
      automaticPlaylistRoutes.contains(route)) {
    return route;
  }
  if (!route.startsWith('playlist ')) return null;
  // Indices move when playlists are added or renamed, so save by ID.
  final id = ctrl.playlists
      .where((p) => route == 'playlist ${p.index}')
      .firstOrNull
      ?.id;
  return id == null || id.isEmpty ? null : 'playlist:$id';
}

/// Only the orders that the song data sent over IPC can back.
enum PlaylistSort {
  original('Playlist order'),
  title('Title'),
  artist('Artist'),
  album('Album'),
  duration('Duration');

  const PlaylistSort(this.label);
  final String label;
}

/// Sorts for display. Each song keeps its backend `key`, which also breaks ties.
List<Song> sortPlaylistSongs(
  List<Song> songs,
  PlaylistSort sort,
  bool descending,
) {
  if (sort == PlaylistSort.original) return songs;
  int compare(Song a, Song b) => switch (sort) {
    PlaylistSort.title => a.title.toLowerCase().compareTo(
      b.title.toLowerCase(),
    ),
    PlaylistSort.artist => a.artist.toLowerCase().compareTo(
      b.artist.toLowerCase(),
    ),
    PlaylistSort.album => a.album.toLowerCase().compareTo(
      b.album.toLowerCase(),
    ),
    PlaylistSort.duration => a.seconds.compareTo(b.seconds),
    PlaylistSort.original => 0,
  };
  return [...songs]..sort((a, b) {
    final result = compare(a, b);
    if (result == 0) return a.key.compareTo(b.key);
    return descending ? -result : result;
  });
}

/// Preserve the current display order and the clicked occurrence in the queue.
void playSelection(
  MetrolistController ctrl,
  List<Song> tracks, {
  int start = 0,
  bool shuffle = false,
}) {
  if (tracks.isEmpty ||
      start < 0 ||
      start >= tracks.length ||
      ctrl.movingSong) {
    return;
  }
  final action = shuffle ? 'shuffle' : 'play:$start';
  ctrl.send(
    'collection ${ctrl.requestId} $action shelf ${tracks.map((s) => s.key).join(',')}',
  );
}

void queueSelection(
  MetrolistController ctrl,
  List<Song> selected, {
  required bool next,
}) {
  if (selected.isEmpty) return;
  ctrl.send(
    'collection ${ctrl.requestId} ${next ? 'next' : 'queue'} shelf ${selected.map((s) => s.key).join(',')}',
  );
}

List<Song> downloadableSelection(
  MetrolistController ctrl,
  List<Song> selected,
) {
  final seen = <String>{};
  return [
    for (final song in selected)
      if (!song.cannotDownload &&
          song.key >= 0 &&
          !const {
            'DOWNLOADED',
            'DOWNLOADING',
            'QUEUED',
          }.contains(ctrl.downloadStates[song.id] ?? song.state) &&
          seen.add(song.id))
        song,
  ];
}

void downloadSelection(MetrolistController ctrl, List<Song> selected) {
  for (final song in downloadableSelection(ctrl, selected)) {
    ctrl.downloadSong(song);
  }
}

bool canRemoveSelection(MetrolistController ctrl, List<Song> selected) =>
    ctrl.editablePlaylist != null && !ctrl.movingSong && selected.isNotEmpty;

void removeSelection(MetrolistController ctrl, List<Song> selected) {
  if (!canRemoveSelection(ctrl, selected)) return;
  ctrl.send(
    'playlistBatch ${ctrl.requestId} remove ${ctrl.editablePlaylist!.id} ${selected.map((s) => s.key).join(',')}',
  );
}

Future<void> addSelectionToPlaylist(
  BuildContext context,
  MetrolistController ctrl,
  List<Song> selected,
) async {
  final request = ctrl.requestId;
  final playlist = await showDialog<PlaylistInfo>(
    context: context,
    builder: (ctx) => SimpleDialog(
      title: const Text('Add to playlist'),
      children: [
        for (final p in ctrl.playlists)
          if (p.editable && p.id.isNotEmpty)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(ctx, p),
              child: Text(p.title),
            ),
      ],
    ),
  );
  // The backend ignores song IDs from a page that is no longer loaded.
  if (playlist == null || request != ctrl.requestId) return;
  ctrl.send(
    'playlistBatch $request add ${playlist.id} ${selected.map((s) => s.key).join(',')}',
  );
}

class PlaylistSortBar extends StatelessWidget {
  const PlaylistSortBar({
    super.key,
    required this.sort,
    required this.descending,
    required this.sortable,
    required this.onSort,
    required this.onDirection,
    required this.onSelect,
    this.reversible = false,
  });

  final PlaylistSort sort;

  /// Whether the original order can be flipped, as in the Top 100.
  final bool descending, sortable, reversible;
  final ValueChanged<PlaylistSort> onSort;
  final VoidCallback onDirection;
  final VoidCallback? onSelect;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Row(
      children: [
        if (sortable) ...[
          PopupMenuButton<PlaylistSort>(
            tooltip: 'Sort by',
            initialValue: sort,
            onSelected: onSort,
            itemBuilder: (_) => [
              for (final value in PlaylistSort.values)
                PopupMenuItem(value: value, child: Text(value.label)),
            ],
            child: Container(
              padding: const EdgeInsets.fromLTRB(16, 8, 10, 8),
              decoration: BoxDecoration(
                color: cs.secondaryContainer,
                borderRadius: BorderRadius.circular(24),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    sort.label,
                    style: TextStyle(color: cs.onSecondaryContainer),
                  ),
                  Icon(
                    Icons.arrow_drop_down_rounded,
                    color: cs.onSecondaryContainer,
                  ),
                ],
              ),
            ),
          ),
          IconButton(
            tooltip: descending ? 'Descending' : 'Ascending',
            onPressed: sort == PlaylistSort.original && !reversible
                ? null
                : onDirection,
            icon: Icon(
              descending
                  ? Icons.arrow_downward_rounded
                  : Icons.arrow_upward_rounded,
            ),
          ),
        ],
        const Spacer(),
        IconButton(
          tooltip: 'Select songs',
          onPressed: onSelect,
          icon: const Icon(Icons.checklist_rounded),
        ),
      ],
    );
  }
}

class SongSelectionBar extends StatelessWidget {
  const SongSelectionBar({
    super.key,
    required this.ctrl,
    required this.selected,
    required this.allSelected,
    required this.onSelectAll,
    required this.onDone,
  });

  final MetrolistController ctrl;
  final List<Song> selected;
  final bool allSelected;
  final VoidCallback onSelectAll, onDone;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final any = selected.isNotEmpty;
    final removable = canRemoveSelection(ctrl, selected);
    Widget action(String tooltip, IconData icon, VoidCallback? run) =>
        IconButton(tooltip: tooltip, onPressed: run, icon: Icon(icon));
    return Material(
      color: cs.surfaceContainerHigh,
      borderRadius: BorderRadius.circular(24),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            action('Done', Icons.close_rounded, onDone),
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: Text('${selected.length} selected'),
            ),
            action(
              allSelected ? 'Deselect all' : 'Select all',
              allSelected ? Icons.deselect_rounded : Icons.select_all_rounded,
              onSelectAll,
            ),
            action(
              'Play selection',
              Icons.play_arrow_rounded,
              any ? () => playSelection(ctrl, selected) : null,
            ),
            action(
              'Shuffle selection',
              Icons.shuffle_rounded,
              any ? () => playSelection(ctrl, selected, shuffle: true) : null,
            ),
            action(
              'Play next',
              Icons.playlist_play_rounded,
              any ? () => queueSelection(ctrl, selected, next: true) : null,
            ),
            action(
              'Add to queue',
              Icons.queue_music_rounded,
              any ? () => queueSelection(ctrl, selected, next: false) : null,
            ),
            action(
              'Download',
              Icons.download_rounded,
              downloadableSelection(ctrl, selected).isNotEmpty
                  ? () => downloadSelection(ctrl, selected)
                  : null,
            ),
            action(
              'Add to playlist',
              Icons.playlist_add_rounded,
              any && ctrl.playlists.any((p) => p.editable && p.id.isNotEmpty)
                  ? () => addSelectionToPlaylist(context, ctrl, selected)
                  : null,
            ),
            if (ctrl.editablePlaylist != null)
              action(
                'Remove from playlist',
                Icons.playlist_remove_rounded,
                removable
                    ? () {
                        removeSelection(ctrl, selected);
                        onDone();
                      }
                    : null,
              ),
          ],
        ),
      ),
    );
  }
}

/// Three lines of the playlist description, expanded on tap.
class PlaylistDescription extends StatefulWidget {
  const PlaylistDescription({super.key, required this.text});
  final String text;

  @override
  State<PlaylistDescription> createState() => _PlaylistDescriptionState();
}

class _PlaylistDescriptionState extends State<PlaylistDescription> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) => InkWell(
    borderRadius: BorderRadius.circular(12),
    onTap: () => setState(() => _expanded = !_expanded),
    child: Padding(
      padding: const EdgeInsets.all(4),
      child: Text(
        widget.text,
        maxLines: _expanded ? null : 3,
        overflow: _expanded ? null : TextOverflow.ellipsis,
        style: TextStyle(
          fontSize: 13,
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
      ),
    ),
  );
}
