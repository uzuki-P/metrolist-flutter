part of 'widgets.dart';

typedef MediaAction = ({IconData icon, String title, VoidCallback run});

class _MenuEntry {
  const _MenuEntry({
    required this.icon,
    required this.title,
    this.description,
    this.onRun,
    this.enabled = true,
    this.selected = false,
  });

  factory _MenuEntry.fromAction(MediaAction action) =>
      _MenuEntry(icon: action.icon, title: action.title, onRun: action.run);

  final IconData icon;
  final String title;
  final String? description;
  final VoidCallback? onRun;
  final bool enabled;
  final bool selected;

  bool get interactive => enabled && onRun != null;
}

class _MenuGroupSpec {
  const _MenuGroupSpec.static(this.entries) : future = null, build = null;

  const _MenuGroupSpec.async({
    required this.entries,
    required Future<Map<String, dynamic>> this.future,
    required List<_MenuEntry> Function(Map<String, dynamic>?) this.build,
  });

  final List<_MenuEntry> entries;
  final Future<Map<String, dynamic>>? future;
  final List<_MenuEntry> Function(Map<String, dynamic>?)? build;

  bool get isAsync => future != null && build != null;
}

class _MenuFocusIntent extends Intent {
  const _MenuFocusIntent(this.delta, {this.edge = false});
  final int delta;
  final bool edge;
}

class _PopupScaleAnimation extends Animation<double>
    with AnimationWithParentMixin<double> {
  _PopupScaleAnimation(this.parent, this.reduced);

  @override
  final Animation<double> parent;
  final bool reduced;

  @override
  double get value {
    if (reduced) return 1.0;
    final v = parent.value;
    if (parent.status == AnimationStatus.reverse) {
      return 0.95 +
          0.05 * (1.0 - MetrolistMotion.popupExitCurve.transform(1.0 - v));
    }
    return 0.93 + 0.07 * MetrolistMotion.popupEnterCurve.transform(v);
  }
}

class _PopupOpacityAnimation extends Animation<double>
    with AnimationWithParentMixin<double> {
  _PopupOpacityAnimation(this.parent, this.reduced);

  @override
  final Animation<double> parent;
  final bool reduced;

  @override
  double get value {
    if (reduced) return 1.0;
    if (parent.status == AnimationStatus.reverse) {
      return (1.0 -
              MetrolistMotion.popupExitCurve.transform(1.0 - parent.value))
          .clamp(0.0, 1.0);
    }
    // Stay fully opaque on enter so frame 1 is immediately crisp without an
    // offscreen SaveLayer pass.
    return 1.0;
  }
}

/// Cursor-anchored popup with immediate first-frame visibility, zero widget
/// rebuilds during the transition, and exact cursor pivot scaling.
class _MediaPopup extends PopupRoute<VoidCallback> {
  _MediaPopup(this.anchor, this.content, this.reduced);

  final Offset anchor;
  final Widget content;
  final bool reduced;

  Animation<double>? _sourceAnimation;
  _PopupScaleAnimation? _scaleAnimation;
  _PopupOpacityAnimation? _opacityAnimation;

  @override
  Color? get barrierColor => null;
  @override
  bool get barrierDismissible => true;
  @override
  String get barrierLabel => 'Dismiss menu';
  @override
  Duration get transitionDuration =>
      reduced ? Duration.zero : MetrolistMotion.popupEnterDuration;
  @override
  Duration get reverseTransitionDuration =>
      reduced ? Duration.zero : MetrolistMotion.popupExitDuration;

  @override
  Widget buildPage(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
  ) {
    if (!identical(_sourceAnimation, animation)) {
      _sourceAnimation = animation;
      _scaleAnimation = reduced ? null : _PopupScaleAnimation(animation, false);
      _opacityAnimation = reduced
          ? null
          : _PopupOpacityAnimation(animation, false);
    }
    final cached = RepaintBoundary(child: content);
    final body = reduced
        ? cached
        : FadeTransition(opacity: _opacityAnimation!, child: cached);
    return _CursorPopupBox(anchor: anchor, scale: _scaleAnimation, child: body);
  }
}

class _CursorPopupBox extends SingleChildRenderObjectWidget {
  const _CursorPopupBox({
    required this.anchor,
    required this.scale,
    required super.child,
  });

  final Offset anchor;
  final Animation<double>? scale;

  @override
  _RenderCursorPopup createRenderObject(BuildContext context) =>
      _RenderCursorPopup(anchor: anchor, scale: scale);

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderCursorPopup renderObject,
  ) {
    renderObject
      ..anchor = anchor
      ..scale = scale;
  }
}

class _RenderCursorPopup extends RenderShiftedBox {
  _RenderCursorPopup({
    required Offset anchor,
    required Animation<double>? scale,
  }) : _anchor = anchor,
       _scale = scale,
       super(null);

  static const double _margin = 8.0;
  static const double _maxWidth = 360.0;
  static const double _maxHeight = 720.0;

  Offset _anchor;
  Animation<double>? _scale;
  Offset _pivot = Offset.zero;
  double _lastPaintedScale = 1.0;
  final LayerHandle<TransformLayer> _transformLayer =
      LayerHandle<TransformLayer>();

  Offset get anchor => _anchor;
  set anchor(Offset value) {
    if (_anchor == value) return;
    _anchor = value;
    markNeedsLayout();
  }

  Animation<double>? get scale => _scale;
  set scale(Animation<double>? value) {
    if (_scale == value) return;
    if (attached) _scale?.removeListener(_handleScaleChanged);
    _scale = value;
    if (attached) _scale?.addListener(_handleScaleChanged);
    markNeedsPaint();
  }

