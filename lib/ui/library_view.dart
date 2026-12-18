import 'dart:async';

import 'package:flutter/material.dart';
import 'package:metrolist_flutter/ui/collection_menu.dart';
import 'package:metrolist_flutter/ui/library_controls.dart';
import 'package:metrolist_flutter/models/models.dart';
import 'package:metrolist_flutter/ui/motion.dart';
import 'package:metrolist_flutter/services/backend_ipc.dart';
import 'package:metrolist_flutter/services/library_prefs.dart';
import 'package:metrolist_flutter/ui/home_view.dart';
import 'package:metrolist_flutter/ui/playlist_controls.dart';
import 'package:metrolist_flutter/ui/widgets.dart';

const _libraryTabs = [
  ('playlists', 'Playlists'),
  ('artists', 'Artists'),
  ('albums', 'Albums'),
  ('downloads', 'Downloaded'),
  ('liked', 'Liked'),
  ('tracks', 'Tracks'),
];

class LibraryView extends StatefulWidget {
  const LibraryView({super.key, required this.ctrl, required this.compact});

  final MetrolistController ctrl;
  final bool compact;

  @override
  State<LibraryView> createState() => _LibraryViewState();
}

class _LibraryViewState extends State<LibraryView> {
  MetrolistController get ctrl => widget.ctrl;
  bool get compact => widget.compact;

  /// What the engine knows about the songs inside stored collections.
  Set<String> _matches = const {};
  Map<String, int> _plays = const {};
  String _matchedQuery = '';
  Object? _indexKey;
  Timer? _indexTimer;
  bool _searching = false;

  @override
  void dispose() {
    _indexTimer?.cancel();
    super.dispose();
  }

  /// Asks again only when the query or the library contents change.
  void _syncIndex(String tab, LibrarySort sort) {
    final query = ctrl.query.trim().toLowerCase();
    final wanted =
        const {'all', 'playlists', 'artists', 'albums'}.contains(tab) &&
        (query.isNotEmpty || sort == LibrarySort.playCount);
    final key = wanted ? (query, ctrl.playlists, ctrl.page) : null;
    if (key == _indexKey) return;
    _indexKey = key;
    _indexTimer?.cancel();
    if (!wanted) return;
    _indexTimer = Timer(
      Duration(milliseconds: query.isEmpty ? 0 : 250),
      () async {
        final reply = await ctrl.libraryIndex(query);
        if (!mounted || _indexKey != key) return;
        setState(() {
          _matchedQuery = query;
          _matches = {
            if (reply['matches'] case final List<dynamic> keys)
              ...keys.whereType<String>(),
          };
          _plays = {
            if (reply['plays'] case final Map<String, dynamic> plays)
              for (final e in plays.entries)
                if (e.value case final num count) e.key: count.toInt(),
          };
        });
      },
    );
  }

