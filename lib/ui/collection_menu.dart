import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:metrolist_flutter/models/models.dart';
import 'package:metrolist_flutter/services/backend_ipc.dart';
import 'package:metrolist_flutter/services/library_prefs.dart';
import 'package:metrolist_flutter/ui/widgets.dart';

void showCollectionMenu(
  BuildContext context,
  Offset position,
  MetrolistController ctrl,
  CardItem item, {
  VoidCallback? open,
  List<MediaAction> library = const [],
}) {
  final kind = item.kind;
  final request = ctrl.requestId;
  final source = kind == 'playlist' ? 'remote' : kind;
  final canPlay = const {
    'album',
    'artist',
    'playlist',
    'liked',
    'downloads',
  }.contains(kind);
  final link = switch (kind) {
    'album' => Uri.https('music.youtube.com', '/browse/${item.id}'),
    'artist' => Uri.https('music.youtube.com', '/channel/${item.id}'),
    'playlist' => Uri.https('music.youtube.com', '/playlist', {
      'list': item.id,
    }),
    _ => null,
  };
  MediaAction action(IconData icon, String title, String command) => (
    icon: icon,
    title: title,
    run: () => ctrl.send('collection $request $command $source ${item.id}'),
  );
  final downloads = <MediaAction>[
    if (const {'album', 'playlist', 'liked'}.contains(kind)) ...[
      action(Icons.download_rounded, 'Download', 'download'),
      if (kind != 'liked')
        (
          icon: Icons.delete_outline_rounded,
          title: 'Remove downloads',
          run: () => confirmRemoveDownloads(
            context,
            item.title,
            () => ctrl.send(
              'collection ${ctrl.requestId} removeDownload $source ${item.id}',
            ),
          ),
        ),
    ],
  ];
  final manage = <MediaAction>[
    if (kind == 'album')
      (
        icon: Icons.library_add_rounded,
        title: 'Add to playlist',
        run: () async {
          final chosen = await pickPlaylist(context, ctrl);
          if (chosen == null) return;
          ctrl.send(
            'collection ${ctrl.requestId} add:${chosen.id} album ${item.id}',
          );
        },
      ),
    if (kind == 'artist' && item.id.isNotEmpty)
      (
        icon: Icons.block_rounded,
        title: 'Block artist',
        run: () => _blockArtist(context, ctrl, item),
      ),
  ];
  showMediaMenu(
    context,
    position,
    title: item.title,
    subtitle: item.artist,
    art: item.art,
    play: canPlay ? action(Icons.play_arrow_rounded, 'Play', 'play') : null,
    primary: [
      (
        icon: Icons.open_in_new_rounded,
        title: kind == 'browse' || open != null ? 'Open' : 'Open $kind',
        run: open ?? () => ctrl.playCard(item),
      ),
      if (canPlay) action(Icons.shuffle_rounded, 'Shuffle', 'shuffle'),
      if (link != null)
        (
          icon: Icons.link_rounded,
          title: 'Copy link',
          run: () => Clipboard.setData(ClipboardData(text: link.toString())),
        ),
    ],
    groups: [
      if (canPlay)
        [
          action(Icons.playlist_play_rounded, 'Play next', 'next'),
          action(Icons.playlist_add_rounded, 'Add to queue', 'queue'),
        ],
      manage,
      downloads,
      library,
      if (kind == 'browse')
        [
          (
            icon: Icons.search_rounded,
            title: 'Search',
            run: () => ctrl.submitSearch(item.title),
          ),
        ],
    ],
  );
}

Future<void> _blockArtist(
  BuildContext context,
  MetrolistController ctrl,
  CardItem artist,
) async {
  final messenger = ScaffoldMessenger.maybeOf(context);
  Future<void> change(bool blocked) async {
    final ok = await ctrl.setArtistBlocked(
      artist.id,
      artist.title,
      artist.art,
      blocked,
    );
    if (messenger == null || !messenger.mounted) return;
    if (!ok) {
      messenger.showSnackBar(
        SnackBar(
          content: Text(ctrl.label('error_unknown', 'Something went wrong')),
        ),
      );
    } else if (blocked) {
      messenger.showSnackBar(
        SnackBar(
          content: const Text('Artist blocked'),
          // A SnackBar with an action would otherwise stay until dismissed.
          persist: false,
          action: SnackBarAction(label: 'Undo', onPressed: () => change(false)),
        ),
      );
    }
  }

  await change(true);
}

/// Pin and hide entries for a library card, keyed by stable type and ID.
List<MediaAction> libraryItemActions(String key, String title) {
  final prefs = LibraryPrefs.instance;
  final pinned = prefs.isPinned(key);
  return [
    (
      icon: pinned ? Icons.push_pin_rounded : Icons.push_pin_outlined,
      title: pinned ? 'Unpin' : 'Pin to top',
      run: () => prefs.togglePin(key),
    ),
    (
      icon: Icons.visibility_off_outlined,
      title: 'Hide from library',
      run: () => prefs.hide(key, title),
    ),
  ];
}

/// Card menu for a stored playlist. Rename and delete stay in the playlist
/// menu shared with the rest of the app.
void showLibraryPlaylistMenu(
  BuildContext context,
  Offset position,
  MetrolistController ctrl,
  PlaylistInfo playlist, {
  List<MediaAction> library = const [],
}) {
  MediaAction send(IconData icon, String title, String command) => (
    icon: icon,
    title: title,
    run: () => ctrl.send('$command ${playlist.id}'),
  );
  final filled = playlist.count > 0 && playlist.id.isNotEmpty;
  showMediaMenu(
    context,
    position,
    title: playlist.title,
    subtitle: '${playlist.count} ${playlist.count == 1 ? 'song' : 'songs'}',
    art: playlist.art,
    play: filled
        ? send(Icons.play_arrow_rounded, 'Play', 'playlistPlay')
        : null,
    primary: [
      (
        icon: Icons.library_music_outlined,
        title: 'Open playlist',
        run: () {
          final current = ctrl.playlists
              .where((p) => p.id == playlist.id)
              .firstOrNull;
          if (current != null) {
            ctrl.open('playlist ${current.index}', current.title);
          }
        },
      ),
      if (filled) send(Icons.shuffle_rounded, 'Shuffle', 'playlistShuffle'),
    ],
    groups: [
      if (filled) ...[
        [
          send(Icons.playlist_play_rounded, 'Play next', 'playlistNext'),
          send(Icons.playlist_add_rounded, 'Add to queue', 'playlistQueue'),
        ],
        [
          send(Icons.download_rounded, 'Download', 'playlistDownload'),
          (
            icon: Icons.delete_outline_rounded,
            title: 'Remove downloads',
            run: () => confirmRemoveDownloads(
              context,
              playlist.title,
              () => ctrl.send('playlistRemoveDownloads ${playlist.id}'),
            ),
          ),
        ],
      ],
      library,
      if (playlist.editable)
        [
          (
            icon: Icons.edit_outlined,
            title: 'Rename or delete…',
            run: () => showPlaylistMenu(context, position, ctrl, playlist),
          ),
        ],
    ],
  );
}

Future<void> confirmRemoveDownloads(
  BuildContext context,
  String title,
  VoidCallback remove,
) async {
  final accepted = await showDialog<bool>(
    context: context,
    builder: (dialog) => AlertDialog(
      title: const Text('Remove downloads?'),
      content: Text(
        'Delete the downloaded songs in "$title" from this device? The collection stays in your library.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialog, false),
          child: const Text('Keep'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(dialog, true),
          child: const Text('Remove downloads'),
        ),
      ],
    ),
  );
  if (accepted == true) remove();
}
