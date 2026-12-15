import 'dart:math';

import 'package:flutter/material.dart';
import 'package:metrolist_flutter/models/models.dart';
import 'package:metrolist_flutter/services/backend_ipc.dart';
import 'package:metrolist_flutter/ui/widgets.dart';

class HomeBrowseView extends StatelessWidget {
  const HomeBrowseView({super.key, required this.ctrl, required this.compact});

  final MetrolistController ctrl;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final p = ctrl.page;
    if (p == null) {
      return Center(
        child: Text(
          ctrl.status.isNotEmpty ? ctrl.status : 'Loading...',
          style: TextStyle(color: cs.onSurfaceVariant),
        ),
      );
    }

    return ListView(
      padding: const EdgeInsets.only(bottom: 24),
      children: [
        if (ctrl.route.startsWith('artist ')) ...[
          _DetailHeaderCard(
            page: p,
            onPlay: ctrl.songs.isNotEmpty ? () => ctrl.playSong(ctrl.songs.first) : null,
            onShuffle: ctrl.songs.isNotEmpty ? () => ctrl.send('shuffleAll ${ctrl.requestId}') : null,
          ),
          const SizedBox(height: 16),
        ],
        if (p.chips.isNotEmpty) ...[
          SizedBox(
            height: 40,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: p.chips.length,
              separatorBuilder: (_, __) => const SizedBox(width: 8),
              itemBuilder: (context, i) {
                final picked = p.selected == i;
                return ChoiceChip(
                  label: Text(p.chips[i]),
                  selected: picked,
                  showCheckmark: false,
                  backgroundColor: cs.surfaceContainer,
                  selectedColor: cs.primaryContainer,
                  labelStyle: TextStyle(
                    fontSize: 13,
                    fontWeight: picked ? FontWeight.w600 : FontWeight.w500,
                    color: picked ? cs.onPrimaryContainer : cs.onSurfaceVariant,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(picked ? 10 : 18),
                  ),
                  onSelected: (_) => ctrl.selectChip(i),
                );
              },
            ),
          ),
          const SizedBox(height: 16),
        ],
        for (final sh in p.shelves)
          if (sh.items.isNotEmpty) ...[
            _ShelfSection(shelf: sh, ctrl: ctrl, compact: compact),
            const SizedBox(height: 20),
          ],
        if (ctrl.status.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Text(ctrl.status, style: TextStyle(color: cs.onSurfaceVariant)),
          ),
      ],
    );
  }
}

class _ShelfSection extends StatelessWidget {
  const _ShelfSection({required this.shelf, required this.ctrl, required this.compact});

  final Shelf shelf;
  final MetrolistController ctrl;
  final bool compact;

