import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:metrolist_flutter/models/models.dart';
import 'package:metrolist_flutter/services/backend_ipc.dart';
import 'package:metrolist_flutter/ui/motion.dart';
import 'package:metrolist_flutter/ui/queue_panel.dart';
import 'package:metrolist_flutter/ui/sleep_timer_dialog.dart';
import 'package:metrolist_flutter/ui/speed_dialog.dart';
import 'package:metrolist_flutter/ui/widgets.dart';

class NowPlayingView extends StatefulWidget {
  const NowPlayingView({super.key, required this.ctrl, required this.compact});

  final MetrolistController ctrl;
  final bool compact;

  @override
  State<NowPlayingView> createState() => _NowPlayingViewState();
}

class _NowPlayingViewState extends State<NowPlayingView>
    with SingleTickerProviderStateMixin {
  late final AnimationController _wideLyricsCtrl;
  late final CurvedAnimation _wideLyricsAnim;

  bool get _lyricsOpen => widget.ctrl.sideSheet == 'lyrics';
  bool get _paneOpen => _lyricsOpen || widget.ctrl.sideSheet == 'queue';

  // Kept while the pane animates closed, when sideSheet is already empty.
  String _lastPane = 'lyrics';

  List<LyricLine> get _activeLyrics => widget.ctrl.sheetLyrics.isNotEmpty
      ? widget.ctrl.sheetLyrics
      : widget.ctrl.lyrics;

  @override
  void initState() {
    super.initState();
    _wideLyricsCtrl = AnimationController(
      vsync: this,
      duration: MetrolistMotion.wideLyricsDuration,
      value: _paneOpen ? 1.0 : 0.0,
    );
    _wideLyricsAnim = CurvedAnimation(
      parent: _wideLyricsCtrl,
      curve: MetrolistMotion.wideLyricsCurve,
      reverseCurve: MetrolistMotion.wideLyricsCurve.flipped,
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncLyricsAnimation();
  }

  @override
  void didUpdateWidget(covariant NowPlayingView oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncLyricsAnimation();
  }

  void _syncLyricsAnimation() {
    if (_paneOpen) _lastPane = widget.ctrl.sideSheet;
    final target = _paneOpen ? 1.0 : 0.0;
    if (_wideLyricsCtrl.value == target && !_wideLyricsCtrl.isAnimating) return;
    final reduced = MetrolistMotion.isReducedMotion(context);
    if (reduced) {
      _wideLyricsCtrl.value = target;
    } else if (_paneOpen) {
      _wideLyricsCtrl.forward();
    } else {
      _wideLyricsCtrl.reverse();
    }
  }

  @override
  void dispose() {
    _wideLyricsAnim.dispose();
    _wideLyricsCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.ctrl;
    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    if (_paneOpen) _lastPane = c.sideSheet;

    return AnimatedContainer(
      duration: MetrolistMotion.duration(
        context,
        const Duration(milliseconds: 500),
      ),
      curve: MetrolistMotion.fastEffectsCurve,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        gradient: RadialGradient(
          center: const Alignment(-0.45, -0.35),
          radius: 1.35,
          colors: [
            cs.primaryContainer.withValues(alpha: isDark ? 0.28 : 0.34),
            cs.secondaryContainer.withValues(alpha: isDark ? 0.14 : 0.18),
            cs.surface.withValues(alpha: 0.0),
          ],
        ),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final maxW = constraints.maxWidth;
          final maxH = constraints.maxHeight;
          final isWide = AdaptiveLayoutMetrics.isWideNowPlaying(maxW, maxH);

          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _buildTopBar(context),
              const SizedBox(height: 8),
              Expanded(
                child: AnimatedSwitcher(
                  duration: MetrolistMotion.duration(
                    context,
                    MetrolistMotion.routeTransitionDuration,
                  ),
                  layoutBuilder: (currentChild, previousChildren) => Stack(
                    fit: StackFit.expand,
                    children: [...previousChildren, ?currentChild],
                  ),
                  child: KeyedSubtree(
                    key: ValueKey<bool>(isWide),
                    child: isWide
                        ? _buildWideLayout(context, maxW, maxH - 56.0)
                        : _buildStackedLayout(context, maxW, maxH - 56.0),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildTopBar(BuildContext context) {
    final c = widget.ctrl;
    final cs = Theme.of(context).colorScheme;
    final track = c.track;

    return Row(
      children: [
        IconButton.filledTonal(
          onPressed: c.goBack,
          icon: const Icon(Icons.arrow_back_rounded),
          tooltip: c.label('back', 'Back'),
        ),
        Expanded(
          child: Center(
            child: track.album.isEmpty
                ? null
                : TrackLink(
                    text: track.album,
                    onTap: track.albumId.isEmpty
                        ? null
                        : () => c.open('album ${track.albumId}', track.album),
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                      color: cs.onSurfaceVariant,
                    ),
                  ),
          ),
        ),
        if (c.sideSheet == 'lyrics') LyricsToolsButton(ctrl: c),
        SleepTimerButton(ctrl: c),
        if (c.advanced.isNotEmpty)
          IconButton(
            onPressed: () => showSpeedDialog(context, c),
            icon: const Icon(Icons.speed_rounded),
            tooltip: 'Speed and pitch',
          ),
        IconButton(
          onPressed: c.toggleCaption,
          isSelected: c.showCaption,
          icon: const Icon(Icons.subtitles_off_outlined),
          selectedIcon: const Icon(Icons.subtitles_rounded),
          tooltip: c.showCaption
              ? c.label('hide_artwork_lyrics', 'Hide lyrics on artwork')
              : c.label('show_artwork_lyrics', 'Show lyrics on artwork'),
        ),
        IconButton(
          onPressed: c.toggleFullscreen,
          icon: Icon(
            c.fullscreen
                ? Icons.fullscreen_exit_rounded
                : Icons.fullscreen_rounded,
          ),
          tooltip: c.fullscreen
              ? c.label('exit_fullscreen', 'Exit fullscreen')
              : c.label('fullscreen', 'Fullscreen'),
        ),
        if (track.id.isNotEmpty)
          MenuOverflow(
            open: (pos) => showSongContextMenu(context, pos, c, c.track),
          ),
      ],
    );
  }

  /// Queue or synced lyrics, shown beside or below the player.
  Widget _buildPane(BuildContext context, {required bool stacked}) {
    final c = widget.ctrl;
    if (_lastPane == 'queue') {
      return Material(
        key: const ValueKey<String>('queue'),
        type: MaterialType.transparency,
        child: QueuePanel(ctrl: c),
      );
    }
    final reduced = MetrolistMotion.isReducedMotion(context);
    return ValueListenableBuilder<int>(
      valueListenable: c.activeLyric,
      builder: (_, index, _) => SyncedLyricsList(
        progress: c.progress,
        position: () => c.positionMs,
        onShare: c.hasDesktopSettings ? c.shareLyrics : null,
        key: const ValueKey<String>('lyrics'),
        neutral: c.neutralLyrics,
        autoScroll: c.lyricsAutoScroll,
        tapSeek: c.tapSeek,
        textAlign: c.lyricsAlign,
        lineSpacing: c.lyricsSpacing,
        lines: _activeLyrics,
        activeIndex: index,
        waiting: c.sheetLyricsWaiting,
        trackKey: '${c.track.id}:${c.track.key}',
        loadingLabel: c.label('loading', 'Loading...'),
        emptyLabel: c.label('lyrics_not_found', 'Lyrics not found'),
        autoScrollLabel: c.label('lyrics_auto_scroll', 'Auto-scroll'),
        onSeek: (ms) => c.send('seek $ms'),
        compact: stacked,
        textScale: (stacked ? (reduced ? 1.0 : 1.05) : 1.22) * c.lyricsScale,
      ),
    );
  }

  /// Two-pane landscape layout matching v14 WidePlayerLayout in FullscreenContentLayout.kt.
  ///
  /// When lyrics open, the artwork scales down and glides over to the right pane
  /// above the controls while full synced lyrics fade and slide in on the left pane.
  Widget _buildWideLayout(BuildContext context, double maxW, double availH) {
    final c = widget.ctrl;
    final reduced = MetrolistMotion.isReducedMotion(context);
    final safeH = math.max(240.0, availH);
    final horizontalPad = (maxW * 0.05).clamp(16.0, 96.0);
    final paneGap = (maxW * 0.04).clamp(24.0, 64.0);
    final contentW = math.max(360.0, maxW - horizontalPad * 2.0);
    final paneW = math.max(220.0, (contentW - paneGap) / 2.0);
    final controlsW = math.min(paneW, 480.0);
    const controlsEstH = 276.0;
    const controlsGap = 20.0;

    final closedArt = math
        .min(paneW, math.min(safeH - 16.0, 440.0))
        .clamp(150.0, 440.0);
    final openArt = math
        .min(
          paneW,
          math.min(
            (safeH - controlsEstH - controlsGap - 12.0).clamp(110.0, 290.0),
            280.0,
          ),
        )
        .clamp(110.0, 280.0);

    final leftCenterX = horizontalPad + paneW / 2.0;
    final rightCenterX = horizontalPad + paneW + paneGap + paneW / 2.0;
    final openStackH = openArt + controlsGap + controlsEstH;
    final openTopY = ((safeH - openStackH) / 2.0).clamp(0.0, safeH);
    final closedControlsY = ((safeH - controlsEstH) / 2.0).clamp(0.0, safeH);

    return AnimatedBuilder(
      animation: _wideLyricsAnim,
      builder: (context, _) {
        final progress = reduced
            ? (_paneOpen ? 1.0 : 0.0)
            : _wideLyricsAnim.value.clamp(0.0, 1.0);
        final liftT = (progress / 0.55).clamp(0.0, 1.0);
        final horizontalT = ((progress - 0.55) / 0.45).clamp(0.0, 1.0);

        final artSize = lerpDouble(closedArt, openArt, liftT)!;
        final queue = _lastPane == 'queue';
        final stackCenter = queue ? leftCenterX : rightCenterX;
        final artCenterX = lerpDouble(leftCenterX, stackCenter, horizontalT)!;
        final controlsCenter = lerpDouble(rightCenterX, stackCenter, liftT)!;
        final artTopY = lerpDouble((safeH - artSize) / 2.0, openTopY, liftT)!;
        final controlsTopY = lerpDouble(
          closedControlsY,
          openTopY + openArt + controlsGap,
          liftT,
        )!;
        final captionAlpha = (1.0 - progress * 2.5).clamp(0.0, 1.0);

        return Stack(
          clipBehavior: Clip.none,
          children: [
            if (_paneOpen || progress > 0.001)
              Positioned(
                left: queue ? rightCenterX - paneW / 2 : horizontalPad,
                top: 0,
                width: paneW,
                height: safeH,
                child: IgnorePointer(
                  ignoring: !_paneOpen || progress < 0.9,
                  child: Opacity(
                    opacity: progress,
                    child: Transform.translate(
                      offset: Offset(
                        reduced
                            ? 0.0
                            : (queue ? paneW : -paneW) *
                                  0.14 *
                                  (1.0 - progress),
                        0.0,
                      ),
                      child: AnimatedSwitcher(
                        duration: MetrolistMotion.duration(
                          context,
                          MetrolistMotion.fastEffectsIn,
                        ),
                        child: _buildPane(context, stacked: false),
                      ),
                    ),
                  ),
                ),
              ),

            // Gliding artwork with active-lyric overlay when lyrics are collapsed
            Positioned(
              left: artCenterX - artSize / 2.0,
              top: artTopY,
              width: artSize,
              height: artSize,
              child: _NowPlayingArtworkCard(
                ctrl: c,
                artUrl: c.track.art,
                size: artSize,
                radius: lerpDouble(22.0, 16.0, liftT)!,
                lines: _activeLyrics,
                captionAlpha: c.showCaption ? captionAlpha : 0,
              ),
            ),

            Positioned(
              left: controlsCenter - controlsW / 2.0,
              top: controlsTopY,
              width: controlsW,
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: math.max(180.0, safeH - controlsTopY),
                ),
                child: SingleChildScrollView(
                  child: _NowPlayingControls(
                    ctrl: c,
                    isWide: true,
                    compactControls: controlsW < 340.0,
                    lyricsOpen: _lyricsOpen,
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  /// Stacked portrait / narrow layout matching v14 PlayerCoreContent & FullscreenContentLayout.
  Widget _buildStackedLayout(BuildContext context, double maxW, double availH) {
    final c = widget.ctrl;
    final scale = AdaptiveLayoutMetrics.fullscreenPlayerScale(
      maxW,
      availH + 56.0,
    );
    final maxControlsW = math.min(maxW - 16.0, math.max(300.0, 560.0 * scale));
    final baseArt = math
        .min(maxControlsW, math.min(availH * 0.44, 360.0))
        .clamp(150.0, 360.0);
    // Keep the pane above the controls so it starts in the visible viewport.
    final paneHeight = (availH - 284.0).clamp(240.0, 480.0);

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(8, 4, 8, 20),
      child: Center(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: maxControlsW),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              AnimatedSwitcher(
                duration: MetrolistMotion.duration(
                  context,
                  MetrolistMotion.sidePaneEnterDuration,
                ),
                switchInCurve: MetrolistMotion.emphasizedDecelerate,
                child: _paneOpen
                    ? SizedBox(
                        key: ValueKey(c.sideSheet),
                        height: paneHeight,
                        child: _buildPane(context, stacked: true),
                      )
                    : _NowPlayingArtworkCard(
                        ctrl: c,
                        artUrl: c.track.art,
                        size: baseArt,
                        radius: 20,
                        lines: _activeLyrics,
                        captionAlpha: c.showCaption ? 1 : 0,
                      ),
              ),
              SizedBox(height: 18.0 * scale.clamp(0.7, 1.0)),
              _NowPlayingControls(
                ctrl: c,
                isWide: false,
                compactControls: maxControlsW < 340.0,
                lyricsOpen: _lyricsOpen,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Artist or album name that navigates when the engine supplied an id.
class TrackLink extends StatelessWidget {
  const TrackLink({
    super.key,
    required this.text,
    required this.style,
    this.onTap,
  });

  final String text;
  final TextStyle style;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final label = Text(
      text,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: style,
    );
    if (onTap == null) return label;
    return InkWell(
      borderRadius: BorderRadius.circular(6),
      onTap: onTap,
      child: label,
    );
  }
}

class _NowPlayingArtworkCard extends StatelessWidget {
  const _NowPlayingArtworkCard({
    required this.artUrl,
    required this.size,
    required this.radius,
    required this.lines,
    required this.captionAlpha,
    required this.ctrl,
  });

  final String artUrl;
  final double size;
  final double radius;
  final List<LyricLine> lines;
  final double captionAlpha;
  final MetrolistController ctrl;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final card = DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(radius),
        boxShadow: [
          BoxShadow(
            color: cs.shadow.withValues(alpha: 0.22),
            blurRadius: 28,
            offset: const Offset(0, 12),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: SizedBox(
          width: size,
          height: size,
          child: Stack(
            fit: StackFit.expand,
            children: [
              MetrolistArtwork(
                url: artUrl,
                size: size,
                radius: radius,
                animateChange: true,
              ),
              if (captionAlpha > 0.01)
                Align(
                  alignment: ctrl.captionTop
                      ? Alignment.topCenter
                      : Alignment.bottomCenter,
                  child: Opacity(
                    opacity: captionAlpha,
                    child: ValueListenableBuilder<int>(
                      valueListenable: ctrl.activeLyric,
                      builder: (_, index, _) => ActiveLyricCaption(
                        lines: lines,
                        activeIndex: index,
                        overArtwork: true,
                        top: ctrl.captionTop,
                        textAlign: ctrl.captionAlign,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
    if (ctrl.track.id.isEmpty) return card;
    return MediaMenuTarget(
      open: (pos) => showSongContextMenu(context, pos, ctrl, ctrl.track),
      child: card,
    );
  }
}

class _NowPlayingControls extends StatelessWidget {
  const _NowPlayingControls({
    required this.ctrl,
    required this.isWide,
    required this.compactControls,
    required this.lyricsOpen,
  });

  final MetrolistController ctrl;
  final bool isWide;
  final bool compactControls;
  final bool lyricsOpen;

  IconData _volumeIcon(double volume) {
    if (volume <= 0.0) return Icons.volume_off_rounded;
    if (volume <= 0.55) return Icons.volume_down_rounded;
    return Icons.volume_up_rounded;
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final reduced = MetrolistMotion.isReducedMotion(context);
    final isQueue = ctrl.route == 'queue' || ctrl.sideSheet == 'queue';
    final trackIdentity =
        '${ctrl.track.id}:${ctrl.track.title}:${ctrl.track.artist}';

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Track title + artist + like toggle
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(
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
                      ctrl.track.title.isNotEmpty
                          ? ctrl.track.title
                          : ctrl.label('now_playing', 'Now playing'),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: isWide ? 24 : 21,
                        fontWeight: FontWeight.w700,
                        height: 1.2,
                        color: cs.onSurface,
                      ),
                    ),
                    if (ctrl.track.artist.isNotEmpty) ...[
                      const SizedBox(height: 3),
                      TrackLink(
                        text: ctrl.track.artist,
                        onTap: ctrl.track.artistId.isEmpty
                            ? null
                            : () => openSongArtist(context, ctrl, ctrl.track),
                        style: TextStyle(
                          fontSize: isWide ? 15 : 14,
                          color: cs.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(width: 12),
            ConnectedSegmentButton(
              icon: ctrl.liked
                  ? Icons.favorite_rounded
                  : Icons.favorite_border_rounded,
              tooltip: ctrl.liked
                  ? ctrl.label('unlike', 'Unlike')
                  : ctrl.label('action_like', 'Like'),
              active: ctrl.liked,
              position: 3,
              height: 40,
              width: 44,
              iconSize: 20,
              onTap: () => ctrl.send('like'),
            ),
          ],
        ),
        const SizedBox(height: 14),
        // Expressive wavy seek bar
        RepaintBoundary(
          child: ListenableBuilder(
            listenable: ctrl.progress,
            builder: (context, _) => Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ExpressiveSeekBar(
                  value: ctrl.seekFraction,
                  isPlaying: ctrl.playing,
                  thickness: ctrl.trackThickness,
                  wavy: ctrl.prefs.wavySeek && ctrl.track.id.isNotEmpty,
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
                      formatClock(
                        (ctrl.durationMs * ctrl.seekFraction).round(),
                      ),
                      style: TextStyle(
                        fontSize: 12,
                        color: cs.onSurfaceVariant,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                    Text(
                      formatClock(ctrl.durationMs),
                      style: TextStyle(
                        fontSize: 12,
                        color: cs.onSurfaceVariant,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        // Expressive transport row matching v14 PlayerTransportControls
        Center(
          child: ExpressivePlayerControls(
            playing: ctrl.playing,
            loading: ctrl.loading,
            playLabel: ctrl.label('play', 'Play'),
            pauseLabel: ctrl.label('pause', 'Pause'),
            previousTooltip: ctrl.label('previous', 'Previous'),
            nextTooltip: ctrl.label('next', 'Next'),
            onPrevious: () => ctrl.send('previous'),
            onTogglePlay: ctrl.togglePlay,
            onNext: () => ctrl.send('next'),
            buttonHeight: isWide ? 60.0 : 54.0,
            showLabels: !compactControls,
            maxWidth: isWide ? 480.0 : 420.0,
            sideContainerColor: cs.secondaryContainer,
            sideContentColor: cs.onSecondaryContainer,
            centerContainerColor: cs.primary,
            centerContentColor: cs.onPrimary,
          ),
        ),
        const SizedBox(height: 16),
        // Secondary connected cluster + volume scroll/popover
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            ConnectedSegmentButton(
              icon: Icons.queue_music_rounded,
              tooltip: ctrl.label('queue', 'Queue'),
              active: isQueue,
              position: 0,
              height: 40,
              width: 46,
              iconSize: 20,
              onTap: () => ctrl.toggleSheet('queue', compact: false),
            ),
            const SizedBox(width: 3),
            ConnectedSegmentButton(
              icon: Icons.lyrics_rounded,
              tooltip: ctrl.label('lyrics', 'Lyrics'),
              active: lyricsOpen,
              position: 1,
              height: 40,
              width: 46,
              iconSize: 20,
              onTap: () => ctrl.toggleSheet('lyrics', compact: false),
            ),
            const SizedBox(width: 3),
            ConnectedSegmentButton(
              icon: Icons.shuffle_rounded,
              tooltip: ctrl.label('shuffle', 'Shuffle'),
              active: ctrl.shuffle,
              position: 1,
              height: 40,
              width: 46,
              iconSize: 20,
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
              height: 40,
              width: 46,
              iconSize: 20,
              onTap: () => ctrl.send('repeat'),
            ),
            const SizedBox(width: 3),
            _NowPlayingVolumeButton(ctrl: ctrl, icon: _volumeIcon(ctrl.volume)),
          ],
        ),
      ],
    );
  }
}

class _NowPlayingVolumeButton extends StatelessWidget {
  const _NowPlayingVolumeButton({required this.ctrl, required this.icon});

  final MetrolistController ctrl;
  final IconData icon;

  void _handleScroll(PointerSignalEvent event) {
    if (event is PointerScrollEvent && event.scrollDelta.dy != 0) {
      final step = event.scrollDelta.dy > 0 ? -0.05 : 0.05;
      ctrl.setVolume((ctrl.volume + step).clamp(0.0, 1.0));
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Listener(
      onPointerSignal: _handleScroll,
      child: MenuAnchor(
        alignmentOffset: const Offset(-170, -76),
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
              onPointerSignal: _handleScroll,
              child: SizedBox(
                width: 220,
                child: Row(
                  children: [
                    IconButton(
                      onPressed: ctrl.toggleMute,
                      icon: Icon(icon, size: 20),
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
          icon: icon,
          tooltip:
              '${ctrl.label('volume', 'Volume')} (${(ctrl.volume * 100).round()}%)',
          active: menuCtrl.isOpen || ctrl.volume == 0,
          position: 2,
          height: 40,
          width: 46,
          iconSize: 20,
          onTap: () => menuCtrl.isOpen ? menuCtrl.close() : menuCtrl.open(),
        ),
      ),
    );
  }
}
