import 'package:flutter/material.dart';
import 'package:metrolist_flutter/ui/collection_menu.dart';
import 'package:metrolist_flutter/models/models.dart';
import 'package:metrolist_flutter/ui/motion.dart';
import 'package:metrolist_flutter/services/backend_ipc.dart';
import 'package:metrolist_flutter/ui/home_view.dart';
import 'package:metrolist_flutter/ui/widgets.dart';

const _libraryTabs = [
  ('playlists', 'Playlists'),
  ('artists', 'Artists'),
  ('albums', 'Albums'),
  ('downloads', 'Downloaded'),
  ('liked', 'Liked'),
  ('tracks', 'Tracks'),
];

class LibraryView extends StatelessWidget {
  const LibraryView({super.key, required this.ctrl, required this.compact});

  final MetrolistController ctrl;
  final bool compact;

  Future<void> _showPlaylistDialog(
    BuildContext context, {
    required String title,
    required String confirmLabel,
    String initial = '',
    required ValueChanged<String> onConfirm,
  }) async {
    final tc = TextEditingController(text: initial);
    try {
      final result = await showDialog<String>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(title),
          content: TextField(
            controller: tc,
            autofocus: true,
            decoration: const InputDecoration(hintText: 'Playlist name'),
            onSubmitted: (v) => Navigator.of(ctx).pop(v.trim()),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: Text(ctrl.label('cancel', 'Cancel')),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(tc.text.trim()),
              child: Text(confirmLabel),
            ),
          ],
        ),
      );
      if (result != null && result.isNotEmpty) onConfirm(result);
    } finally {
      tc.dispose();
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final reducedMotion = MetrolistMotion.isReducedMotion(context);
    final isPlaylists = ctrl.route == 'playlists';
    final isDownloads = ctrl.route == 'downloads';
    final isTracksList =
        ctrl.route == 'library' || ctrl.route == 'liked' || isDownloads;
    final firstPlayable = ctrl.firstPlayableVisibleSong;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Expressive filter chips row matching v14 ChipShelf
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
        const SizedBox(height: 10),
        // Sub-toolbar: Split sort pill with animated arrow rotation + primary action
        Row(
          children: [
            _SplitSortControl(
              label: isPlaylists ? 'Name' : 'Title',
              descending: ctrl.librarySortDesc,
              onToggleDirection: ctrl.toggleLibrarySort,
            ),
            const Spacer(),
            if (isPlaylists)
              IconButton(
                tooltip: ctrl.prefs.playlistGrid ? 'List view' : 'Grid view',
                icon: Icon(
                  ctrl.prefs.playlistGrid
                      ? Icons.view_list_rounded
                      : Icons.grid_view_rounded,
                ),
                onPressed: ctrl.togglePlaylistGrid,
              ),
            if (isPlaylists)
              FilledButton.tonalIcon(
                onPressed: () => _showPlaylistDialog(
                  context,
                  title: ctrl.label('new_playlist', 'New playlist'),
                  confirmLabel: 'Create',
                  onConfirm: ctrl.createPlaylist,
                ),
                icon: const Icon(Icons.add_rounded, size: 18),
                label: Text(ctrl.label('new_playlist', 'New playlist')),
              ),
            if (isDownloads && ctrl.hasActiveDownloads) ...[
              FilledButton.tonalIcon(
                onPressed: () => _confirmDownloads(context, ctrl, clear: false),
                icon: const Icon(Icons.stop_circle_outlined, size: 18),
                label: Text(ctrl.label('download_cancel_all', 'Cancel all')),
              ),
              if (firstPlayable != null) const SizedBox(width: 8),
            ],
            if (isDownloads &&
                ctrl.downloads.any((s) => s.state == 'DOWNLOADED'))
              IconButton(
                tooltip: 'Clear downloads',
                icon: const Icon(Icons.delete_sweep_outlined),
                onPressed: () => _confirmDownloads(context, ctrl, clear: true),
              ),
            if (isTracksList && firstPlayable != null)
              FilledButton.icon(
                onPressed: () => ctrl.playSong(firstPlayable),
                icon: const Icon(Icons.play_arrow_rounded, size: 18),
                label: Text(ctrl.label('artist_play_all', 'Play all')),
              ),
          ],
        ),
        const SizedBox(height: 10),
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
              child: isPlaylists
                  ? _buildPlaylistsList(context, cs)
                  : (ctrl.isShelfRoute()
                        ? HomeBrowseView(ctrl: ctrl, compact: compact)
                        : DetailTracksView(ctrl: ctrl, compact: compact)),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildPlaylistsList(BuildContext context, ColorScheme cs) {
    final q = ctrl.query.trim().toLowerCase();
    final items =
        List<PlaylistInfo>.from(ctrl.playlists)
            .where((p) => q.isEmpty || p.title.toLowerCase().contains(q))
            .toList()
          ..sort((a, b) {
            final cmp = a.title.toLowerCase().compareTo(b.title.toLowerCase());
            return ctrl.librarySortDesc ? -cmp : cmp;
          });

    final grid = ctrl.prefs.playlistGrid;
    final entries = <(String, String, Widget, VoidCallback, PlaylistInfo?)>[];
    void special(
      String label,
      String subtitle,
      String tab,
      IconData icon,
      Color bg,
      Color fg,
    ) {
      entries.add((
        label,
        subtitle,
        ColoredBox(
          color: bg,
          child: Center(
            child: Icon(icon, color: fg, size: grid ? 52 : 26),
          ),
        ),
        () => ctrl.openLibraryTab(tab),
        null,
      ));
    }

    if (q.isEmpty && ctrl.showLiked) {
      special(
        'Liked songs',
        'Favorites',
        'liked',
        Icons.favorite_rounded,
        cs.primaryContainer,
        cs.onPrimaryContainer,
      );
    }
    if (q.isEmpty && ctrl.showDownloads) {
      special(
        'Downloads',
        'Offline songs',
        'downloads',
        Icons.download_rounded,
        cs.tertiaryContainer,
        cs.onTertiaryContainer,
      );
    }
    for (final pl in items) {
      entries.add((
        pl.title,
        '${pl.count} ${pl.count == 1 ? 'song' : 'songs'}',
        MetrolistArtwork(url: pl.art, size: grid ? 196 : 52, radius: 12),
        () => ctrl.open('playlist ${pl.index}', pl.title),
        pl,
      ));
    }
    Widget tile(BuildContext context, int i) {
      final (title, subtitle, art, open, pl) = entries[i];
      void menu(Offset pos) {
        if (pl != null) {
          showPlaylistMenu(context, pos, ctrl, pl);
        } else {
          final kind = title == 'Downloads' ? 'downloads' : 'liked';
          showCollectionMenu(
            context,
            pos,
            ctrl,
            CardItem(kind: kind, id: kind, title: title, artist: subtitle),
            open: open,
          );
        }
      }

      final overflow = MenuOverflow(open: menu);
      final cover = ClipRRect(
        borderRadius: BorderRadius.circular(grid ? 20 : 12),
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
              leading: SizedBox.square(dimension: 52, child: cover),
              title: title,
              subtitle: subtitle,
              trailing: overflow,
            );
      return MediaMenuTarget(open: menu, child: child);
    }

    if (!grid) {
      return ListView.separated(
        itemCount: entries.length,
        itemBuilder: tile,
        separatorBuilder: (_, _) => const SizedBox(height: 3),
      );
    }
    return LayoutBuilder(
      builder: (context, c) {
        final targetWidth = (c.maxHeight - 60).clamp(132.0, 184.0);
        final columns = ((c.maxWidth + 16) / (targetWidth + 16)).ceil().clamp(
          1,
          12,
        );
        final size = (c.maxWidth - (columns - 1) * 16) / columns;
        return GridView.builder(
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: columns,
            mainAxisExtent: size + 60,
            crossAxisSpacing: 16,
            mainAxisSpacing: 12,
          ),
          itemCount: entries.length,
          itemBuilder: tile,
        );
      },
    );
  }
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