  void _handleScaleChanged() {
    final next = _scale?.value ?? 1.0;
    if ((next - _lastPaintedScale).abs() < 0.0005 &&
        ((next - 1.0).abs() < 0.0005) ==
            ((_lastPaintedScale - 1.0).abs() < 0.0005)) {
      return;
    }
    markNeedsPaint();
  }

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    _scale?.addListener(_handleScaleChanged);
  }

  @override
  void detach() {
    _scale?.removeListener(_handleScaleChanged);
    super.detach();
  }

  @override
  void dispose() {
    _transformLayer.layer = null;
    super.dispose();
  }

  @override
  bool get alwaysNeedsCompositing => _scale != null;

  @override
  void performLayout() {
    final maxW = constraints.maxWidth;
    final maxH = constraints.maxHeight;
    size = constraints.biggest;
    final c = child;
    if (c == null) return;

    final targetW = math.min(_maxWidth, math.max(0.0, maxW - _margin * 2));
    final targetH = math.min(_maxHeight, math.max(0.0, maxH - _margin * 2));
    c.layout(
      BoxConstraints(minWidth: targetW, maxWidth: targetW, maxHeight: targetH),
      parentUsesSize: true,
    );
    final childSize = c.size;
    final maxX = math.max(_margin, maxW - childSize.width - _margin);
    final maxY = math.max(_margin, maxH - childSize.height - _margin);

    final double dx;
    if (_anchor.dx + childSize.width <= maxW - _margin) {
      dx = _anchor.dx.clamp(_margin, maxX);
    } else if (_anchor.dx - childSize.width >= _margin) {
      dx = (_anchor.dx - childSize.width).clamp(_margin, maxX);
    } else {
      dx = _anchor.dx.clamp(_margin, maxX);
    }

    final double dy;
    if (_anchor.dy + childSize.height <= maxH - _margin) {
      dy = _anchor.dy.clamp(_margin, maxY);
    } else if (_anchor.dy - childSize.height >= _margin) {
      dy = (_anchor.dy - childSize.height).clamp(_margin, maxY);
    } else {
      dy = _anchor.dy.clamp(_margin, maxY);
    }

    (c.parentData! as BoxParentData).offset = Offset(dx, dy);
    _pivot = Offset(
      (_anchor.dx - dx).clamp(0.0, childSize.width),
      (_anchor.dy - dy).clamp(0.0, childSize.height),
    );
  }

  Matrix4? _currentMatrix(Offset childOffset) {
    final s = _scale?.value ?? 1.0;
    if ((s - 1.0).abs() < 0.0005) return null;
    final px = childOffset.dx + _pivot.dx;
    final py = childOffset.dy + _pivot.dy;
    return Matrix4.diagonal3Values(s, s, 1.0)
      ..setTranslationRaw(px * (1.0 - s), py * (1.0 - s), 0.0);
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    final c = child;
    if (c == null) return;
    _lastPaintedScale = _scale?.value ?? 1.0;
    final childOffset = (c.parentData! as BoxParentData).offset;
    final matrix = _currentMatrix(childOffset);
    if (matrix == null) {
      _transformLayer.layer = null;
      context.paintChild(c, offset + childOffset);
      return;
    }
    _transformLayer.layer = context.pushTransform(
      needsCompositing,
      offset,
      matrix,
      (ctx, innerOffset) => ctx.paintChild(c, innerOffset + childOffset),
      oldLayer: _transformLayer.layer,
    );
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) {
    final c = child;
    if (c == null) return false;
    final childOffset = (c.parentData! as BoxParentData).offset;
    final matrix = _currentMatrix(childOffset);
    if (matrix == null) {
      return result.addWithPaintOffset(
        offset: childOffset,
        position: position,
        hitTest: (res, transformed) => c.hitTest(res, position: transformed),
      );
    }
    return result.addWithPaintTransform(
      transform: matrix,
      position: position,
      hitTest: (res, transformed) => res.addWithPaintOffset(
        offset: childOffset,
        position: transformed,
        hitTest: (innerRes, local) => c.hitTest(innerRes, position: local),
      ),
    );
  }

  @override
  void applyPaintTransform(RenderBox child, Matrix4 transform) {
    final childOffset = (child.parentData! as BoxParentData).offset;
    final matrix = _currentMatrix(childOffset);
    if (matrix != null) transform.multiply(matrix);
    super.applyPaintTransform(child, transform);
  }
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
}) {
  return _showMediaMenuEntries(
    context,
    globalPos,
    title: title,
    subtitle: subtitle,
    art: art,
    headerActions: [
      if (like != null) _MenuEntry.fromAction(like),
      if (play != null) _MenuEntry.fromAction(play),
    ],
    primary: [for (final a in primary) _MenuEntry.fromAction(a)],
    groups: [
      for (final g in groups)
        if (g.isNotEmpty)
          _MenuGroupSpec.static([for (final a in g) _MenuEntry.fromAction(a)]),
    ],
  );
}

Future<void> _showMediaMenuEntries(
  BuildContext context,
  Offset globalPos, {
  required String title,
  required String subtitle,
  required String art,
  List<_MenuEntry> headerActions = const [],
  required List<_MenuEntry> primary,
  required List<_MenuGroupSpec> groups,
}) async {
  final nav = Navigator.of(context);
  final overlay = nav.overlay!.context.findRenderObject()! as RenderBox;
  final anchor = overlay.globalToLocal(globalPos);
  final cs = Theme.of(context).colorScheme;
  final reduced = MetrolistMotion.isReducedMotion(context);

  // Follow v14 ContextMediaMenu rule: merge header actions into the primary row
  // when total <= 3, otherwise present them as the first unified action group.
  final topActions = <_MenuEntry>[...headerActions, ...primary];
  final List<_MenuEntry> effectivePrimary;
  final List<_MenuEntry> promotedGroup;
  if (topActions.length <= 3) {
    effectivePrimary = topActions;
    promotedGroup = const [];
  } else {
    effectivePrimary = primary.take(3).toList(growable: false);
    promotedGroup = <_MenuEntry>[...headerActions, ...primary.skip(3)];
  }
  final allGroups = <_MenuGroupSpec>[
    if (promotedGroup.isNotEmpty) _MenuGroupSpec.static(promotedGroup),
    for (final g in groups)
      if (g.isAsync || g.entries.isNotEmpty) g,
  ];
  final content = _MediaMenuSurface(
    colorScheme: cs,
    title: title,
    subtitle: subtitle,
    art: art,
    primary: effectivePrimary,
    groups: allGroups,
  );
  final selection = nav.push(_MediaPopup(anchor, content, reduced));
  if (Platform.isWindows && !reduced) {
    WidgetsBinding.instance.scheduleWarmUpFrame();
  }
  final run = await selection;
  if (context.mounted) run?.call();
}

