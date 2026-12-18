import 'dart:math';

import 'package:flutter/material.dart';
import 'package:metrolist_flutter/ui/collection_menu.dart';
import 'package:flutter/services.dart';
import 'package:metrolist_flutter/models/models.dart';
import 'package:metrolist_flutter/ui/motion.dart';
import 'package:metrolist_flutter/ui/playlist_controls.dart';
import 'package:metrolist_flutter/ui/playlist_editor.dart';
import 'package:metrolist_flutter/services/backend_ipc.dart';
import 'package:metrolist_flutter/services/library_prefs.dart';
import 'package:metrolist_flutter/ui/phase4_header.dart';
import 'package:metrolist_flutter/ui/widgets.dart';

part 'shelf_actions.dart';

class HomeBrowseView extends StatelessWidget {
  const HomeBrowseView({super.key, required this.ctrl, required this.compact});

  final MetrolistController ctrl;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final reducedMotion = MetrolistMotion.isReducedMotion(context);
    final p = ctrl.page;
    if (p == null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              ctrl.status.isNotEmpty ? ctrl.status : 'Loading...',
              style: TextStyle(color: cs.onSurfaceVariant),
            ),
            if (!ctrl.pageLoading)
              TextButton.icon(
                onPressed: ctrl.refresh,
                icon: const Icon(Icons.refresh),
                label: const Text('Retry'),
              ),
          ],
        ),
      );
    }

    final shelves = p.shelves;
    final shelvesKey =
        '${ctrl.route}|${p.selected}|${shelves.map((s) => '${s.title}:${s.items.length}').join(',')}';

    if (ctrl.route.startsWith('search ') && p.selected >= 0) {
      return _FilteredSearch(ctrl: ctrl, page: p);
    }
    final moreHome = ctrl.route.split(' ').first == 'home' && p.hasMore;
    final moreBrowse =
        ctrl.route.startsWith('browse ') && ctrl.canLoadMoreBrowse;
    void loadMore() => moreBrowse ? ctrl.browseMore() : ctrl.loadMoreHome();
    // As in v14, a Browse page holding only songs plays or shuffles them all.
    final items = [for (final sh in shelves) ...sh.items];
    final browseKeys =
        ctrl.route.startsWith('browse ') && items.every((c) => c.kind == 'song')
        ? items.where((c) => c.key >= 0).map((c) => c.key).join(',')
        : '';
    void playBrowse(String action) =>
        ctrl.send('collection ${ctrl.requestId} $action shelf $browseKeys');
    return NotificationListener<ScrollUpdateNotification>(
      onNotification: (n) {
        if ((moreHome || moreBrowse) &&
            !ctrl.pageLoading &&
            ctrl.status.isEmpty &&
            n.depth == 0 &&
            n.metrics.axis == Axis.vertical &&
            n.metrics.extentAfter < 360 &&
            (n.scrollDelta ?? 0) > 0) {
          loadMore();
        }
        return false;
      },
      child: ListView(
        key: PageStorageKey('shelves-${ctrl.route}'),
        padding: const EdgeInsets.only(bottom: 24),
        children: [
          if (ctrl.route.startsWith('artist ')) ...[
            _withCardMenu(
              context,
              ctrl,
              CardItem(
                kind: 'artist',
                id: ctrl.route.substring(7),
                title: p.title,
                artist: p.subtitle,
                art: p.art,
              ),
              _DetailHeaderCard(
                page: p,
                onPlay: ctrl.songs.isNotEmpty
                    ? () => ctrl.playSong(ctrl.songs.first)
                    : null,
                onShuffle: ctrl.songs.isNotEmpty
                    ? () => ctrl.send('shuffleAll ${ctrl.requestId}')
                    : null,
              ),
            ),
            Phase4Header(ctrl: ctrl),
            const SizedBox(height: 16),
          ],
          if (p.chips.isNotEmpty) ...[
            _ChipRow(ctrl: ctrl, page: p, height: 32),
            const SizedBox(height: 10),
          ],
          // Revalidation progress indicator matching v14 HomeRevalidationIndicator
          AnimatedSize(
            duration: reducedMotion
                ? Duration.zero
                : MetrolistMotion.fastSpatialDuration,
            curve: MetrolistMotion.fastSpatialCurve,
            alignment: Alignment.topCenter,
            child: AnimatedOpacity(
              duration: reducedMotion
                  ? Duration.zero
                  : MetrolistMotion.defaultEffectsDuration,
              curve: MetrolistMotion.defaultEffectsCurve,
              opacity: ctrl.pageLoading ? 1.0 : 0.0,
              child: ctrl.pageLoading
                  ? Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: const LinearProgressIndicator(minHeight: 3),
                      ),
                    )
                  : const SizedBox.shrink(),
            ),
          ),
          if (p.chips.isNotEmpty && !ctrl.pageLoading)
            const SizedBox(height: 20),
          if (browseKeys.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 16),
              child: Row(
                children: [
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: () => playBrowse('play'),
                      icon: const Icon(Icons.play_arrow_rounded),
                      label: const Text('Play all'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: FilledButton.tonalIcon(
                      onPressed: () => playBrowse('shuffle'),
                      icon: const Icon(Icons.shuffle_rounded),
                      label: const Text('Shuffle'),
                    ),
                  ),
                ],
              ),
            ),
          AnimatedSwitcher(
            duration: reducedMotion
                ? Duration.zero
                : MetrolistMotion.defaultSpatialDuration,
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
              final scale = Tween<double>(begin: 0.96, end: 1.0).animate(
                CurvedAnimation(
                  parent: animation,
                  curve: MetrolistMotion.defaultSpatialCurve,
                ),
              );
              return FadeTransition(
                opacity: fade,
                child: ScaleTransition(
                  scale: scale,
                  alignment: Alignment.topCenter,
                  child: child,
                ),
              );
            },
            child: Column(
              key: ValueKey(shelvesKey),
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final sh in shelves)
                  if (sh.items.isNotEmpty) ...[
                    if (ctrl.route.startsWith('search ') &&
                        sh.title.isNotEmpty) ...[
                      _ShelfHeading(ctrl: ctrl, shelf: sh),
                      const SizedBox(height: 12),
                      for (final item in sh.items)
                        _ResultRow(
                          ctrl: ctrl,
                          item: item,
                          featured:
                              sh.title.toLowerCase().startsWith('top result') &&
                              !compact,
                        ),
                    ] else if (ctrl.route.startsWith('search '))
                      Material(
                        borderRadius: BorderRadius.circular(24),
                        color: cs.surfaceContainerHigh,
                        clipBehavior: Clip.antiAlias,
                        child: Column(
                          children: [
                            for (final item in sh.items)
                              _ResultRow(ctrl: ctrl, item: item),
                          ],
                        ),
                      )
                    else
                      _ShelfSection(shelf: sh, ctrl: ctrl, compact: compact),
                    const SizedBox(height: 20),
                  ],
                if (ctrl.status.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Text(
                      ctrl.status,
                      style: TextStyle(color: cs.onSurfaceVariant),
                    ),
                  ),
              ],
            ),
          ),
          if (moreHome || moreBrowse)
            Center(
              child: TextButton(
                onPressed: ctrl.pageLoading ? null : loadMore,
                child: Text(
                  ctrl.pageLoading
                      ? 'Loading…'
                      : ctrl.status.isEmpty
                      ? 'Load more'
                      : 'Retry',
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _ExpressiveFilterChip extends StatefulWidget {
  const _ExpressiveFilterChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  State<_ExpressiveFilterChip> createState() => _ExpressiveFilterChipState();
}

class _ExpressiveFilterChipState extends State<_ExpressiveFilterChip> {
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
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              child: Center(
                child: AnimatedDefaultTextStyle(
                  duration: reducedMotion
                      ? Duration.zero
                      : MetrolistMotion.fastEffectsDuration,
                  curve: MetrolistMotion.fastFadeCurve,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: widget.selected
                        ? FontWeight.w600
                        : FontWeight.w500,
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

class _ShelfSection extends StatelessWidget {
  const _ShelfSection({
    required this.shelf,
    required this.ctrl,
    required this.compact,
  });

  final Shelf shelf;
  final MetrolistController ctrl;
  final bool compact;

  bool get _isSpeedDial =>
      shelf.style == 'SPEED_DIAL' ||
      shelf.title.toLowerCase().contains('speed dial');

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (shelf.title.isNotEmpty) ...[
          Row(
            children: [
              Expanded(
                child: _ShelfHeading(ctrl: ctrl, shelf: shelf),
              ),
            ],
          ),
          SizedBox(height: _isSpeedDial ? 16 : 12),
        ],
        if (_isSpeedDial)
          _SpeedDialSection(shelf: shelf, ctrl: ctrl, compact: compact)
        else
          _buildCarousel(context, cs),
      ],
    );
  }

  Widget _buildCarousel(BuildContext context, ColorScheme cs) {
    final cardW = compact ? 142.0 : 162.0;
    final artSize = cardW - 20;
    return SizedBox(
      height: artSize + 74,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: shelf.items.length,
        separatorBuilder: (_, __) => const SizedBox(width: 12),
        itemBuilder: (context, i) {
          final c = shelf.items[i];
          final isArtist = c.kind == 'artist';
          final isCurrent = c.id.isNotEmpty && c.id == ctrl.track.id;
          return _withCardMenu(
            context,
            ctrl,
            c,
            _InteractiveCarouselCard(
              item: c,
              width: cardW,
              artSize: artSize,
              isArtist: isArtist,
              isCurrent: isCurrent,
              onTap: () => ctrl.playCard(c),
            ),
          );
        },
      ),
    );
  }
}

class _ExpressiveActionPill extends StatefulWidget {
  const _ExpressiveActionPill({required this.onTap, required this.child});
  final VoidCallback onTap;
  final Widget child;

  @override
  State<_ExpressiveActionPill> createState() => _ExpressiveActionPillState();
}

class _ExpressiveActionPillState extends State<_ExpressiveActionPill> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final reducedMotion = MetrolistMotion.isReducedMotion(context);
    final radius = _pressed ? 8.0 : 16.0;
    return AnimatedScale(
      scale: _pressed ? 0.92 : 1.0,
      duration: reducedMotion
          ? Duration.zero
          : MetrolistMotion.fastSpatialDuration,
      curve: MetrolistMotion.fastSpatialCurve,
      child: AnimatedContainer(
        duration: reducedMotion
            ? Duration.zero
            : MetrolistMotion.fastSpatialDuration,
        curve: MetrolistMotion.fastSpatialCurve,
        width: 40,
        height: 32,
        decoration: BoxDecoration(
          color: cs.primary,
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
            child: Center(child: widget.child),
          ),
        ),
      ),
    );
  }
}

