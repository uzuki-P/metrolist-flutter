import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:metrolist_flutter/models/models.dart';
import 'package:metrolist_flutter/services/backend_ipc.dart';
import 'package:metrolist_flutter/ui/motion.dart';

part 'media_menu.dart';
part 'song_actions.dart';

class LyricsToolsButton extends StatelessWidget {
  const LyricsToolsButton({super.key, required this.ctrl});
  final MetrolistController ctrl;

  @override
  Widget build(BuildContext context) {
    if (!ctrl.hasDesktopSettings || ctrl.track.id.isEmpty) {
      return const SizedBox.shrink();
    }
    if (ctrl.advanced['lyricsAiTranslationEnabled'] == true &&
        ctrl.advanced['lyricsAiActivationMode'] == 'Manual') {
      return PopupMenuButton<String>(
        tooltip: 'Lyrics tools',
        icon: const Icon(Icons.tune_rounded, size: 20),
        onSelected: (action) => ctrl.send('$action ${ctrl.track.id}'),
        itemBuilder: (_) => const [
          PopupMenuItem(
            value: 'translateLyrics',
            child: Text('Toggle translation'),
          ),
          PopupMenuItem(value: 'lyricsTools', child: Text('Lyrics tools')),
        ],
      );
    }
    return IconButton(
      tooltip: 'Lyrics tools',
      icon: const Icon(Icons.tune_rounded, size: 20),
      onPressed: () => ctrl.send('lyricsTools ${ctrl.track.id}'),
    );
  }
}

class MetrolistArtwork extends StatelessWidget {
  const MetrolistArtwork({
    super.key,
    required this.url,
    required this.size,
    this.radius = 10,
    this.circle = false,
    this.animateChange = false,
  });

  final String url;
  final double size;
  final double radius;
  final bool circle;
  final bool animateChange;

  static final Uri? _coverRoot = () {
    final launcher = Platform.environment['APPIMAGE'];
    return launcher == null
        ? null
        : File(launcher).parent.uri.resolve('covers/');
  }();
  static final RegExp _localCoverPattern = RegExp(r'^[a-f0-9-]{36}[.]png$');

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final br = BorderRadius.circular(circle ? size / 2 : radius);

    Widget buildPlaceholder() => Container(
      width: size,
      height: size,
      decoration: BoxDecoration(color: cs.secondaryContainer, borderRadius: br),
      alignment: Alignment.center,
      child: Icon(
        Icons.music_note_rounded,
        size: (size * 0.45).clamp(12.0, 96.0),
        color: cs.onSecondaryContainer,
      ),
    );

    if (url.isEmpty) return buildPlaceholder();

    final bool local;
    File? localFile;
    if (_coverRoot != null && url.endsWith('.png')) {
      final candidate = File(url);
      final segments = candidate.uri.pathSegments;
      local =
          candidate.parent.uri == _coverRoot &&
          segments.isNotEmpty &&
          _localCoverPattern.hasMatch(segments.last);
      if (local) localFile = candidate;
    } else {
      local = false;
    }

    if (!local && !isTrustedArtUrl(url)) return buildPlaceholder();

    final reduced = MetrolistMotion.isReducedMotion(context);
    final art = ClipRRect(
      key: ValueKey<String>(url),
      borderRadius: br,
      child: Image(
        image: ResizeImage.resizeIfNeeded(
          (size * 2).round().clamp(128, 800),
          null,
          local ? FileImage(localFile!) : NetworkImage(url) as ImageProvider,
        ),
        width: size,
        height: size,
        fit: BoxFit.cover,
        gaplessPlayback: !animateChange,
        errorBuilder: (_, __, ___) => buildPlaceholder(),
        frameBuilder: (_, child, frame, wasSynchronouslyLoaded) {
          if (wasSynchronouslyLoaded || reduced) {
            return frame == null ? buildPlaceholder() : child;
          }
          return AnimatedSwitcher(
            duration: MetrolistMotion.fastEffectsIn,
            switchInCurve: MetrolistMotion.fastEffectsCurve,
            child: frame == null ? buildPlaceholder() : child,
          );
        },
      ),
    );

    if (!animateChange || reduced) return art;
    return SizedBox(
      width: size,
      height: size,
      child: AnimatedSwitcher(
        duration: MetrolistMotion.artworkTransitionDuration,
        switchInCurve: MetrolistMotion.artworkBoundsCurve,
        switchOutCurve: MetrolistMotion.fastEffectsCurve,
        child: art,
      ),
    );
  }
}

/// Material 3 Expressive thick seek bar with tall vertical pill thumb, gaps,
/// end-stop dot, hover/drag morphing, and optional playing wavy track.
class ExpressiveSeekBar extends StatefulWidget {
  const ExpressiveSeekBar({
    super.key,
    required this.value,
    required this.onChanged,
    this.onChangeStart,
    this.onChangeEnd,
    this.isPlaying = false,
    this.thickness = 5,
    this.wavy = false,
  });

  final double value;
  final ValueChanged<double> onChanged;
  final VoidCallback? onChangeStart;
  final ValueChanged<double>? onChangeEnd;
  final bool isPlaying;
  final double thickness;
  final bool wavy;

  @override
  State<ExpressiveSeekBar> createState() => _ExpressiveSeekBarState();
}

