import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:metrolist_flutter/models/models.dart';
import 'package:metrolist_flutter/services/backend_ipc.dart';
import 'package:metrolist_flutter/ui/motion.dart';
import 'package:metrolist_flutter/ui/now_playing_view.dart' show TrackLink;
import 'package:metrolist_flutter/ui/sleep_timer_dialog.dart';
import 'package:metrolist_flutter/ui/speed_dialog.dart';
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

    return LayoutBuilder(
      builder: (context, constraints) {
        final w = constraints.maxWidth.isFinite
            ? constraints.maxWidth
            : MediaQuery.sizeOf(context).width;
        final isCompact = w < 600.0;
        final isMedium = w >= 600.0 && w < 960.0;
        final isWide = w >= 960.0;
        final horizontalPad = isWide ? 24.0 : 16.0;
        final sectionGap = isWide ? 16.0 : 10.0;

        return Container(
          padding: EdgeInsets.fromLTRB(horizontalPad, 4, horizontalPad, 12),
          color: cs.surfaceContainer,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Progress row with wavy expressive seek bar
              RepaintBoundary(
                child: ListenableBuilder(
                  listenable: ctrl.progress,
                  builder: (context, _) => Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(
                        children: [
                          SizedBox(
                            width: isCompact ? 36 : 42,
                            child: Text(
                              formatClock(
                                (ctrl.durationMs * ctrl.seekFraction).round(),
                              ),
                              style: TextStyle(
                                fontSize: 12,
                                color: cs.onSurfaceVariant,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: ExpressiveSeekBar(
                              value: ctrl.seekFraction,
                              isPlaying: ctrl.playing,
                              thickness: ctrl.trackThickness,
                              wavy: ctrl.prefs.wavySeek && hasTrack,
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
                            width: isCompact ? 36 : 42,
                            child: Text(
                              formatClock(ctrl.durationMs),
                              textAlign: TextAlign.end,
                              style: TextStyle(
                                fontSize: 12,
                                color: cs.onSurfaceVariant,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 6),
              if (isCompact)
                _buildCompactRow(
                  context,
                  cs: cs,
                  hasTrack: hasTrack,
                  isQueue: isQueue,
                  isLyrics: isLyrics,
                )
              else
                _buildStandardRow(
                  context,
                  cs: cs,
                  width: w,
                  hasTrack: hasTrack,
                  isMedium: isMedium,
                  isWide: isWide,
                  sectionGap: sectionGap,
                  isQueue: isQueue,
                  isLyrics: isLyrics,
                ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildCompactRow(
    BuildContext context, {
    required ColorScheme cs,
    required bool hasTrack,
    required bool isQueue,
    required bool isLyrics,
  }) {
    final reduced = MetrolistMotion.isReducedMotion(context);

    return SizedBox(
      height: 52,
      child: Row(
        children: [
          Expanded(
            child: _TrackInfoCluster(
              ctrl: ctrl,
              artSize: 44,
              artRadius: 8,
              compactTypography: true,
              hasTrack: hasTrack,
            ),
          ),
          const SizedBox(width: 8),
          if (hasTrack) ...[
            _AnimatedLikeButton(
              liked: ctrl.liked,
              size: 36,
              iconSize: 18,
              tooltip: ctrl.liked
                  ? ctrl.label('unlike', 'Unlike')
                  : ctrl.label('action_like', 'Like'),
              onTap: () => ctrl.send('like'),
            ),
            const SizedBox(width: 8),
          ],
          // Compact circular morphing play/pause button
          _CompactPlayButton(
            playing: ctrl.playing,
            loading: ctrl.loading,
            tooltip: ctrl.playing
                ? ctrl.label('pause', 'Pause')
                : ctrl.label('play', 'Play'),
            reduced: reduced,
            onTap: ctrl.togglePlay,
          ),
          const SizedBox(width: 8),
          _CompactMoreMenuButton(
            ctrl: ctrl,
            isQueue: isQueue,
            isLyrics: isLyrics,
            compactShell: compact,
          ),
        ],
      ),
    );
  }

  Widget _buildStandardRow(
    BuildContext context, {
    required ColorScheme cs,
    required double width,
    required bool hasTrack,
    required bool isMedium,
    required bool isWide,
    required double sectionGap,
    required bool isQueue,
    required bool isLyrics,
  }) {
    final controlsHeight = isWide ? 48.0 : 44.0;
    final controlsMaxWidth = isWide ? 280.0 : 210.0;
    final useCompactRightCluster = width < 780.0;

    return SizedBox(
      height: 56,
      child: Row(
        children: [
          // Left: Track info + wide-mode like button
          Expanded(
            child: Row(
              children: [
                Expanded(
                  child: _TrackInfoCluster(
                    ctrl: ctrl,
                    artSize: 48,
                    artRadius: 10,
                    compactTypography: false,
                    hasTrack: hasTrack,
                  ),
                ),
                if (isWide && hasTrack) ...[
                  const SizedBox(width: 10),
                  _AnimatedLikeButton(
                    liked: ctrl.liked,
                    size: 38,
                    iconSize: 19,
                    tooltip: ctrl.liked
                        ? ctrl.label('unlike', 'Unlike')
                        : ctrl.label('action_like', 'Like'),
                    onTap: () => ctrl.send('like'),
                  ),
                ],
              ],
            ),
          ),
          SizedBox(width: sectionGap),
          // Center: v14 weight-shifting ExpressivePlayerControls
          ExpressivePlayerControls(
            playing: ctrl.playing,
            loading: ctrl.loading,
            playLabel: ctrl.label('play', 'Play'),
            pauseLabel: ctrl.label('pause', 'Pause'),
            previousTooltip: ctrl.label('previous', 'Previous'),
            nextTooltip: ctrl.label('next', 'Next'),
            onPrevious: () => ctrl.send('previous'),
            onTogglePlay: ctrl.togglePlay,
            onNext: () => ctrl.send('next'),
            buttonHeight: controlsHeight,
            showLabels: isWide,
            maxWidth: controlsMaxWidth,
            sideContainerColor: cs.surfaceContainerHighest,
            sideContentColor: cs.onSurfaceVariant,
            centerContainerColor: cs.primaryContainer,
            centerContentColor: cs.onPrimaryContainer,
          ),
          SizedBox(width: sectionGap),
          // Right: Connected segmented cluster with graceful medium overflow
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
                  if (!useCompactRightCluster) ...[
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
                    _VolumePopoverButton(ctrl: ctrl, position: 1),
                    if (isWide) ...[
                      const SizedBox(width: 3),
                      ConnectedSegmentButton(
                        icon: ctrl.fullscreen
                            ? Icons.fullscreen_exit_rounded
                            : Icons.fullscreen_rounded,
                        tooltip: _fullscreenLabel(ctrl),
                        active: ctrl.fullscreen,
                        position: 1,
                        onTap: ctrl.toggleFullscreen,
                      ),
                    ],
                  ] else ...[
                    const SizedBox(width: 3),
                    _VolumePopoverButton(ctrl: ctrl, position: 1),
                  ],
                  const SizedBox(width: 3),
                  _OverflowClusterMenu(
                    ctrl: ctrl,
                    hasTrack: hasTrack,
                    compactCluster: useCompactRightCluster,
                    showFullscreen: !isWide,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

String _fullscreenLabel(MetrolistController ctrl) => ctrl.fullscreen
    ? ctrl.label('exit_fullscreen', 'Exit fullscreen')
    : ctrl.label('fullscreen', 'Fullscreen');

Widget _fullscreenItem(MetrolistController ctrl) => MenuItemButton(
  leadingIcon: Icon(
    ctrl.fullscreen ? Icons.fullscreen_exit_rounded : Icons.fullscreen_rounded,
    size: 18,
  ),
  onPressed: ctrl.toggleFullscreen,
  child: Text(_fullscreenLabel(ctrl)),
);

bool _showSleep(MetrolistController ctrl) =>
    sleepTimerAvailable(ctrl.sleepTimer.value);

bool _showSpeed(MetrolistController ctrl) => ctrl.advanced.isNotEmpty;

/// [context] must outlive the menu that holds these items.
List<Widget> _playbackItems(BuildContext context, MetrolistController ctrl) => [
  if (ctrl.castAvailable)
    MenuItemButton(
      leadingIcon: const Icon(Icons.cast_rounded, size: 18),
      onPressed: () => ctrl.send('castDialog'),
      child: const Text('Cast'),
    ),
  if (ctrl.hasDesktopSettings)
    MenuItemButton(
      leadingIcon: const Icon(Icons.picture_in_picture_alt_rounded, size: 18),
      onPressed: () => ctrl.send('miniplayer'),
      child: const Text('Toggle miniplayer'),
    ),
  if (_showSleep(ctrl))
    ValueListenableBuilder<SleepTimerState>(
      valueListenable: ctrl.sleepTimer,
      builder: (_, state, _) => MenuItemButton(
        leadingIcon: Icon(
          state.active ? Icons.bedtime_rounded : Icons.bedtime_outlined,
          size: 18,
        ),
        onPressed: () => showSleepTimerDialog(context, ctrl),
        child: Text(sleepTimerStatus(ctrl, state)),
      ),
    ),
  if (_showSpeed(ctrl))
    MenuItemButton(
      leadingIcon: const Icon(Icons.speed_rounded, size: 18),
      onPressed: () => showSpeedDialog(context, ctrl),
      child: const Text('Speed and pitch'),
    ),
];

/// [context] must outlive the menu that holds this item.
Widget _songOptionsItem(BuildContext context, MetrolistController ctrl) =>
    MenuItemButton(
      leadingIcon: const Icon(Icons.more_vert_rounded, size: 18),
      onPressed: () {
        final box = context.findRenderObject();
        if (box is RenderBox && box.hasSize) {
          showSongContextMenu(
            context,
            box.localToGlobal(box.size.center(Offset.zero)),
            ctrl,
            ctrl.track,
          );
        }
      },
      child: Text(ctrl.label('song_options', 'Song options')),
    );

class _TrackInfoCluster extends StatefulWidget {
  const _TrackInfoCluster({
    required this.ctrl,
    required this.artSize,
    required this.artRadius,
    required this.compactTypography,
    required this.hasTrack,
  });

  final MetrolistController ctrl;
  final double artSize;
  final double artRadius;
  final bool compactTypography;
  final bool hasTrack;

  @override
  State<_TrackInfoCluster> createState() => _TrackInfoClusterState();
}

class _TrackInfoClusterState extends State<_TrackInfoCluster> {
  bool _artHovered = false;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final reduced = MetrolistMotion.isReducedMotion(context);
    final c = widget.ctrl;
    final titleText = c.reconnecting
        ? 'Reconnecting…'
        : c.loading
        ? c.label('loading', 'Loading...')
        : (widget.hasTrack
              ? c.track.title
              : c.label('now_playing', 'Now playing'));
    final trackIdentity =
        '${c.track.id}:${c.track.title}:${c.loading}:${c.reconnecting}';

    final cluster = Row(
      children: [
        // Artwork with v14 hover expand scrim + arrow
        MouseRegion(
          cursor: widget.hasTrack
              ? SystemMouseCursors.click
              : SystemMouseCursors.basic,
          onEnter: (_) => setState(() => _artHovered = true),
          onExit: (_) => setState(() => _artHovered = false),
          child: GestureDetector(
            onTap: widget.hasTrack
                ? () => c.open(
                    'now_playing',
                    c.label('now_playing', 'Now playing'),
                  )
                : null,
            child: Tooltip(
              message: widget.hasTrack
                  ? c.label('expand', 'Open Now Playing')
                  : '',
              child: ClipRRect(
                borderRadius: BorderRadius.circular(widget.artRadius),
                child: SizedBox(
                  width: widget.artSize,
                  height: widget.artSize,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      MetrolistArtwork(
                        url: c.track.art,
                        size: widget.artSize,
                        radius: widget.artRadius,
                        animateChange: true,
                      ),
                      if (widget.hasTrack)
                        AnimatedOpacity(
                          opacity: _artHovered ? 1.0 : 0.0,
                          duration: MetrolistMotion.duration(
                            context,
                            MetrolistMotion.fastEffectsOut,
                          ),
                          curve: MetrolistMotion.fastEffectsCurve,
                          child: Container(
                            color: Colors.black.withValues(alpha: 0.56),
                            alignment: Alignment.center,
                            child: const Icon(
                              Icons.keyboard_arrow_up_rounded,
                              color: Colors.white,
                              size: 22,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: widget.hasTrack
                ? () => c.open(
                    'now_playing',
                    c.label('now_playing', 'Now playing'),
                  )
                : null,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 2, horizontal: 2),
              child: AnimatedSwitcher(
                duration: MetrolistMotion.duration(
                  context,
                  MetrolistMotion.fastEffectsIn,
                ),
                switchInCurve: MetrolistMotion.fastEffectsCurve,
                switchOutCurve: MetrolistMotion.fastEffectsCurve,
                layoutBuilder: (currentChild, previousChildren) => Stack(
                  alignment: Alignment.centerLeft,
                  children: [
                    ...previousChildren,
                    if (currentChild != null) currentChild,
                  ],
                ),
                transitionBuilder: (child, anim) {
                  if (reduced) return child;
                  return FadeTransition(opacity: anim, child: child);
                },
                child: Column(
                  key: ValueKey<String>(trackIdentity),
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      titleText,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: widget.compactTypography ? 13.5 : 14.5,
                        fontWeight: FontWeight.w600,
                        color: cs.onSurface,
                      ),
                    ),
                    if (c.track.artist.isNotEmpty)
                      TrackLink(
                        text: c.track.artist,
                        onTap: c.track.artistId.isEmpty
                            ? null
                            : () => openSongArtist(context, c, c.track),
                        style: TextStyle(
                          fontSize: widget.compactTypography ? 11.5 : 12.5,
                          color: cs.onSurfaceVariant,
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
    if (!widget.hasTrack) return cluster;
    return MediaMenuTarget(
      open: (pos) => showSongContextMenu(context, pos, c, c.track),
      child: cluster,
    );
  }
}

class _AnimatedLikeButton extends StatefulWidget {
  const _AnimatedLikeButton({
    required this.liked,
    required this.size,
    required this.iconSize,
    required this.tooltip,
    required this.onTap,
  });

  final bool liked;
  final double size;
  final double iconSize;
  final String tooltip;
  final VoidCallback onTap;

  @override
  State<_AnimatedLikeButton> createState() => _AnimatedLikeButtonState();
}

class _AnimatedLikeButtonState extends State<_AnimatedLikeButton> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final reduced = MetrolistMotion.isReducedMotion(context);
    final radius = widget.liked ? 12.0 : widget.size / 2.0;

    return Tooltip(
      message: widget.tooltip,
      child: AnimatedScale(
        scale: (!reduced && _pressed) ? 0.90 : 1.0,
        duration: MetrolistMotion.duration(
          context,
          MetrolistMotion.pressDuration,
        ),
        curve: MetrolistMotion.curve(context, MetrolistMotion.pressSpring),
        child: AnimatedContainer(
          duration: MetrolistMotion.duration(
            context,
            MetrolistMotion.fastEffectsIn,
          ),
          curve: MetrolistMotion.curve(
            context,
            MetrolistMotion.fastEffectsCurve,
          ),
          width: widget.size,
          height: widget.size,
          decoration: BoxDecoration(
            color: widget.liked ? cs.primary : cs.secondaryContainer,
            borderRadius: BorderRadius.circular(radius),
          ),
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              borderRadius: BorderRadius.circular(radius),
              onTap: widget.onTap,
              onHighlightChanged: (v) {
                if (_pressed != v) setState(() => _pressed = v);
              },
              child: Center(
                child: AnimatedSwitcher(
                  duration: MetrolistMotion.duration(
                    context,
                    MetrolistMotion.fastEffectsIn,
                  ),
                  transitionBuilder: (child, anim) {
                    if (reduced) return child;
                    return ScaleTransition(
                      scale: Tween<double>(begin: 0.72, end: 1.0).animate(
                        CurvedAnimation(
                          parent: anim,
                          curve: MetrolistMotion.pressSpring,
                        ),
                      ),
                      child: FadeTransition(opacity: anim, child: child),
                    );
                  },
                  child: Icon(
                    widget.liked
                        ? Icons.favorite_rounded
                        : Icons.favorite_border_rounded,
                    key: ValueKey<bool>(widget.liked),
                    size: widget.iconSize,
                    color: widget.liked
                        ? cs.onPrimary
                        : cs.onSecondaryContainer,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _CompactPlayButton extends StatefulWidget {
  const _CompactPlayButton({
    required this.playing,
    required this.loading,
    required this.tooltip,
    required this.reduced,
    required this.onTap,
  });

  final bool playing;
  final bool loading;
  final String tooltip;
  final bool reduced;
  final VoidCallback onTap;

  @override
  State<_CompactPlayButton> createState() => _CompactPlayButtonState();
}

class _CompactPlayButtonState extends State<_CompactPlayButton> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final radius = _pressed && !widget.reduced
        ? 8.0
        : (widget.playing ? 12.0 : 18.0);

    return Tooltip(
      message: widget.tooltip,
      child: AnimatedScale(
        scale: (!widget.reduced && _pressed) ? 0.92 : 1.0,
        duration: MetrolistMotion.duration(
          context,
          MetrolistMotion.pressDuration,
        ),
        curve: MetrolistMotion.curve(context, MetrolistMotion.pressSpring),
        child: AnimatedContainer(
          duration: MetrolistMotion.duration(
            context,
            MetrolistMotion.fastEffectsIn,
          ),
          curve: MetrolistMotion.curve(
            context,
            MetrolistMotion.spatialStandard,
          ),
          width: 38,
          height: 38,
          decoration: BoxDecoration(
            color: cs.primaryContainer,
            borderRadius: BorderRadius.circular(radius),
          ),
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              borderRadius: BorderRadius.circular(radius),
              onTap: widget.onTap,
              onHighlightChanged: (v) {
                if (_pressed != v) setState(() => _pressed = v);
              },
              child: Center(
                child: widget.loading
                    ? SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.2,
                          color: cs.onPrimaryContainer,
                        ),
                      )
                    : AnimatedSwitcher(
                        duration: MetrolistMotion.duration(
                          context,
                          MetrolistMotion.fastEffectsIn,
                        ),
                        child: Icon(
                          widget.playing
                              ? Icons.pause_rounded
                              : Icons.play_arrow_rounded,
                          key: ValueKey<bool>(widget.playing),
                          size: 21,
                          color: cs.onPrimaryContainer,
                        ),
                      ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Compact player overflow button matching v14 Player.kt rotating chevron.
class _CompactMoreMenuButton extends StatelessWidget {
  const _CompactMoreMenuButton({
    required this.ctrl,
    required this.isQueue,
    required this.isLyrics,
    required this.compactShell,
  });

  final MetrolistController ctrl;
  final bool isQueue;
  final bool isLyrics;
  final bool compactShell;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<SleepTimerState>(
    valueListenable: ctrl.sleepTimer,
    builder: (context, _, _) => _menu(context),
  );

  Widget _menu(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final reduced = MetrolistMotion.isReducedMotion(context);

    // Menu rows are 48 tall; keep the whole menu above the docked player.
    final rows =
        (ctrl.track.id.isNotEmpty ? 9 : 8) +
        (ctrl.castAvailable ? 1 : 0) +
        (ctrl.hasDesktopSettings ? 1 : 0) +
        (_showSleep(ctrl) ? 1 : 0) +
        (_showSpeed(ctrl) ? 1 : 0);

    return MenuAnchor(
      alignmentOffset: Offset(-168, -(rows * 48.0 + 8 + 12 + 40)),
      style: MenuStyle(
        backgroundColor: WidgetStatePropertyAll(cs.surface),
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        ),
        padding: const WidgetStatePropertyAll(
          EdgeInsets.symmetric(vertical: 6),
        ),
      ),
      menuChildren: [
        MenuItemButton(
          leadingIcon: const Icon(Icons.skip_previous_rounded, size: 18),
          onPressed: () => ctrl.send('previous'),
          child: Text(ctrl.label('previous', 'Previous')),
        ),
        MenuItemButton(
          leadingIcon: const Icon(Icons.skip_next_rounded, size: 18),
          onPressed: () => ctrl.send('next'),
          child: Text(ctrl.label('next', 'Next')),
        ),
        const Divider(height: 8),
        MenuItemButton(
          leadingIcon: Icon(
            Icons.queue_music_rounded,
            size: 18,
            color: isQueue ? cs.primary : null,
          ),
          onPressed: () => ctrl.toggleSheet('queue', compact: compactShell),
          child: Text(ctrl.label('queue', 'Queue')),
        ),
        MenuItemButton(
          leadingIcon: Icon(
            Icons.lyrics_rounded,
            size: 18,
            color: isLyrics ? cs.primary : null,
          ),
          onPressed: () => ctrl.toggleSheet('lyrics', compact: compactShell),
          child: Text(ctrl.label('lyrics', 'Lyrics')),
        ),
        MenuItemButton(
          leadingIcon: Icon(
            Icons.shuffle_rounded,
            size: 18,
            color: ctrl.shuffle ? cs.primary : null,
          ),
          onPressed: () => ctrl.send('shuffle'),
          child: Text(ctrl.label('shuffle', 'Shuffle')),
        ),
        MenuItemButton(
          leadingIcon: Icon(
            ctrl.repeat == 'ONE'
                ? Icons.repeat_one_rounded
                : Icons.repeat_rounded,
            size: 18,
            color: ctrl.repeat != 'OFF' ? cs.primary : null,
          ),
          onPressed: () => ctrl.send('repeat'),
          child: Text(ctrl.label('repeat', 'Repeat')),
        ),
        MenuItemButton(
          leadingIcon: Icon(
            ctrl.volume == 0
                ? Icons.volume_off_rounded
                : Icons.volume_up_rounded,
            size: 18,
          ),
          onPressed: ctrl.toggleMute,
          child: Text(
            ctrl.volume == 0
                ? 'Unmute'
                : 'Mute (${(ctrl.volume * 100).round()}%)',
          ),
        ),
        _fullscreenItem(ctrl),
        ..._playbackItems(context, ctrl),
        if (ctrl.track.id.isNotEmpty) _songOptionsItem(context, ctrl),
      ],
      builder: (context, menuCtrl, _) {
        final expanded = menuCtrl.isOpen;
        return Tooltip(
          message: ctrl.label('more', 'More controls'),
          child: AnimatedContainer(
            duration: MetrolistMotion.duration(
              context,
              MetrolistMotion.pressDuration,
            ),
            curve: MetrolistMotion.curve(
              context,
              MetrolistMotion.fastEffectsCurve,
            ),
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: expanded ? cs.primaryContainer : cs.secondaryContainer,
              shape: BoxShape.circle,
            ),
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                customBorder: const CircleBorder(),
                onTap: () => expanded ? menuCtrl.close() : menuCtrl.open(),
                child: Center(
                  child: AnimatedRotation(
                    turns: expanded ? 0.5 : 0.0,
                    duration: reduced
                        ? Duration.zero
                        : MetrolistMotion.pressDuration,
                    curve: MetrolistMotion.curve(
                      context,
                      MetrolistMotion.pressSpring,
                    ),
                    child: Icon(
                      Icons.keyboard_arrow_up_rounded,
                      size: 20,
                      color: expanded
                          ? cs.onPrimaryContainer
                          : cs.onSecondaryContainer,
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _OverflowClusterMenu extends StatelessWidget {
  const _OverflowClusterMenu({
    required this.ctrl,
    required this.hasTrack,
    required this.compactCluster,
    required this.showFullscreen,
  });

  final MetrolistController ctrl;
  final bool hasTrack;
  final bool compactCluster;
  final bool showFullscreen;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<SleepTimerState>(
    valueListenable: ctrl.sleepTimer,
    builder: (context, _, _) => _menu(context),
  );

  Widget _menu(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final rows =
        (compactCluster ? (hasTrack ? 3 : 2) : 0) +
        (showFullscreen ? 1 : 0) +
        (hasTrack ? 1 : 0) +
        (ctrl.castAvailable ? 1 : 0) +
        (ctrl.hasDesktopSettings ? 1 : 0) +
        (_showSleep(ctrl) ? 1 : 0) +
        (_showSpeed(ctrl) ? 1 : 0);
    return MenuAnchor(
      alignmentOffset: Offset(-140, -(rows * 48.0 + 12 + 40)),
      style: MenuStyle(
        backgroundColor: WidgetStatePropertyAll(cs.surface),
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        ),
        padding: const WidgetStatePropertyAll(
          EdgeInsets.symmetric(vertical: 6),
        ),
      ),
      menuChildren: [
        if (compactCluster && hasTrack)
          MenuItemButton(
            leadingIcon: Icon(
              ctrl.liked
                  ? Icons.favorite_rounded
                  : Icons.favorite_border_rounded,
              size: 18,
              color: ctrl.liked ? cs.primary : null,
            ),
            onPressed: () => ctrl.send('like'),
            child: Text(
              ctrl.liked
                  ? ctrl.label('unlike', 'Unlike')
                  : ctrl.label('action_like', 'Like'),
            ),
          ),
        if (compactCluster) ...[
          MenuItemButton(
            leadingIcon: Icon(
              Icons.shuffle_rounded,
              size: 18,
              color: ctrl.shuffle ? cs.primary : null,
            ),
            onPressed: () => ctrl.send('shuffle'),
            child: Text(ctrl.label('shuffle', 'Shuffle')),
          ),
          MenuItemButton(
            leadingIcon: Icon(
              ctrl.repeat == 'ONE'
                  ? Icons.repeat_one_rounded
                  : Icons.repeat_rounded,
              size: 18,
              color: ctrl.repeat != 'OFF' ? cs.primary : null,
            ),
            onPressed: () => ctrl.send('repeat'),
            child: Text(ctrl.label('repeat', 'Repeat')),
          ),
        ],
        if (showFullscreen) _fullscreenItem(ctrl),
        ..._playbackItems(context, ctrl),
        if (hasTrack) _songOptionsItem(context, ctrl),
      ],
      builder: (context, menuCtrl, _) => ConnectedSegmentButton(
        icon: Icons.more_horiz_rounded,
        tooltip: ctrl.label('more', 'More'),
        active:
            menuCtrl.isOpen ||
            ctrl.sleepTimer.value.active ||
            (compactCluster && (ctrl.shuffle || ctrl.repeat != 'OFF')),
        position: 2,
        onTap: () => menuCtrl.isOpen ? menuCtrl.close() : menuCtrl.open(),
      ),
    );
  }
}

class _VolumePopoverButton extends StatelessWidget {
  const _VolumePopoverButton({required this.ctrl, required this.position});

  final MetrolistController ctrl;
  final int position;

  IconData _volumeIcon(double volume) {
    if (volume <= 0.0) return Icons.volume_off_rounded;
    if (volume <= 0.55) return Icons.volume_down_rounded;
    return Icons.volume_up_rounded;
  }

  void _onPointerSignal(PointerSignalEvent event) {
    if (event is PointerScrollEvent && event.scrollDelta.dy != 0) {
      final step = event.scrollDelta.dy > 0 ? -0.05 : 0.05;
      ctrl.setVolume((ctrl.volume + step).clamp(0.0, 1.0));
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Listener(
      onPointerSignal: _onPointerSignal,
      child: MenuAnchor(
        alignmentOffset: const Offset(-180, -76),
        style: MenuStyle(
          backgroundColor: WidgetStatePropertyAll(cs.surface),
          shape: WidgetStatePropertyAll(
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
          ),
          padding: const WidgetStatePropertyAll(
            EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          ),
        ),
        menuChildren: [
          AnimatedBuilder(
            animation: ctrl,
            builder: (context, _) => Listener(
              onPointerSignal: _onPointerSignal,
              child: SizedBox(
                width: 224,
                child: Row(
                  children: [
                    IconButton(
                      onPressed: ctrl.toggleMute,
                      icon: Icon(_volumeIcon(ctrl.volume), size: 20),
                      tooltip: ctrl.volume == 0 ? 'Unmute' : 'Mute',
                    ),
                    Expanded(
                      child: ExpressiveSeekBar(
                        value: ctrl.volume,
                        onChanged: ctrl.setVolume,
                      ),
                    ),
                    SizedBox(
                      width: 38,
                      child: Text(
                        '${(ctrl.volume * 100).round()}%',
                        textAlign: TextAlign.end,
                        style: TextStyle(
                          fontSize: 12,
                          color: cs.onSurfaceVariant,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
        builder: (context, menuCtrl, _) => ConnectedSegmentButton(
          icon: _volumeIcon(ctrl.volume),
          tooltip:
              '${ctrl.label('volume', 'Volume')} (${(ctrl.volume * 100).round()}%)',
          active: menuCtrl.isOpen || ctrl.volume == 0,
          position: position,
          onTap: () => menuCtrl.isOpen ? menuCtrl.close() : menuCtrl.open(),
        ),
      ),
    );
  }
}
