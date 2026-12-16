part of 'widgets.dart';

typedef MediaAction = ({IconData icon, String title, VoidCallback run});

/// A cursor popup with a fixed layout throughout the transition. The spring
/// transforms one cached child, including its artwork and action groups.
class _MediaPopup extends PopupRoute<VoidCallback> {
  _MediaPopup(this.anchor, this.content, this.reduced);
  final Offset anchor;
  final Widget content;
  final bool reduced;
  static final enter = ExpressiveSpringCurve(
    dampingRatio: .7,
    stiffness: 500,
    settleSeconds: .34,
  );
  static final leave = ExpressiveSpringCurve(
    dampingRatio: .8,
    stiffness: 600,
    settleSeconds: .26,
  );

  @override
  Color? get barrierColor => null;
  @override
  bool get barrierDismissible => true;
  @override
  String get barrierLabel => 'Dismiss menu';
  @override
  Duration get transitionDuration =>
      reduced ? Duration.zero : const Duration(milliseconds: 340);
  @override
  Duration get reverseTransitionDuration =>
      reduced ? Duration.zero : const Duration(milliseconds: 260);

  @override
  Widget buildPage(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
  ) {
    return CustomSingleChildLayout(
      delegate: _CursorLayout(anchor),
      child: AnimatedBuilder(
        animation: animation,
        child: RepaintBoundary(child: content),
        builder: (context, child) {
          if (reduced) return child!;
          final t = animation.status == AnimationStatus.reverse
              ? 1 - leave.transform(1 - animation.value)
              : enter.transform(animation.value);
          return Transform.scale(
            scale: .85 + .15 * t,
            alignment: Alignment.topCenter,
            child: Opacity(opacity: t.clamp(0.0, 1.0), child: child),
          );
        },
      ),
    );
  }
}

class _CursorLayout extends SingleChildLayoutDelegate {
  const _CursorLayout(this.anchor);
  final Offset anchor;
  @override
  BoxConstraints getConstraintsForChild(BoxConstraints c) => BoxConstraints(
    maxWidth: math.min(360, math.max(0, c.maxWidth - 16)),
    maxHeight: math.min(720, math.max(0, c.maxHeight - 16)),
  );
  @override
  Offset getPositionForChild(Size size, Size childSize) => Offset(
    anchor.dx.clamp(8.0, math.max(8.0, size.width - childSize.width - 8)),
    anchor.dy.clamp(8.0, math.max(8.0, size.height - childSize.height - 8)),
  );
  @override
  bool shouldRelayout(_CursorLayout oldDelegate) =>
      oldDelegate.anchor != anchor;
}

Future<void> showMediaMenu(
  BuildContext context,
  Offset globalPos, {
  required String title,
  required String subtitle,
  required String art,
  required List<MediaAction> primary,
  required List<List<MediaAction>> groups,
  MediaAction? play,
  MediaAction? like,
}) async {
  final nav = Navigator.of(context);
  final overlay = nav.overlay!.context.findRenderObject()! as RenderBox;
  final anchor = overlay.globalToLocal(globalPos);
  final cs = Theme.of(context).colorScheme;
  final content = Builder(
    builder: (popup) {
      void choose(MediaAction action) => Navigator.of(popup).pop(action.run);
      Widget group(List<MediaAction> actions, {bool horizontal = false}) {
        final tiles = <Widget>[];
        for (var i = 0; i < actions.length; i++) {
          final a = actions[i];
          final start = Radius.circular(i == 0 ? 20 : 5);
          final end = Radius.circular(i == actions.length - 1 ? 20 : 5);
          final radius = horizontal
              ? BorderRadius.horizontal(left: start, right: end)
              : BorderRadius.vertical(top: start, bottom: end);
          final tile = Material(
            color: horizontal
                ? cs.secondaryContainer
                : cs.surfaceContainerHighest,
            borderRadius: radius,
            child: InkWell(
              borderRadius: radius,
              onTap: () => choose(a),
              child: horizontal
                  ? SizedBox(
                      height: 76,
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            a.icon,
                            size: 24,
                            color: cs.onSecondaryContainer,
                          ),
                          const SizedBox(height: 6),
                          Text(
                            a.title,
                            textAlign: TextAlign.center,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12,
                              color: cs.onSecondaryContainer,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    )
                  : Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 12,
                      ),
                      child: Row(
                        children: [
                          Icon(a.icon, size: 22),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Text(
                              a.title,
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
            ),
          );
          if (i > 0) {
            tiles.add(
              horizontal ? const SizedBox(width: 4) : const SizedBox(height: 2),
            );
          }
          tiles.add(horizontal ? Expanded(child: tile) : tile);
        }
        return horizontal
            ? Row(children: tiles)
            : Column(mainAxisSize: MainAxisSize.min, children: tiles);
      }

      return Material(
        color: cs.surfaceContainer,
        elevation: 4,
        borderRadius: BorderRadius.circular(28),
        clipBehavior: Clip.antiAlias,
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            spacing: 6,
            children: [
              Padding(
                padding: const EdgeInsets.all(8),
                child: Row(
                  children: [
                    MetrolistArtwork(url: art, size: 52, radius: 12),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontWeight: FontWeight.w600,
                              fontSize: 16,
                            ),
                          ),
                          if (subtitle.isNotEmpty)
                            Text(
                              subtitle,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: cs.onSurfaceVariant,
                                fontSize: 13,
                              ),
                            ),
                        ],
                      ),
                    ),
                    if (like != null)
                      IconButton(
                        tooltip: like.title,
                        icon: Icon(like.icon),
                        onPressed: () => choose(like),
                      ),
                    if (play != null)
                      IconButton.filled(
                        tooltip: play.title,
                        icon: Icon(play.icon),
                        onPressed: () => choose(play),
                      ),
                  ],
                ),
              ),
              if (primary.isNotEmpty) group(primary, horizontal: true),
              for (final actions in groups)
                if (actions.isNotEmpty) group(actions),
            ],
          ),
        ),
      );
    },
  );
  final run = await nav.push(
    _MediaPopup(anchor, content, MetrolistMotion.isReducedMotion(context)),
  );
  if (context.mounted) run?.call();
}