class _SplitSortControl extends StatefulWidget {
  const _SplitSortControl({
    required this.label,
    required this.descending,
    required this.onToggleDirection,
  });

  final String label;
  final bool descending;
  final VoidCallback onToggleDirection;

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
      right: const Radius.circular(17),
    );

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          height: 34,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          decoration: BoxDecoration(
            color: cs.secondaryContainer,
            borderRadius: const BorderRadius.horizontal(
              left: Radius.circular(17),
              right: Radius.circular(6),
            ),
          ),
          alignment: Alignment.center,
          child: Text(
            widget.label,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w500,
              color: cs.onSecondaryContainer,
            ),
          ),
        ),
        const SizedBox(width: 3),
        AnimatedContainer(
          duration: reducedMotion
              ? Duration.zero
              : MetrolistMotion.fastSpatialDuration,
          curve: MetrolistMotion.fastSpatialCurve,
          width: 36,
          height: 34,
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
                    color: cs.onSecondaryContainer,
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

/// Segmented grouped row matching v14 ShapeUtils.segmentedGroupShape
/// (20dp outer corners, 5dp inner corners, morphing all corners to 20dp on press).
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
    final top = (widget.isFirst || _pressed) ? 20.0 : 5.0;
    final bottom = (widget.isLast || _pressed) ? 20.0 : 5.0;
    final br = BorderRadius.vertical(
      top: Radius.circular(top),
      bottom: Radius.circular(bottom),
    );

    return AnimatedContainer(
      duration: reducedMotion
          ? Duration.zero
          : MetrolistMotion.fastSpatialDuration,
      curve: MetrolistMotion.fastSpatialCurve,
      decoration: BoxDecoration(
        color: _pressed ? cs.surfaceContainerHighest : cs.surfaceContainer,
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
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            child: Row(
              children: [
                widget.leading,
                const SizedBox(width: 14),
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