class _ExpressiveSeekBarState extends State<ExpressiveSeekBar>
    with TickerProviderStateMixin {
  bool _hover = false;
  bool _dragging = false;

  late final AnimationController _phaseCtrl;
  late final AnimationController _amplitudeCtrl;
  late final AnimationController _hoverCtrl;
  late final AnimationController _dragCtrl;
  late final ValueNotifier<double> _valueNotifier;
  late final Listenable _repaint;
  Color? _cachedPrimary;
  double? _cachedThickness;
  Widget? _cachedTree;

  @override
  void initState() {
    super.initState();
    _phaseCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1800),
    );
    _amplitudeCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 300),
      value: (widget.wavy && widget.isPlaying) ? 1.0 : 0.0,
    );
    _hoverCtrl = AnimationController(
      vsync: this,
      duration: MetrolistMotion.hoverDuration,
    );
    _dragCtrl = AnimationController(
      vsync: this,
      duration: MetrolistMotion.fastEffectsIn,
    );
    _valueNotifier = ValueNotifier<double>(widget.value.clamp(0.0, 1.0));
    _repaint = Listenable.merge([
      _phaseCtrl,
      _amplitudeCtrl,
      _hoverCtrl,
      _dragCtrl,
      _valueNotifier,
    ]);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncWaveAnimations();
  }

  @override
  void didUpdateWidget(covariant ExpressiveSeekBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    final clamped = widget.value.clamp(0.0, 1.0);
    if (_valueNotifier.value != clamped) {
      _valueNotifier.value = clamped;
    }
    if (oldWidget.isPlaying != widget.isPlaying ||
        oldWidget.wavy != widget.wavy) {
      _syncWaveAnimations();
    }
  }

  void _syncWaveAnimations() {
    final reduced = MetrolistMotion.isReducedMotion(context);
    final shouldWave =
        widget.wavy && widget.isPlaying && !_dragging && !reduced;

    if (shouldWave) {
      if (!_phaseCtrl.isAnimating) {
        _phaseCtrl.repeat();
      }
      _amplitudeCtrl.animateTo(1.0, curve: MetrolistMotion.fastEffectsCurve);
    } else {
      if (_phaseCtrl.isAnimating) {
        _phaseCtrl.stop();
      }
      if (reduced) {
        _amplitudeCtrl.value = 0.0;
      } else {
        _amplitudeCtrl.animateTo(0.0, curve: MetrolistMotion.fastEffectsCurve);
      }
    }
  }

  void _setHover(bool value) {
    if (_hover == value) return;
    _hover = value;
    final reduced = MetrolistMotion.isReducedMotion(context);
    if (reduced) {
      _hoverCtrl.value = value ? 1.0 : 0.0;
    } else {
      _hoverCtrl.animateTo(
        value ? 1.0 : 0.0,
        curve: MetrolistMotion.fastEffectsCurve,
      );
    }
  }

  void _setDragging(bool value) {
    if (_dragging == value) return;
    _dragging = value;
    final reduced = MetrolistMotion.isReducedMotion(context);
    if (reduced) {
      _dragCtrl.value = value ? 1.0 : 0.0;
    } else {
      _dragCtrl.animateTo(
        value ? 1.0 : 0.0,
        curve: MetrolistMotion.fastEffectsCurve,
      );
    }
    _syncWaveAnimations();
  }

  @override
  void dispose() {
    _phaseCtrl.dispose();
    _amplitudeCtrl.dispose();
    _hoverCtrl.dispose();
    _dragCtrl.dispose();
    _valueNotifier.dispose();
    super.dispose();
  }

  void _update(Offset local, double width) {
    if (width <= 0) return;
    widget.onChanged((local.dx / width).clamp(0.0, 1.0));
  }

  @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).colorScheme.primary;
    if (_cachedTree != null &&
        _cachedPrimary == primary &&
        _cachedThickness == widget.thickness) {
      return _cachedTree!;
    }
    _cachedPrimary = primary;
    _cachedThickness = widget.thickness;
    return _cachedTree = MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => _setHover(true),
      onExit: (_) => _setHover(false),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final w = constraints.maxWidth;
          return GestureDetector(
            behavior: HitTestBehavior.opaque,
            onHorizontalDragStart: (d) {
              _setDragging(true);
              widget.onChangeStart?.call();
              _update(d.localPosition, w);
            },
            onHorizontalDragUpdate: (d) => _update(d.localPosition, w),
            onHorizontalDragEnd: (_) {
              _setDragging(false);
              widget.onChangeEnd?.call(widget.value);
            },
            onHorizontalDragCancel: () => _setDragging(false),
            onTapDown: (d) {
              widget.onChangeStart?.call();
              _update(d.localPosition, w);
              widget.onChangeEnd?.call(
                (d.localPosition.dx / w).clamp(0.0, 1.0),
              );
            },
            child: RepaintBoundary(
              child: SizedBox(
                height: 28,
                width: double.infinity,
                child: CustomPaint(
                  painter: _ExpressiveSeekPainter(
                    thickness: widget.thickness,
                    valueListenable: _valueNotifier,
                    activeColor: primary,
                    inactiveColor: primary.withValues(alpha: 0.24),
                    phaseListenable: _phaseCtrl,
                    amplitudeListenable: _amplitudeCtrl,
                    hoverListenable: _hoverCtrl,
                    dragListenable: _dragCtrl,
                    repaint: _repaint,
                  ),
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
  final double thickness;
  _ExpressiveSeekPainter({
    required this.thickness,
    required this.valueListenable,
    required this.activeColor,
    required this.inactiveColor,
    required this.phaseListenable,
    required this.amplitudeListenable,
    required this.hoverListenable,
    required this.dragListenable,
    required super.repaint,
  });

  final ValueListenable<double> valueListenable;
  final Color activeColor;
  final Color inactiveColor;
  final Animation<double> phaseListenable;
  final Animation<double> amplitudeListenable;
  final Animation<double> hoverListenable;
  final Animation<double> dragListenable;

  @override
  void paint(Canvas canvas, Size size) {
    final value = valueListenable.value;
    final hoverT = hoverListenable.value;
    final dragT = dragListenable.value;
    final activeExpand = math.max(hoverT, dragT);
    final waveAmp = amplitudeListenable.value;
    final phase = phaseListenable.value * math.pi * 2.0;

    final trackH = thickness + 2.0 * activeExpand;
    final trackY = (size.height - trackH) / 2.0;
    final thumbW = 4.0 - 1.0 * dragT;
    final thumbH = 24.0 + 2.0 * dragT;
    const gap = 5.0;
    final usableW = (size.width - thumbW).clamp(1.0, double.infinity);
    final thumbX = value * usableW;
    final thumbCenter = thumbX + thumbW / 2.0;

    final activePaint = Paint()..color = activeColor;
    final inactivePaint = Paint()..color = inactiveColor;

    final activeEnd = thumbCenter - thumbW / 2.0 - gap;
    if (activeEnd > 2.0) {
      if (waveAmp > 0.01 && activeEnd > 16.0) {
        // Material 3 Expressive wavy active track matching v14 WavyProgress.
        final strokeW = thickness + 1.0 * activeExpand;
        final maxAmp = 2.6 * waveAmp;
        const wavelength = 24.0;
        final centerY = size.height / 2.0;
        final startX = strokeW / 2.0;
        final endX = activeEnd - strokeW / 2.0;
        if (endX > startX) {
          final path = Path();
          final span = endX - startX;
          final steps = math.max(12, (span / 2.5).ceil());
          for (var i = 0; i <= steps; i++) {
            final t = i / steps;
            final x = startX + span * t;
            // Taper gently at the start and near the thumb gap.
            final edgeFade = math.min(
              1.0,
              math.min((x - startX) / 10.0, (endX - x) / 10.0),
            );
            final y =
                centerY +
                math.sin((x / wavelength) * math.pi * 2.0 - phase) *
                    maxAmp *
                    edgeFade;
            if (i == 0) {
              path.moveTo(x, y);
            } else {
              path.lineTo(x, y);
            }
          }
          canvas.drawPath(
            path,
            Paint()
              ..color = activeColor
              ..style = PaintingStyle.stroke
              ..strokeWidth = strokeW
              ..strokeCap = StrokeCap.round
              ..strokeJoin = StrokeJoin.round,
          );
        }
      } else {
        canvas.drawRRect(
          RRect.fromRectAndCorners(
            Rect.fromLTWH(0, trackY, activeEnd, trackH),
            topLeft: Radius.circular(trackH / 2.0),
            bottomLeft: Radius.circular(trackH / 2.0),
            topRight: const Radius.circular(3.0),
            bottomRight: const Radius.circular(3.0),
          ),
          activePaint,
        );
      }
    }

    final inactiveStart = thumbCenter + thumbW / 2.0 + gap;
    final inactiveW = size.width - inactiveStart;
    if (inactiveW > 2.0) {
      canvas.drawRRect(
        RRect.fromRectAndCorners(
          Rect.fromLTWH(inactiveStart, trackY, inactiveW, trackH),
          topLeft: const Radius.circular(3.0),
          bottomLeft: const Radius.circular(3.0),
          topRight: Radius.circular(trackH / 2.0),
          bottomRight: Radius.circular(trackH / 2.0),
        ),
        inactivePaint,
      );
      if (inactiveW > 14.0) {
        canvas.drawCircle(
          Offset(size.width - 6.0, size.height / 2.0),
          2.0,
          Paint()..color = activeColor.withValues(alpha: 0.6),
        );
      }
    }

    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(thumbX, (size.height - thumbH) / 2.0, thumbW, thumbH),
        Radius.circular(thumbW / 2.0),
      ),
      activePaint,
    );
  }

  @override
  bool shouldRepaint(covariant _ExpressiveSeekPainter old) =>
      old.thickness != thickness ||
      old.valueListenable != valueListenable ||
      old.activeColor != activeColor ||
      old.inactiveColor != inactiveColor;
}

/// Connected button group segment matching v14 PlayerGroupToggleButton with
/// spring press feedback and shape morphing.
class ConnectedSegmentButton extends StatefulWidget {
  const ConnectedSegmentButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.active,
    required this.position, // 0=left, 1=middle, 2=right, 3=solo
    required this.onTap,
    this.height = 36.0,
    this.width,
    this.iconSize = 18.0,
  });

  final IconData icon;
  final String tooltip;
  final bool active;
  final int position;
  final VoidCallback onTap;
  final double height;
  final double? width;
  final double iconSize;

  @override
  State<ConnectedSegmentButton> createState() => _ConnectedSegmentButtonState();
}

class _ConnectedSegmentButtonState extends State<ConnectedSegmentButton> {
  bool _pressed = false;
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final reduced = MetrolistMotion.isReducedMotion(context);
    final pillR = widget.height / 2.0;
    final BorderRadius br;
    if (_pressed) {
      br = BorderRadius.circular(8.0);
    } else if (widget.position == 3) {
      br = BorderRadius.circular(widget.active ? 12.0 : pillR);
    } else if (widget.active) {
      br = BorderRadius.circular(12.0);
    } else if (widget.position == 0) {
      br = BorderRadius.horizontal(
        left: Radius.circular(pillR),
        right: const Radius.circular(6.0),
      );
    } else if (widget.position == 2) {
      br = BorderRadius.horizontal(
        left: const Radius.circular(6.0),
        right: Radius.circular(pillR),
      );
    } else {
      br = BorderRadius.circular(6.0);
    }