typedef _MenuItemKey = (int group, int item);

class _MenuItemHandle {
  const _MenuItemHandle({required this.activate, required this.ensureVisible});
  final VoidCallback activate;
  final ValueChanged<ScrollPositionAlignmentPolicy> ensureVisible;
}

class _MenuFocusController {
  final ValueNotifier<_MenuItemKey?> focused = ValueNotifier<_MenuItemKey?>(
    null,
  );
  final Map<_MenuItemKey, _MenuItemHandle> _handles = {};

  void register(_MenuItemKey key, _MenuItemHandle handle) {
    _handles[key] = handle;
  }

  void unregister(_MenuItemKey key, _MenuItemHandle handle) {
    if (identical(_handles[key], handle)) {
      _handles.remove(key);
      if (focused.value == key) focused.value = null;
    }
  }

  void move(_MenuFocusIntent intent) {
    if (_handles.isEmpty) return;
    final keys = _handles.keys.toList(growable: false)
      ..sort((a, b) {
        final cmp = a.$1.compareTo(b.$1);
        return cmp != 0 ? cmp : a.$2.compareTo(b.$2);
      });
    final _MenuItemKey target;
    if (intent.edge) {
      target = intent.delta < 0 ? keys.first : keys.last;
    } else {
      final current = focused.value == null ? -1 : keys.indexOf(focused.value!);
      if (current < 0) {
        target = intent.delta >= 0 ? keys.first : keys.last;
      } else {
        final next = (current + intent.delta) % keys.length;
        target = keys[next < 0 ? next + keys.length : next];
      }
    }
    focused.value = target;
    _handles[target]?.ensureVisible(
      intent.delta >= 0
          ? ScrollPositionAlignmentPolicy.keepVisibleAtEnd
          : ScrollPositionAlignmentPolicy.keepVisibleAtStart,
    );
  }

  void activateFocused() {
    final key = focused.value;
    if (key == null) return;
    _handles[key]?.activate();
  }

  void dispose() {
    _handles.clear();
    focused.dispose();
  }
}

class _MediaMenuSurface extends StatefulWidget {
  const _MediaMenuSurface({
    required this.colorScheme,
    required this.title,
    required this.subtitle,
    required this.art,
    required this.primary,
    required this.groups,
  });

  final ColorScheme colorScheme;
  final String title;
  final String subtitle;
  final String art;
  final List<_MenuEntry> primary;
  final List<_MenuGroupSpec> groups;

  @override
  State<_MediaMenuSurface> createState() => _MediaMenuSurfaceState();
}

class _MediaMenuSurfaceState extends State<_MediaMenuSurface> {
  final _MenuFocusController _focusCtrl = _MenuFocusController();

  static const _shortcuts = <ShortcutActivator, Intent>{
    SingleActivator(LogicalKeyboardKey.escape): DismissIntent(),
    SingleActivator(LogicalKeyboardKey.arrowDown): _MenuFocusIntent(1),
    SingleActivator(LogicalKeyboardKey.arrowUp): _MenuFocusIntent(-1),
    SingleActivator(LogicalKeyboardKey.arrowRight): _MenuFocusIntent(1),
    SingleActivator(LogicalKeyboardKey.arrowLeft): _MenuFocusIntent(-1),
    SingleActivator(LogicalKeyboardKey.tab): _MenuFocusIntent(1),
    SingleActivator(LogicalKeyboardKey.tab, shift: true): _MenuFocusIntent(-1),
    SingleActivator(LogicalKeyboardKey.home): _MenuFocusIntent(-1, edge: true),
    SingleActivator(LogicalKeyboardKey.end): _MenuFocusIntent(1, edge: true),
    SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
    SingleActivator(LogicalKeyboardKey.numpadEnter): ActivateIntent(),
    SingleActivator(LogicalKeyboardKey.space): ActivateIntent(),
  };

  @override
  void dispose() {
    _focusCtrl.dispose();
    super.dispose();
  }

  void _choose(_MenuEntry entry) {
    if (!entry.interactive) return;
    Navigator.of(context).pop(entry.onRun);
  }