/// Speed Dial grid implementing Metrolist+ v14 SpeedDialRollMotion:
/// 360-degree spin + squash/stretch + cookie-4 shape morph + target tile pulse.
class _SpeedDialSection extends StatefulWidget {
  const _SpeedDialSection({
    required this.shelf,
    required this.ctrl,
    required this.compact,
  });

  final Shelf shelf;
  final MetrolistController ctrl;
  final bool compact;

  @override
  State<_SpeedDialSection> createState() => _SpeedDialSectionState();
}

class _SpeedDialSectionState extends State<_SpeedDialSection>
    with TickerProviderStateMixin, _ShelfPaging<_SpeedDialSection> {
  final Random _rng = Random();
  late final AnimationController _rollCtrl;
  late final AnimationController _highlightCtrl;
  int _diceFace = 5;
  bool _rolling = false;
  int? _highlightedIndex;
  bool get _surprisePinned => widget.ctrl.surprisePinned;
  void _toggleSurprisePin() {
    setState(() => widget.ctrl.surprisePinned = !_surprisePinned);
    widget.ctrl.send('surprisePin $_surprisePinned');
  }

  @override
  void initState() {
    super.initState();
    _rollCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 420),
    );
    _highlightCtrl = AnimationController(
      vsync: this,
      duration: MetrolistMotion.fastEffectsDuration,
    );
  }

  @override
  void dispose() {
    _rollCtrl.dispose();
    _highlightCtrl.dispose();
    super.dispose();
  }

  Future<void> _rollDice() async {
    if (_rolling || widget.shelf.items.isEmpty) return;
    final reducedMotion = MetrolistMotion.isReducedMotion(context);
    final pickedIdx = _rng.nextInt(widget.shelf.items.length);
    final chosen = widget.shelf.items[pickedIdx];

    if (reducedMotion) {
      setState(() {
        final candidates = [
          for (var f = 1; f <= 6; f++)
            if (f != _diceFace) f,
        ];
        _diceFace = candidates[_rng.nextInt(candidates.length)];
      });
      widget.ctrl.playCard(chosen);
      return;
    }

    setState(() => _rolling = true);
    try {
      _rollCtrl.value = 0.0;
      await _rollCtrl.animateTo(1.0, curve: MetrolistMotion.fastSpatialCurve);
      if (!mounted) return;
      final candidates = [
        for (var f = 1; f <= 6; f++)
          if (f != _diceFace) f,
      ];
      setState(() {
        _diceFace = candidates[_rng.nextInt(candidates.length)];
        _highlightedIndex = pickedIdx;
      });
      _highlightCtrl.value = 0.0;
      await _highlightCtrl.animateTo(1.0, curve: MetrolistMotion.fastFadeCurve);
      if (!mounted) return;
      await _highlightCtrl.animateTo(0.0, curve: MetrolistMotion.fastFadeCurve);
      if (!mounted) return;
      if (pickedIdx < widget.shelf.items.length) {
        widget.ctrl.playCard(widget.shelf.items[pickedIdx]);
      }
    } finally {
      if (mounted) {
        setState(() {
          _rolling = false;
          _highlightedIndex = null;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tileSize = widget.compact ? 136.0 : 170.0;
    const gap = 6.0;
    final total = widget.shelf.items.length + 1;

    return SizedBox(
      height: tileSize * 3 + gap * 2,
      child: Stack(
        alignment: Alignment.center,
        children: [
          NotificationListener<ScrollMetricsNotification>(
            onNotification: (n) => _update(n.metrics),
            child: NotificationListener<ScrollUpdateNotification>(
              onNotification: (n) => _update(n.metrics),
              child: GridView.builder(
                controller: _scroll,
                scrollDirection: Axis.horizontal,
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 3,
                  mainAxisSpacing: gap,
                  crossAxisSpacing: gap,
                  childAspectRatio: 1,
                ),
                itemCount: total,
                itemBuilder: (context, idx) {
                  if (idx == 0) {
                    return MediaMenuTarget(
                      open: (pos) => showMediaMenu(
                        context,
                        pos,
                        title: 'Surprise me',
                        subtitle: 'Speed dial',
                        art: '',
                        primary: [
                          (
                            icon: Icons.casino_rounded,
                            title: 'Roll dice',
                            run: _rollDice,
                          ),
                          (
                            icon: _surprisePinned
                                ? Icons.push_pin_outlined
                                : Icons.push_pin_rounded,
                            title: _surprisePinned
                                ? 'Unpin from Speed dial'
                                : 'Pin to Speed dial',
                            run: _toggleSurprisePin,
                          ),
                        ],
                        groups: [
                          [
                            (
                              icon: Icons.grid_view_rounded,
                              title: 'View all',
                              run: () => _openShelf(
                                context,
                                widget.ctrl,
                                widget.shelf,
                              ),
                            ),
                          ],
                        ],
                      ),
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          _SpeedDialDiceTile(
                            face: _diceFace,
                            rollAnimation: _rollCtrl,
                            onTap: _rollDice,
                          ),
                          if (_surprisePinned)
                            Positioned(
                              top: 8,
                              right: 8,
                              child: Icon(
                                Icons.push_pin_rounded,
                                size: 16,
                                color: cs.onSecondaryContainer,
                                semanticLabel: 'Surprise tile pinned',
                              ),
                            ),
                        ],
                      ),
                    );
                  }
                  final itemIdx = idx - 1;
                  final c = widget.shelf.items[itemIdx];
                  final isCurrent =
                      c.id.isNotEmpty && c.id == widget.ctrl.track.id;
                  return AnimatedBuilder(
                    animation: _highlightCtrl,
                    builder: (context, child) {
                      final highlight = _highlightedIndex == itemIdx
                          ? _highlightCtrl.value
                          : 0.0;
                      return _withCardMenu(
                        context,
                        widget.ctrl,
                        c,
                        _SpeedDialMediaTile(
                          item: c,
                          tileSize: tileSize,
                          isCurrent: isCurrent,
                          rollHighlight: highlight,
                          primaryColor: cs.primary,
                          onTap: () {
                            if (_rolling) {
                              _rollCtrl.stop();
                              _highlightCtrl.stop();
                              setState(() {
                                _rolling = false;
                                _highlightedIndex = null;
                              });
                            }
                            widget.ctrl.playCard(c);
                          },
                        ),
                      );
                    },
                  );
                },
              ),
            ),
          ),
          for (final direction in [-1, 1])
            if (direction < 0 ? _back : _forward)
              Positioned(
                left: direction < 0 ? 8 : null,
                right: direction > 0 ? 8 : null,
                child: IconButton.filledTonal(
                  tooltip: direction < 0
                      ? 'Scroll Speed dial left'
                      : 'Scroll Speed dial right',
                  onPressed: () => _page(direction),
                  icon: Icon(
                    direction < 0
                        ? Icons.chevron_left_rounded
                        : Icons.chevron_right_rounded,
                  ),
                ),
              ),
        ],
      ),
    );
  }
}

