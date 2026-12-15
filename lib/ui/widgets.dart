import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:metrolist_flutter/models/models.dart';
import 'package:metrolist_flutter/services/backend_ipc.dart';

class MetrolistArtwork extends StatelessWidget {
  const MetrolistArtwork({
    super.key,
    required this.url,
    required this.size,
    this.radius = 10,
    this.circle = false,
  });

  final String url;
  final double size;
  final double radius;
  final bool circle;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final br = BorderRadius.circular(circle ? size / 2 : radius);
    final placeholder = Container(
      width: size,
      height: size,
      decoration: BoxDecoration(color: cs.secondaryContainer, borderRadius: br),
      alignment: Alignment.center,
      child: Icon(Icons.music_note_rounded, size: size * 0.45, color: cs.onSecondaryContainer),
    );
    if (!isTrustedArtUrl(url)) return placeholder;
    return ClipRRect(
      borderRadius: br,
      child: Image.network(
        url,
        width: size,
        height: size,
        fit: BoxFit.cover,
        cacheWidth: (size * 2).round().clamp(128, 640),
        errorBuilder: (_, __, ___) => placeholder,
        frameBuilder: (_, child, frame, __) => frame == null ? placeholder : child,
      ),
    );
  }
}

/// Material 3 Expressive thick seek bar with tall vertical pill thumb, gaps, and end-stop dot.
class ExpressiveSeekBar extends StatefulWidget {
  const ExpressiveSeekBar({
    super.key,
    required this.value,
    required this.onChanged,
    this.onChangeStart,
    this.onChangeEnd,
  });

  final double value;
  final ValueChanged<double> onChanged;
  final VoidCallback? onChangeStart;
  final ValueChanged<double>? onChangeEnd;

  @override
  State<ExpressiveSeekBar> createState() => _ExpressiveSeekBarState();
}

class _ExpressiveSeekBarState extends State<ExpressiveSeekBar> {
  bool _hover = false;
  bool _dragging = false;

  void _update(Offset local, double width) {
    if (width <= 0) return;
    widget.onChanged((local.dx / width).clamp(0.0, 1.0));
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final w = constraints.maxWidth;
          return GestureDetector(
            behavior: HitTestBehavior.opaque,
            onHorizontalDragStart: (d) {
              setState(() => _dragging = true);
              widget.onChangeStart?.call();
              _update(d.localPosition, w);
            },
            onHorizontalDragUpdate: (d) => _update(d.localPosition, w),
            onHorizontalDragEnd: (_) {
              setState(() => _dragging = false);
              widget.onChangeEnd?.call(widget.value);
            },
            onTapDown: (d) {
              widget.onChangeStart?.call();
              _update(d.localPosition, w);
              widget.onChangeEnd?.call((d.localPosition.dx / w).clamp(0.0, 1.0));
            },
            child: SizedBox(
              height: 28,
              width: double.infinity,
              child: CustomPaint(
                painter: _ExpressiveSeekPainter(
                  value: widget.value.clamp(0.0, 1.0),
                  activeColor: cs.primary,
                  inactiveColor: cs.primary.withValues(alpha: 0.24),
                  hovered: _hover,
                  dragging: _dragging,
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _ExpressiveSeekPainter extends CustomPainter {
  _ExpressiveSeekPainter({
    required this.value,
    required this.activeColor,
    required this.inactiveColor,
    required this.hovered,
    required this.dragging,
  });

  final double value;
  final Color activeColor;
  final Color inactiveColor;
  final bool hovered;
  final bool dragging;

  @override
  void paint(Canvas canvas, Size size) {
    final trackH = (hovered || dragging) ? 12.0 : 10.0;
    final trackY = (size.height - trackH) / 2;
    final thumbW = dragging ? 3.0 : 4.0;
    final thumbH = dragging ? 26.0 : 24.0;
    const gap = 5.0;
    final usableW = (size.width - thumbW).clamp(1.0, double.infinity);
    final thumbX = value * usableW;
    final thumbCenter = thumbX + thumbW / 2;

    final activePaint = Paint()..color = activeColor;
    final inactivePaint = Paint()..color = inactiveColor;

    final activeEnd = thumbCenter - thumbW / 2 - gap;
    if (activeEnd > 2) {
      canvas.drawRRect(
        RRect.fromRectAndCorners(
          Rect.fromLTWH(0, trackY, activeEnd, trackH),
          topLeft: Radius.circular(trackH / 2),
          bottomLeft: Radius.circular(trackH / 2),
          topRight: const Radius.circular(3),
          bottomRight: const Radius.circular(3),
        ),
        activePaint,
      );
    }

    final inactiveStart = thumbCenter + thumbW / 2 + gap;
    final inactiveW = size.width - inactiveStart;
    if (inactiveW > 2) {
      canvas.drawRRect(
        RRect.fromRectAndCorners(
          Rect.fromLTWH(inactiveStart, trackY, inactiveW, trackH),
          topLeft: const Radius.circular(3),
          bottomLeft: const Radius.circular(3),
          topRight: Radius.circular(trackH / 2),
          bottomRight: Radius.circular(trackH / 2),
        ),
        inactivePaint,
      );
      if (inactiveW > 14) {
        canvas.drawCircle(
          Offset(size.width - 6, size.height / 2),
          2.0,
          Paint()..color = activeColor.withValues(alpha: 0.6),
        );
      }
    }

    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(thumbX, (size.height - thumbH) / 2, thumbW, thumbH),
        Radius.circular(thumbW / 2),
      ),
      activePaint,
    );
  }

  @override
  bool shouldRepaint(covariant _ExpressiveSeekPainter old) =>
      old.value != value ||
      old.activeColor != activeColor ||
      old.inactiveColor != inactiveColor ||
      old.hovered != hovered ||
      old.dragging != dragging;
}

class ConnectedSegmentButton extends StatelessWidget {
  const ConnectedSegmentButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.active,
    required this.position, // 0=left, 1=middle, 2=right
    required this.onTap,
  });

  final IconData icon;
  final String tooltip;
  final bool active;
  final int position;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final BorderRadius br;
    if (active) {
      br = BorderRadius.circular(12);
    } else if (position == 0) {
      br = const BorderRadius.horizontal(left: Radius.circular(18), right: Radius.circular(6));
    } else if (position == 2) {
      br = const BorderRadius.horizontal(left: Radius.circular(6), right: Radius.circular(18));
    } else {
      br = BorderRadius.circular(6);
    }
    return Tooltip(
      message: tooltip,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOutCubic,
        width: 36,
        height: 36,
        decoration: BoxDecoration(
          color: active ? cs.primary : cs.secondaryContainer,
          borderRadius: br,
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: br,
            onTap: onTap,
            child: Icon(
              icon,
              size: 18,
              color: active ? cs.onPrimary : cs.onSecondaryContainer,
            ),
          ),
        ),
      ),
    );
  }
}