  Future<void> _showPlaylistDialog(
    BuildContext context, {
    required String title,
    required String confirmLabel,
    String initial = '',
    required ValueChanged<String> onConfirm,
  }) async {
    var name = initial;
    final result = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: TextFormField(
          initialValue: initial,
          autofocus: true,
          decoration: const InputDecoration(hintText: 'Playlist name'),
          onChanged: (v) => name = v,
          onFieldSubmitted: (v) => Navigator.of(ctx).pop(v.trim()),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(ctrl.label('cancel', 'Cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(name.trim()),
            child: Text(confirmLabel),
          ),
        ],
      ),
    );
    if (result != null && result.isNotEmpty) onConfirm(result);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: LibraryPrefs.instance,
    builder: (context, _) => _build(context),
  );

  Widget _build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final reducedMotion = MetrolistMotion.isReducedMotion(context);
    final tab = libraryTabOfRoute(ctrl.route) ?? ctrl.libraryTab;
    final (sort, descending) = LibraryPrefs.instance.tabSort(tab);
    final sorts = switch (tab) {
      'all' || 'albums' => const [
        LibrarySort.added,
        LibrarySort.name,
        LibrarySort.artist,
        LibrarySort.playCount,
        LibrarySort.manual,
      ],
      'playlists' || 'artists' => const [
        LibrarySort.added,
        LibrarySort.name,
        LibrarySort.songCount,
        LibrarySort.playCount,
        LibrarySort.manual,
      ],
      _ => const [
        LibrarySort.added,
        LibrarySort.name,
        LibrarySort.artist,
        LibrarySort.album,
        LibrarySort.duration,
      ],
    };
    _syncIndex(tab, sort);
    final grid = ctrl.prefs.playlistGrid;
    final isPlaylists = ctrl.route == 'playlists';
    final isDownloads = ctrl.route == 'downloads';
    final isTracksList =
        ctrl.route == 'library' || ctrl.route == 'liked' || isDownloads;
    final tracks = isTracksList
        ? _sortedTracks(sort, descending)
        : const <Song>[];
    final firstPlayable = isDownloads
        ? tracks.where((s) => s.state == 'DOWNLOADED').firstOrNull
        : tracks.firstOrNull;

    final body = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Filter chips row matching v14 ChipShelf
        SizedBox(
          height: 38,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: _libraryTabs.length,
            separatorBuilder: (_, __) => const SizedBox(width: 8),
            itemBuilder: (context, i) {
              final (id, label) = _libraryTabs[i];
              return _LibraryFilterChip(
                label: ctrl.label(id, label),
                selected: ctrl.libraryTab == id,
                onTap: () => ctrl.openLibraryTab(id),
              );
            },
          ),
        ),
        const SizedBox(height: 14),
        // Sub-toolbar: Split sort pill with animated arrow rotation + primary action
        Row(
          children: [
            _SplitSortControl(
              sort: sort,
              sorts: sorts,
              descending: descending,
              onSort: (value) =>
                  LibraryPrefs.instance.setTabSort(tab, value, descending),
              onToggleDirection: sort == LibrarySort.manual
                  ? null
                  : () => LibraryPrefs.instance.setTabSort(
                      tab,
                      sort,
                      !descending,
                    ),
            ),
            const SizedBox(width: 8),
            IconButton.filledTonal(
              tooltip: _searching ? 'Close search' : 'Search library',
              style: IconButton.styleFrom(
                fixedSize: const Size.square(40),
                backgroundColor: cs.secondaryContainer,
                foregroundColor: cs.onSecondaryContainer,
              ),
              icon: Icon(
                _searching ? Icons.close_rounded : Icons.search_rounded,
              ),
              onPressed: () {
                if (_searching) ctrl.setQuery('');
                setState(() => _searching = !_searching);
              },
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Wrap(
                alignment: WrapAlignment.end,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 4,
                runSpacing: 4,
                children: [
                  if (LibraryPrefs.instance.hidden.isNotEmpty &&
                      const {
                        'all',
                        'playlists',
                        'artists',
                        'albums',
                      }.contains(tab))
                    TextButton.icon(
                      onPressed: () => showHiddenLibraryItems(context),
                      icon: const Icon(Icons.visibility_off_outlined, size: 18),
                      label: Text(
                        '${LibraryPrefs.instance.hidden.length} hidden',
                      ),
                    ),
                  if (grid) const GridSizeButtons(),
                  if (ctrl.hasDesktopSettings &&
                      const {'all', 'playlists'}.contains(tab))
                    IconButton(
                      tooltip: 'Import playlist',
                      icon: const Icon(Icons.file_download_outlined),
                      onPressed: () =>
                          ctrl.showDesktopSettings('playlistImport'),
                    ),
                  if (isDownloads && ctrl.hasActiveDownloads) ...[
                    FilledButton.tonalIcon(
                      onPressed: () =>
                          _confirmDownloads(context, ctrl, clear: false),
                      icon: const Icon(Icons.stop_circle_outlined, size: 18),
                      label: Text(
                        ctrl.label('download_cancel_all', 'Cancel all'),
                      ),
                    ),
                  ],
                  if (isDownloads &&
                      ctrl.downloads.any((s) => s.state == 'DOWNLOADED'))
                    IconButton(
                      tooltip: 'Clear downloads',
                      icon: const Icon(Icons.delete_sweep_outlined),
                      onPressed: () =>
                          _confirmDownloads(context, ctrl, clear: true),
                    ),
                  if (isTracksList && firstPlayable != null)
                    FilledButton.icon(
                      onPressed: () => ctrl.playSong(firstPlayable),
                      icon: const Icon(Icons.play_arrow_rounded, size: 18),
                      label: Text(ctrl.label('artist_play_all', 'Play all')),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            _ViewToggle(grid: grid, onToggle: ctrl.togglePlaylistGrid),
          ],
        ),
        if (_searching)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: TextFormField(
              initialValue: ctrl.query,
              autofocus: true,
              onChanged: ctrl.setQuery,
              decoration: InputDecoration(
                hintText: 'Search library',
                isDense: true,
                filled: true,
                fillColor: cs.surfaceContainer,
                prefixIcon: const Icon(Icons.search_rounded),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(20),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
          ),
        const SizedBox(height: 12),
        Expanded(
          child: AnimatedSwitcher(
            duration: reducedMotion
                ? Duration.zero
                : MetrolistMotion.libraryTabDuration,
            reverseDuration: reducedMotion
                ? Duration.zero
                : MetrolistMotion.fastEffectsDuration,
            switchInCurve: MetrolistMotion.defaultSpatialCurve,
            switchOutCurve: MetrolistMotion.fastFadeCurve,
            transitionBuilder: (child, animation) {
              if (reducedMotion) return child;
              final fade = CurvedAnimation(
                parent: animation,
                curve: MetrolistMotion.defaultEffectsCurve,
                reverseCurve: MetrolistMotion.fastFadeCurve,
              );
              final scale = Tween<double>(begin: 0.97, end: 1.0).animate(
                CurvedAnimation(
                  parent: animation,
                  curve: MetrolistMotion.defaultSpatialCurve,
                ),
              );
              return FadeTransition(
                opacity: fade,
                child: ScaleTransition(scale: scale, child: child),
              );
            },
            child: KeyedSubtree(
              key: ValueKey(ctrl.route),
              child: isTracksList
                  ? (grid
                        ? _buildCollection(context, cs, tab, tracks)
                        : DetailTracksView(ctrl: ctrl, compact: compact))
                  : (ctrl.route == 'library_all' ||
                            isPlaylists ||
                            ctrl.page != null
                        ? _buildCollection(context, cs, tab, tracks)
                        : HomeBrowseView(ctrl: ctrl, compact: compact)),
            ),
          ),
        ),
      ],
    );
    if (!isPlaylists) return body;
    return Stack(
      children: [
        Positioned.fill(child: body),
        Positioned(
          right: 4,
          bottom: 4,
          child: FloatingActionButton.extended(
            heroTag: 'library-new-playlist',
            onPressed: () => _showPlaylistDialog(
              context,
              title: ctrl.label('new_playlist', 'New playlist'),
              confirmLabel: 'Create',
              onConfirm: (name) => createPlaylistAndOpen(ctrl, name),
            ),
            icon: const Icon(Icons.add_rounded),
            label: Text(ctrl.label('new_playlist', 'New playlist')),
          ),
        ),
      ],
    );
  }

  List<Song> _sortedTracks(LibrarySort sort, bool descending) {
    final songs = ctrl.visibleSongs;
    final order = switch (sort) {
      LibrarySort.name => PlaylistSort.title,
      LibrarySort.artist => PlaylistSort.artist,
      LibrarySort.album => PlaylistSort.album,
      LibrarySort.duration => PlaylistSort.duration,
      _ => PlaylistSort.original,
    };
    if (order != PlaylistSort.original) {
      return sortPlaylistSongs(songs, order, descending);
    }
    return descending ? songs.reversed.toList() : songs;
  }

  Widget _buildCollection(
    BuildContext context,
    ColorScheme cs,
    String tab,
    List<Song> tracks,
  ) {
    final (sort, descending) = LibraryPrefs.instance.tabSort(tab);
    final q = ctrl.query.trim().toLowerCase();
    bool matches(String text, [String? key]) =>
        q.isEmpty ||
        text.toLowerCase().contains(q) ||
        (q == _matchedQuery && _matches.contains(key));
    final grid = ctrl.prefs.playlistGrid;
    final artSize = LibraryPrefs.instance.gridSize ?? 196;
    final entries = <_Entry>[];
    final prefs = LibraryPrefs.instance;

    void special(
      String title,
      String subtitle,
      String kind,
      IconData icon,
      List<Color> bg,
      Color fg,
      VoidCallback open,
    ) {
      final key = LibraryPrefs.itemKey('auto', kind);
      if (!matches(title) || prefs.isHidden(key)) return;
      entries.add(
        _Entry(
          key,
          title,
          subtitle,
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: bg,
              ),
            ),
            child: Center(
              child: Icon(icon, color: fg, size: grid ? 52 : 24),
            ),
          ),
          open,
          (context, pos) => showCollectionMenu(
            context,
            pos,
            ctrl,
            CardItem(kind: kind, id: kind, title: title, artist: subtitle),
            open: open,
            library: libraryItemActions(key, title),
          ),
        ),
      );
    }

    if (tab == 'all' || tab == 'playlists') {
      if (ctrl.showLiked) {
        special(
          'Liked',
          'Favorite songs',
          'liked',
          Icons.favorite_rounded,
          const [Color(0xFFF2477E), Color(0xFFC2185B)],
          const Color(0xFF5B0A2A),
          () => ctrl.openLibraryTab('liked'),
        );
      }
      if (ctrl.showDownloads) {
        special(
          'Downloaded',
          'Offline songs',
          'downloads',
          Icons.download_rounded,
          const [Color(0xFFFFB347), Color(0xFFFF8A4C)],
          const Color(0xFF4A2200),
          () => ctrl.openLibraryTab('downloads'),
        );
      }
      void automatic(
        String route,
        String title,
        String subtitle,
        IconData icon,
        List<Color> bg,
        Color fg,
      ) => special(
        title,
        subtitle,
        route,
        icon,
        bg,
        fg,
        () => ctrl.open(route, title),
      );
      if (ctrl.showTop) {
        automatic(
          'top100',
          ctrl.label('my_top_100', 'My top 100'),
          'Your top songs',
          Icons.trending_up_rounded,
          const [Color(0xFFB4EDA0), Color(0xFF6FD08C)],
          const Color(0xFF0F3D1F),
        );
      }
      if (ctrl.showCached) {
        automatic(
          'cached',
          ctrl.label('cached_playlist', 'Cached'),
          'Cached songs',
          Icons.cached_rounded,
          const [Color(0xFFB6D96B), Color(0xFF6D7FE0)],
          const Color(0xFF1B2A4A),
        );
      }
      if (ctrl.showUploaded) {
        automatic(
          'uploaded',
          ctrl.label('uploaded_playlist_name', 'Uploaded'),
          'Your uploaded songs',
          Icons.cloud_upload_outlined,
          const [Color(0xFF8FD3F4), Color(0xFF5C9CF5)],
          const Color(0xFF0D2B5A),
        );
      }
    }
    // Automatic playlists stay on top. The rest follows the chosen order.
    final pinned = entries.length;

    if (tab == 'all' || tab == 'playlists') {
      for (final pl in ctrl.playlists) {
        final key = LibraryPrefs.itemKey(
          'playlist',
          pl.id.isEmpty ? pl.title : pl.id,
        );
        if (!matches(pl.title, key) || prefs.isHidden(key)) continue;
        entries.add(
          _Entry(
            key,
            pl.title,
            '${pl.count} ${pl.count == 1 ? 'song' : 'songs'}',
            MetrolistArtwork(
              url: pl.art,
              size: grid ? artSize : 48,
              radius: 12,
            ),
            () => ctrl.open('playlist ${pl.index}', pl.title),
            (context, pos) => showLibraryPlaylistMenu(
              context,
              pos,
              ctrl,
              pl,
              library: libraryItemActions(key, pl.title),
            ),
            count: pl.count,
          ),
        );
      }
    }
    if (const {'all', 'artists', 'albums'}.contains(tab)) {
      for (final shelf in ctrl.page?.shelves ?? const <Shelf>[]) {
        for (final card in shelf.items) {
          final key = LibraryPrefs.itemKey(card.kind, card.id);
          if (!matches('${card.title} ${card.artist}', key) ||
              prefs.isHidden(key)) {
            continue;
          }
          entries.add(
            _Entry(
              key,
              card.title,
              card.artist,
              MetrolistArtwork(
                url: card.art,
                size: grid ? artSize : 48,
                radius: 12,
                circle: card.kind == 'artist',
              ),
              () => ctrl.playCard(card),
              (context, pos) {
                final song = card.key >= 0 && card.key < ctrl.songs.length
                    ? ctrl.songs[card.key]
                    : null;
                if (const {'local', 'song'}.contains(card.kind)) {
                  if (song?.id == card.id) {
                    showSongContextMenu(context, pos, ctrl, song!);
                  }
                } else {
                  showCollectionMenu(
                    context,
                    pos,
                    ctrl,
                    card,
                    library: libraryItemActions(key, card.title),
                  );
                }
              },
              artist: card.artist,
              count: int.tryParse(card.artist.split(' ').first) ?? 0,
              circle: card.kind == 'artist',
            ),
          );
        }
      }
    }
    for (final song in tracks) {
      final playable = ctrl.route != 'downloads' || song.state == 'DOWNLOADED';
      entries.add(
        _Entry(
          LibraryPrefs.itemKey('song', song.id),
          song.title,
          playable ? song.artist : song.state,
          MetrolistArtwork(
            url: song.art,
            size: grid ? artSize : 48,
            radius: 12,
          ),
          playable
              ? () => ctrl.playSong(song)
              : () {
                  if (song.state == 'FAILED') ctrl.retryDownload(song.id);
                },
          (context, pos) => showSongContextMenu(context, pos, ctrl, song),
        ),
      );
    }

    // Tracks arrive already sorted.
    var manual = false;
    var shown = const <String>[];
    if (libraryTabOfRoute(ctrl.route)
        case 'all' || 'playlists' || 'artists' || 'albums') {
      final automatic = entries.sublist(0, pinned);
      var rest = entries.sublist(pinned);
      manual = sort == LibrarySort.manual;
      if (manual) {
        final rank = {for (final (i, key) in prefs.order(tab).indexed) key: i};
        // New items follow the ordered ones in their default order.
        final ranked = [
          for (final (i, entry) in rest.indexed)
            (rank[entry.key] ?? rank.length + i, entry),
        ]..sort((a, b) => a.$1.compareTo(b.$1));
        rest = [for (final r in ranked) r.$2];
      } else {
        if (sort != LibrarySort.added) {
          int compare(_Entry a, _Entry b) {
            final result = switch (sort) {
              LibrarySort.artist => a.artist.toLowerCase().compareTo(
                b.artist.toLowerCase(),
              ),
              LibrarySort.songCount => a.count.compareTo(b.count),
              LibrarySort.playCount => (_plays[a.key] ?? 0).compareTo(
                _plays[b.key] ?? 0,
              ),
              _ => 0,
            };
            return result != 0
                ? result
                : a.title.toLowerCase().compareTo(b.title.toLowerCase());
          }

          rest.sort(compare);
        }
        if (descending) rest = rest.reversed.toList();
      }
      final all = [...automatic, ...rest];
      final top = all.where((e) => prefs.isPinned(e.key)).toList()
        ..sort((a, b) => prefs.pinIndex(a.key) - prefs.pinIndex(b.key));
      entries
        ..clear()
        ..addAll(top)
        ..addAll(all.where((e) => !prefs.isPinned(e.key)));
      shown = [
        for (final e in rest)
          if (!prefs.isPinned(e.key)) e.key,
      ];
    }
    if (entries.isEmpty) {
      return Center(
        child: Text(
          ctrl.status.isNotEmpty ? ctrl.status : 'Nothing here yet',
          style: TextStyle(color: cs.onSurfaceVariant),
        ),
      );
    }

    Widget tile(BuildContext context, int i) {
      final entry = entries[i];
      final _Entry(:title, :subtitle, :art, :open) = entry;
      void menu(Offset pos) => entry.menu(context, pos);

      final overflow = MenuOverflow(open: menu);
      final cover = ClipRRect(
        borderRadius: BorderRadius.circular(
          entry.circle ? 999 : 12,
        ),
        child: art,
      );
      final child = grid
          ? InkWell(
              onTap: open,
              borderRadius: BorderRadius.circular(20),
              child: Column(
                children: [
                  Expanded(child: SizedBox.expand(child: cover)),
                  SizedBox(
                    height: 60,
                    child: Row(
                      children: [
                        const SizedBox(width: 4),
                        Expanded(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              Text(
                                subtitle,
                                style: TextStyle(
                                  color: cs.onSurfaceVariant,
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ),
                        ),
                        overflow,
                      ],
                    ),
                  ),
                ],
              ),
            )
          : _ExpressiveGroupedRow(
              isFirst: i == 0,
              isLast: i == entries.length - 1,
              onTap: open,
              leading: SizedBox.square(dimension: 48, child: cover),
              title: title,
              subtitle: subtitle,
              trailing: overflow,
            );
      var result = child;
      if (manual && shown.contains(entry.key)) {
        result = ReorderTile(
          id: entry.key,
          label: title,
          onMove: (from) => prefs.move(tab, shown, from, entry.key),
          onStep: (delta) {
            final next = shown.indexOf(entry.key) + delta;
            if (next >= 0 && next < shown.length) {
              prefs.move(tab, shown, entry.key, shown[next]);
            }
          },
          child: child,
        );
      }
      return KeyedSubtree(
        key: ValueKey(entry.key),
        child: MediaMenuTarget(
          open: menu,
          child: grid ? GridZoomTarget(child: result) : result,
        ),
      );
    }

    if (!grid) {
      return ListView.separated(
        itemCount: entries.length,
        itemBuilder: tile,
        separatorBuilder: (_, _) => const SizedBox.shrink(),
      );
    }
    return LayoutBuilder(
      builder: (context, c) {
        final targetWidth =
            prefs.gridSize ?? (c.maxHeight - 60).clamp(132.0, 184.0);
        final columns = ((c.maxWidth + 16) / (targetWidth + 16)).ceil().clamp(
          1,
          12,
        );
        final size = (c.maxWidth - (columns - 1) * 16) / columns;
        return GridPinch(
          size: targetWidth,
          child: GridView.builder(
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: columns,
              mainAxisExtent: size + 60,
              crossAxisSpacing: 16,
              mainAxisSpacing: 12,
            ),
            itemCount: entries.length,
            itemBuilder: tile,
          ),
        );
      },
    );
  }
}

