import 'package:flutter/material.dart';
import 'package:metrolist_flutter/models/models.dart';
import 'package:metrolist_flutter/services/backend_ipc.dart';
import 'package:metrolist_flutter/ui/widgets.dart';

class BottomPlayer extends StatelessWidget {
  const BottomPlayer({super.key, required this.ctrl, required this.compact});

  final MetrolistController ctrl;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final hasTrack = ctrl.track.id.isNotEmpty;
    final isQueue = ctrl.route == 'queue' || ctrl.sideSheet == 'queue';
    final isLyrics = ctrl.route == 'lyrics' || ctrl.sideSheet == 'lyrics';

    return Container(
      padding: const EdgeInsets.fromLTRB(18, 4, 18, 12),
      color: cs.surfaceContainer,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              SizedBox(
                width: 38,
                child: Text(
                  formatClock((ctrl.durationMs * ctrl.seekFraction).round()),
                  style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: ExpressiveSeekBar(
                  value: ctrl.seekFraction,
                  onChangeStart: () => ctrl.draggingSeek = true,
                  onChanged: ctrl.previewSeekFraction,
                  onChangeEnd: (v) {
                    ctrl.draggingSeek = false;
                    ctrl.seekToFraction(v);
                  },
                ),
              ),
              const SizedBox(width: 8),
              SizedBox(
                width: 38,
                child: Text(
                  formatClock(ctrl.durationMs),
                  textAlign: TextAlign.end,
                  style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              // Left: Track info
              Expanded(
                child: InkWell(
                  borderRadius: BorderRadius.circular(14),
                  onTap: hasTrack
                      ? () => ctrl.open('now_playing', ctrl.label('now_playing', 'Now playing'))
                      : null,
                  child: Row(
                    children: [
                      MetrolistArtwork(url: ctrl.track.art, size: 48, radius: 10),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              ctrl.loading
                                  ? ctrl.label('loading', 'Loading...')
                                  : (hasTrack
                                      ? ctrl.track.title
                                      : ctrl.label('now_playing', 'Now playing')),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                                color: cs.onSurface,
                              ),
                            ),
                            if (ctrl.track.artist.isNotEmpty)
                              Text(
                                ctrl.track.artist,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 12),
              // Center: Like + Previous + Morphing Play/Pause pill + Next
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (!compact && hasTrack) ...[
                    IconButton.filledTonal(
                      onPressed: () => ctrl.send('like'),
                      style: IconButton.styleFrom(
                        backgroundColor: ctrl.liked ? cs.primary : cs.secondaryContainer,
                        foregroundColor: ctrl.liked ? cs.onPrimary : cs.onSecondaryContainer,
                      ),
                      icon: Icon(
                        ctrl.liked ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                        size: 20,
                      ),
                      tooltip: ctrl.liked
                          ? ctrl.label('unlike', 'Unlike')
                          : ctrl.label('action_like', 'Like'),
                    ),
                    const SizedBox(width: 8),
                  ],
                  IconButton.filledTonal(
                    onPressed: () => ctrl.send('previous'),
                    style: IconButton.styleFrom(
                      backgroundColor: cs.surfaceContainerHigh,
                      foregroundColor: cs.onPrimaryContainer,
                    ),
                    icon: const Icon(Icons.skip_previous_rounded, size: 22),
                    tooltip: ctrl.label('previous', 'Previous'),
                  ),
                  const SizedBox(width: 8),
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 220),
                    curve: Curves.easeOutBack,
                    height: 44,
                    constraints: const BoxConstraints(minWidth: 112),
                    decoration: BoxDecoration(
                      color: cs.primaryContainer,
                      borderRadius: BorderRadius.circular(ctrl.playing ? 14 : 22),
                    ),
                    child: Material(
                      color: Colors.transparent,
                      child: InkWell(
                        borderRadius: BorderRadius.circular(ctrl.playing ? 14 : 22),
                        onTap: ctrl.togglePlay,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 22),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(
                                ctrl.playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
                                size: 22,
                                color: cs.onPrimaryContainer,
                              ),
                              const SizedBox(width: 6),
                              Text(
                                ctrl.playing
                                    ? ctrl.label('pause', 'Pause')
                                    : ctrl.label('play', 'Play'),
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                  color: cs.onPrimaryContainer,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filledTonal(
                    onPressed: () => ctrl.send('next'),
                    style: IconButton.styleFrom(
                      backgroundColor: cs.surfaceContainerHigh,
                      foregroundColor: cs.onPrimaryContainer,
                    ),
                    icon: const Icon(Icons.skip_next_rounded, size: 22),
                    tooltip: ctrl.label('next', 'Next'),
                  ),
                ],
              ),
              const SizedBox(width: 12),
              // Right: Connected segmented cluster [Queue | Lyrics | Shuffle | Repeat | Volume]
              Expanded(
                child: Align(
                  alignment: Alignment.centerRight,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      ConnectedSegmentButton(
                        icon: Icons.queue_music_rounded,
                        tooltip: ctrl.label('queue', 'Queue'),
                        active: isQueue,
                        position: 0,
                        onTap: () => ctrl.toggleSheet('queue', compact: compact),
                      ),
                      const SizedBox(width: 3),
                      ConnectedSegmentButton(
                        icon: Icons.lyrics_rounded,
                        tooltip: ctrl.label('lyrics', 'Lyrics'),
                        active: isLyrics,
                        position: 1,
                        onTap: () => ctrl.toggleSheet('lyrics', compact: compact),
                      ),
                      const SizedBox(width: 3),
                      ConnectedSegmentButton(
                        icon: Icons.shuffle_rounded,
                        tooltip: ctrl.label('shuffle', 'Shuffle'),
                        active: ctrl.shuffle,
                        position: 1,
                        onTap: () => ctrl.send('shuffle'),
                      ),
                      const SizedBox(width: 3),
                      ConnectedSegmentButton(
                        icon: ctrl.repeat == 'ONE'
                            ? Icons.repeat_one_rounded
                            : Icons.repeat_rounded,
                        tooltip: ctrl.label('repeat', 'Repeat'),
                        active: ctrl.repeat != 'OFF',
                        position: 1,
                        onTap: () => ctrl.send('repeat'),
                      ),
                      const SizedBox(width: 3),
                      _VolumePopoverButton(ctrl: ctrl),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _VolumePopoverButton extends StatelessWidget {
  const _VolumePopoverButton({required this.ctrl});
  final MetrolistController ctrl;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return MenuAnchor(
      alignmentOffset: const Offset(-180, -76),
      style: MenuStyle(
        backgroundColor: WidgetStatePropertyAll(cs.surface),
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        ),
        padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 14, vertical: 10)),
      ),
      menuChildren: [
        AnimatedBuilder(
          animation: ctrl,
          builder: (context, _) => SizedBox(
            width: 220,
            child: Row(
              children: [
                IconButton(
                  onPressed: ctrl.toggleMute,
                  icon: Icon(
                    ctrl.volume == 0 ? Icons.volume_off_rounded : Icons.volume_up_rounded,
                    size: 20,
                  ),
                ),
                Expanded(
                  child: ExpressiveSeekBar(
                    value: ctrl.volume,
                    onChanged: ctrl.setVolume,
                  ),
                ),
                SizedBox(
                  width: 36,
                  child: Text(
                    '${(ctrl.volume * 100).round()}%',
                    textAlign: TextAlign.end,
                    style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
      builder: (context, menuCtrl, _) => ConnectedSegmentButton(
        icon: ctrl.volume == 0 ? Icons.volume_off_rounded : Icons.volume_up_rounded,
        tooltip: ctrl.label('volume', 'Volume'),
        active: menuCtrl.isOpen || ctrl.volume == 0,
        position: 2,
        onTap: () => menuCtrl.isOpen ? menuCtrl.close() : menuCtrl.open(),
      ),
    );
  }
}