  bool get _isSpeedDial =>
      shelf.style == 'SPEED_DIAL' || shelf.title.toLowerCase().contains('speed dial');

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (shelf.title.isNotEmpty) ...[
          Row(
            children: [
              Expanded(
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
              InkWell(
                borderRadius: BorderRadius.circular(13),
                onTap: () => ctrl.playCard(shelf.items.first),
                child: Container(
                  width: 34,
                  height: 26,
                  decoration: BoxDecoration(
                    color: cs.primary,
                    borderRadius: BorderRadius.circular(13),
                  ),
                  child: Icon(Icons.chevron_right_rounded, size: 20, color: cs.onPrimary),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
        ],
        if (_isSpeedDial) _buildSpeedDial(context, cs) else _buildCarousel(context, cs),
      ],
    );
  }

  Widget _buildSpeedDial(BuildContext context, ColorScheme cs) {
    final tileSize = compact ? 112.0 : 138.0;
    const gap = 8.0;
    final total = shelf.items.length + 1;
    return SizedBox(
      height: tileSize * 3 + gap * 2,
      child: GridView.builder(
        scrollDirection: Axis.horizontal,
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 3,
          mainAxisSpacing: gap,
          crossAxisSpacing: gap,
          childAspectRatio: 1,
        ),
        itemCount: total,
        itemBuilder: (context, idx) {
          if (idx == 0) {
            return Material(
              color: cs.secondaryContainer,
              borderRadius: BorderRadius.circular(16),
              child: InkWell(
                borderRadius: BorderRadius.circular(16),
                onTap: () {
                  if (shelf.items.isNotEmpty) {
                    ctrl.playCard(shelf.items[Random().nextInt(shelf.items.length)]);
                  }
                },
                child: Tooltip(
                  message: 'Play random from Speed dial',
                  child: Icon(Icons.casino_rounded, size: tileSize * 0.44, color: cs.onSecondaryContainer),
                ),
              ),
            );
          }
          final c = shelf.items[idx - 1];
          return ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: InkWell(
              onTap: () => ctrl.playCard(c),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  MetrolistArtwork(url: c.art, size: tileSize, radius: 16),
                  Align(
                    alignment: Alignment.bottomCenter,
                    child: Container(
                      height: 44,
                      padding: const EdgeInsets.fromLTRB(9, 14, 9, 6),
                      decoration: const BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [Colors.transparent, Color(0xCC000000)],
                        ),
                      ),
                      alignment: Alignment.bottomLeft,
                      child: Text(
                        c.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildCarousel(BuildContext context, ColorScheme cs) {
    final cardW = compact ? 142.0 : 162.0;
    final artSize = cardW - 20;
    return SizedBox(
      height: artSize + 74,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: shelf.items.length,
        separatorBuilder: (_, __) => const SizedBox(width: 12),
        itemBuilder: (context, i) {
          final c = shelf.items[i];
          final isArtist = c.kind == 'artist';
          return Material(
            color: cs.surfaceContainer,
            borderRadius: BorderRadius.circular(18),
            child: InkWell(
              borderRadius: BorderRadius.circular(18),
              onTap: () => ctrl.playCard(c),
              child: SizedBox(
                width: cardW,
                child: Padding(
                  padding: const EdgeInsets.all(10),
                  child: Column(
                    crossAxisAlignment:
                        isArtist ? CrossAxisAlignment.center : CrossAxisAlignment.start,
                    children: [
                      MetrolistArtwork(
                        url: c.art,
                        size: artSize,
                        radius: 12,
                        circle: isArtist,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        c.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: isArtist ? TextAlign.center : TextAlign.start,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: cs.onSurface,
                        ),
                      ),
                      if (c.artist.isNotEmpty)
                        Text(
                          c.artist,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: isArtist ? TextAlign.center : TextAlign.start,
                          style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _DetailHeaderCard extends StatelessWidget {
  const _DetailHeaderCard({required this.page, this.onPlay, this.onShuffle});
  final PageData page;
  final VoidCallback? onPlay;
  final VoidCallback? onShuffle;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: cs.surfaceContainer,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        children: [
          MetrolistArtwork(url: page.art, size: 128, radius: 16),
          const SizedBox(width: 18),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  page.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold, color: cs.onSurface),
                ),
                if (page.subtitle.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(page.subtitle, style: TextStyle(fontSize: 14, color: cs.onSurfaceVariant)),
                ],
                const SizedBox(height: 12),
                Row(
                  children: [
                    if (onPlay != null)
                      FilledButton.icon(
                        onPressed: onPlay,
                        icon: const Icon(Icons.play_arrow_rounded),
                        label: const Text('Play'),
                      ),
                    if (onShuffle != null) ...[
                      const SizedBox(width: 10),
                      FilledButton.tonalIcon(
                        onPressed: onShuffle,
                        icon: const Icon(Icons.shuffle_rounded),
                        label: const Text('Shuffle'),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class DetailTracksView extends StatelessWidget {
  const DetailTracksView({super.key, required this.ctrl, required this.compact});
  final MetrolistController ctrl;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tracks = ctrl.visibleSongs;
    final isLocalPlaylist = ctrl.route.startsWith('playlist ');
    final plIdx = isLocalPlaylist ? ctrl.route.substring('playlist '.length) : null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (ctrl.isDetailRoute() && ctrl.page != null) ...[
          _DetailHeaderCard(
            page: ctrl.page!,
            onPlay: tracks.isNotEmpty ? () => ctrl.playSong(tracks.first) : null,
            onShuffle: tracks.isNotEmpty ? () => ctrl.send('shuffleAll ${ctrl.requestId}') : null,
          ),
          const SizedBox(height: 12),
        ] else ...[
          Row(
            children: [
              Expanded(
                child: Text(
                  ctrl.heading,
                  style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: cs.onSurface),
                ),
              ),
              Text('${tracks.length} tracks', style: TextStyle(color: cs.onSurfaceVariant)),
            ],
          ),
          const SizedBox(height: 10),
        ],
        if (ctrl.status.isNotEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Text(ctrl.status, style: TextStyle(color: cs.onSurfaceVariant)),
          ),
        Expanded(
          child: ListView.builder(
            itemExtent: 62,
            itemCount: tracks.length,
            itemBuilder: (context, i) {
              final t = tracks[i];
              final current = t.id == ctrl.track.id;
              return GestureDetector(
                onSecondaryTapDown: (d) => showSongContextMenu(
                  context,
                  d.globalPosition,
                  ctrl,
                  t,
                  inLocalPlaylist: isLocalPlaylist,
                  playlistIndex: plIdx,
                ),
                child: Material(
                  color: current ? cs.secondaryContainer.withValues(alpha: 0.55) : Colors.transparent,
                  borderRadius: BorderRadius.circular(12),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: () => ctrl.playSong(t),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      child: Row(
                        children: [
                          MetrolistArtwork(url: t.art, size: 44, radius: 8),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  t.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w600,
                                    color: current ? cs.primary : cs.onSurface,
                                  ),
                                ),
                                Text(
                                  t.artist,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
                                ),
                              ],
                            ),
                          ),
                          if (!compact && t.album.isNotEmpty)
                            SizedBox(
                              width: 160,
                              child: Text(
                                t.album,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
                              ),
                            ),
                          if (t.seconds > 0) ...[
                            const SizedBox(width: 10),
                            Text(
                              formatClock(t.seconds * 1000),
                              style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
                            ),
                          ],
                          const SizedBox(width: 4),
                          IconButton(
                            visualDensity: VisualDensity.compact,
                            iconSize: 18,
                            onPressed: () => ctrl.send('add ${ctrl.requestId} ${t.key}'),
                            icon: const Icon(Icons.playlist_add_rounded),
                            tooltip: ctrl.label('add_to_queue', 'Add to queue'),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}
