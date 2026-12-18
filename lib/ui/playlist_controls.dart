import 'dart:io';

import 'package:file_selector/file_selector.dart';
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

/// The v14 collection export formats.
enum PlaylistExportFormat {
  csv('CSV', 'Spreadsheet with title, artist, album, link and ID'),
  m3u('M3U', 'Playlist file for other music players');

  const PlaylistExportFormat(this.label, this.description);
  final String label, description;
}

/// Returns the chosen save path, or null when cancelled. Replaced in tests.
Future<String?> Function(String name, String extension) pickExportPath =
    (name, extension) async => (await getSaveLocation(
      suggestedName: '$name.$extension',
      acceptedTypeGroups: [
        XTypeGroup(label: extension.toUpperCase(), extensions: [extension]),
      ],
    ))?.path;

/// Local songs have a path or URI for an ID, which is exported unchanged.
String _exportUrl(String id) => id.startsWith('LOCAL') || id.contains('/')
    ? id
    : 'https://music.youtube.com/watch?v=$id';

/// Quotes a cell and defuses spreadsheet formulas, as v14 does.
String _csvCell(String value) {
  final formula =
      value.startsWith(RegExp(r'[\t\r\n]')) ||
      value.trimLeft().startsWith(RegExp(r'[=+\-@]'));
  return '"${(formula ? "'$value" : value).replaceAll('"', '""')}"';
}

/// The v14 CSV and M3U layouts. CSV adds an ID column after them.
String renderPlaylist(List<Song> songs, PlaylistExportFormat format) {
  final out = StringBuffer();
  if (format == PlaylistExportFormat.csv) {
    out.writeln('Title,Artist,Album,URL,ID');
    for (final s in songs) {
      out.writeln(
        [
          s.title,
          s.artist,
          s.album,
          _exportUrl(s.id),
          s.id,
        ].map(_csvCell).join(','),
      );
    }
  } else {
    final breaks = RegExp(r'[\r\n]+');
    out.writeln('#EXTM3U');
    for (final s in songs) {
      final artist = s.artist.replaceAll(breaks, ' ').trim();
      final title = s.title.replaceAll(breaks, ' ').trim();
      // These hints let the v14 importer split names that contain " - ".
      if (artist.isNotEmpty) {
        out.writeln('#METROLIST:ARTIST-LENGTH:${artist.length}');
      } else if (title.contains(' - ')) {
        out.writeln('#METROLIST:TITLE-ONLY');
      }
      out.writeln(
        '#EXTINF:${s.seconds > 0 ? s.seconds : -1},'
        '${artist.isEmpty ? title : '$artist - $title'}',
      );
      out.writeln(_exportUrl(s.id));
    }
  }
  return out.toString();
}

Future<void> exportPlaylist(
  BuildContext context,
  String title,
  List<Song> songs,
) async {
  final messenger = ScaffoldMessenger.maybeOf(context);
  // A reload while a dialog is open must not change what was asked for.
  final snapshot = List.of(songs);
  final format = await showDialog<PlaylistExportFormat>(
    context: context,
    builder: (dialog) => SimpleDialog(
      title: const Text('Export playlist'),
      children: [
        for (final value in PlaylistExportFormat.values)
          ListTile(
            title: Text(value.label),
            subtitle: Text(value.description),
            onTap: () => Navigator.pop(dialog, value),
          ),
      ],
    ),
  );
  if (format == null) return;
  String message;
  try {
    final path = await pickExportPath(
      title.replaceAll(RegExp(r'[\\/:*?"<>|\x00-\x1f]'), '_'),
      format.name,
    );
    if (path == null) return;
    File(path).writeAsStringSync(renderPlaylist(snapshot, format), flush: true);
    message = 'Playlist exported';
  } catch (_) {
    message = 'Could not export the playlist';
  }
  messenger?.showSnackBar(SnackBar(content: Text(message)));
}

/// Only the orders that the song data sent over IPC can back.
enum PlaylistSort {
  original('Playlist order'),
  title('Title'),
  artist('Artist'),
  album('Album'),
  duration('Duration'),
  dateAdded('Date added'),
  year('Year'),
  listeningTime('Listening time');

  const PlaylistSort(this.label);
  final String label;
}

/// Menu order. An album page leaves out the orders its songs all share.
List<PlaylistSort> playlistSortsFor({required bool album}) => [
  PlaylistSort.original,
  if (!album) PlaylistSort.dateAdded,
  PlaylistSort.title,
  PlaylistSort.artist,
  if (!album) PlaylistSort.album,
  PlaylistSort.duration,
  if (!album) PlaylistSort.year,
  PlaylistSort.listeningTime,
];