  @override
  Widget build(BuildContext context) {
    final cs = widget.colorScheme;
    return Shortcuts(
      shortcuts: _shortcuts,
      child: Actions(
        actions: <Type, Action<Intent>>{
          DismissIntent: CallbackAction<DismissIntent>(
            onInvoke: (_) {
              Navigator.of(context).pop();
              return null;
            },
          ),
          _MenuFocusIntent: CallbackAction<_MenuFocusIntent>(
            onInvoke: (intent) {
              _focusCtrl.move(intent);
              return null;
            },
          ),
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) {
              _focusCtrl.activateFocused();
              return null;
            },
          ),
        },
        child: Focus(
          autofocus: true,
          skipTraversal: true,
          debugLabel: 'MediaMenuRoot',
          child: Semantics(
            scopesRoute: true,
            explicitChildNodes: true,
            label: widget.title.isEmpty
                ? 'Context menu'
                : '${widget.title} menu',
            child: Material(
              color: cs.surfaceContainerLow,
              elevation: 3,
              shadowColor: cs.shadow,
              borderRadius: BorderRadius.circular(28),
              clipBehavior: Clip.antiAlias,
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(8),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  spacing: 6,
                  children: [
                    _MenuHeader(
                      colorScheme: cs,
                      title: widget.title,
                      subtitle: widget.subtitle,
                      art: widget.art,
                    ),
                    if (widget.primary.isNotEmpty)
                      _MenuPrimaryRow(
                        colorScheme: cs,
                        actions: widget.primary,
                        focusCtrl: _focusCtrl,
                        onChoose: _choose,
                      ),
                    for (var g = 0; g < widget.groups.length; g++)
                      if (widget.groups[g].isAsync)
                        _AsyncMenuGroup(
                          colorScheme: cs,
                          groupIndex: g + 1,
                          spec: widget.groups[g],
                          focusCtrl: _focusCtrl,
                          onChoose: _choose,
                        )
                      else
                        _MenuGroupCard(
                          colorScheme: cs,
                          groupIndex: g + 1,
                          actions: widget.groups[g].entries,
                          focusCtrl: _focusCtrl,
                          onChoose: _choose,
                        ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _MenuHeader extends StatelessWidget {
  const _MenuHeader({
    required this.colorScheme,
    required this.title,
    required this.subtitle,
    required this.art,
  });

  final ColorScheme colorScheme;
  final String title;
  final String subtitle;
  final String art;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      child: Row(
        children: [
          MetrolistArtwork(url: art, size: 52, radius: 12),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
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
                      color: colorScheme.onSurfaceVariant,
                      fontSize: 13,
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _MenuPrimaryRow extends StatelessWidget {
  const _MenuPrimaryRow({
    required this.colorScheme,
    required this.actions,
    required this.focusCtrl,
    required this.onChoose,
  });

  final ColorScheme colorScheme;
  final List<_MenuEntry> actions;
  final _MenuFocusController focusCtrl;
  final ValueChanged<_MenuEntry> onChoose;

  @override
  Widget build(BuildContext context) {
    final cs = colorScheme;
    final tiles = <Widget>[];
    for (var i = 0; i < actions.length; i++) {
      final a = actions[i];
      final BorderRadius radius;
      if (actions.length == 1) {
        radius = BorderRadius.circular(20);
      } else {
        final start = Radius.circular(i == 0 ? 20 : 5);
        final end = Radius.circular(i == actions.length - 1 ? 20 : 5);
        radius = BorderRadius.horizontal(left: start, right: end);
      }
      final fg = a.enabled
          ? cs.onSecondaryContainer
          : cs.onSecondaryContainer.withValues(alpha: 0.42);
      final body = ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 74),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(a.icon, size: 22, color: fg),
              const SizedBox(height: 6),
              Text(
                a.title,
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12,
                  color: fg,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      );
      final tile = a.interactive
          ? _MenuTile(
              itemKey: (0, i),
              focusCtrl: focusCtrl,
              radius: radius,
              baseColor: cs.secondaryContainer,
              overlayColor: cs.onSecondaryContainer,
              focusRingColor: cs.primary,
              selected: a.selected,
              onTap: () => onChoose(a),
              child: body,
            )
          : DecoratedBox(
              decoration: BoxDecoration(
                color: cs.secondaryContainer,
                borderRadius: radius,
              ),
              child: body,
            );
      if (i > 0) tiles.add(const SizedBox(width: 4));
      tiles.add(Expanded(child: tile));
    }
    return Row(children: tiles);
  }
}

class _AsyncMenuGroup extends StatelessWidget {
  const _AsyncMenuGroup({
    required this.colorScheme,
    required this.groupIndex,
    required this.spec,
    required this.focusCtrl,
    required this.onChoose,
  });

  final ColorScheme colorScheme;
  final int groupIndex;
  final _MenuGroupSpec spec;
  final _MenuFocusController focusCtrl;
  final ValueChanged<_MenuEntry> onChoose;

  @override
  Widget build(BuildContext context) {
    final initialCard = spec.entries.isEmpty
        ? const SizedBox.shrink()
        : _MenuGroupCard(
            colorScheme: colorScheme,
            groupIndex: groupIndex,
            actions: spec.entries,
            focusCtrl: focusCtrl,
            onChoose: onChoose,
          );
    return FutureBuilder<Map<String, dynamic>>(
      future: spec.future,
      builder: (_, snapshot) {
        if (snapshot.data?.isNotEmpty != true) return initialCard;
        final entries = spec.build!(snapshot.data);
        if (entries.isEmpty) return const SizedBox.shrink();
        return _MenuGroupCard(
          colorScheme: colorScheme,
          groupIndex: groupIndex,
          actions: entries,
          focusCtrl: focusCtrl,
          onChoose: onChoose,
        );
      },
    );
  }
}

class _MenuGroupCard extends StatelessWidget {
  const _MenuGroupCard({
    required this.colorScheme,
    required this.groupIndex,
    required this.actions,
    required this.focusCtrl,
    required this.onChoose,
  });

  final ColorScheme colorScheme;
  final int groupIndex;
  final List<_MenuEntry> actions;
  final _MenuFocusController focusCtrl;
  final ValueChanged<_MenuEntry> onChoose;

  @override
  Widget build(BuildContext context) {
    final cs = colorScheme;
    final rows = <Widget>[];
    for (var i = 0; i < actions.length; i++) {
      final a = actions[i];
      final isFirst = i == 0;
      final isLast = i == actions.length - 1;
      final radius = actions.length == 1
          ? BorderRadius.circular(20)
          : BorderRadius.vertical(
              top: Radius.circular(isFirst ? 20 : 4),
              bottom: Radius.circular(isLast ? 20 : 4),
            );
      final hasDesc = a.description != null && a.description!.isNotEmpty;
      final titleColor = a.enabled
          ? cs.onSurface
          : cs.onSurface.withValues(alpha: 0.45);
      final iconColor = !a.enabled
          ? cs.onSurface.withValues(alpha: 0.42)
          : a.selected
          ? cs.primary
          : cs.onSurfaceVariant;
      final titleWidget = Text(
        a.title,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.w500,
          color: titleColor,
        ),
      );
      final body = ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 44),
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: 14,
            vertical: hasDesc ? 9 : 10,
          ),
          child: Row(
            children: [
              Icon(a.icon, size: 21, color: iconColor),
              const SizedBox(width: 14),
              Expanded(
                child: hasDesc
                    ? Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          titleWidget,
                          const SizedBox(height: 1),
                          Text(
                            a.description!,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12,
                              color: a.enabled
                                  ? cs.onSurfaceVariant
                                  : cs.onSurfaceVariant.withValues(alpha: 0.45),
                            ),
                          ),
                        ],
                      )
                    : titleWidget,
              ),
            ],
          ),
        ),
      );
      if (a.interactive) {
        rows.add(
          _MenuTile(
            itemKey: (groupIndex, i),
            focusCtrl: focusCtrl,
            radius: radius,
            overlayColor: cs.onSurface,
            focusRingColor: cs.primary,
            selected: a.selected,
            onTap: () => onChoose(a),
            child: body,
          ),
        );
      } else {
        rows.add(body);
      }
    }
    return DecoratedBox(
      decoration: BoxDecoration(
        color: cs.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(mainAxisSize: MainAxisSize.min, children: rows),
    );
  }
}

class _MenuTile extends StatefulWidget {
  const _MenuTile({
    required this.itemKey,
    required this.focusCtrl,
    required this.radius,
    required this.overlayColor,
    required this.focusRingColor,
    required this.selected,
    required this.onTap,
    required this.child,
    this.baseColor,
  });

  final _MenuItemKey itemKey;
  final _MenuFocusController focusCtrl;
  final BorderRadius radius;
  final Color? baseColor;
  final Color overlayColor;
  final Color focusRingColor;
  final bool selected;
  final VoidCallback onTap;
  final Widget child;

  @override
  State<_MenuTile> createState() => _MenuTileState();
}

class _MenuTileState extends State<_MenuTile> {
  bool _hovered = false;
  bool _pressed = false;
  bool _focused = false;
  int? _downPointer;
  Offset _downPos = Offset.zero;
  double? _downScrollPixels;
  late final _MenuItemHandle _handle = _MenuItemHandle(
    activate: _activate,
    ensureVisible: _ensureVisible,
  );

  void _activate() => widget.onTap();

  void _ensureVisible(ScrollPositionAlignmentPolicy policy) {
    if (!mounted) return;
    Scrollable.ensureVisible(context, alignmentPolicy: policy);
  }

  void _onFocusChanged() {
    final next = widget.focusCtrl.focused.value == widget.itemKey;
    if (next != _focused && mounted) {
      setState(() => _focused = next);
    }
  }

  void _clearPress() {
    _downPointer = null;
    _downScrollPixels = null;
    if (_pressed && mounted) setState(() => _pressed = false);
  }

  void _onPointerDown(PointerDownEvent e) {
    if (e.kind == PointerDeviceKind.mouse &&
        (e.buttons & kPrimaryMouseButton) == 0) {
      return;
    }
    _downPointer = e.pointer;
    _downPos = e.position;
    _downScrollPixels = Scrollable.maybeOf(context)?.position.pixels;
    if (!_pressed) setState(() => _pressed = true);
  }

  void _onPointerMove(PointerMoveEvent e) {
    if (_downPointer != e.pointer) return;
    final moved =
        (e.position - _downPos).distanceSquared > kTouchSlop * kTouchSlop;
    if (moved) _clearPress();
  }

  void _onPointerUp(PointerUpEvent e) {
    if (_downPointer != e.pointer) return;
    final downPos = _downPos;
    final startScroll = _downScrollPixels;
    _clearPress();
    final curScroll = Scrollable.maybeOf(context)?.position.pixels;
    if (startScroll != null &&
        curScroll != null &&
        (curScroll - startScroll).abs() > 1.0) {
      return;
    }
    if ((e.position - downPos).distanceSquared > kTouchSlop * kTouchSlop) {
      return;
    }
    final ro = context.findRenderObject();
    if (ro is RenderBox && ro.hasSize) {
      final local = ro.globalToLocal(e.position);
      if (!(Offset.zero & ro.size).contains(local)) return;
    }
    widget.onTap();
  }

  @override
  void initState() {
    super.initState();
    _focused = widget.focusCtrl.focused.value == widget.itemKey;
    widget.focusCtrl.register(widget.itemKey, _handle);
    widget.focusCtrl.focused.addListener(_onFocusChanged);
  }

  @override
  void didUpdateWidget(covariant _MenuTile oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.focusCtrl != widget.focusCtrl ||
        oldWidget.itemKey != widget.itemKey) {
      oldWidget.focusCtrl.focused.removeListener(_onFocusChanged);
      oldWidget.focusCtrl.unregister(oldWidget.itemKey, _handle);
      _focused = widget.focusCtrl.focused.value == widget.itemKey;
      widget.focusCtrl.register(widget.itemKey, _handle);
      widget.focusCtrl.focused.addListener(_onFocusChanged);
    }
  }

  @override
  void dispose() {
    widget.focusCtrl.focused.removeListener(_onFocusChanged);
    widget.focusCtrl.unregister(widget.itemKey, _handle);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final double stateAlpha = _pressed
        ? 0.12
        : _focused
        ? 0.10
        : _hovered
        ? 0.08
        : 0.0;
    final Color? fill;
    if (widget.baseColor != null) {
      fill = stateAlpha > 0
          ? Color.alphaBlend(
              widget.overlayColor.withValues(alpha: stateAlpha),
              widget.baseColor!,
            )
          : widget.baseColor;
    } else {
      fill = stateAlpha > 0
          ? widget.overlayColor.withValues(alpha: stateAlpha)
          : null;
    }

    Widget content = widget.child;
    if (fill != null || _focused) {
      content = DecoratedBox(
        decoration: BoxDecoration(
          color: fill,
          borderRadius: widget.radius,
          border: _focused
              ? Border.all(
                  color: widget.focusRingColor.withValues(alpha: 0.55),
                  width: 1.5,
                )
              : null,
        ),
        child: content,
      );
    }

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() {
        _hovered = false;
        _pressed = false;
      }),
      child: Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: _onPointerDown,
        onPointerMove: _onPointerMove,
        onPointerUp: _onPointerUp,
        onPointerCancel: (_) => _clearPress(),
        child: Semantics(
          button: true,
          enabled: true,
          selected: widget.selected,
          focused: _focused,
          onTap: widget.onTap,
          child: content,
        ),
      ),
    );
  }
}

