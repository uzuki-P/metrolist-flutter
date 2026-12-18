part of 'home_view.dart';

void _openShelf(BuildContext context, MetrolistController ctrl, Shelf shelf) {
  if (shelf.action == 'LIBRARY') {
    ctrl.openLibraryTab(shelf.destination == 'albums' ? 'albums' : 'playlists');
    return;
  }
  if (shelf.action == 'BROWSE' && shelf.destination.isNotEmpty) {
    ctrl.open('browse ${shelf.destination}', shelf.title);
    return;
  }
  if (ctrl.route.startsWith('search ')) {
    final index = ctrl.page!.chips.indexWhere(
      (label) => label.toLowerCase() == shelf.title.toLowerCase(),
    );
    if (index >= 0) {
      ctrl.selectChip(index);
      return;
    }
  }
  showDialog<void>(
    context: context,
    builder: (dialog) => AlertDialog(
      title: Text(shelf.title),
      contentPadding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
      content: SizedBox(
        width: 540,
        height: min(540.0, shelf.items.length * 72.0),
        child: ListView.builder(
          itemCount: shelf.items.length,
          itemBuilder: (context, i) => _ResultRow(
            ctrl: ctrl,
            item: shelf.items[i],
            onOpen: () => Navigator.pop(dialog),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialog),
          child: const Text('Close'),
        ),
      ],
    ),
  );
}

class _ShelfHeading extends StatelessWidget {
  const _ShelfHeading({required this.ctrl, required this.shelf});
  final MetrolistController ctrl;
  final Shelf shelf;
  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final shuffle = shelf.action == 'SHUFFLE';
    final keys = shelf.items
        .where((c) => c.kind == 'song' && c.key >= 0)
        .map((c) => c.key);
    void browse() => _openShelf(context, ctrl, shelf);
    return Row(
      children: [
        Expanded(
          child: InkWell(
            onTap: browse,
            borderRadius: BorderRadius.circular(12),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Text(
                shelf.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 28,
                  height: 36 / 28,
                  fontWeight: FontWeight.w500,
                  color: cs.primary,
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 8),
        Tooltip(
          message: 'View all',
          child: _ExpressiveActionPill(
            onTap: browse,
            child: Icon(
              Icons.chevron_right_rounded,
              size: 20,
              color: cs.onPrimary,
            ),
          ),
        ),
        if ((shuffle || shelf.action == 'PLAY_ALL') && keys.isNotEmpty) ...[
          const SizedBox(width: 8),
          FilledButton.tonalIcon(
            onPressed: () => ctrl.send(
              'collection ${ctrl.requestId} ${shuffle ? 'shuffle' : 'play'} shelf ${keys.join(',')}',
            ),
            icon: Icon(
              shuffle ? Icons.shuffle_rounded : Icons.play_arrow_rounded,
            ),
            label: Text(shuffle ? 'Shuffle' : 'Play all'),
          ),
        ],
      ],
    );
  }
}

class _ResultRow extends StatelessWidget {
  const _ResultRow({
    required this.ctrl,
    required this.item,
    this.onOpen,
    this.featured = false,
  });
  final bool featured;
  final MetrolistController ctrl;
  final CardItem item;
  final VoidCallback? onOpen;
  @override
  Widget build(BuildContext context) {
    final song =
        item.key >= 0 &&
            item.key < ctrl.songs.length &&
            ctrl.songs[item.key].id == item.id
        ? ctrl.songs[item.key]
        : null;
    void menu(Offset position) {
      if (song != null) {
        showSongContextMenu(context, position, ctrl, song);
      } else {
        showCollectionMenu(context, position, ctrl, item);
      }
    }

    final row = MediaMenuTarget(
      open: menu,
      child: Row(
        children: [
          if (featured)
            Padding(
              padding: const EdgeInsets.only(left: 8),
              child: InkWell(
                onTap: () => ctrl.playCard(item),
                child: MetrolistArtwork(
                  url: item.art,
                  size: 120,
                  circle: item.kind == 'artist',
                ),
              ),
            ),
          Expanded(
            child: ListTile(
              minTileHeight: featured ? 144 : null,
              contentPadding: featured
                  ? const EdgeInsets.symmetric(horizontal: 8)
                  : null,
              leading: featured
                  ? null
                  : MetrolistArtwork(
                      url: item.art,
                      size: 48,
                      circle: item.kind == 'artist',
                    ),
              title: Text(
                item.title,
                style: featured ? Theme.of(context).textTheme.titleLarge : null,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              subtitle:
                  song == null ||
                      (song.artistId.isEmpty && song.albumId.isEmpty)
                  ? Text(
                      item.artist.isEmpty ? item.kind : item.artist,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    )
                  : _SongLinks(ctrl: ctrl, song: song, onOpen: onOpen),
              onTap: () {
                onOpen?.call();
                ctrl.playCard(item);
              },
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (song != null)
                    IconButton(
                      tooltip: song.liked ? 'Unlike' : 'Like',
                      icon: Icon(
                        song.liked ? Icons.favorite : Icons.favorite_border,
                      ),
                      onPressed: () => ctrl.send(
                        'songAction ${ctrl.requestId} ${song.id} like',
                      ),
                    ),
                  if (song != null)
                    IconButton(
                      tooltip: 'Add to playlist',
                      icon: const Icon(Icons.playlist_add_rounded),
                      onPressed: () async {
                        final request = ctrl.requestId;
                        final chosen = await pickPlaylist(context, ctrl);
                        if (chosen != null) {
                          ctrl.send(
                            'songAction $request ${song.id} add ${chosen.id}',
                          );
                        }
                      },
                    ),
                  if (item.kind == 'album' || item.kind == 'playlist')
                    IconButton(
                      tooltip: 'Play',
                      icon: const Icon(Icons.play_arrow_rounded),
                      onPressed: () => ctrl.send(
                        'collection ${ctrl.requestId} play ${item.kind == 'playlist' ? 'remote' : 'album'} ${item.id}',
                      ),
                    ),
                  if (item.kind == 'artist')
                    IconButton(
                      tooltip: 'Mix',
                      icon: const Icon(Icons.sensors_rounded),
                      onPressed: () => ctrl.send(
                        'collection ${ctrl.requestId} play mix ${item.id}',
                      ),
                    ),
                  if (item.kind == 'artist')
                    IconButton(
                      tooltip: 'Shuffle',
                      icon: const Icon(Icons.shuffle_rounded),
                      onPressed: () => ctrl.send(
                        'collection ${ctrl.requestId} shuffle artist ${item.id}',
                      ),
                    ),
                  MenuOverflow(open: menu),
                ],
              ),
            ),
          ),
        ],
      ),
    );
    if (song == null) return row;
    return SongSwipeActions(
      ctrl: ctrl,
      song: song,
      borderRadius: BorderRadius.zero,
      child: row,
    );
  }
}