class _SpeedDialDiceTile extends StatelessWidget {
  const _SpeedDialDiceTile({
    required this.face,
    required this.rollAnimation,
    required this.onTap,
  });

  final int face;
  final Animation<double> rollAnimation;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final reducedMotion = MetrolistMotion.isReducedMotion(context);

    return AnimatedBuilder(
      animation: rollAnimation,
      builder: (context, child) {
        final p = rollAnimation.value.clamp(0.0, 1.0);
        final stretch = sin(p * 2 * pi);
        final rotation = p * 2 * pi;
        final scaleX = 1.0 + stretch * 0.18;
        final scaleY = 1.0 - stretch * 0.14;
        final morph = sin(p * pi).clamp(0.0, 1.0);

        return Tooltip(
          message: 'Play random from Speed dial',
          child: ClipPath(
            clipper: _DiceMorphClipper(morph: morph, baseRadius: 12.0),
            child: Material(
              color: cs.secondaryContainer,
              child: InkWell(
                onTap: onTap,
                child: Center(
                  child: Transform(
                    alignment: Alignment.center,
                    transform: Matrix4.identity()
                      ..rotateZ(rotation)
                      ..scaleByDouble(scaleX, scaleY, 1.0, 1.0),
                    child: AnimatedSwitcher(
                      duration: reducedMotion
                          ? Duration.zero
                          : MetrolistMotion.fastEffectsDuration,
                      switchInCurve: MetrolistMotion.fastFadeCurve,
                      switchOutCurve: MetrolistMotion.fastFadeCurve,
                      child: CustomPaint(
                        key: ValueKey(face),
                        size: Size.infinite,
                        painter: _DiceFacePainter(
                          face: face,
                          dotColor: cs.onSecondaryContainer,
                        ),
                      ),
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

/// Morphs a rounded rectangle toward a 4-lobed cookie silhouette during the dice roll.
class _DiceMorphClipper extends CustomClipper<Path> {
  const _DiceMorphClipper({required this.morph, required this.baseRadius});

  final double morph;
  final double baseRadius;

  @override
  Path getClip(Size size) {
    if (morph <= 0.001) {
      return Path()..addRRect(
        RRect.fromRectAndRadius(
          Offset.zero & size,
          Radius.circular(baseRadius),
        ),
      );
    }
    final cx = size.width / 2;
    final cy = size.height / 2;
    final rx = cx;
    final ry = cy;
    final path = Path();
    const steps = 64;
    for (var i = 0; i <= steps; i++) {
      final theta = (i / steps) * 2 * pi;
      final cosT = cos(theta);
      final sinT = sin(theta);
      // Rounded-square radius (superellipse approximation)
      final powN = 6.0;
      final sqDenom = pow(cosT.abs(), powN) + pow(sinT.abs(), powN);
      final rSquare = pow(sqDenom, -1.0 / powN).toDouble();
      // 4-sided scalloped cookie silhouette
      final rCookie = 0.84 + 0.14 * cos(4 * theta);
      final r = rSquare + (rCookie - rSquare) * morph;
      final x = cx + cosT * rx * r;
      final y = cy + sinT * ry * r;
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    path.close();
    return path;
  }

  @override
  bool shouldReclip(covariant _DiceMorphClipper old) =>
      old.morph != morph || old.baseRadius != baseRadius;
}

class _DiceFacePainter extends CustomPainter {
  const _DiceFacePainter({required this.face, required this.dotColor});

  final int face;
  final Color dotColor;

  static const _positions = <int, List<int>>{
    1: [4],
    2: [0, 8],
    3: [0, 4, 8],
    4: [0, 2, 6, 8],
    5: [0, 2, 4, 6, 8],
    6: [0, 2, 3, 5, 6, 8],
  };

  @override
  void paint(Canvas canvas, Size size) {
    final minDim = min(size.width, size.height);
    final dotRadius = minDim * (15.0 / 123.0) / 2.0;
    final spacing = minDim * (25.0 / 123.0);
    final center = Offset(size.width / 2, size.height / 2);
    final paint = Paint()..color = dotColor;
    final dots = _positions[face] ?? const [4];
    for (final index in dots) {
      final dx = (index % 3 - 1) * spacing;
      final dy = (index ~/ 3 - 1) * spacing;
      canvas.drawCircle(center + Offset(dx, dy), dotRadius, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _DiceFacePainter old) =>
      old.face != face || old.dotColor != dotColor;
}

class _SpeedDialMediaTile extends StatefulWidget {
  const _SpeedDialMediaTile({
    required this.item,
    required this.tileSize,
    required this.isCurrent,
    required this.rollHighlight,
    required this.primaryColor,
    required this.onTap,
  });

  final CardItem item;
  final double tileSize;
  final bool isCurrent;
  final double rollHighlight;
  final Color primaryColor;
  final VoidCallback onTap;

  @override
  State<_SpeedDialMediaTile> createState() => _SpeedDialMediaTileState();
}

class _SpeedDialMediaTileState extends State<_SpeedDialMediaTile> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final reducedMotion = MetrolistMotion.isReducedMotion(context);
    final radius = _pressed ? 6.0 : 10.0;
    final br = BorderRadius.circular(radius);

    return AnimatedScale(
      scale: _pressed ? 0.95 : 1.0,
      duration: reducedMotion
          ? Duration.zero
          : MetrolistMotion.fastSpatialDuration,
      curve: MetrolistMotion.fastSpatialCurve,
      child: AnimatedContainer(
        duration: reducedMotion
            ? Duration.zero
            : MetrolistMotion.fastSpatialDuration,
        curve: MetrolistMotion.fastSpatialCurve,
        decoration: BoxDecoration(borderRadius: br),
        clipBehavior: Clip.antiAlias,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: br,
            onHighlightChanged: (v) {
              if (_pressed != v) setState(() => _pressed = v);
            },
            onTap: widget.onTap,
            child: Stack(
              fit: StackFit.expand,
              children: [
                MetrolistArtwork(
                  url: widget.item.art,
                  size: widget.tileSize,
                  radius: radius,
                  circle: widget.item.kind == 'artist',
                ),
                Align(
                  alignment: Alignment.bottomCenter,
                  child: Container(
                    height: 44,
                    padding: const EdgeInsets.fromLTRB(9, 14, 9, 6),
                    decoration: const BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [Colors.transparent, Color(0xCC000000)],
                      ),
                    ),
                    alignment: Alignment.bottomLeft,
                    child: Text(
                      widget.item.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
                if (widget.isCurrent)
                  Positioned(
                    top: 6,
                    right: 6,
                    child: Container(
                      width: 24,
                      height: 24,
                      decoration: BoxDecoration(
                        color: widget.primaryColor,
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        Icons.graphic_eq_rounded,
                        size: 14,
                        color: Theme.of(context).colorScheme.onPrimary,
                      ),
                    ),
                  ),
                if (widget.rollHighlight > 0.0)
                  Positioned.fill(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: widget.primaryColor.withValues(
                          alpha: widget.rollHighlight * 0.2,
                        ),
                        borderRadius: br,
                        border: Border.all(
                          color: widget.primaryColor.withValues(
                            alpha: widget.rollHighlight,
                          ),
                          width: 3,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _InteractiveCarouselCard extends StatefulWidget {
  const _InteractiveCarouselCard({
    required this.item,
    required this.width,
    required this.artSize,
    required this.isArtist,
    required this.isCurrent,
    required this.onTap,
  });

  final CardItem item;
  final double width;
  final double artSize;
  final bool isArtist;
  final bool isCurrent;
  final VoidCallback onTap;

  @override
  State<_InteractiveCarouselCard> createState() =>
      _InteractiveCarouselCardState();
}

class _InteractiveCarouselCardState extends State<_InteractiveCarouselCard> {
  bool _pressed = false;
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final reducedMotion = MetrolistMotion.isReducedMotion(context);
    final radius = _pressed ? 14.0 : 18.0;
    final bg = widget.isCurrent
        ? cs.primaryContainer
        : (_pressed
              ? cs.surfaceContainerHighest
              : (_hovered ? cs.surfaceContainerHigh : cs.surfaceContainer));
    final titleColor = widget.isCurrent ? cs.onPrimaryContainer : cs.onSurface;
    final subColor = widget.isCurrent
        ? cs.onPrimaryContainer
        : cs.onSurfaceVariant;

    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: AnimatedScale(
        scale: _pressed ? 0.96 : 1.0,
        duration: reducedMotion
            ? Duration.zero
            : MetrolistMotion.fastSpatialDuration,
        curve: MetrolistMotion.fastSpatialCurve,
        child: AnimatedContainer(
          duration: reducedMotion
              ? Duration.zero
              : MetrolistMotion.fastEffectsDuration,
          curve: MetrolistMotion.fastFadeCurve,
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
              child: SizedBox(
                width: widget.width,
                child: Padding(
                  padding: const EdgeInsets.all(10),
                  child: Column(
                    crossAxisAlignment: widget.isArtist
                        ? CrossAxisAlignment.center
                        : CrossAxisAlignment.start,
                    children: [
                      MetrolistArtwork(
                        url: widget.item.art,
                        size: widget.artSize,
                        radius: 12,
                        circle: widget.isArtist,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        widget.item.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: widget.isArtist
                            ? TextAlign.center
                            : TextAlign.start,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: titleColor,
                        ),
                      ),
                      if (widget.item.artist.isNotEmpty)
                        Text(
                          widget.item.artist,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: widget.isArtist
                              ? TextAlign.center
                              : TextAlign.start,
                          style: TextStyle(fontSize: 12, color: subColor),
                        ),
                    ],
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

class _DetailHeaderCard extends StatelessWidget {
  const _DetailHeaderCard({required this.page, this.onPlay, this.onShuffle});

  final PageData page;
  final VoidCallback? onPlay;
  final VoidCallback? onShuffle;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: cs.surfaceContainer,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        children: [
          MetrolistArtwork(url: page.art, size: 128, radius: 16),
          const SizedBox(width: 18),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  page.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.bold,
                    color: cs.onSurface,
                  ),
                ),
                if (page.subtitle.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    page.subtitle,
                    style: TextStyle(fontSize: 14, color: cs.onSurfaceVariant),
                  ),
                ],
                const SizedBox(height: 12),
                Wrap(
                  spacing: 10,
                  runSpacing: 8,
                  children: [
                    if (onPlay != null)
                      FilledButton.icon(
                        onPressed: onPlay,
                        icon: const Icon(Icons.play_arrow_rounded),
                        label: const Text('Play'),
                      ),
                    if (onShuffle != null)
                      FilledButton.tonalIcon(
                        onPressed: onShuffle,
                        icon: const Icon(Icons.shuffle_rounded),
                        label: const Text('Shuffle'),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class DetailTracksView extends StatefulWidget {
  const DetailTracksView({
    super.key,
    required this.ctrl,
    required this.compact,
  });

  final MetrolistController ctrl;
  final bool compact;

  @override
  State<DetailTracksView> createState() => _DetailTracksViewState();
}

class _DetailTracksViewState extends State<DetailTracksView> {
  PlaylistSort _sort = PlaylistSort.original;
  bool _descending = false;
  bool _selecting = false;
  // Identity, so two copies of one song are selected independently.
  final Set<Song> _selected = Set.identity();
  Song? _anchor;
  String? _route;
  List<Song>? _sortBase, _sorted;
  (PlaylistSort, bool)? _sortKey;
  final _focus = FocusNode();
  // Bumped to empty the search field when reordering starts.
  int _searchEpoch = 0;
  bool _searchOpen = false;

  MetrolistController get ctrl => widget.ctrl;
  bool get compact => widget.compact;

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  void _saveSort(String? key, PlaylistSort sort, bool descending) =>
      setState(() {
        _sort = sort;
        _descending = descending;
        if (key != null) {
          LibraryPrefs.instance.save(key, sort.name, descending);
        }
      });

  List<Song> _ordered(List<Song> base) {
    final key = (_sort, _descending);
    if (!identical(base, _sortBase) || key != _sortKey) {
      _sortBase = base;
      _sortKey = key;
      _sorted = sortPlaylistSongs(base, _sort, _descending);
    }
    return _sorted!;
  }

  void _setLock(bool locked) => setState(() {
    if (!locked && ctrl.playlistQuery.isNotEmpty) {
      ctrl.setPlaylistQuery('');
      _searchEpoch++;
    }
    ctrl.setPlaylistEditLock(locked);
  });

  void _endSelection() => setState(() {
    _selecting = false;
    _selected.clear();
    _anchor = null;
  });

  void _toggle(Song song, List<Song> tracks) {
    final from = _anchor == null
        ? -1
        : tracks.indexWhere((s) => identical(s, _anchor));
    final to = tracks.indexWhere((s) => identical(s, song));
    setState(() {
      _selecting = true;
      if (HardwareKeyboard.instance.isShiftPressed && from >= 0 && to >= 0) {
        _selected.addAll(tracks.sublist(min(from, to), max(from, to) + 1));
      } else {
        if (!_selected.remove(song)) _selected.add(song);
        _anchor = song;
      }
    });
    _focus.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final reducedMotion = MetrolistMotion.isReducedMotion(context);
    final sortKey = detailSortKey(ctrl);
    if (_route != ctrl.route) {
      _route = ctrl.route;
      _searchOpen = false;
      _selecting = false;
      _selected.clear();
      _anchor = null;
    }
    final libraryTab = libraryTabOfRoute(ctrl.route);
    if (libraryTab != null) {
      final (sort, descending) = LibraryPrefs.instance.tabSort(libraryTab);
      _sort = switch (sort) {
        LibrarySort.name => PlaylistSort.title,
        LibrarySort.artist => PlaylistSort.artist,
        LibrarySort.album => PlaylistSort.album,
        LibrarySort.duration => PlaylistSort.duration,
        _ => PlaylistSort.original,
      };
      _descending = descending;
    } else {
      final saved = sortKey == null
          ? null
          : LibraryPrefs.instance.saved(sortKey);
      _sort =
          PlaylistSort.values.asNameMap()[saved?.sort] ?? PlaylistSort.original;
      _descending = saved?.descending ?? false;
    }
    final album = ctrl.route.startsWith('album ');
    if (libraryTab == null && !playlistSortsFor(album: album).contains(_sort)) {
      _sort = PlaylistSort.original;
      _descending = false;
    }
    final isDownloads = ctrl.route == 'downloads';
    final isLocalPlaylist = ctrl.route.startsWith('playlist ');
    final plIdx = isLocalPlaylist
        ? ctrl.route.substring('playlist '.length)
        : null;

    final detailPage = ctrl.page;
    final automatic = automaticPlaylistRoutes.contains(ctrl.route);
    final detail = (ctrl.isDetailRoute() || automatic) && detailPage != null;
    final sortable = ctrl.isDetailRoute() || automatic;
    var tracks = sortable || libraryTab != null
        ? _ordered(ctrl.visibleSongs)
        : ctrl.visibleSongs;
    // The original order only flips where the direction can be toggled.
    if (_sort == PlaylistSort.original &&
        _descending &&
        (ctrl.route == 'top100' || libraryTab != null)) {
      tracks = tracks.reversed.toList();
    }
    // A reload replaces every Song, which drops the old selection.
    if (_selected.isNotEmpty) {
      final loaded = Set<Song>.identity()..addAll(ctrl.songs);
      _selected.removeWhere((s) => !loaded.contains(s));
    }
    final selected = [
      for (final s in tracks)
        if (_selected.contains(s)) s,
    ];
    final hasDownloadable =
        !isDownloads && tracks.any((t) => !t.cannotDownload);
    final canMove =
        isLocalPlaylist &&
        ctrl.editablePlaylist != null &&
        ctrl.playlistQuery.trim().isEmpty &&
        _sort == PlaylistSort.original &&
        !_selecting &&
        tracks.length > 1;
    final canDrag = canMove && !ctrl.playlistEditLock;
    final editable = ctrl.editablePlaylist != null;
    // Rows don't swipe while they can be dragged or selected.
    final swipeable = detail && !_selecting && !canDrag;
    final suggestions = editable && ctrl.playlistQuery.trim().isEmpty
        ? PlaylistSuggestions(ctrl: ctrl)
        : null;
    // The search field stays open while a query is active.
    final searchOpen = _searchOpen || ctrl.playlistQuery.isNotEmpty;
    Widget trackRow(BuildContext context, int i, bool narrow) {
      final t = tracks[i];
      final current = t.id.isNotEmpty && t.id == ctrl.track.id;
      final dlState = isDownloads ? t.state : (ctrl.downloadStates[t.id] ?? '');
      final dlPct = ctrl.downloadProgress[t.id];
      final playable = !isDownloads || t.state == 'DOWNLOADED';

      void menu(Offset pos) => showSongContextMenu(
        context,
        pos,
        ctrl,
        t,
        inLocalPlaylist: isLocalPlaylist,
        playlistIndex: plIdx,
        allowMove: canMove,
        onPlay: sortable ? () => playSelection(ctrl, tracks, start: i) : null,
      );
      final checked = _selected.contains(t);
      final radius = current
          ? BorderRadius.circular(28)
          : detail
          ? BorderRadius.vertical(
              top: Radius.circular(i == 0 ? 16 : 4),
              bottom: Radius.circular(i == tracks.length - 1 ? 16 : 4),
            )
          : BorderRadius.circular(12);
      return Padding(
        key: ObjectKey(t),
        padding: EdgeInsets.only(bottom: detail ? 3 : 2),
        child: SongSwipeActions(
          ctrl: ctrl,
          song: t,
          borderRadius: radius,
          enabled: swipeable,
          child: MediaMenuTarget(
            open: _selecting ? (_) => _toggle(t, tracks) : menu,
            child: AnimatedContainer(
              duration: reducedMotion
                  ? Duration.zero
                  : MetrolistMotion.fastEffectsDuration,
              curve: MetrolistMotion.fastFadeCurve,
              decoration: BoxDecoration(
                color: checked
                    ? cs.secondaryContainer
                    : current
                    ? cs.primaryContainer
                    : detail
                    ? cs.surfaceContainer
                    : Colors.transparent,
                borderRadius: radius,
              ),
              child: Material(
                color: Colors.transparent,
                child: InkWell(
                  borderRadius: radius,
                  onTap: _selecting
                      ? () => _toggle(t, tracks)
                      : playable
                      ? () => sortable
                            ? playSelection(ctrl, tracks, start: i)
                            : ctrl.playSong(t)
                      : null,
                  onLongPress: detail ? () => _toggle(t, tracks) : null,
                  child: Padding(
                    padding: EdgeInsets.symmetric(
                      horizontal: detail ? 8 : 10,
                      vertical: 6,
                    ),
                    child: Row(
                      children: [
                        MetrolistArtwork(
                          url: t.art,
                          size: detail ? 48 : 44,
                          radius: current ? (detail ? 24 : 22) : 8,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                t.title,
                                maxLines: ctrl.multiline ? 2 : 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: detail ? 16 : 14,
                                  fontWeight: detail
                                      ? FontWeight.w500
                                      : FontWeight.w600,
                                  color: current
                                      ? cs.onPrimaryContainer
                                      : cs.onSurface,
                                ),
                              ),
                              Text(
                                isDownloads && t.state != 'DOWNLOADED'
                                    ? _downloadStateLabel(ctrl, t.state, dlPct)
                                    : isDownloads && t.bytes > 0
                                    ? '${t.artist} · ${(t.bytes / 1048576).toStringAsFixed(1)} MiB'
                                    : detail && t.seconds > 0
                                    ? '${t.artist} \u2022 ${formatClock(t.seconds * 1000)}'
                                    : t.artist,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 12,
                                  color: current
                                      ? cs.onPrimaryContainer
                                      : cs.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (!detail && !narrow && t.album.isNotEmpty)
                          SizedBox(
                            width: 160,
                            child: Text(
                              t.album,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12,
                                color: current
                                    ? cs.onPrimaryContainer
                                    : cs.onSurfaceVariant,
                              ),
                            ),
                          ),
                        if (!detail && t.seconds > 0) ...[
                          const SizedBox(width: 10),
                          Text(
                            formatClock(t.seconds * 1000),
                            style: TextStyle(
                              fontSize: 12,
                              color: current
                                  ? cs.onPrimaryContainer
                                  : cs.onSurfaceVariant,
                            ),
                          ),
                        ],
                        const SizedBox(width: 4),
                        if (isDownloads && !playable)
                          _buildDownloadRowAction(cs, t, dlPct)
                        else if (dlState == 'DOWNLOADED')
                          Icon(
                            Icons.download_done_rounded,
                            color: cs.primary,
                            size: 18,
                          ),
                        if (_selecting)
                          Checkbox(
                            value: checked,
                            onChanged: (_) => _toggle(t, tracks),
                          )
                        else
                          MenuOverflow(open: menu),
                        if (canDrag)
                          ReorderableDragStartListener(
                            enabled: !ctrl.movingSong,
                            index: i,
                            child: const Tooltip(
                              message: 'Drag to reorder',
                              child: MouseRegion(
                                cursor: SystemMouseCursors.grab,
                                child: Padding(
                                  padding: EdgeInsets.all(8),
                                  child: Icon(Icons.drag_handle_rounded),
                                ),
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
        ),
      );
    }

    Widget list(bool narrow) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (detail && sortable && searchOpen)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: TextField(
              key: ValueKey((ctrl.route, _searchEpoch)),
              autofocus: true,
              onChanged: ctrl.setPlaylistQuery,
              decoration: InputDecoration(
                isDense: true,
                hintText: 'Search in playlist',
                prefixIcon: const Icon(Icons.search_rounded),
                suffixIcon: IconButton(
                  tooltip: 'Close search',
                  onPressed: () => setState(() {
                    _searchOpen = false;
                    if (ctrl.playlistQuery.isNotEmpty) {
                      ctrl.setPlaylistQuery('');
                    }
                    _searchEpoch++;
                  }),
                  icon: const Icon(Icons.close_rounded),
                ),
              ),
            ),
          ),
        if (detail)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: _selecting
                ? SongSelectionBar(
                    ctrl: ctrl,
                    selected: selected,
                    allSelected:
                        tracks.isNotEmpty && selected.length == tracks.length,
                    onSelectAll: () => setState(() {
                      if (selected.length == tracks.length) {
                        _selected.clear();
                      } else {
                        _selected.addAll(tracks);
                      }
                    }),
                    onDone: _endSelection,
                  )
                : PlaylistSortBar(
                    sort: _sort,
                    descending: _descending,
                    sortable: sortable,
                    reversible: ctrl.route == 'top100',
                    album: album,
                    locked: editable ? ctrl.playlistEditLock : null,
                    onLock: _setLock,
                    onSearch: sortable && !searchOpen
                        ? () => setState(() => _searchOpen = true)
                        : null,
                    extraActions: [
                      if (editable) ...[
                        IconButton(
                          tooltip: 'Add song',
                          onPressed: () => addPlaylistSong(context, ctrl),
                          icon: const Icon(Icons.playlist_add_rounded),
                        ),
                        IconButton(
                          tooltip: 'Edit playlist',
                          onPressed: () => editPlaylistDetails(context, ctrl),
                          icon: const Icon(Icons.edit_outlined),
                        ),
                      ],
                    ],
                    onSort: (value) => _saveSort(sortKey, value, _descending),
                    onDirection: () => _saveSort(sortKey, _sort, !_descending),
                    onSelect: tracks.isEmpty
                        ? null
                        : () {
                            setState(() => _selecting = true);
                            _focus.requestFocus();
                          },
                  ),
          ),
        if (!detail) ...[
          Row(
            children: [
              Expanded(
                child: Text(
                  ctrl.heading,
                  style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.bold,
                    color: cs.onSurface,
                  ),
                ),
              ),
              Text(
                '${tracks.length} tracks',
                style: TextStyle(color: cs.onSurfaceVariant),
              ),
            ],
          ),
          const SizedBox(height: 10),
        ],
        if (detail && ctrl.filterQuery.trim().isNotEmpty && tracks.isEmpty)
          const Padding(
            padding: EdgeInsets.all(12),
            child: Text('No matching songs'),
          )
        else if (ctrl.status.isNotEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Wrap(
              children: [
                Text(ctrl.status, style: TextStyle(color: cs.onSurfaceVariant)),
                if (!ctrl.pageLoading && tracks.isEmpty)
                  TextButton(
                    onPressed: ctrl.refresh,
                    child: const Text('Retry'),
                  ),
              ],
            ),
          ),
        Expanded(
          child: canDrag
              ? ReorderableListView.builder(
                  key: PageStorageKey('tracks-${ctrl.route}'),
                  buildDefaultDragHandles: false,
                  itemExtent: 64,
                  itemCount: tracks.length,
                  itemBuilder: (ctx, i) => trackRow(ctx, i, narrow),
                  onReorder: ctrl.movePlaylistSong,
                  footer: suggestions,
                )
              : suggestions != null
              ? CustomScrollView(
                  key: PageStorageKey('tracks-${ctrl.route}'),
                  slivers: [
                    SliverFixedExtentList.builder(
                      itemExtent: 64,
                      itemCount: tracks.length,
                      itemBuilder: (ctx, i) => trackRow(ctx, i, narrow),
                    ),
                    SliverToBoxAdapter(child: suggestions),
                  ],
                )
              : ListView.builder(
                  key: PageStorageKey('tracks-${ctrl.route}'),
                  itemExtent: 64,
                  itemCount: tracks.length,
                  itemBuilder: (ctx, i) => trackRow(ctx, i, narrow),
                ),
        ),
      ],
    );

    if (!detail) return list(compact);
    final body = LayoutBuilder(
      builder: (context, c) {
        final wide = c.maxWidth >= 840;
        final header = _PlaylistHeader(
          page: detailPage,
          availableHeight: c.maxHeight,
          ctrl: ctrl,
          wide: wide,
          tracks: tracks,
          downloadable: hasDownloadable,
        );
        if (wide) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 384,
                child: SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(horizontal: 24),
                  child: header,
                ),
              ),
              Expanded(child: list(c.maxWidth < 1080)),
            ],
          );
        }
        return Column(
          children: [
            ConstrainedBox(
              constraints: BoxConstraints(maxHeight: c.maxHeight * .48),
              child: SingleChildScrollView(child: header),
            ),
            const SizedBox(height: 12),
            Expanded(child: list(c.maxWidth < 660)),
          ],
        );
      },
    );
    return CallbackShortcuts(
      bindings: {
        if (_selecting)
          const SingleActivator(LogicalKeyboardKey.escape): _endSelection,
      },
      child: Focus(focusNode: _focus, child: body),
    );
  }

  String _downloadStateLabel(MetrolistController ctrl, String state, int? pct) {
    switch (state) {
      case 'DOWNLOADING':
        final base = ctrl.label('downloading', 'Downloading');
        return pct != null ? '$base ($pct%)' : base;
      case 'QUEUED':
        return ctrl.label('queued', 'Queued');
      case 'FAILED':
        return ctrl.label('error_unknown', 'Failed');
      default:
        return state;
    }
  }

  Widget _buildDownloadRowAction(ColorScheme cs, Song t, int? pct) {
    if (t.state == 'FAILED') {
      return IconButton(
        visualDensity: VisualDensity.compact,
        iconSize: 18,
        onPressed: () => ctrl.retryDownload(t.id),
        icon: Icon(Icons.refresh_rounded, color: cs.error),
        tooltip: ctrl.label('retry', 'Retry'),
      );
    }
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: SizedBox(
        width: 18,
        height: 18,
        child: CircularProgressIndicator(
          strokeWidth: 2,
          value: pct != null ? (pct / 100.0).clamp(0.0, 1.0) : null,
        ),
      ),
    );
  }
}

Widget _withCardMenu(
  BuildContext context,
  MetrolistController ctrl,
  CardItem item,
  Widget child,
) {
  if (const {'playlist', 'album', 'artist', 'browse'}.contains(item.kind) &&
      item.id.isNotEmpty) {
    return MediaMenuTarget(
      open: (pos) => showCollectionMenu(context, pos, ctrl, item),
      child: child,
    );
  }
  if (item.key < 0 || item.key >= ctrl.songs.length) return child;
  final song = ctrl.songs[item.key];
  if (song.id != item.id) return child;
  return MediaMenuTarget(
    open: (pos) => showSongContextMenu(context, pos, ctrl, song),
    child: child,
  );
}

class _PlaylistHeader extends StatelessWidget {
  const _PlaylistHeader({
    required this.availableHeight,
    required this.page,
    required this.ctrl,
    required this.wide,
    required this.tracks,
    required this.downloadable,
  });
  final MetrolistController ctrl;
  final PageData page;
  final double availableHeight;
  final bool wide, downloadable;
  final List<Song> tracks;
  @override
  Widget build(BuildContext context) {
    final pl = ctrl.playlists
        .where((p) => ctrl.route == 'playlist ${p.index}')
        .firstOrNull;
    final seconds = ctrl.songs.fold<int>(0, (sum, s) => sum + s.seconds);
    final subtitle = [
      if (pl != null)
        '${pl.count} ${pl.count == 1 ? 'song' : 'songs'}'
      else if (page.subtitle.isNotEmpty)
        page.subtitle,
      if (seconds > 0) formatClock(seconds * 1000),
    ].join('  ·  ');
    final cover = MetrolistArtwork(
      url: page.art,
      size: wide
          ? (availableHeight - 236).clamp(72.0, 336.0)
          : (availableHeight * .48 - 64).clamp(60.0, 140.0),
      radius: wide ? 20 : 28,
    );
    void menu(Offset point) {
      if (pl != null) {
        showPlaylistMenu(context, point, ctrl, pl);
        return;
      }
      showMediaMenu(
        context,
        point,
        title: page.title,
        subtitle: subtitle,
        art: page.art,
        primary: [
          if (tracks.isNotEmpty) ...[
            (
              icon: Icons.play_arrow_rounded,
              title: 'Play',
              run: () => playSelection(ctrl, tracks),
            ),
            (
              icon: Icons.shuffle_rounded,
              title: 'Shuffle',
              run: () => playSelection(ctrl, tracks, shuffle: true),
            ),
          ],
        ],
        groups: [
          if (downloadable)
            [
              (
                icon: Icons.download_rounded,
                title: 'Download all',
                run: ctrl.downloadAll,
              ),
            ],
          if (ctrl.route.startsWith('remote '))
            [
              (
                icon: Icons.link,
                title: 'Copy link',
                run: () => copyPlaylistLink(ctrl.route.substring(7)),
              ),
            ],
        ],
      );
    }

    final description = page.description.isNotEmpty
        ? Padding(
            padding: const EdgeInsets.only(top: 8),
            child: PlaylistDescription(
              key: ValueKey(ctrl.route),
              text: page.description,
            ),
          )
        : null;
    final info = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                pl?.title ?? page.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: wide ? 28 : 24,
                  fontWeight: FontWeight.w600,
                  height: 1.15,
                ),
              ),
            ),
            if (downloadable && wide)
              IconButton(
                tooltip: 'Download all',
                onPressed: ctrl.downloadAll,
                icon: const Icon(Icons.download_rounded),
              ),
            if (ctrl.songs.isNotEmpty && !ctrl.route.startsWith('album '))
              IconButton(
                tooltip: 'Export playlist',
                onPressed: () => exportPlaylist(
                  context,
                  pl?.title ?? page.title,
                  ctrl.songs,
                ),
                icon: const Icon(Icons.file_download_outlined),
              ),
            MenuOverflow(open: menu),
          ],
        ),
        if (subtitle.isNotEmpty)
          Text(
            subtitle,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 14,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ?description,
      ],
    );
    final infoCard = Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(20),
      ),
      child: info,
    );
    final actions = SizedBox(
      height: 48,
      child: Row(
        children: [
          Expanded(
            child: SizedBox.expand(
              child: FilledButton.icon(
                style: FilledButton.styleFrom(
                  padding: EdgeInsets.zero,
                  shape: const RoundedRectangleBorder(
                    borderRadius: BorderRadius.horizontal(
                      left: Radius.circular(24),
                      right: Radius.circular(4),
                    ),
                  ),
                ),
                onPressed: tracks.isEmpty
                    ? null
                    : () => playSelection(ctrl, tracks, shuffle: true),
                icon: const Icon(Icons.shuffle_rounded),
                label: const Text('Shuffle'),
              ),
            ),
          ),
          const SizedBox(width: 2),
          Expanded(
            child: SizedBox.expand(
              child: FilledButton.icon(
                style: FilledButton.styleFrom(
                  padding: EdgeInsets.zero,
                  shape: const RoundedRectangleBorder(
                    borderRadius: BorderRadius.horizontal(
                      left: Radius.circular(4),
                      right: Radius.circular(24),
                    ),
                  ),
                ),
                onPressed: tracks.isEmpty
                    ? null
                    : () => playSelection(ctrl, tracks),
                icon: const Icon(Icons.play_arrow_rounded),
                label: const Text('Play all'),
              ),
            ),
          ),
          if (!wide && downloadable)
            IconButton(
              tooltip: 'Download all',
              onPressed: ctrl.downloadAll,
              icon: const Icon(Icons.download_rounded),
            ),
        ],
      ),
    );
    return MediaMenuTarget(
      open: menu,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (wide) ...[
            Center(child: cover),
            const SizedBox(height: 16),
            infoCard,
          ] else
            Row(
              children: [
                cover,
                const SizedBox(width: 24),
                Expanded(child: infoCard),
              ],
            ),
          const SizedBox(height: 16),
          actions,
          Phase4Header(ctrl: ctrl),
        ],
      ),
    );
  }
}