    final bgColor = widget.active
        ? cs.primary
        : (_hovered
              ? Color.alphaBlend(
                  cs.onSecondaryContainer.withValues(alpha: 0.08),
                  cs.secondaryContainer,
                )
              : cs.secondaryContainer);
    final fgColor = widget.active ? cs.onPrimary : cs.onSecondaryContainer;
    final w = widget.width ?? (widget.height + 4.0);

    return Tooltip(
      message: widget.tooltip,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: AnimatedScale(
          scale: (!reduced && _pressed) ? 0.93 : 1.0,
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
            width: w,
            height: widget.height,
            decoration: BoxDecoration(color: bgColor, borderRadius: br),
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                borderRadius: br,
                onTap: widget.onTap,
                onHighlightChanged: (v) {
                  if (_pressed != v) setState(() => _pressed = v);
                },
                child: Center(
                  child: AnimatedSwitcher(
                    duration: MetrolistMotion.duration(
                      context,
                      MetrolistMotion.fastEffectsOut,
                    ),
                    child: Icon(
                      widget.icon,
                      key: ValueKey<IconData>(widget.icon),
                      size: widget.iconSize,
                      color: fgColor,
                    ),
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

/// Expressive three-button transport cluster mirroring v14 PlayerPrimaryControls.
///
/// Pressing any button smoothly expands its share of the row while compressing
/// its neighbors using v14's damped spring (dampingRatio 0.6, stiffness 500),
/// and the center play/pause button morphs its corner radius between pill and
/// rounded rectangle states.
class ExpressivePlayerControls extends StatefulWidget {
  const ExpressivePlayerControls({
    super.key,
    required this.playing,
    required this.loading,
    required this.playLabel,
    required this.pauseLabel,
    required this.previousTooltip,
    required this.nextTooltip,
    required this.onPrevious,
    required this.onTogglePlay,
    required this.onNext,
    this.buttonHeight = 48.0,
    this.showLabels = true,
    this.sideContainerColor,
    this.sideContentColor,
    this.centerContainerColor,
    this.centerContentColor,
    this.maxWidth = 280.0,
  });

  final bool playing;
  final bool loading;
  final String playLabel;
  final String pauseLabel;
  final String previousTooltip;
  final String nextTooltip;
  final VoidCallback onPrevious;
  final VoidCallback onTogglePlay;
  final VoidCallback onNext;
  final double buttonHeight;
  final bool showLabels;
  final Color? sideContainerColor;
  final Color? sideContentColor;
  final Color? centerContainerColor;
  final Color? centerContentColor;
  final double maxWidth;

  @override
  State<ExpressivePlayerControls> createState() =>
      _ExpressivePlayerControlsState();
}

class _ExpressivePlayerControlsState extends State<ExpressivePlayerControls>
    with SingleTickerProviderStateMixin {
  bool _prevPressed = false;
  bool _playPressed = false;
  bool _nextPressed = false;

  late final AnimationController _weightCtrl;
  late Tween<double> _backTween;
  late Tween<double> _playTween;
  late Tween<double> _nextTween;

  double get _compactFactor => widget.buttonHeight < 48.0 ? 0.55 : 1.0;

  double get _targetBackWeight {
    if (_prevPressed) return 0.9;
    if (_playPressed) return 0.4;
    if (_nextPressed) return 0.5;
    return 0.6;
  }

  double get _targetPlayWeight {
    if (_playPressed) return 2.2 * _compactFactor;
    if (_prevPressed || _nextPressed) return 1.3 * _compactFactor;
    return 1.9 * _compactFactor;
  }

  double get _targetNextWeight {
    if (_nextPressed) return 0.9;
    if (_playPressed) return 0.4;
    if (_prevPressed) return 0.5;
    return 0.6;
  }

  @override
  void initState() {
    super.initState();
    _weightCtrl = AnimationController(
      vsync: this,
      duration: MetrolistMotion.pressDuration,
      value: 1.0,
    );
    _backTween = Tween<double>(begin: 0.6, end: 0.6);
    _playTween = Tween<double>(
      begin: 1.9 * _compactFactor,
      end: 1.9 * _compactFactor,
    );
    _nextTween = Tween<double>(begin: 0.6, end: 0.6);
  }

  @override
  void didUpdateWidget(covariant ExpressivePlayerControls oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.buttonHeight != widget.buttonHeight) {
      _retargetWeights(instant: true);
    }
  }

  void _retargetWeights({bool instant = false}) {
    final reduced = instant || MetrolistMotion.isReducedMotion(context);
    final curved = MetrolistMotion.pressSpring.transform(_weightCtrl.value);
    final curBack = _backTween.transform(curved);
    final curPlay = _playTween.transform(curved);
    final curNext = _nextTween.transform(curved);

    final targetBack = _targetBackWeight;
    final targetPlay = _targetPlayWeight;
    final targetNext = _targetNextWeight;

    if (reduced) {
      _backTween = Tween<double>(begin: targetBack, end: targetBack);
      _playTween = Tween<double>(begin: targetPlay, end: targetPlay);
      _nextTween = Tween<double>(begin: targetNext, end: targetNext);
      _weightCtrl.value = 1.0;
      return;
    }

    _backTween = Tween<double>(begin: curBack, end: targetBack);
    _playTween = Tween<double>(begin: curPlay, end: targetPlay);
    _nextTween = Tween<double>(begin: curNext, end: targetNext);
    _weightCtrl.forward(from: 0.0);
  }

  void _setPressed({bool? prev, bool? play, bool? next}) {
    var changed = false;
    if (prev != null && _prevPressed != prev) {
      _prevPressed = prev;
      changed = true;
    }
    if (play != null && _playPressed != play) {
      _playPressed = play;
      changed = true;
    }
    if (next != null && _nextPressed != next) {
      _nextPressed = next;
      changed = true;
    }
    if (changed) {
      setState(() {});
      _retargetWeights();
    }
  }

  @override
  void dispose() {
    _weightCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final reduced = MetrolistMotion.isReducedMotion(context);
    final isCompact = widget.buttonHeight < 52.0;
    final gap = isCompact ? 6.0 : 8.0;
    final sideRadius = BorderRadius.circular(widget.buttonHeight / 2.0);
    final iconSize = isCompact ? 20.0 : 24.0;
    final playIconSize = isCompact ? 20.0 : 26.0;

    final double playCorner;
    if (_playPressed && !reduced) {
      playCorner = 8.0;
    } else if (isCompact) {
      playCorner = widget.playing ? 14.0 : widget.buttonHeight / 2.0;
    } else {
      playCorner = widget.playing ? 18.0 : widget.buttonHeight / 2.0;
    }

    final sideBg = widget.sideContainerColor ?? cs.surfaceContainerHighest;
    final sideFg = widget.sideContentColor ?? cs.onSurfaceVariant;
    final centerBg = widget.centerContainerColor ?? cs.primaryContainer;
    final centerFg = widget.centerContentColor ?? cs.onPrimaryContainer;

    return ConstrainedBox(
      constraints: BoxConstraints(maxWidth: widget.maxWidth),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final boundedW = constraints.hasBoundedWidth
              ? math.min(constraints.maxWidth, widget.maxWidth)
              : widget.maxWidth;
          return AnimatedBuilder(
            animation: _weightCtrl,
            builder: (context, _) {
              final t = reduced
                  ? 1.0
                  : MetrolistMotion.pressSpring.transform(_weightCtrl.value);
              final backW = _backTween.transform(t).clamp(0.25, 2.0);
              final playW = _playTween.transform(t).clamp(0.4, 4.0);
              final nextW = _nextTween.transform(t).clamp(0.25, 2.0);
              final total = backW + playW + nextW;
              final available = (boundedW - gap * 2.0).clamp(
                0.0,
                double.infinity,
              );
              final backPx = (available * backW / total).roundToDouble();
              final nextPx = (available * nextW / total).roundToDouble();
              final playPx = (available - backPx - nextPx).clamp(
                0.0,
                double.infinity,
              );

              return SizedBox(
                width: boundedW,
                height: widget.buttonHeight,
                child: Row(
                  children: [
                    // Previous button
                    Tooltip(
                      message: widget.previousTooltip,
                      child: SizedBox(
                        width: backPx,
                        height: widget.buttonHeight,
                        child: Material(
                          color: sideBg,
                          borderRadius: sideRadius,
                          clipBehavior: Clip.antiAlias,
                          child: InkWell(
                            borderRadius: sideRadius,
                            onTap: widget.onPrevious,
                            onHighlightChanged: (v) => _setPressed(prev: v),
                            child: Center(
                              child: Icon(
                                Icons.skip_previous_rounded,
                                size: iconSize,
                                color: sideFg,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    SizedBox(width: gap),
                    // Morphing Play / Pause center button
                    Expanded(
                      child: Tooltip(
                        message: widget.playing
                            ? widget.pauseLabel
                            : widget.playLabel,
                        child: SizedBox(
                          height: widget.buttonHeight,
                          child: AnimatedContainer(
                            duration: MetrolistMotion.duration(
                              context,
                              MetrolistMotion.pressDuration,
                            ),
                            curve: MetrolistMotion.curve(
                              context,
                              MetrolistMotion.spatialStandard,
                            ),
                            decoration: BoxDecoration(
                              color: centerBg,
                              borderRadius: BorderRadius.circular(playCorner),
                            ),
                            clipBehavior: Clip.antiAlias,
                            child: Material(
                              color: Colors.transparent,
                              child: InkWell(
                                borderRadius: BorderRadius.circular(playCorner),
                                onTap: widget.onTogglePlay,
                                onHighlightChanged: (v) => _setPressed(play: v),
                                child: Center(
                                  child: _buildPlayPauseContent(
                                    context,
                                    reduced: reduced,
                                    isCompact: isCompact,
                                    playIconSize: playIconSize,
                                    fgColor: centerFg,
                                    availableWidth: playPx,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    SizedBox(width: gap),
                    // Next button
                    Tooltip(
                      message: widget.nextTooltip,
                      child: SizedBox(
                        width: nextPx,
                        height: widget.buttonHeight,
                        child: Material(
                          color: sideBg,
                          borderRadius: sideRadius,
                          clipBehavior: Clip.antiAlias,
                          child: InkWell(
                            borderRadius: sideRadius,
                            onTap: widget.onNext,
                            onHighlightChanged: (v) => _setPressed(next: v),
                            child: Center(
                              child: Icon(
                                Icons.skip_next_rounded,
                                size: iconSize,
                                color: sideFg,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              );
            },
          );
        },
      ),
    );
  }

  Widget _buildPlayPauseContent(
    BuildContext context, {
    required bool reduced,
    required bool isCompact,
    required double playIconSize,
    required Color fgColor,
    required double availableWidth,
  }) {
    if (widget.loading) {
      return SizedBox(
        width: isCompact ? 18 : 22,
        height: isCompact ? 18 : 22,
        child: CircularProgressIndicator(strokeWidth: 2.4, color: fgColor),
      );
    }

    final showLabel = widget.showLabels && availableWidth >= 92.0;
    final iconWidget = AnimatedSwitcher(
      duration: MetrolistMotion.duration(
        context,
        const Duration(milliseconds: 220),
      ),
      transitionBuilder: (child, anim) {
        if (reduced) return child;
        return FadeTransition(
          opacity: anim,
          child: ScaleTransition(
            scale: Tween<double>(
              begin: 0.72,
              end: 1.0,
            ).animate(CurvedAnimation(parent: anim, curve: Curves.easeOutBack)),
            child: child,
          ),
        );
      },
      child: Icon(
        widget.playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
        key: ValueKey<bool>(widget.playing),
        size: playIconSize,
        color: fgColor,
      ),
    );

    if (!showLabel) return iconWidget;

    final label = widget.playing ? widget.pauseLabel : widget.playLabel;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          iconWidget,
          SizedBox(width: isCompact ? 5 : 8),
          Flexible(
            child: AnimatedSwitcher(
              duration: MetrolistMotion.duration(
                context,
                MetrolistMotion.fastEffectsIn,
              ),
              transitionBuilder: (child, anim) {
                if (reduced) return child;
                final isIncoming = child.key == ValueKey<String>(label);
                final offsetTween = Tween<Offset>(
                  begin: Offset(0, isIncoming ? 0.35 : -0.35),
                  end: Offset.zero,
                );
                return FadeTransition(
                  opacity: anim,
                  child: SlideTransition(
                    position: offsetTween.animate(
                      CurvedAnimation(
                        parent: anim,
                        curve: MetrolistMotion.fastEffectsCurve,
                      ),
                    ),
                    child: child,
                  ),
                );
              },
              child: Text(
                label,
                key: ValueKey<String>(label),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: isCompact ? 14 : 16,
                  fontWeight: FontWeight.w600,
                  color: fgColor,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Synced lyrics list mirroring v14 LyricsView:
/// - Smooth centered auto-scrolling to active lyric line
/// - Top & bottom fading edges
/// - Distance-based active/inactive emphasis & subtle scale
/// - Manual scroll pause detection + animated "Auto-scroll" resume pill
/// - Reduced-motion jumpTo fallback and no scale animations
class SyncedLyricsList extends StatefulWidget {
  final ValueListenable<double>? progress;
  final int Function()? position;
  const SyncedLyricsList({
    this.progress,
    this.position,
    super.key,
    this.onShare,
    required this.lines,
    required this.activeIndex,
    required this.waiting,
    required this.trackKey,
    required this.loadingLabel,
    required this.emptyLabel,
    required this.onSeek,
    this.autoScrollLabel = 'Sync lyrics',
    this.autoScroll = true,
    this.tapSeek = true,
    this.neutral = false,
    this.lineSpacing = 1.3,
    this.textScale = 1.0,
    this.textAlign = TextAlign.center,
    this.compact = false,
  });

  final List<LyricLine> lines;
  final int activeIndex;
  final bool waiting;
  final String trackKey;
  final String loadingLabel;
  final String emptyLabel;
  final String autoScrollLabel;
  final bool autoScroll, tapSeek, neutral;
  final double lineSpacing;
  final ValueChanged<String>? onShare;
  final ValueChanged<int> onSeek;
  final double textScale;
  final TextAlign textAlign;
  final bool compact;

  @override
  State<SyncedLyricsList> createState() => _SyncedLyricsListState();
}

typedef _LyricsListConfig = ({
  ColorScheme cs,
  bool isSynced,
  bool neutral,
  bool compact,
  double lineSpacing,
  double textScale,
  TextAlign textAlign,
  bool reduced,
  bool tapSeek,
  String trackKey,
  int lineCount,
});

typedef _LyricLineStyle = ({
  bool active,
  Color bgColor,
  double scale,
  Color textColor,
  double fontSize,
  FontWeight fontWeight,
  bool selected,
});

class _SyncedLyricsListState extends State<SyncedLyricsList> {
  final ScrollController _scrollCtrl = ScrollController();
  final Map<int, GlobalKey> _lineKeys = {};

  late bool _isSynced = _computeSynced(widget.lines);
  late bool _autoScrollEnabled = widget.autoScroll;
  bool _isFirstPass = true;
  int _programmaticScrolls = 0;
  int _lastScrolledActive = -2;
  double _viewportHeight = 0;
  bool _pointerDown = false;
  bool _scrollScheduled = false;
  bool _pendingForceJump = false;

  ColorScheme? _cs;
  bool _reduced = false;
  final List<ValueNotifier<_LyricLineStyle>> _lineNotifiers = [];

  _LyricsListConfig? _lastListConfig;
  List<LyricLine>? _lastLinesRef;
  (bool, bool, String, int, bool)? _lastOuterStateKey;
  Widget? _cachedOuterTree;

  // v14 LYRICS_SHARE_LINE_LIMIT.
  static const _selectionLimit = 5;
  final Set<int> _selected = {};
  bool _limitReached = false;
  final Map<int, FocusNode> _lineFocus = {};

  static bool _computeSynced(List<LyricLine> lines) {
    for (var i = 0; i < lines.length; i++) {
      if (lines[i].timeMs >= 0) return true;
    }
    return false;
  }

  _LyricLineStyle _computeLineStyle(int listIdx, ColorScheme cs, bool reduced) {
    final line = widget.lines[listIdx];
    final isActive = _isSynced && widget.activeIndex == line.index;
    final distance = widget.activeIndex >= 0
        ? (line.index - widget.activeIndex).abs()
        : 0;
    final selectionActive = _selected.isNotEmpty;
    final double textAlpha;
    if (!_isSynced) {
      textAlpha = 0.88;
    } else if (isActive) {
      textAlpha = 1.0;
    } else if (!_autoScrollEnabled || selectionActive) {
      textAlpha = 0.80;
    } else if (distance == 1) {
      textAlpha = 0.64;
    } else if (distance == 2) {
      textAlpha = 0.48;
    } else {
      textAlpha = 0.34;
    }
    final baseSize = (widget.compact ? 15.5 : 16.5) * widget.textScale;
    final activeSize = (widget.compact ? 18.0 : 19.5) * widget.textScale;
    final selected = selectionActive && _selected.contains(listIdx);
    final textColor = isActive
        ? (widget.neutral ? cs.onSurface : cs.primary)
        : cs.onSurface.withValues(alpha: textAlpha);
    final bgColor = selected
        ? cs.primary.withValues(alpha: 0.2)
        : isActive && !widget.neutral
        ? cs.secondaryContainer.withValues(alpha: 0.48)
        : Colors.transparent;
    return (
      bgColor: bgColor,
      scale: (!reduced && isActive) ? 1.03 : 1.0,
      textColor: textColor,
      fontSize: isActive ? activeSize : baseSize,
      fontWeight: isActive ? FontWeight.w700 : FontWeight.w600,
      active: isActive,
      selected: selected,
    );
  }

  void _syncLineStyles() {
    final cs = _cs;
    if (cs == null) return;
    final count = widget.lines.length;
    while (_lineNotifiers.length > count) {
      _lineNotifiers.removeLast().dispose();
    }
    for (var i = 0; i < count; i++) {
      final style = _computeLineStyle(i, cs, _reduced);
      if (i < _lineNotifiers.length) {
        if (_lineNotifiers[i].value != style) {
          _lineNotifiers[i].value = style;
        }
      } else {
        _lineNotifiers.add(ValueNotifier<_LyricLineStyle>(style));
      }
    }
  }

  void _requestAutoScroll({bool forceJump = false}) {
    if (forceJump) _pendingForceJump = true;
    if (_scrollScheduled) return;
    _scrollScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _scrollScheduled = false;
      final force = _pendingForceJump;
      _pendingForceJump = false;
      if (mounted) _scheduleAutoScroll(forceJump: force);
    });
  }

  void _pruneFocusNodes(int maxLength) {
    if (_lineFocus.isEmpty) return;
    final stale = <int>[];
    for (final key in _lineFocus.keys) {
      if (key >= maxLength) stale.add(key);
    }
    for (final key in stale) {
      _lineFocus.remove(key)?.dispose();
    }
  }

  @override
  void initState() {
    super.initState();
    // Runs before focused shortcuts, so Escape cancels the selection before
    // any page or side sheet closes, wherever focus currently is.
    FocusManager.instance.addEarlyKeyEventHandler(_handleSelectionKey);
    _requestAutoScroll(forceJump: true);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final nextCs = Theme.of(context).colorScheme;
    final nextReduced = MetrolistMotion.isReducedMotion(context);
    if (_cs != nextCs || _reduced != nextReduced) {
      _cs = nextCs;
      _reduced = nextReduced;
      _syncLineStyles();
    }
  }

  @override
  void didUpdateWidget(covariant SyncedLyricsList oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.lines, widget.lines)) {
      _isSynced = _computeSynced(widget.lines);
      _pruneFocusNodes(widget.lines.length);
    }
    if (oldWidget.trackKey != widget.trackKey ||
        oldWidget.tapSeek != widget.tapSeek ||
        (!identical(oldWidget.lines, widget.lines) &&
            (oldWidget.lines.length != widget.lines.length ||
                _selected.any(
                  (i) => oldWidget.lines[i].text != widget.lines[i].text,
                )))) {
      _selected.clear();
      _limitReached = false;
    }
    if (oldWidget.autoScroll != widget.autoScroll ||
        oldWidget.trackKey != widget.trackKey ||
        oldWidget.lines.length != widget.lines.length) {
      _lineKeys.clear();
      _lastListConfig = null;
      _cachedOuterTree = null;
      _autoScrollEnabled = widget.autoScroll;
      _isFirstPass = true;
      _lastScrolledActive = -2;
      _syncLineStyles();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        if (_isSynced && widget.activeIndex >= 0) {
          _scheduleAutoScroll(forceJump: true);
        } else if (_scrollCtrl.hasClients) {
          _jumpProgrammatic(0.0);
        }
      });
      return;
    }
    _syncLineStyles();
    if (oldWidget.activeIndex != widget.activeIndex &&
        _autoScrollEnabled &&
        _isSynced) {
      _requestAutoScroll();
    }
  }

  @override
  void dispose() {
    FocusManager.instance.removeEarlyKeyEventHandler(_handleSelectionKey);
    for (final node in _lineFocus.values) {
      node.dispose();
    }
    for (final notifier in _lineNotifiers) {
      notifier.dispose();
    }
    _scrollCtrl.dispose();
    super.dispose();
  }

  GlobalKey _keyFor(int index) =>
      _lineKeys.putIfAbsent(index, () => GlobalKey());

  void _jumpProgrammatic(double offset) {
    if (!_scrollCtrl.hasClients) return;
    final clamped = offset.clamp(
      _scrollCtrl.position.minScrollExtent,
      _scrollCtrl.position.maxScrollExtent,
    );
    _programmaticScrolls++;
    try {
      _scrollCtrl.jumpTo(clamped);
    } finally {
      _programmaticScrolls = math.max(0, _programmaticScrolls - 1);
    }
  }

  Future<void> _animateProgrammatic(double offset) async {
    if (!_scrollCtrl.hasClients) return;
    final minExtent = _scrollCtrl.position.minScrollExtent;
    final maxExtent = _scrollCtrl.position.maxScrollExtent;
    final clamped = offset.clamp(minExtent, maxExtent);
    final signedDelta = clamped - _scrollCtrl.offset;
    final absDelta = signedDelta.abs();
    if (absDelta < 1.5) return;

    _programmaticScrolls++;
    try {
      // Match v14 LyricsView lead-in for far seeks: jump near the target and
      // smoothly ease only the final 35% of viewport height.
      double animateDelta = absDelta;
      if (_viewportHeight > 0 && absDelta > _viewportHeight * 1.6) {
        final leadPx = _viewportHeight * 0.35;
        final leadStart = (clamped - signedDelta.sign * leadPx).clamp(
          minExtent,
          maxExtent,
        );
        _scrollCtrl.jumpTo(leadStart);
        animateDelta = (clamped - leadStart).abs();
        if (animateDelta < 1.5) return;
      }
      await _scrollCtrl.animateTo(
        clamped,
        duration: MetrolistMotion.lyricScrollDurationFor(
          animateDelta,
          _viewportHeight,
        ),
        curve: MetrolistMotion.wideLyricsCurve,
      );
    } catch (_) {
      // Ignore interrupted scroll animations.
    } finally {
      _programmaticScrolls = math.max(0, _programmaticScrolls - 1);
    }
  }

  double? _computeTargetOffsetForLine(int activeIndex) {
    if (!_scrollCtrl.hasClients || _viewportHeight <= 0) return null;
    final key = _lineKeys[activeIndex];
    final itemCtx = key?.currentContext;
    if (itemCtx == null) return null;
    final itemBox = itemCtx.findRenderObject() as RenderBox?;
    final scrollBox = context.findRenderObject() as RenderBox?;
    if (itemBox == null || scrollBox == null || !itemBox.attached) return null;

    final itemTopInViewport = itemBox
        .localToGlobal(Offset.zero, ancestor: scrollBox)
        .dy;
    final itemCenterInViewport = itemTopInViewport + itemBox.size.height / 2.0;
    final anchorY = _viewportHeight * 0.44;
    final delta = itemCenterInViewport - anchorY;
    return _scrollCtrl.offset + delta;
  }

  void _scheduleAutoScroll({bool forceJump = false}) {
    if (!mounted || !_isSynced || !_autoScrollEnabled || _selected.isNotEmpty) {
      return;
    }
    final active = widget.activeIndex;
    if (active < 0) return;
    if (!forceJump && active == _lastScrolledActive && !_isFirstPass) return;

    final targetOffset = _computeTargetOffsetForLine(active);
    if (targetOffset == null) return;

    _lastScrolledActive = active;
    final reduced = MetrolistMotion.isReducedMotion(context);
    if (forceJump || _isFirstPass || reduced) {
      _isFirstPass = false;
      _jumpProgrammatic(targetOffset);
    } else {
      _animateProgrammatic(targetOffset);
    }
  }

  void _pauseAutoScrollFromUser() {
    if (!_isSynced || !_autoScrollEnabled) return;
    setState(() {
      _autoScrollEnabled = false;
      _syncLineStyles();
    });
  }

  void _resumeAutoScroll() {
    setState(() {
      _autoScrollEnabled = true;
      _lastScrolledActive = -2;
      _syncLineStyles();
    });
    _requestAutoScroll();
  }

  FocusNode _focusFor(int index) => _lineFocus.putIfAbsent(
    index,
    () => FocusNode(debugLabel: 'lyric $index'),
  );

  int? get _focusedLine {
    for (final entry in _lineFocus.entries) {
      if (entry.value.hasPrimaryFocus) return entry.key;
    }
    return null;
  }

  void _toggleSelected(int index) {
    if (widget.lines[index].text.trim().isEmpty) return;
    setState(() {
      _limitReached = false;
      if (!_selected.remove(index)) {
        if (_selected.length < _selectionLimit) {
          _selected.add(index);
        } else {
          _limitReached = true;
        }
      }
      _syncLineStyles();
    });
    if (_selected.isEmpty) _followAfterSelection();
  }

  void _clearSelection() {
    setState(() {
      _selected.clear();
      _limitReached = false;
      _syncLineStyles();
    });
    _followAfterSelection();
  }

  void _followAfterSelection() {
    if (_autoScrollEnabled) _resumeAutoScroll();
  }

  Future<void> _copy(Iterable<int> indices) async {
    final sorted = indices.toList()..sort();
    final text = sorted.map((i) => widget.lines[i].text).join('\n');
    final messenger = ScaffoldMessenger.maybeOf(context);
    await Clipboard.setData(ClipboardData(text: text));
    if (!mounted) return;
    if (_selected.isNotEmpty) _clearSelection();
    messenger?.showSnackBar(
      const SnackBar(
        content: Text('Lyrics copied'),
        duration: Duration(seconds: 2),
      ),
    );
  }

  KeyEventResult _handleSelectionKey(KeyEvent event) {
    if (_selected.isEmpty ||
        event is! KeyDownEvent ||
        !(ModalRoute.of(context)?.isCurrent ?? true) ||
        FocusManager.instance.primaryFocus?.context
                ?.findAncestorWidgetOfExactType<EditableText>() !=
            null) {
      return KeyEventResult.ignored;
    }
    final keyboard = HardwareKeyboard.instance;
    if (event.logicalKey == LogicalKeyboardKey.escape) {
      _clearSelection();
    } else if (event.logicalKey == LogicalKeyboardKey.keyC &&
        (keyboard.isControlPressed || keyboard.isMetaPressed)) {
      _copy(_selected);
    } else {
      return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  /// Keys for a focused line. They take priority over the shell's playback
  /// keys (Space, up and down) only while a lyric line has focus.
  KeyEventResult _handleLineKey(FocusNode _, KeyEvent event) {
    final index = _focusedLine;
    if (index == null || event is KeyUpEvent) return KeyEventResult.ignored;
    final key = event.logicalKey;
    final keyboard = HardwareKeyboard.instance;
    if (keyboard.isControlPressed || keyboard.isMetaPressed) {
      if (key != LogicalKeyboardKey.keyC) return KeyEventResult.ignored;
      _copy([index]);
    } else if (key == LogicalKeyboardKey.arrowUp ||
        key == LogicalKeyboardKey.arrowDown) {
      final step = key == LogicalKeyboardKey.arrowUp ? -1 : 1;
      var next = index + step;
      while (next >= 0 &&
          next < widget.lines.length &&
          widget.lines[next].text.trim().isEmpty) {
        next += step;
      }
      if (next >= 0 && next < widget.lines.length) {
        _pauseAutoScrollFromUser();
        _focusFor(next).requestFocus();
        final lineContext = _lineKeys[widget.lines[next].index]?.currentContext;
        if (lineContext != null) {
          Scrollable.ensureVisible(lineContext, alignment: 0.5);
        }
      }
    } else if (key == LogicalKeyboardKey.space ||
        key == LogicalKeyboardKey.contextMenu ||
        (key == LogicalKeyboardKey.f10 && keyboard.isShiftPressed)) {
      if (event is KeyDownEvent) _toggleSelected(index);
    } else {
      return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final reduced = MetrolistMotion.isReducedMotion(context);

    if (widget.waiting && widget.lines.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: 24,
              height: 24,
              child: CircularProgressIndicator(
                strokeWidth: 2.5,
                color: cs.primary,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              widget.loadingLabel,
              style: TextStyle(color: cs.onSurfaceVariant),
            ),
          ],
        ),
      );
    }

    if (widget.lines.isEmpty) {
      return Center(
        child: Text(
          widget.emptyLabel,
          style: TextStyle(color: cs.onSurfaceVariant),
        ),
      );
    }

    final listConfig = (
      cs: cs,
      isSynced: _isSynced,
      neutral: widget.neutral,
      compact: widget.compact,
      lineSpacing: widget.lineSpacing,
      textScale: widget.textScale,
      textAlign: widget.textAlign,
      reduced: reduced,
      tapSeek: widget.tapSeek,
      trackKey: widget.trackKey,
      lineCount: widget.lines.length,
    );
    final selectionActive = _selected.isNotEmpty;
    final showResumePill =
        widget.autoScroll &&
        !_autoScrollEnabled &&
        _isSynced &&
        !selectionActive;
    final outerKey = (
      selectionActive,
      showResumePill,
      widget.autoScrollLabel,
      _selected.length,
      _limitReached,
    );

    if (_cachedOuterTree != null &&
        _lastListConfig == listConfig &&
        identical(_lastLinesRef, widget.lines) &&
        _lastOuterStateKey == outerKey) {
      return _cachedOuterTree!;
    }

    _lastListConfig = listConfig;
    _lastLinesRef = widget.lines;
    _lastOuterStateKey = outerKey;

    final lineWidgets = List<Widget>.generate(
      widget.lines.length,
      (i) => _buildLine(
        line: widget.lines[i],
        listIdx: i,
        styleListenable: _lineNotifiers[i],
        selectionActive: selectionActive,
        reduced: reduced,
      ),
      growable: false,
    );

    final resumePill = _LyricsResumePill(
      visible: showResumePill,
      label: widget.autoScrollLabel,
      reduced: reduced,
      onResume: _resumeAutoScroll,
    );

    return _cachedOuterTree = LayoutBuilder(
      builder: (context, constraints) {
        final vh = constraints.maxHeight.isFinite
            ? constraints.maxHeight
            : 400.0;
        final prevVh = _viewportHeight;
        _viewportHeight = vh;
        if ((prevVh - vh).abs() > 4.0 && _autoScrollEnabled && _isSynced) {
          _requestAutoScroll(forceJump: true);
        }

        final verticalPad = _isSynced ? (vh * 0.40).clamp(48.0, 260.0) : 24.0;
        final fadeStop = widget.compact ? 0.08 : 0.14;

        return Stack(
          children: [
            RepaintBoundary(
              child: Listener(
                // A scrollbar thumb drag only reports plain scroll updates.
                onPointerDown: (_) => _pointerDown = true,
                onPointerUp: (_) => _pointerDown = false,
                onPointerCancel: (_) => _pointerDown = false,
                onPointerSignal: (event) {
                  if (event is PointerScrollEvent &&
                      event.scrollDelta.dy.abs() > 0.5) {
                    _pauseAutoScrollFromUser();
                  }
                },
                child: NotificationListener<ScrollNotification>(
                  onNotification: (notification) {
                    if (notification is UserScrollNotification &&
                        notification.direction != ScrollDirection.idle) {
                      _pauseAutoScrollFromUser();
                    } else if (notification is ScrollUpdateNotification &&
                        (notification.dragDetails != null ||
                            (_pointerDown && _programmaticScrolls == 0))) {
                      _pauseAutoScrollFromUser();
                    }
                    return false;
                  },
                  child: ShaderMask(
                    shaderCallback: (rect) => LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: const [
                        Colors.transparent,
                        Colors.white,
                        Colors.white,
                        Colors.transparent,
                      ],
                      stops: [0.0, fadeStop, 1.0 - fadeStop, 1.0],
                    ).createShader(rect),
                    blendMode: BlendMode.dstIn,
                    child: Focus(
                      canRequestFocus: false,
                      skipTraversal: true,
                      onKeyEvent: _handleLineKey,
                      child: SingleChildScrollView(
                        controller: _scrollCtrl,
                        padding: EdgeInsets.symmetric(
                          horizontal: widget.compact ? 4 : 8,
                          vertical: verticalPad,
                        ),
                        child: Material(
                          type: MaterialType.transparency,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              for (var i = 0; i < lineWidgets.length; i += 8)
                                RepaintBoundary(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: lineWidgets.sublist(
                                      i,
                                      math.min(i + 8, lineWidgets.length),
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
            ),
            if (selectionActive)
              Positioned(
                left: 8,
                right: 8,
                bottom: 8,
                child: _buildSelectionBar(cs),
              ),
            // Animated auto-scroll resume pill matching v14 LyricsView.kt
            Positioned(left: 0, right: 0, bottom: 16, child: resumePill),
          ],
        );
      },
    );
  }

  Widget _buildSelectionBar(ColorScheme cs) {
    return Material(
      color: cs.surfaceContainerHigh,
      elevation: 6,
      borderRadius: BorderRadius.circular(24),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        child: Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 8,
          children: [
            Semantics(
              liveRegion: true,
              child: Text(
                _limitReached
                    ? 'You can select up to $_selectionLimit lines'
                    : '${_selected.length}/$_selectionLimit selected',
                style: TextStyle(color: _limitReached ? cs.error : null),
              ),
            ),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextButton(
                  onPressed: _clearSelection,
                  child: const Text('Cancel'),
                ),
                if (widget.onShare != null)
                  IconButton(
                    tooltip: 'Share lyrics',
                    icon: const Icon(Icons.share_outlined),
                    onPressed: () {
                      final lines = _selected.toList()..sort();
                      widget.onShare!(
                        lines.map((i) => widget.lines[i].text).join('\n'),
                      );
                    },
                  ),
                TextButton.icon(
                  onPressed: () => _copy(_selected),
                  icon: const Icon(Icons.copy_rounded, size: 18),
                  label: const Text('Copy'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLine({
    required LyricLine line,
    required int listIdx,
    required ValueListenable<_LyricLineStyle> styleListenable,
    required bool selectionActive,
    required bool reduced,
  }) {
    final selectable = line.text.trim().isNotEmpty;
    final seekable = widget.tapSeek && line.timeMs >= 0;

    return Padding(
      key: _keyFor(line.index),
      padding: EdgeInsets.symmetric(vertical: widget.compact ? 3 : 5),
      child: InkWell(
        focusNode: selectable ? _focusFor(listIdx) : null,
        onFocusChange: (focused) {
          if (focused &&
              HardwareKeyboard.instance.isLogicalKeyPressed(
                LogicalKeyboardKey.tab,
              )) {
            _pauseAutoScrollFromUser();
          }
        },
        borderRadius: BorderRadius.circular(14),
        onTap: selectionActive && selectable
            ? () => _toggleSelected(listIdx)
            : seekable
            ? () {
                widget.onSeek(line.timeMs);
                if (widget.autoScroll && !_autoScrollEnabled) {
                  _resumeAutoScroll();
                }
              }
            // v14: with click to seek off, a click starts a selection.
            : selectable && _isSynced
            ? () => _toggleSelected(listIdx)
            : null,
        onLongPress: selectable
            ? () {
                if (!_selected.contains(listIdx)) _toggleSelected(listIdx);
              }
            : null,
        onSecondaryTap: selectable ? () => _toggleSelected(listIdx) : null,
        child: _AnimatedLyricLine(
          styleListenable: styleListenable,
          scaleAlignment: widget.textAlign == TextAlign.start
              ? Alignment.centerLeft
              : Alignment.center,
          lineSpacing: widget.lineSpacing,
          textAlign: widget.textAlign,
          padding: EdgeInsets.symmetric(
            horizontal: widget.compact ? 10 : 14,
            vertical: widget.compact ? 10 : 12,
          ),
          reduced: reduced,
          line: line,
          progress: widget.progress,
          position: widget.position,
        ),
      ),
    );
  }
}

class _LyricsResumePill extends StatelessWidget {
  const _LyricsResumePill({
    required this.visible,
    required this.label,
    required this.reduced,
    required this.onResume,
  });

  final bool visible;
  final String label;
  final bool reduced;
  final VoidCallback onResume;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      ignoring: !visible,
      child: Center(
        child: AnimatedSlide(
          offset: visible ? Offset.zero : const Offset(0, 0.9),
          duration: reduced
              ? Duration.zero
              : MetrolistMotion.sidePaneEnterDuration,
          curve: reduced ? Curves.linear : MetrolistMotion.spatialStandard,
          child: AnimatedOpacity(
            opacity: visible ? 1.0 : 0.0,
            duration: reduced ? Duration.zero : MetrolistMotion.fastEffectsIn,
            curve: MetrolistMotion.fastEffectsCurve,
            child: FilledButton.tonalIcon(
              onPressed: onResume,
              style: FilledButton.styleFrom(
                shape: const StadiumBorder(),
                elevation: 2,
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 10,
                ),
              ),
              icon: const Icon(Icons.sync_rounded, size: 18),
              label: Text(label),
            ),
          ),
        ),
      ),
    );
  }
}

/// Single-controller lyric line transition replacing three nested
/// ImplicitlyAnimatedWidgets (AnimatedContainer + AnimatedScale +
/// AnimatedDefaultTextStyle). Driven by per-line [styleListenable] so active
/// line ticks never rebuild unchanged rows or parent scroll/InkWell trees.
class _AnimatedLyricLine extends StatefulWidget {
  final LyricLine line;
  final ValueListenable<double>? progress;
  final int Function()? position;
  const _AnimatedLyricLine({
    required this.progress,
    required this.position,
    required this.line,
    required this.styleListenable,
    required this.scaleAlignment,
    required this.lineSpacing,
    required this.textAlign,
    required this.padding,
    required this.reduced,
  });

  final ValueListenable<_LyricLineStyle> styleListenable;
  final Alignment scaleAlignment;
  final double lineSpacing;
  final TextAlign textAlign;
  final EdgeInsets padding;
  final bool reduced;

  @override
  State<_AnimatedLyricLine> createState() => _AnimatedLyricLineState();
}

class _AnimatedLyricLineState extends State<_AnimatedLyricLine>
    with SingleTickerProviderStateMixin {
  late _LyricLineStyle _target = widget.styleListenable.value;
  AnimationController? _ctrl;
  ColorTween? _bgTween;
  ColorTween? _textColorTween;
  Tween<double>? _scaleTween;
  Color? _lastBg;
  Color? _lastTextColor;
  double? _lastScale;

  @override
  void initState() {
    super.initState();
    widget.styleListenable.addListener(_onStyleChanged);
  }

  @override
  void didUpdateWidget(covariant _AnimatedLyricLine oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.styleListenable != widget.styleListenable) {
      oldWidget.styleListenable.removeListener(_onStyleChanged);
      widget.styleListenable.addListener(_onStyleChanged);
      _applyStyle(widget.styleListenable.value, triggerRebuild: false);
    } else if (widget.reduced && _ctrl != null) {
      _ctrl!.stop();
      _bgTween = null;
      _textColorTween = null;
      _scaleTween = null;
    }
  }

  void _onStyleChanged() {
    if (!mounted) return;
    _applyStyle(widget.styleListenable.value, triggerRebuild: true);
  }

  void _onTick() {
    if (!mounted || widget.reduced) return;
    final bg = _currentBg();
    final scale = _currentScale();
    final textColor = _currentTextColor();
    if (bg == _lastBg &&
        textColor == _lastTextColor &&
        _lastScale != null &&
        (scale - _lastScale!).abs() < 0.0005) {
      return;
    }
    setState(() {});
  }

  void _applyStyle(_LyricLineStyle next, {required bool triggerRebuild}) {
    final prev = _target;
    if (prev == next) return;
    final animatedChanged =
        prev.bgColor != next.bgColor ||
        prev.textColor != next.textColor ||
        prev.scale != next.scale;
    if (!animatedChanged || widget.reduced) {
      _ctrl?.stop();
      _bgTween = null;
      _textColorTween = null;
      _scaleTween = null;
      _target = next;
      if (triggerRebuild) setState(() {});
      return;
    }

    final startBg = _bgTween != null ? _currentBg() : prev.bgColor;
    final startText = _textColorTween != null
        ? _currentTextColor()
        : prev.textColor;
    final startScale = _scaleTween != null ? _currentScale() : prev.scale;
    _target = next;

    _bgTween = ColorTween(begin: startBg, end: next.bgColor);
    _textColorTween = ColorTween(begin: startText, end: next.textColor);
    _scaleTween = Tween<double>(begin: startScale, end: next.scale);

    final ctrl = _ctrl ??= AnimationController(
      vsync: this,
      duration: MetrolistMotion.lyricLineFadeDuration,
    )..addListener(_onTick);
    ctrl.forward(from: 0.0);
    if (triggerRebuild) setState(() {});
  }

  Color _currentBg() {
    final c = _ctrl;
    if (c == null || _bgTween == null) return _target.bgColor;
    final t = MetrolistMotion.emphasizedDecelerate.transform(c.value);
    return _bgTween!.transform(t) ?? _target.bgColor;
  }

  Color _currentTextColor() {
    final c = _ctrl;
    if (c == null || _textColorTween == null) return _target.textColor;
    final t = MetrolistMotion.fastEffectsCurve.transform(c.value);
    return _textColorTween!.transform(t) ?? _target.textColor;
  }

  double _currentScale() {
    final c = _ctrl;
    if (c == null || _scaleTween == null) return _target.scale;
    final t = MetrolistMotion.emphasizedDecelerate.transform(c.value);
    return _scaleTween!.transform(t);
  }

  @override
  void dispose() {
    widget.styleListenable.removeListener(_onStyleChanged);
    _ctrl?.removeListener(_onTick);
    _ctrl?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bg = widget.reduced ? _target.bgColor : _currentBg();
    final scale = widget.reduced ? _target.scale : _currentScale();
    final textColor = widget.reduced ? _target.textColor : _currentTextColor();
    _lastBg = bg;
    _lastScale = scale;
    _lastTextColor = textColor;

    final style = TextStyle(
      fontSize: _target.fontSize,
      height: widget.lineSpacing,
      fontWeight: _target.fontWeight,
      color: textColor,
    );
    final line = widget.line;
    final plain = Text(line.text, textAlign: widget.textAlign, style: style);
    Widget content = Semantics(
      selected: _target.selected,
      child:
          !_target.active ||
              line.words.isEmpty ||
              widget.progress == null ||
              widget.position == null
          ? plain
          : ValueListenableBuilder<double>(
              valueListenable: widget.progress!,
              builder: (context, _, child) {
                final ms = widget.position!();
                final active = line.words
                    .where((w) => w.start <= ms && ms < w.end)
                    .firstOrNull;
                if (active == null) return plain;
                return Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(text: line.text.substring(0, active.from)),
                      TextSpan(
                        text: line.text.substring(active.from, active.to),
                        style: TextStyle(
                          color: textColor,
                          decoration: TextDecoration.underline,
                        ),
                      ),
                      TextSpan(text: line.text.substring(active.to)),
                    ],
                  ),
                  textAlign: widget.textAlign,
                  style: style.copyWith(
                    color: textColor.withValues(alpha: .65),
                  ),
                );
              },
            ),
    );
    if (line.translation.isNotEmpty) {
      content = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          content,
          Text(
            line.translation,
            textAlign: widget.textAlign,
            style: style.copyWith(
              fontSize: _target.fontSize * .78,
              fontWeight: FontWeight.normal,
            ),
          ),
        ],
      );
    }
    if ((scale - 1.0).abs() > 0.0005) {
      content = Transform.scale(
        scale: scale,
        alignment: widget.scaleAlignment,
        child: content,
      );
    }
    content = Padding(padding: widget.padding, child: content);
    if (bg.a > 0) {
      content = DecoratedBox(
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(14),
        ),
        child: content,
      );
    }
    return content;
  }
}

/// Compact active lyric line overlay mirroring v14 ActiveLyricsLine.kt.
class ActiveLyricCaption extends StatelessWidget {
  const ActiveLyricCaption({
    super.key,
    required this.lines,
    required this.activeIndex,
    this.overArtwork = false,
    this.top = false,
    this.textAlign = TextAlign.center,
  });

  final List<LyricLine> lines;
  final int activeIndex;
  final bool overArtwork, top;
  final TextAlign textAlign;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final reduced = MetrolistMotion.isReducedMotion(context);
    LyricLine? current;
    if (activeIndex >= 0) {
      if (activeIndex < lines.length) {
        final direct = lines[activeIndex];
        if (direct.index == activeIndex &&
            direct.timeMs >= 0 &&
            direct.text.trim().isNotEmpty) {
          current = direct;
        }
      }
      if (current == null) {
        for (final line in lines) {
          if (line.index == activeIndex &&
              line.timeMs >= 0 &&
              line.text.trim().isNotEmpty) {
            current = line;
            break;
          }
        }
      }
    }

    final visible = current != null;
    final textColor = overArtwork ? Colors.white : cs.onSurface;

    return AnimatedSize(
      duration: MetrolistMotion.duration(
        context,
        MetrolistMotion.lyricLineFadeDuration,
      ),
      curve: MetrolistMotion.curve(
        context,
        MetrolistMotion.emphasizedDecelerate,
      ),
      child: visible
          ? Container(
              width: double.infinity,
              decoration: overArtwork
                  ? BoxDecoration(
                      gradient: LinearGradient(
                        begin: top
                            ? Alignment.bottomCenter
                            : Alignment.topCenter,
                        end: top ? Alignment.topCenter : Alignment.bottomCenter,
                        colors: [
                          Colors.transparent,
                          Colors.black.withValues(alpha: 0.68),
                        ],
                      ),
                    )
                  : null,
              padding: overArtwork
                  ? const EdgeInsets.fromLTRB(16, 36, 16, 14)
                  : const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              child: AnimatedSwitcher(
                layoutBuilder: (current, previous) => Stack(
                  alignment: textAlign == TextAlign.start
                      ? Alignment.centerLeft
                      : textAlign == TextAlign.end
                      ? Alignment.centerRight
                      : Alignment.center,
                  children: [...previous, if (current != null) current],
                ),
                duration: MetrolistMotion.duration(
                  context,
                  MetrolistMotion.lyricLineFadeDuration,
                ),
                switchInCurve: MetrolistMotion.fastEffectsCurve,
                switchOutCurve: MetrolistMotion.fastEffectsCurve,
                transitionBuilder: (child, anim) {
                  if (reduced) return child;
                  return FadeTransition(opacity: anim, child: child);
                },
                child: Text(
                  current.text,
                  key: ValueKey<String>('${current.index}:${current.text}'),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  textAlign: textAlign,
                  style: TextStyle(
                    fontSize: overArtwork ? 17 : 15,
                    fontWeight: FontWeight.w700,
                    color: textColor,
                    shadows: overArtwork
                        ? [
                            Shadow(
                              color: Colors.black.withValues(alpha: 0.65),
                              blurRadius: 8,
                            ),
                          ]
                        : null,
                  ),
                ),
              ),
            )
          : const SizedBox.shrink(),
    );
  }
}
