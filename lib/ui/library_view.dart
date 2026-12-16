import 'package:flutter/material.dart';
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
                onPressed: ctrl.stopDownloads,
                icon: const Icon(Icons.stop_circle_outlined, size: 18),
                label: Text(ctrl.label('download_cancel_all', 'Cancel all')),
              ),
              if (firstPlayable != null) const SizedBox(width: 8),
            ],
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

    return ListView(
      padding: const EdgeInsets.only(bottom: 24),
      children: [
        if (q.isEmpty && (ctrl.showLiked || ctrl.showDownloads)) ...[
          if (ctrl.showLiked)
            _ExpressiveGroupedRow(
              isFirst: true,
              isLast: !ctrl.showDownloads,
              onTap: () => ctrl.openLibraryTab('liked'),
              leading: Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: const Color(0xFFEC407A),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(Icons.favorite_rounded, color: Colors.white),
              ),
              title: ctrl.label('liked_songs', 'Liked'),
              subtitle: 'Favorite songs',
            ),
          if (ctrl.showLiked && ctrl.showDownloads) const SizedBox(height: 3),
          if (ctrl.showDownloads)
            _ExpressiveGroupedRow(
              isFirst: !ctrl.showLiked,
              isLast: true,
              onTap: () => ctrl.openLibraryTab('downloads'),
              leading: Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: const Color(0xFFFFB74D),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  Icons.download_rounded,
                  color: Color(0xFF3E2723),
                ),
              ),
              title: ctrl.label('downloads', 'Downloaded'),
              subtitle: 'Offline songs',
            ),
          if (items.isNotEmpty) const SizedBox(height: 14),
        ],
        for (var i = 0; i < items.length; i++) ...[
          _ExpressiveGroupedRow(
            isFirst: i == 0,
            isLast: i == items.length - 1,
            onTap: () =>
                ctrl.open('playlist ${items[i].index}', items[i].title),
            leading: MetrolistArtwork(url: items[i].art, size: 48, radius: 10),
            title: items[i].title,
            subtitle: '${items[i].count} ${ctrl.label('songs', 'songs')}',
            trailing: items[i].editable
                ? PopupMenuButton<String>(
                    onSelected: (v) async {
                      final pl = items[i];
                      if (v == 'rename') {
                        await _showPlaylistDialog(
                          context,
                          title: 'Rename playlist',
                          confirmLabel: 'Save',
                          initial: pl.title,
                          onConfirm: (name) =>
                              ctrl.renamePlaylist(pl.index, name),
                        );
                      } else if (v == 'delete') {
                        ctrl.deletePlaylist(pl.index);
                      }
                    },
                    itemBuilder: (_) => [
                      PopupMenuItem(
                        value: 'rename',
                        child: Text(ctrl.label('rename', 'Rename playlist')),
                      ),
                      PopupMenuItem(
                        value: 'delete',
                        child: Text(ctrl.label('delete', 'Delete playlist')),
                      ),
                    ],
                  )
                : null,
          ),
          if (i < items.length - 1) const SizedBox(height: 3),
        ],
      ],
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