class _Entry {
  const _Entry(
    this.key,
    this.title,
    this.subtitle,
    this.art,
    this.open,
    this.menu, {
    this.artist = '',
    this.count = 0,
    this.circle = false,
  });

  final String key, title, subtitle, artist;
  final Widget art;
  final VoidCallback open;
  final void Function(BuildContext, Offset) menu;
  final int count;
  final bool circle;
}

class _LibraryFilterChip extends StatefulWidget {
  const _LibraryFilterChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  State<_LibraryFilterChip> createState() => _LibraryFilterChipState();
}

class _LibraryFilterChipState extends State<_LibraryFilterChip> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final reducedMotion = MetrolistMotion.isReducedMotion(context);
    final radius = _pressed ? 8.0 : (widget.selected ? 10.0 : 18.0);
    final bg = widget.selected ? cs.primaryContainer : cs.surfaceContainer;
    final fg = widget.selected ? cs.onPrimaryContainer : cs.onSurfaceVariant;

    return AnimatedScale(
      scale: _pressed ? 0.96 : 1.0,
      duration: reducedMotion
          ? Duration.zero
          : MetrolistMotion.fastSpatialDuration,
      curve: MetrolistMotion.fastSpatialCurve,
      child: AnimatedContainer(
        duration: reducedMotion
            ? Duration.zero
            : MetrolistMotion.fastSpatialDuration,
        curve: MetrolistMotion.fastSpatialCurve,
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(radius),
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(radius),
            onHighlightChanged: (v) {
              if (_pressed != v) setState(() => _pressed = v);
            },
            onTap: widget.onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              child: Center(
                child: AnimatedDefaultTextStyle(
                  duration: reducedMotion
                      ? Duration.zero
                      : MetrolistMotion.fastEffectsDuration,
                  curve: MetrolistMotion.fastFadeCurve,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: fg,
                  ),
                  child: Text(widget.label, maxLines: 1),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ViewToggle extends StatelessWidget {
  const _ViewToggle({required this.grid, required this.onToggle});

  final bool grid;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    Widget button(bool isGrid, IconData icon, String tip, BorderRadius br) {
      final selected = grid == isGrid;
      return Tooltip(
        message: tip,
        child: Material(
          color: selected ? cs.primary : cs.secondaryContainer,
          borderRadius: br,
          child: InkWell(
            borderRadius: br,
            onTap: selected ? null : onToggle,
            child: SizedBox(
              width: 40,
              height: 40,
              child: Icon(
                icon,
                size: 22,
                color: selected ? cs.onPrimary : cs.onSecondaryContainer,
              ),
            ),
          ),
        ),
      );
    }

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        button(
          false,
          Icons.view_list_rounded,
          'List view',
          const BorderRadius.horizontal(
            left: Radius.circular(20),
            right: Radius.circular(6),
          ),
        ),
        const SizedBox(width: 3),
        button(
          true,
          Icons.grid_view_rounded,
          'Grid view',
          const BorderRadius.horizontal(
            left: Radius.circular(6),
            right: Radius.circular(20),
          ),
        ),
      ],
    );
  }
}