Future<void> openSongArtist(
  BuildContext context,
  MetrolistController ctrl,
  Song song,
) async {
  if (song.artistLinks.length < 2) {
    if (song.artistId.isNotEmpty) {
      ctrl.open(
        'artist ${song.artistId}',
        song.artistLinks[song.artistId] ?? song.artist,
      );
    }
    return;
  }
  final artist = await showDialog<MapEntry<String, String>>(
    context: context,
    builder: (dialog) => SimpleDialog(
      title: const Text('View artist'),
      children: [
        for (final entry in song.artistLinks.entries)
          SimpleDialogOption(
            onPressed: () => Navigator.pop(dialog, entry),
            child: Text(entry.value),
          ),
      ],
    ),
  );
  if (artist != null && context.mounted) {
    ctrl.open('artist ${artist.key}', artist.value);
  }
}

Future<void> showSongContextMenu(
  BuildContext context,
  Offset globalPos,
  MetrolistController ctrl,
  Song song, {
  bool inLocalPlaylist = false,
  bool queueOccurrence = false,
  String? playlistIndex,
  bool allowMove = true,
  VoidCallback? onPlay,
}) async {
  final request = ctrl.requestId;
  final current = identical(song, ctrl.track);
  final fromQueue = current || queueOccurrence;
  final available =
      song.id.isNotEmpty &&
      (fromQueue || ctrl.route != 'downloads' || song.state == 'DOWNLOADED');
  PlaylistInfo? editable;
  if (inLocalPlaylist && playlistIndex != null) {
    final parsedIdx = int.tryParse(playlistIndex);
    if (parsedIdx != null) {
      if (parsedIdx >= 0 &&
          parsedIdx < ctrl.playlists.length &&
          ctrl.playlists[parsedIdx].index == parsedIdx) {
        final candidate = ctrl.playlists[parsedIdx];
        if (candidate.editable) editable = candidate;
      } else {
        for (final p in ctrl.playlists) {
          if (p.index == parsedIdx && p.editable) {
            editable = p;
            break;
          }
        }
      }
    }
  }
  final liked = song.id == ctrl.track.id ? ctrl.liked : song.liked;
  final state = ctrl.downloadStates[song.id] ?? song.state;
  final dlProgress = (ctrl.downloadProgress[song.id] ?? 0).clamp(0, 100);
  var songPos = -1;
  if (allowMove &&
      !ctrl.playlistEditLock &&
      editable != null &&
      ctrl.editablePlaylist?.id == editable.id &&
      !ctrl.movingSong &&
      ctrl.playlistQuery.trim().isEmpty &&
      ctrl.songs.length > 1) {
    songPos = ctrl.songs.indexWhere((s) => identical(s, song));
    if (songPos < 0 && song.key >= 0) {
      songPos = ctrl.songs.indexWhere(
        (s) => s.key == song.key && s.id == song.id,
      );
    }
  }
  void action(String name) => ctrl.send('songAction $request ${song.id} $name');
  final songUrl = 'https://music.youtube.com/watch?v=${song.id}';

  final download = <_MenuEntry>[
    if (state == 'DOWNLOADED')
      _MenuEntry(
        icon: Icons.offline_pin_outlined,
        title: 'Remove download',
        onRun: () => ctrl.deleteDownload(song.id),
      )
    else if (state == 'DOWNLOADING' || state == 'QUEUED')
      _MenuEntry(
        icon: Icons.downloading_rounded,
        title: state == 'QUEUED' && dlProgress == 0
            ? 'Queued for download'
            : 'Downloading $dlProgress%',
        enabled: false,
      )
    else if (state == 'FAILED')
      _MenuEntry(
        icon: Icons.refresh_rounded,
        title: 'Retry download',
        description: 'Download failed, try again',
        onRun: () => ctrl.retryDownload(song.id),
      )
    else if (!song.cannotDownload && song.key >= 0 && state.isEmpty)
      _MenuEntry(
        icon: Icons.download_outlined,
        title: 'Download',
        description: 'Make available for offline playback',
        onRun: () => fromQueue
            ? ctrl.send('queueDownload ${song.key}')
            : ctrl.downloadSong(song),
      ),
  ];

  // Queried once per opening, never while building lists.
  final songState = song.id.isEmpty ? null : ctrl.songState(song);
  final stateGroup = songState == null
      ? _MenuGroupSpec.static(download)
      : _MenuGroupSpec.async(
          future: songState,
          entries: _songStateActions(
            context,
            ctrl,
            song,
            null,
            download: download,
          ),
          build: (data) =>
              _songStateActions(context, ctrl, song, data, download: download),
        );
  final menuGroups = <_MenuGroupSpec>[
    if (available)
      _MenuGroupSpec.static([
        _MenuEntry(
          icon: Icons.playlist_play_rounded,
          title: 'Play next',
          description: 'Add to the top of your queue',
          onRun: () => action('next'),
        ),
        _MenuEntry(
          icon: Icons.queue_music_rounded,
          title: 'Add to queue',
          description: 'Add to the bottom of your queue',
          onRun: () => action('queue'),
        ),
      ]),
    if (editable != null)
      _MenuGroupSpec.static([
        if (songPos > 0)
          _MenuEntry(
            icon: Icons.arrow_upward_rounded,
            title: 'Move up',
            onRun: () => ctrl.movePlaylistSong(songPos, songPos - 1),
          ),
        if (songPos >= 0 && songPos < ctrl.songs.length - 1)
          _MenuEntry(
            icon: Icons.arrow_downward_rounded,
            title: 'Move down',
            onRun: () => ctrl.movePlaylistSong(songPos, songPos + 2),
          ),
        _MenuEntry(
          icon: Icons.delete_outline_rounded,
          title: 'Remove from playlist',
          onRun: () => ctrl.send(
            'playlistBatch $request remove ${editable!.id} ${song.key}',
          ),
        ),
      ]),
    stateGroup,
    if (song.artistId.isNotEmpty || song.albumId.isNotEmpty)
      _MenuGroupSpec.static([
        if (song.artistId.isNotEmpty)
          _MenuEntry(
            icon: Icons.person_outline_rounded,
            title: 'View artist',
            description: song.artist.isNotEmpty ? song.artist : null,
            onRun: () => openSongArtist(context, ctrl, song),
          ),
        if (song.albumId.isNotEmpty)
          _MenuEntry(
            icon: Icons.album_outlined,
            title: 'View album',
            description: song.album.isNotEmpty ? song.album : null,
            onRun: () => ctrl.open('album ${song.albumId}', song.album),
          ),
      ]),
    _MenuGroupSpec.static([
      if (ctrl.hasDesktopSettings && song.id.isNotEmpty)
        _MenuEntry(
          icon: Icons.refresh_rounded,
          title: 'Refetch metadata',
          description:
              'Replace local title and artist edits with YouTube metadata',
          onRun: () async {
            final messenger = ScaffoldMessenger.maybeOf(context);
            final ok = await ctrl.changeSong(song, 'refetch');
            if (messenger?.mounted == true) {
              messenger!.showSnackBar(
                SnackBar(
                  content: Text(
                    ok ? 'Metadata refreshed' : 'Could not refresh metadata',
                  ),
                ),
              );
            }
          },
        ),
      _MenuEntry(
        icon: Icons.info_outline_rounded,
        title: 'Details',
        onRun: () {
          final format = ctrl.songFormat(song);
          showDialog<void>(
            context: context,
            builder: (ctx) => AlertDialog(
              title: Text(song.title),
              scrollable: true,
              content: FutureBuilder<Map<String, dynamic>>(
                future: format,
                builder: (context, snapshot) {
                  final data = snapshot.data ?? const {};
                  return SelectableText(
                    [
                      if (song.artist.isNotEmpty) 'Artist: ${song.artist}',
                      if (song.album.isNotEmpty) 'Album: ${song.album}',
                      if (song.seconds > 0)
                        'Duration: ${formatClock(song.seconds * 1000)}',
                      if (song.year > 0) 'Year: ${song.year}',
                      if (song.trackNumber > 0) 'Track: ${song.trackNumber}',
                      if (song.listeningMs > 0)
                        'Listening time: ${formatClock(song.listeningMs)}',
                      if (song.albumId.isNotEmpty) 'Album ID: ${song.albumId}',
                      if (song.artistId.isNotEmpty)
                        'Artist ID: ${song.artistId}',
                      if (song.id.isNotEmpty) 'ID: ${song.id}',
                      if (data['mime'] != null)
                        'Format: ${data['mime']} (itag ${data['itag']})',
                      if (data['codec'] != null) 'Codec: ${data['codec']}',
                      if ((data['bitrate'] ?? 0) > 0)
                        'Bitrate: ${(data['bitrate'] / 1000).round()} kbps',
                      if ((data['sampleRate'] ?? 0) > 0)
                        'Sample rate: ${data['sampleRate']} Hz',
                      if ((data['bytes'] ?? 0) > 0)
                        'Size: ${(data['bytes'] / 1048576).toStringAsFixed(2)} MiB',
                    ].join('\n'),
                  );
                },
              ),
              actions: [
                if (song.id.isNotEmpty)
                  TextButton(
                    onPressed: () {
                      Clipboard.setData(ClipboardData(text: songUrl));
                      Navigator.pop(ctx);
                    },
                    child: const Text('Copy link'),
                  ),
                TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text('Close'),
                ),
              ],
            ),
          );
        },
      ),
      if (ctrl.sleepTimer.value.guest && available)
        _MenuEntry(
          icon: Icons.groups_outlined,
          title: 'Suggest to room',
          onRun: () => ctrl.changeSong(song, 'suggestTrack'),
        ),
    ]),
  ];

  await _showMediaMenuEntries(
    context,
    globalPos,
    title: song.title,
    subtitle: song.artist,
    art: song.art,
    headerActions: [
      if (available)
        _MenuEntry(
          icon: liked ? Icons.favorite_rounded : Icons.favorite_border_rounded,
          title: liked ? 'Unlike' : 'Like',
          selected: liked,
          onRun: () => action('like'),
        ),
      if (available)
        _MenuEntry(
          icon: current && ctrl.playing
              ? Icons.pause_rounded
              : Icons.play_arrow_rounded,
          title: current && ctrl.playing ? 'Pause' : 'Play',
          onRun:
              onPlay ??
              () {
                if (current) {
                  if (song.key == ctrl.track.key && song.id == ctrl.track.id) {
                    ctrl.togglePlay();
                  }
                } else {
                  ctrl.playSong(song);
                }
              },
        ),
    ],
    primary: [
      if (available)
        _MenuEntry(
          icon: Icons.sensors_rounded,
          title: 'Start radio',
          onRun: () => action('radio'),
        ),
      if (available)
        _MenuEntry(
          icon: Icons.playlist_add_rounded,
          title: 'Add to playlist',
          onRun: () async {
            final chosen = await pickPlaylist(context, ctrl);
            if (chosen != null) action('add ${chosen.id}');
          },
        ),
      if (song.id.isNotEmpty)
        _MenuEntry(
          icon: Icons.share_outlined,
          title: 'Share',
          onRun: () => Clipboard.setData(ClipboardData(text: songUrl)),
        ),
    ],
    groups: menuGroups,
  );
}