Future<void> showSongContextMenu(
  BuildContext context,
  Offset globalPos,
  MetrolistController ctrl,
  Song song, {
  bool inLocalPlaylist = false,
  String? playlistIndex,
}) async {
  final request = ctrl.requestId;
  final available =
      song.id.isNotEmpty &&
      (ctrl.route != 'downloads' || song.state == 'DOWNLOADED');
  final editable = inLocalPlaylist && playlistIndex != null
      ? ctrl.playlists
            .where((p) => p.index.toString() == playlistIndex && p.editable)
            .firstOrNull
      : null;
  final liked = song.id == ctrl.track.id ? ctrl.liked : song.liked;
  final state = ctrl.downloadStates[song.id] ?? song.state;
  void action(String name) => ctrl.send('songAction $request ${song.id} $name');
  await showMediaMenu(
    context,
    globalPos,
    title: song.title,
    subtitle: song.artist,
    art: song.art,
    play: available
        ? (
            icon: Icons.play_arrow_rounded,
            title: 'Play',
            run: () => ctrl.playSong(song),
          )
        : null,
    like: available
        ? (
            icon: liked ? Icons.favorite : Icons.favorite_border,
            title: liked ? 'Unlike' : 'Like',
            run: () => action('like'),
          )
        : null,
    primary: [
      if (available)
        (
          icon: Icons.radio_rounded,
          title: 'Start radio',
          run: () => action('radio'),
        ),
      if (available)
        (
          icon: Icons.playlist_add_rounded,
          title: 'Add to playlist',
          run: () async {
            final chosen = await _pickPlaylist(context, ctrl);
            if (chosen != null) action('add ${chosen.id}');
          },
        ),
      if (song.id.isNotEmpty)
        (
          icon: Icons.link_rounded,
          title: 'Copy link',
          run: () => Clipboard.setData(
            ClipboardData(text: 'https://music.youtube.com/watch?v=${song.id}'),
          ),
        ),
    ],
    groups: [
      if (available)
        [
          (
            icon: Icons.playlist_play_rounded,
            title: 'Play next',
            run: () => action('next'),
          ),
          (
            icon: Icons.queue_music_rounded,
            title: 'Add to queue',
            run: () => action('queue'),
          ),
        ],
      if (editable != null)
        [
          (
            icon: Icons.playlist_remove_rounded,
            title: 'Remove from playlist',
            run: () => action('remove ${editable.id}'),
          ),
        ],
      [
        if (state == 'DOWNLOADED')
          (
            icon: Icons.download_done_rounded,
            title: 'Remove download',
            run: () => ctrl.deleteDownload(song.id),
          )
        else if (state == 'FAILED')
          (
            icon: Icons.refresh_rounded,
            title: 'Retry download',
            run: () => ctrl.retryDownload(song.id),
          )
        else if (!song.cannotDownload && song.key >= 0 && state.isEmpty)
          (
            icon: Icons.download_rounded,
            title: 'Download',
            run: () => ctrl.downloadSong(song),
          ),
      ],
      [
        if (song.artistId.isNotEmpty)
          (
            icon: Icons.person_outline_rounded,
            title: 'View artist',
            run: () => ctrl.open('artist ${song.artistId}', song.artist),
          ),
        if (song.albumId.isNotEmpty)
          (
            icon: Icons.album_outlined,
            title: 'View album',
            run: () => ctrl.open('album ${song.albumId}', song.album),
          ),
      ],
      [
        (
          icon: Icons.info_outline_rounded,
          title: 'Details',
          run: () => showDialog<void>(
            context: context,
            builder: (ctx) => AlertDialog(
              title: Text(song.title),
              content: SelectableText(
                [
                  song.artist,
                  song.album,
                  if (song.seconds > 0) formatClock(song.seconds * 1000),
                  song.id,
                ].where((v) => v.isNotEmpty).join('\n'),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text('Close'),
                ),
              ],
            ),
          ),
        ),
      ],
    ],
  );
}

