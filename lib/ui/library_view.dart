import 'package:flutter/material.dart';
import 'package:metrolist_flutter/models/models.dart';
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
          TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Cancel')),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(tc.text.trim()),
            child: Text(confirmLabel),
          ),
        ],
      ),
    );
    if (result != null && result.isNotEmpty) onConfirm(result);
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final isPlaylists = ctrl.route == 'playlists';
    final isTracksList =
        ctrl.route == 'library' || ctrl.route == 'liked' || ctrl.route == 'downloads';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Filter chips row (matching metrolist-v14-library.png)
        SizedBox(
          height: 38,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: _libraryTabs.length,
            separatorBuilder: (_, __) => const SizedBox(width: 8),
            itemBuilder: (context, i) {
              final (id, label) = _libraryTabs[i];
              final active = ctrl.libraryTab == id;
              return ChoiceChip(
                label: Text(label),
                selected: active,
                showCheckmark: false,
                backgroundColor: cs.surfaceContainer,
                selectedColor: cs.primaryContainer,
                labelStyle: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: active ? cs.onPrimaryContainer : cs.onSurfaceVariant,
                ),
                onSelected: (_) => ctrl.openLibraryTab(id),
              );
            },
          ),
        ),
        const SizedBox(height: 10),
        // Sub-toolbar: Sort pill + New playlist / Play all
        Row(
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
                isPlaylists ? 'Name' : 'Title',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                  color: cs.onSecondaryContainer,
                ),
              ),
            ),
            const SizedBox(width: 3),
            InkWell(
              borderRadius: const BorderRadius.horizontal(
                left: Radius.circular(6),
                right: Radius.circular(17),
              ),
              onTap: ctrl.toggleLibrarySort,
              child: Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: cs.secondaryContainer,
                  borderRadius: const BorderRadius.horizontal(
                    left: Radius.circular(6),
                    right: Radius.circular(17),
                  ),
                ),
                child: Icon(
                  ctrl.librarySortDesc ? Icons.arrow_downward_rounded : Icons.arrow_upward_rounded,
                  size: 16,
                  color: cs.onSecondaryContainer,
                ),
              ),
            ),
            const Spacer(),
            if (isPlaylists)
              FilledButton.tonalIcon(
                onPressed: () => _showPlaylistDialog(
                  context,
                  title: 'New playlist',
                  confirmLabel: 'Create',
                  onConfirm: (name) => ctrl.send('createPlaylist $name'),
                ),
                icon: const Icon(Icons.add_rounded, size: 18),
                label: const Text('New playlist'),
              ),
            if (isTracksList && ctrl.visibleSongs.isNotEmpty)
              FilledButton.icon(
                onPressed: () => ctrl.playSong(ctrl.visibleSongs.first),
                icon: const Icon(Icons.play_arrow_rounded, size: 18),
                label: Text(ctrl.label('artist_play_all', 'Play all')),
              ),
          ],
        ),
        const SizedBox(height: 10),
        Expanded(
          child: isPlaylists
              ? _buildPlaylistsList(context, cs)
              : (ctrl.isShelfRoute()
                  ? HomeBrowseView(ctrl: ctrl, compact: compact)
                  : DetailTracksView(ctrl: ctrl, compact: compact)),
        ),
      ],
    );
  }

  Widget _buildPlaylistsList(BuildContext context, ColorScheme cs) {
    final q = ctrl.query.trim().toLowerCase();
    final items = List<PlaylistInfo>.from(ctrl.playlists)
        .where((p) => q.isEmpty || p.title.toLowerCase().contains(q))
        .toList()
      ..sort((a, b) {
        final cmp = a.title.toLowerCase().compareTo(b.title.toLowerCase());
        return ctrl.librarySortDesc ? -cmp : cmp;
      });

    return ListView(
      children: [
        if (q.isEmpty) ...[
          _autoRow(
            context,
            icon: Icons.favorite_rounded,
            title: 'Liked',
            subtitle: 'Favorite songs',
            bg: const Color(0xFFEC407A),
            fg: Colors.white,
            onTap: () => ctrl.openLibraryTab('liked'),
          ),
          _autoRow(
            context,
            icon: Icons.download_rounded,
            title: 'Downloaded',
            subtitle: 'Offline songs',
            bg: const Color(0xFFFFB74D),
            fg: const Color(0xFF3E2723),
            onTap: () => ctrl.openLibraryTab('downloads'),
          ),
        ],
        for (final pl in items)
          ListTile(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            leading: MetrolistArtwork(url: pl.art, size: 48, radius: 10),
            title: Text(pl.title, maxLines: 1, overflow: TextOverflow.ellipsis),
            subtitle: Text('${pl.count} songs'),
            onTap: () => ctrl.open('playlist ${pl.index}', pl.title),
            trailing: PopupMenuButton<String>(
              onSelected: (v) async {
                if (v == 'rename') {
                  await _showPlaylistDialog(
                    context,
                    title: 'Rename playlist',
                    confirmLabel: 'Save',
                    initial: pl.title,
                    onConfirm: (name) => ctrl.send('renamePlaylist ${pl.index} $name'),
                  );
                } else if (v == 'delete') {
                  ctrl.send('deletePlaylist ${pl.index}');
                }
              },
              itemBuilder: (_) => const [
                PopupMenuItem(value: 'rename', child: Text('Rename playlist')),
                PopupMenuItem(value: 'delete', child: Text('Delete playlist')),
              ],
            ),
          ),
      ],
    );
  }

  Widget _autoRow(
    BuildContext context, {
    required IconData icon,
    required String title,
    required String subtitle,
    required Color bg,
    required Color fg,
    required VoidCallback onTap,
  }) {
    return ListTile(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      leading: Container(
        width: 48,
        height: 48,
        decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(12)),
        child: Icon(icon, color: fg),
      ),
      title: Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
      subtitle: Text(subtitle),
      onTap: onTap,
    );
  }
}