Future<PlaylistInfo?> pickPlaylist(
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
        final size = MediaQuery.sizeOf(ctx);
        return AlertDialog(
          title: const Text('Add to playlist'),
          content: SizedBox(
            width: math.min(360.0, math.max(200.0, size.width - 64.0)),
            height: math.min(360.0, math.max(180.0, size.height - 200.0)),
            child: Column(
              children: [
                TextField(
                  autofocus: true,
                  decoration: const InputDecoration(
                    hintText: 'Search playlists',
                    prefixIcon: Icon(Icons.search),
                  ),
                  onChanged: (v) =>
                      update(() => query = v.trim().toLowerCase()),
                ),
                const SizedBox(height: 8),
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
            TextButton.icon(
              icon: const Icon(Icons.add),
              label: const Text('New playlist'),
              onPressed: () async {
                var name = '';
                final title = await showDialog<String>(
                  context: ctx,
                  builder: (dialog) => AlertDialog(
                    title: const Text('New playlist'),
                    content: TextField(
                      autofocus: true,
                      decoration: const InputDecoration(
                        labelText: 'Playlist name',
                      ),
                      onChanged: (v) => name = v.trim(),
                      onSubmitted: (v) {
                        if (v.trim().isNotEmpty) {
                          Navigator.pop(dialog, v.trim());
                        }
                      },
                    ),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.pop(dialog),
                        child: const Text('Cancel'),
                      ),
                      TextButton(
                        onPressed: () {
                          if (name.isNotEmpty) Navigator.pop(dialog, name);
                        },
                        child: const Text('Create'),
                      ),
                    ],
                  ),
                );
                if (title == null || !ctx.mounted) return;
                final created = await ctrl.createPlaylistForPicker(title);
                if (!ctx.mounted) return;
                if (created != null) {
                  Navigator.pop(ctx, created);
                } else {
                  ScaffoldMessenger.of(ctx).showSnackBar(
                    const SnackBar(content: Text('Could not create playlist')),
                  );
                }
              },
            ),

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

  // Nested listeners receive transformed copies of the same pointer event.
  // A warm-up frame can drain microtasks before dispatch reaches the parent.
  static final _handled = Expando<bool>();

  KeyEventResult _handleKey(BuildContext context, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    final key = event.logicalKey;
    final kb = HardwareKeyboard.instance;
    final opens =
        key == LogicalKeyboardKey.contextMenu ||
        (key == LogicalKeyboardKey.f10 &&
            kb.isShiftPressed &&
            !kb.isControlPressed &&
            !kb.isAltPressed &&
            !kb.isMetaPressed);
    if (!opens) return KeyEventResult.ignored;
    final ro = context.findRenderObject();
    if (ro is RenderBox && ro.hasSize) {
      open(ro.localToGlobal(ro.size.center(Offset.zero)));
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    return Focus(
      canRequestFocus: false,
      skipTraversal: true,
      includeSemantics: false,
      onKeyEvent: (_, event) => _handleKey(context, event),
      child: Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: (e) {
          if (e.buttons != kSecondaryMouseButton) return;
          final event = e.original ?? e;
          if (_handled[event] == true) return;
          _handled[event] = true;
          open(e.position);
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
      final ro = context.findRenderObject();
      if (ro is RenderBox && ro.hasSize) {
        open(ro.localToGlobal(ro.size.bottomRight(Offset.zero)));
      }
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
  final idx = currentIndex();
  final canOpen = idx != null && ctrl.route != 'playlist $idx';
  await _showMediaMenuEntries(
    context,
    point,
    title: pl.title,
    subtitle: '${pl.count} ${pl.count == 1 ? 'song' : 'songs'}',
    art: pl.art,
    primary: [
      if (pl.count > 0) ...[
        _MenuEntry(
          icon: Icons.play_arrow_rounded,
          title: 'Play',
          onRun: () => ctrl.send('playlistPlay ${pl.id}'),
        ),
        _MenuEntry(
          icon: Icons.shuffle_rounded,
          title: 'Shuffle',
          onRun: () => ctrl.send('playlistShuffle ${pl.id}'),
        ),
      ],
      if (canOpen)
        _MenuEntry(
          icon: Icons.library_music_outlined,
          title: 'Open playlist',
          onRun: () {
            final index = currentIndex();
            if (index != null && ctrl.route != 'playlist $index') {
              ctrl.open('playlist $index', pl.title);
            }
          },
        ),
    ],
    groups: [
      if (pl.editable)
        _MenuGroupSpec.static([
          _MenuEntry(
            icon: Icons.edit_outlined,
            title: 'Rename playlist',
            description: 'Edit playlist title',
            onRun: () async {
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
          _MenuEntry(
            icon: Icons.delete_outline_rounded,
            title: 'Delete playlist',
            onRun: () async {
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
        ]),
    ],
  );
}

Future<void> copyPlaylistLink(String id) => Clipboard.setData(
  ClipboardData(
    text:
        'https://music.youtube.com/playlist?list=${Uri.encodeQueryComponent(id)}',
  ),
);