Future<PlaylistInfo?> _pickPlaylist(
  BuildContext context,
  MetrolistController ctrl,
) {
  var query = '';
  return showDialog<PlaylistInfo>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, update) {
        final items = ctrl.playlists
            .where((p) => p.editable && p.title.toLowerCase().contains(query))
            .toList();
        return AlertDialog(
          title: const Text('Add to playlist'),
          content: SizedBox(
            width: 360,
            height: 360,
            child: Column(
              children: [
                TextField(
                  decoration: const InputDecoration(
                    hintText: 'Search playlists',
                    prefixIcon: Icon(Icons.search),
                  ),
                  onChanged: (v) =>
                      update(() => query = v.trim().toLowerCase()),
                ),
                Expanded(
                  child: items.isEmpty
                      ? const Center(child: Text('No editable playlists found'))
                      : ListView.builder(
                          itemCount: items.length,
                          itemBuilder: (ctx, i) => ListTile(
                            leading: MetrolistArtwork(
                              url: items[i].art,
                              size: 40,
                            ),
                            title: Text(items[i].title),
                            onTap: () => Navigator.pop(ctx, items[i]),
                          ),
                        ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
          ],
        );
      },
    ),
  );
}

/// Use the same menu for right press, the keyboard and the overflow button.
class MediaMenuTarget extends StatelessWidget {
  const MediaMenuTarget({super.key, required this.open, required this.child});
  final ValueChanged<Offset> open;
  final Widget child;
  @override
  Widget build(BuildContext context) {
    void openFocused() {
      final box = context.findRenderObject()! as RenderBox;
      open(box.localToGlobal(box.size.center(Offset.zero)));
    }

    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.contextMenu): openFocused,
        const SingleActivator(LogicalKeyboardKey.f10, shift: true): openFocused,
      },
      child: Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: (e) {
          if (e.buttons == kSecondaryMouseButton) open(e.position);
        },
        child: child,
      ),
    );
  }
}

class MenuOverflow extends StatelessWidget {
  const MenuOverflow({super.key, required this.open});
  final ValueChanged<Offset> open;
  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: 'More options',
    icon: const Icon(Icons.more_vert_rounded),
    onPressed: () {
      final box = context.findRenderObject()! as RenderBox;
      open(box.localToGlobal(box.size.bottomRight(Offset.zero)));
    },
  );
}

Future<void> showPlaylistMenu(
  BuildContext context,
  Offset point,
  MetrolistController ctrl,
  PlaylistInfo pl,
) async {
  int? currentIndex() =>
      ctrl.playlists.where((item) => item.id == pl.id).firstOrNull?.index;
  await showMediaMenu(
    context,
    point,
    title: pl.title,
    subtitle: '${pl.count} ${pl.count == 1 ? 'song' : 'songs'}',
    art: pl.art,
    primary: [
      if (pl.count > 0) ...[
        (
          icon: Icons.play_arrow_rounded,
          title: 'Play',
          run: () => ctrl.send('playlistPlay ${pl.id}'),
        ),
        (
          icon: Icons.shuffle_rounded,
          title: 'Shuffle',
          run: () => ctrl.send('playlistShuffle ${pl.id}'),
        ),
      ],
      (
        icon: Icons.library_music_outlined,
        title: 'Open playlist',
        run: () {
          final index = currentIndex();
          if (index != null && ctrl.route != 'playlist $index') {
            ctrl.open('playlist $index', pl.title);
          }
        },
      ),
    ],
    groups: [
      if (pl.editable)
        [
          (
            icon: Icons.edit_outlined,
            title: 'Rename playlist',
            run: () async {
              var name = pl.title;
              final result = await showDialog<String>(
                context: context,
                builder: (ctx) => AlertDialog(
                  title: const Text('Rename playlist'),
                  content: TextFormField(
                    initialValue: pl.title,
                    autofocus: true,
                    onChanged: (v) => name = v,
                    onFieldSubmitted: (v) => Navigator.pop(ctx, v),
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(ctx),
                      child: const Text('Cancel'),
                    ),
                    FilledButton(
                      onPressed: () => Navigator.pop(ctx, name),
                      child: const Text('Save'),
                    ),
                  ],
                ),
              );
              final index = currentIndex();
              if (index != null && result != null && result.trim().isNotEmpty) {
                ctrl.renamePlaylist(index, result);
              }
            },
          ),
          (
            icon: Icons.delete_outline,
            title: 'Delete playlist',
            run: () async {
              final delete = await showDialog<bool>(
                context: context,
                builder: (ctx) => AlertDialog(
                  title: const Text('Delete playlist?'),
                  content: Text(pl.title),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(ctx),
                      child: const Text('Cancel'),
                    ),
                    FilledButton(
                      onPressed: () => Navigator.pop(ctx, true),
                      child: const Text('Delete'),
                    ),
                  ],
                ),
              );
              final index = currentIndex();
              if (index != null && delete == true) ctrl.deletePlaylist(index);
            },
          ),
        ],
    ],
  );
}

Future<void> copyPlaylistLink(String id) => Clipboard.setData(
  ClipboardData(
    text:
        'https://music.youtube.com/playlist?list=${Uri.encodeQueryComponent(id)}',
  ),
);