class _SplitSortControl extends StatefulWidget {
  const _SplitSortControl({
    required this.sort,
    required this.sorts,
    required this.descending,
    required this.onSort,
    required this.onToggleDirection,
  });

  final LibrarySort sort;
  final List<LibrarySort> sorts;
  final ValueChanged<LibrarySort> onSort;
  final bool descending;
  final VoidCallback? onToggleDirection;

  @override
  State<_SplitSortControl> createState() => _SplitSortControlState();
}

class _SplitSortControlState extends State<_SplitSortControl> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final reducedMotion = MetrolistMotion.isReducedMotion(context);
    final trailingRadius = BorderRadius.horizontal(
      left: Radius.circular(_pressed ? 10 : 6),
      right: const Radius.circular(20),
    );

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        PopupMenuButton<LibrarySort>(
          tooltip: 'Sort by',
          initialValue: widget.sort,
          onSelected: widget.onSort,
          itemBuilder: (_) => [
            for (final value in widget.sorts)
              PopupMenuItem(value: value, child: Text(value.label)),
          ],
          child: Container(
            height: 40,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            decoration: BoxDecoration(
              color: cs.secondaryContainer,
              borderRadius: const BorderRadius.horizontal(
                left: Radius.circular(20),
                right: Radius.circular(6),
              ),
            ),
            alignment: Alignment.center,
            child: Text(
              widget.sort.label,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w500,
                color: cs.onSecondaryContainer,
              ),
            ),
          ),
        ),
        const SizedBox(width: 3),
        AnimatedContainer(
          duration: reducedMotion
              ? Duration.zero
              : MetrolistMotion.fastSpatialDuration,
          curve: MetrolistMotion.fastSpatialCurve,
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: cs.secondaryContainer,
            borderRadius: trailingRadius,
          ),
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              borderRadius: trailingRadius,
              onHighlightChanged: (v) {
                if (_pressed != v) setState(() => _pressed = v);
              },
              onTap: widget.onToggleDirection,
              child: Center(
                child: AnimatedRotation(
                  turns: widget.descending ? 0.0 : 0.5,
                  duration: reducedMotion
                      ? Duration.zero
                      : MetrolistMotion.fastSpatialDuration,
                  curve: MetrolistMotion.fastSpatialCurve,
                  child: Icon(
                    Icons.keyboard_arrow_down_rounded,
                    size: 20,
                    color: cs.onSecondaryContainer.withValues(
                      alpha: widget.onToggleDirection == null ? 0.38 : 1,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Flat compact row (48dp art, 56dp tall) matching the v14 library list.
class _ExpressiveGroupedRow extends StatefulWidget {
  const _ExpressiveGroupedRow({
    required this.isFirst,
    required this.isLast,
    required this.leading,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.trailing,
  });

  final bool isFirst;
  final bool isLast;
  final Widget leading;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final Widget? trailing;

  @override
  State<_ExpressiveGroupedRow> createState() => _ExpressiveGroupedRowState();
}

class _ExpressiveGroupedRowState extends State<_ExpressiveGroupedRow> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final reducedMotion = MetrolistMotion.isReducedMotion(context);
    final br = BorderRadius.circular(12);

    return AnimatedContainer(
      duration: reducedMotion
          ? Duration.zero
          : MetrolistMotion.fastSpatialDuration,
      curve: MetrolistMotion.fastSpatialCurve,
      decoration: BoxDecoration(
        color: _pressed ? cs.surfaceContainerHighest : Colors.transparent,
        borderRadius: br,
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: br,
          onHighlightChanged: (v) {
            if (_pressed != v) setState(() => _pressed = v);
          },
          onTap: widget.onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(
              children: [
                widget.leading,
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        widget.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: cs.onSurface,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        widget.subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          color: cs.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                if (widget.trailing != null) widget.trailing!,
              ],
            ),
          ),
        ),
      ),
    );
  }
}

Future<void> _confirmDownloads(
  BuildContext context,
  MetrolistController ctrl, {
  required bool clear,
}) async {
  final ids = {
    for (final song in ctrl.downloads)
      if (song.state == 'DOWNLOADED') song.id,
  };
  final accepted = await showDialog<bool>(
    context: context,
    builder: (dialog) => AlertDialog(
      title: Text(clear ? 'Clear downloads?' : 'Cancel all downloads?'),
      content: Text(
        clear
            ? 'Remove ${ids.length} downloaded songs from this device? Your playlists will stay intact.'
            : 'Stop active and queued downloads? Completed songs will stay on this device.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialog, false),
          child: const Text('Keep'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(dialog, true),
          child: Text(clear ? 'Clear downloads' : 'Cancel all'),
        ),
      ],
    ),
  );
  if (accepted != true || !context.mounted) return;
  if (clear) {
    for (final id in ids) {
      ctrl.deleteDownload(id);
    }
  } else {
    ctrl.stopDownloads();
  }
}