/// Sorts for display. Each song keeps its backend `key`, which also breaks ties.
List<Song> sortPlaylistSongs(
  List<Song> songs,
  PlaylistSort sort,
  bool descending,
) {
  if (sort == PlaylistSort.original) return songs;
  // Without a stamp on every song, the loaded order is the insertion order.
  if (sort == PlaylistSort.dateAdded && songs.any((s) => s.addedAt <= 0)) {
    return descending ? songs.reversed.toList() : songs;
  }
  // Unknown albums and years stay last in both directions.
  bool missing(Song s) => switch (sort) {
    PlaylistSort.album => s.album.isEmpty,
    PlaylistSort.year => s.year <= 0,
    _ => false,
  };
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
    PlaylistSort.dateAdded => a.addedAt.compareTo(b.addedAt),
    PlaylistSort.year => a.year.compareTo(b.year),
    PlaylistSort.listeningTime => a.listeningMs.compareTo(b.listeningMs),
    PlaylistSort.original => 0,
  };
  return [...songs]..sort((a, b) {
    if (missing(a) != missing(b)) return missing(a) ? 1 : -1;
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
    this.album = false,
    this.locked,
    this.onLock,
    this.onSearch,
    this.extraActions = const [],
  });

  final PlaylistSort sort;

  /// Whether the original order can be flipped, as in the Top 100.
  final bool descending, sortable, reversible;
  final ValueChanged<PlaylistSort> onSort;
  final VoidCallback onDirection;
  final VoidCallback? onSelect;
  final bool album;

  /// The playlist edit lock, or null where songs can't be reordered.
  final bool? locked;
  final ValueChanged<bool>? onLock;

  /// Opens the in-list search field, shown as a round tonal button.
  final VoidCallback? onSearch;

  /// Extra trailing actions, such as adding songs to a local playlist.
  final List<Widget> extraActions;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final reordering = locked == false && sort == PlaylistSort.original;
    return Row(
      children: [
        if (sortable) ...[
          PopupMenuButton<PlaylistSort>(
            tooltip: 'Sort by',
            enabled: !reordering,
            initialValue: sort,
            onSelected: onSort,
            itemBuilder: (_) => [
              for (final value in playlistSortsFor(album: album))
                PopupMenuItem(value: value, child: Text(value.label)),
            ],
            child: Container(
              height: 48,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: cs.secondaryContainer,
                borderRadius: const BorderRadius.horizontal(
                  left: Radius.circular(24),
                  right: Radius.circular(4),
                ),
              ),
              child: Text(
                sort.label,
                style: TextStyle(color: cs.onSecondaryContainer),
              ),
            ),
          ),
          const SizedBox(width: 2),
          Tooltip(
            message: descending ? 'Descending' : 'Ascending',
            child: Material(
              color: cs.secondaryContainer,
              borderRadius: const BorderRadius.horizontal(
                left: Radius.circular(4),
                right: Radius.circular(24),
              ),
              child: InkWell(
                borderRadius: const BorderRadius.horizontal(
                  left: Radius.circular(4),
                  right: Radius.circular(24),
                ),
                onTap:
                    reordering || sort == PlaylistSort.original && !reversible
                    ? null
                    : onDirection,
                child: SizedBox(
                  width: 48,
                  height: 48,
                  child: AnimatedRotation(
                    turns: descending ? 0 : .5,
                    duration: const Duration(milliseconds: 200),
                    child: Icon(
                      Icons.keyboard_arrow_down_rounded,
                      color: cs.onSecondaryContainer,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
        const Spacer(),
        if (locked != null) ...[
          FilledButton.tonalIcon(
            onPressed: sort == PlaylistSort.original
                ? () => onLock?.call(!locked!)
                : null,
            icon: Icon(
              reordering ? Icons.lock_open_rounded : Icons.lock_rounded,
              size: 18,
            ),
            label: Text(reordering ? 'Lock' : 'Reorder'),
          ),
          const SizedBox(width: 4),
        ],
        IconButton(
          tooltip: 'Select songs',
          onPressed: onSelect,
          icon: const Icon(Icons.checklist_rounded),
        ),
        ...extraActions,
        if (onSearch != null)
          IconButton.filledTonal(
            tooltip: 'Search songs',
            onPressed: onSearch,
            icon: const Icon(Icons.search_rounded),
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

/// Swipe right plays next. Swipe left removes from an editable playlist, or
/// else adds to the queue. Each follows its own preference.
class SongSwipeActions extends StatelessWidget {
  const SongSwipeActions({
    super.key,
    required this.ctrl,
    required this.song,
    required this.borderRadius,
    required this.child,
    this.enabled = true,
  });

  final MetrolistController ctrl;
  final Song song;
  final BorderRadius borderRadius;
  final Widget child;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final editable = ctrl.editablePlaylist != null;
    // v14 turns every swipe off while a playlist is unlocked for reordering.
    final reordering = editable && !ctrl.playlistEditLock;
    final remove = ctrl.swipeToRemoveSong && editable && !reordering;
    final next = ctrl.swipeToSong;
    if (!enabled || reordering || !(remove || next)) return child;
    final cs = Theme.of(context).colorScheme;
    Widget background(Alignment alignment, IconData icon, Color color) =>
        Container(
          color: color,
          alignment: alignment,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Icon(icon),
        );
    void say(String message) => ScaffoldMessenger.maybeOf(context)
      ?..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(message), duration: const Duration(seconds: 2)),
      );
    return ClipRRect(
      borderRadius: borderRadius,
      child: Dismissible(
        key: ObjectKey(song),
        direction: next
            ? DismissDirection.horizontal
            : DismissDirection.endToStart,
        dismissThresholds: const {
          DismissDirection.startToEnd: .2,
          DismissDirection.endToStart: .2,
        },
        background: background(
          Alignment.centerLeft,
          Icons.playlist_play_rounded,
          cs.primaryContainer,
        ),
        secondaryBackground: background(
          Alignment.centerRight,
          remove ? Icons.delete_outline_rounded : Icons.queue_music_rounded,
          cs.secondaryContainer,
        ),
        // The row always springs back; the backend reload drops removed songs.
        confirmDismiss: (direction) async {
          if (!ctrl.songs.any((s) => identical(s, song))) return false;
          if (direction == DismissDirection.startToEnd) {
            queueSelection(ctrl, [song], next: true);
            say('Play next');
          } else if (remove) {
            removeSelection(ctrl, [song]);
          } else {
            queueSelection(ctrl, [song], next: false);
            say('Add to queue');
          }
          return false;
        },
        child: child,
      ),
    );
  }
}
