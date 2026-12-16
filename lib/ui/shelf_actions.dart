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
        Flexible(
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
                  fontSize: 24,
                  fontWeight: FontWeight.w600,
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
          const Spacer(),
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
  const _ResultRow({required this.ctrl, required this.item, this.onOpen});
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

    return MediaMenuTarget(
      open: menu,
      child: ListTile(
        leading: MetrolistArtwork(
          url: item.art,
          size: 48,
          circle: item.kind == 'artist',
        ),
        title: Text(item.title, maxLines: 1, overflow: TextOverflow.ellipsis),
        subtitle: Text(
          item.artist.isEmpty ? item.kind : item.artist,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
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
                icon: Icon(song.liked ? Icons.favorite : Icons.favorite_border),
                onPressed: () =>
                    ctrl.send('songAction ${ctrl.requestId} ${song.id} like'),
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
        SizedBox(
          height: 44,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: page.chips.length,
            separatorBuilder: (_, _) => const SizedBox(width: 8),
            itemBuilder: (context, i) => _ExpressiveFilterChip(
              label: page.chips[i],
              selected: page.selected == i,
              onTap: () => ctrl.selectChip(i),
            ),
          ),
        ),
        Expanded(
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
      ],
    );
  }
}