/// Artist and album links under a song result.
class _SongLinks extends StatelessWidget {
  const _SongLinks({required this.ctrl, required this.song, this.onOpen});
  final MetrolistController ctrl;
  final Song song;
  final VoidCallback? onOpen;

  @override
  Widget build(BuildContext context) {
    Widget link(String text, String route, String title) => Flexible(
      child: InkWell(
        borderRadius: BorderRadius.circular(6),
        onTap: route.isEmpty
            ? null
            : () {
                onOpen?.call();
                ctrl.open(route, title);
              },
        child: Text(text, maxLines: 1, overflow: TextOverflow.ellipsis),
      ),
    );
    final artists = song.artistLinks.isNotEmpty
        ? song.artistLinks
        : {song.artistId: song.artist};
    return Row(
      children: [
        for (final (i, artist) in artists.entries.indexed) ...[
          if (i > 0) const Text(', '),
          link(
            artist.value,
            artist.key.isEmpty ? '' : 'artist ${artist.key}',
            artist.value,
          ),
        ],
        if (song.album.isNotEmpty) ...[
          const Text(' • '),
          link(
            song.album,
            song.albumId.isEmpty ? '' : 'album ${song.albumId}',
            song.album,
          ),
        ],
      ],
    );
  }
}

/// Filter chips with v14's desktop scroll arrows when they overflow.
class _ChipRow extends StatefulWidget {
  const _ChipRow({
    required this.ctrl,
    required this.page,
    required this.height,
  });
  final MetrolistController ctrl;
  final PageData page;
  final double height;

