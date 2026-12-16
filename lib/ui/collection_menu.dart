import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:metrolist_flutter/models/models.dart';
import 'package:metrolist_flutter/services/backend_ipc.dart';
import 'package:metrolist_flutter/ui/widgets.dart';

void showCollectionMenu(
  BuildContext context,
  Offset position,
  MetrolistController ctrl,
  CardItem item, {
  VoidCallback? open,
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
