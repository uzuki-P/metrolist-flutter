import 'package:flutter/material.dart';
import 'package:metrolist_flutter/models/models.dart';
import 'package:metrolist_flutter/services/backend_ipc.dart';
import 'package:metrolist_flutter/ui/widgets.dart';

class NowPlayingView extends StatelessWidget {
  const NowPlayingView({super.key, required this.ctrl, required this.compact});
  final MetrolistController ctrl;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final artSize = compact ? 230.0 : 340.0;
    final isQueue = ctrl.route == 'queue' || ctrl.sideSheet == 'queue';
    final isLyrics = ctrl.route == 'lyrics' || ctrl.sideSheet == 'lyrics';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        IconButton.filledTonal(
          onPressed: ctrl.goBack,
          icon: const Icon(Icons.arrow_back_rounded),
          tooltip: ctrl.label('back', 'Back'),
        ),
        Expanded(
          child: Center(
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                MetrolistArtwork(url: ctrl.track.art, size: artSize, radius: 20),
                const SizedBox(width: 36),
                Flexible(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 460),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    ctrl.track.title,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 24,
                                      fontWeight: FontWeight.bold,
                                      color: cs.onSurface,
                                    ),
                                  ),
                                  if (ctrl.track.artist.isNotEmpty)
                                    Text(
                                      ctrl.track.artist,
                                      style: TextStyle(fontSize: 15, color: cs.onSurfaceVariant),
                                    ),
                                ],
                              ),
                            ),
                            IconButton.filledTonal(
                              onPressed: () => ctrl.send('like'),
                              style: IconButton.styleFrom(
                                backgroundColor: ctrl.liked ? cs.primary : cs.secondaryContainer,
                                foregroundColor: ctrl.liked ? cs.onPrimary : cs.onSecondaryContainer,
                              ),
                              icon: Icon(
                                ctrl.liked ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),
                        ExpressiveSeekBar(
                          value: ctrl.seekFraction,
                          onChangeStart: () => ctrl.draggingSeek = true,
                          onChanged: ctrl.previewSeekFraction,
                          onChangeEnd: (v) {
                            ctrl.draggingSeek = false;
                            ctrl.seekToFraction(v);
                          },
                        ),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              formatClock((ctrl.durationMs * ctrl.seekFraction).round()),
                              style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
                            ),
                            Text(
                              formatClock(ctrl.durationMs),
                              style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),
                        Row(
                          children: [
                            SizedBox(
                              width: 76,
                              height: 52,
                              child: FilledButton.tonal(
                                onPressed: () => ctrl.send('previous'),
                                child: const Icon(Icons.skip_previous_rounded, size: 24),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: SizedBox(
                                height: 52,
                                child: FilledButton.icon(
                                  onPressed: ctrl.togglePlay,
                                  icon: Icon(
                                    ctrl.playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
                                  ),
                                  label: Text(ctrl.playing ? 'Pause' : 'Play'),
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            SizedBox(
                              width: 76,
                              height: 52,
                              child: FilledButton.tonal(
                                onPressed: () => ctrl.send('next'),
                                child: const Icon(Icons.skip_next_rounded, size: 24),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),
                        Row(
                          children: [
                            ConnectedSegmentButton(
                              icon: Icons.queue_music_rounded,
                              tooltip: 'Queue',
                              active: isQueue,
                              position: 0,
                              onTap: () => ctrl.toggleSheet('queue', compact: compact),
                            ),
                            const SizedBox(width: 3),
                            ConnectedSegmentButton(
                              icon: Icons.lyrics_rounded,
                              tooltip: 'Lyrics',
                              active: isLyrics,
                              position: 1,
                              onTap: () => ctrl.toggleSheet('lyrics', compact: compact),
                            ),
                            const SizedBox(width: 3),
                            ConnectedSegmentButton(
                              icon: Icons.shuffle_rounded,
                              tooltip: 'Shuffle',
                              active: ctrl.shuffle,
                              position: 1,
                              onTap: () => ctrl.send('shuffle'),
                            ),
                            const SizedBox(width: 3),
                            ConnectedSegmentButton(
                              icon: ctrl.repeat == 'ONE'
                                  ? Icons.repeat_one_rounded
                                  : Icons.repeat_rounded,
                              tooltip: 'Repeat',
                              active: ctrl.repeat != 'OFF',
                              position: 2,
                              onTap: () => ctrl.send('repeat'),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