  @override
  State<_ChipRow> createState() => _ChipRowState();
}

mixin _ShelfPaging<T extends StatefulWidget> on State<T> {
  final _scroll = ScrollController();
  bool _back = false;
  bool _forward = false;

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  bool _update(ScrollMetrics metrics) {
    final back = metrics.extentBefore > 0.5;
    final forward = metrics.extentAfter > 0.5;
    if (back != _back || forward != _forward) {
      setState(() {
        _back = back;
        _forward = forward;
      });
    }
    return false;
  }

  void _page(int direction) {
    final position = _scroll.position;
    final target =
        (position.pixels + direction * position.viewportDimension * .8).clamp(
          position.minScrollExtent,
          position.maxScrollExtent,
        );
    if (MetrolistMotion.isReducedMotion(context)) {
      position.jumpTo(target);
    } else {
      position.animateTo(
        target,
        duration: MetrolistMotion.defaultSpatialDuration,
        curve: MetrolistMotion.defaultSpatialCurve,
      );
    }
  }
}

class _ChipRowState extends State<_ChipRow> with _ShelfPaging<_ChipRow> {
  @override
  Widget build(BuildContext context) {
    final overflow = _back || _forward;
    Widget arrow(String tooltip, IconData icon, bool enabled, int direction) =>
        IconButton(
          tooltip: tooltip,
          visualDensity: VisualDensity.compact,
          icon: Icon(icon),
          onPressed: enabled ? () => _page(direction) : null,
        );
    return SizedBox(
      height: widget.height,
      child: Row(
        children: [
          Expanded(
            child: NotificationListener<ScrollMetricsNotification>(
              onNotification: (n) => _update(n.metrics),
              child: NotificationListener<ScrollUpdateNotification>(
                onNotification: (n) => _update(n.metrics),
                child: ListView.separated(
                  controller: _scroll,
                  scrollDirection: Axis.horizontal,
                  itemCount: widget.page.chips.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 8),
                  itemBuilder: (context, i) => _ExpressiveFilterChip(
                    label: widget.page.chips[i],
                    selected: widget.page.selected == i,
                    onTap: () => widget.ctrl.selectChip(i),
                  ),
                ),
              ),
            ),
          ),
          if (overflow) ...[
            arrow('Scroll chips left', Icons.chevron_left_rounded, _back, -1),
            arrow(
              'Scroll chips right',
              Icons.chevron_right_rounded,
              _forward,
              1,
            ),
          ],
        ],
      ),
    );
  }
}

class _FilteredSearch extends StatelessWidget {
  const _FilteredSearch({required this.ctrl, required this.page});
  final MetrolistController ctrl;
  final PageData page;
  @override
  Widget build(BuildContext context) {
    final items = page.shelves.firstOrNull?.items ?? const <CardItem>[];
    return Column(
      children: [
        _ChipRow(ctrl: ctrl, page: page, height: 44),
        Expanded(
          child: NotificationListener<ScrollUpdateNotification>(
            onNotification: (n) {
              // A failed page leaves a status, so only the button retries it.
              if (page.hasMore &&
                  !ctrl.pageLoading &&
                  ctrl.status.isEmpty &&
                  n.depth == 0 &&
                  n.metrics.axis == Axis.vertical &&
                  n.metrics.extentAfter < 360 &&
                  (n.scrollDelta ?? 0) > 0) {
                ctrl.loadMoreSearch();
              }
              return false;
            },
            child: ListView.builder(
              key: PageStorageKey(ctrl.route),
              itemCount: items.length + 1,
              itemBuilder: (context, i) {
                if (i < items.length) {
                  return _ResultRow(ctrl: ctrl, item: items[i]);
                }
                return Center(
                  child: Column(
                    children: [
                      if (ctrl.status.isNotEmpty) Text(ctrl.status),
                      if (ctrl.pageLoading)
                        const LinearProgressIndicator()
                      else if (page.hasMore)
                        TextButton(
                          onPressed: ctrl.loadMoreSearch,
                          child: Text(
                            ctrl.status.isEmpty ? 'Load more' : 'Retry',
                          ),
                        ),
                    ],
                  ),
                );
              },
            ),
          ),
        ),
      ],
    );
  }
}