Future<void> showSongContextMenu(
  BuildContext context,
  Offset globalPos,
  MetrolistController ctrl,
  Song song, {
  bool inLocalPlaylist = false,
  String? playlistIndex,
}) async {
  final items = <PopupMenuEntry<String>>[
    if (song.artistId.isNotEmpty)
      PopupMenuItem(value: 'artist', child: Text('Go to ${song.artist}')),
    if (song.albumId.isNotEmpty)
      PopupMenuItem(value: 'album', child: Text('Go to ${song.album}')),
    if (ctrl.route != 'downloads') ...[
      PopupMenuItem(value: 'play_next', child: Text(ctrl.label('play_next', 'Play next'))),
      PopupMenuItem(value: 'add_queue', child: Text(ctrl.label('add_to_queue', 'Add to queue'))),
    ],
    if (inLocalPlaylist && playlistIndex != null && song.id.isNotEmpty)
      const PopupMenuItem(value: 'remove_pl', child: Text('Remove from playlist')),
    if (song.id.isNotEmpty)
      for (final pl in ctrl.playlists)
        PopupMenuItem(value: 'add_pl:${pl.index}', child: Text('Add to ${pl.title}')),
    if (song.id.isNotEmpty)
      const PopupMenuItem(value: 'copy_link', child: Text('Copy YouTube link')),
  ];
  if (items.isEmpty) return;
  final chosen = await showMenu<String>(
    context: context,
    position: RelativeRect.fromLTRB(globalPos.dx, globalPos.dy, globalPos.dx + 1, globalPos.dy + 1),
    items: items,
  );
  if (chosen == null) return;
  if (chosen == 'artist') {
    ctrl.open('artist ${song.artistId}', song.artist);
  } else if (chosen == 'album') {
    ctrl.open('album ${song.albumId}', song.album);
  } else if (chosen == 'play_next') {
    ctrl.send('playNext ${ctrl.requestId} ${song.key}');
  } else if (chosen == 'add_queue') {
    ctrl.send('add ${ctrl.requestId} ${song.key}');
  } else if (chosen == 'remove_pl' && playlistIndex != null) {
    ctrl.send('removeFromPlaylist $playlistIndex ${song.id}');
    ctrl.refresh();
  } else if (chosen.startsWith('add_pl:')) {
    final idx = chosen.substring('add_pl:'.length);
    ctrl.send('addToPlaylist $idx ${song.id}');
  } else if (chosen == 'copy_link') {
    await Clipboard.setData(ClipboardData(text: 'https://music.youtube.com/watch?v=${song.id}'));
  }
}
