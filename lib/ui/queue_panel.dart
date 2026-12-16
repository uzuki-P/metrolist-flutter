import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:metrolist_flutter/models/models.dart';
import 'package:metrolist_flutter/services/backend_ipc.dart';
import 'package:metrolist_flutter/ui/motion.dart';
import 'package:metrolist_flutter/ui/widgets.dart';

/// The v14 queue: summary, queue actions and the reorderable track list.
///
/// Rows are addressed by occurrence ([Song.key]), so duplicates of one song
/// stay independent. Needs a bounded height. The host draws the title.
class QueuePanel extends StatefulWidget {
  const QueuePanel({super.key, required this.ctrl});

  final MetrolistController ctrl;

  @override
  State<QueuePanel> createState() => _QueuePanelState();
}

class _QueuePanelState extends State<QueuePanel> {
  final _scroll = ScrollController();
  final _focus = <int, FocusNode>{};
  double _extent = 58;
  bool _showedCurrent = false;

  /// Row to refocus once the engine publishes the queue that follows a
  /// keyboard command.
  (int, List<Song>)? _pendingFocus;

  MetrolistController get ctrl => widget.ctrl;

  int get _currentIndex =>
      ctrl.queueItems.indexWhere((t) => t.key == ctrl.track.key);

  @override
  void dispose() {
    _scroll.dispose();
    for (final node in _focus.values) {
      node.dispose();
    }
    super.dispose();
  }

  void _play(Song t) => ctrl.send('queuePlay ${t.key}');

  void _remove(int key) {
    if (ctrl.queueLocked || !ctrl.queueItems.any((t) => t.key == key)) return;
    ctrl.send('queueRemove $key');
  }

  /// Moves the occurrence [key] to the position [to] of the current queue.
  void _move(int key, int to) {
    final items = ctrl.queueItems;
    final from = items.indexWhere((t) => t.key == key);
    if (ctrl.queueLocked || from < 0 || to < 0 || to >= items.length) return;
    if (from != to) ctrl.send('move $key ${items[to].key}');
  }

  void _moveFocused(int key, int to) {
    if (ctrl.queueLocked || to < 0 || to >= ctrl.queueItems.length) return;
    _pendingFocus = (key, ctrl.queueItems);
    _move(key, to);
  }

  void _removeFocused(int index) {
    if (ctrl.queueLocked) return;
    final items = ctrl.queueItems;
    final next = index + 1 < items.length ? index + 1 : index - 1;
    if (next >= 0) _pendingFocus = (items[next].key, items);
    _remove(items[index].key);
  }

  void _scrollTo(double offset, {required bool animate}) {
    final target = offset.clamp(0.0, _scroll.position.maxScrollExtent);
    if (!animate || MetrolistMotion.isReducedMotion(context)) {
      _scroll.jumpTo(target);
    } else {
      _scroll.animateTo(
        target,
        duration: MetrolistMotion.fastSpatialDuration,
        curve: MetrolistMotion.emphasizedDecelerate,
      );
    }
  }

  void _scrollToCurrent({bool animate = true}) {
    final index = _currentIndex;
    if (index < 0 || !_scroll.hasClients) return;
    final viewport = _scroll.position.viewportDimension;
    _scrollTo(index * _extent - (viewport - _extent) / 3, animate: animate);
  }

  void _restoreFocus() {
    final (key, before) = _pendingFocus!;
    if (identical(before, ctrl.queueItems)) return;
    _pendingFocus = null;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final index = ctrl.queueItems.indexWhere((t) => t.key == key);
      if (!mounted || index < 0 || !_scroll.hasClients) return;
      final top = index * _extent;
      final viewport = _scroll.position.viewportDimension;
      if (top < _scroll.offset) {
        _scrollTo(top, animate: false);
      } else if (top + _extent > _scroll.offset + viewport) {
        _scrollTo(top + _extent - viewport, animate: false);
      }
      // A row that was off screen is only built in the next frame.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _focus[key]?.requestFocus();
      });
      WidgetsBinding.instance.scheduleFrame();
    });
  }

  Future<void> _clear() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Clear queue?'),
        content: const Text('This removes the songs from your queue.'),
        actions: [
          TextButton(
            autofocus: true,
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Clear'),
          ),
        ],
      ),
    );
    if (ok == true && mounted && !ctrl.queueLocked) ctrl.clearQueue();
  }

  Future<void> _save() async {
    final name = await showDialog<String>(
      context: context,
      builder: (_) => const _SaveQueueDialog(),
    );
    if (name != null && mounted) ctrl.saveQueue(name);
  }

  void _menu(Offset point, Song t) {
    final items = ctrl.queueItems;
    final index = items.indexWhere((s) => s.key == t.key);
    final movable = !ctrl.queueLocked && index >= 0;
    showMediaMenu(
      context,
      point,
      title: t.title,
      subtitle: t.artist,
      art: t.art,
      primary: [
        (icon: Icons.play_arrow_rounded, title: 'Play', run: () => _play(t)),
        if (movable)
          (
            icon: Icons.playlist_remove_rounded,
            title: 'Remove',
            run: () => _remove(t.key),
          ),
        (
          icon: Icons.more_horiz_rounded,
          title: 'More actions',
          run: () {
            if (!mounted) return;
            showSongContextMenu(
              context,
              point,
              ctrl,
              t,
              queueOccurrence: true,
              onPlay: () => _play(t),
            );
          },
        ),
      ],
      groups: [
        if (movable)
          [
            if (index > 0) ...[
              (
                icon: Icons.vertical_align_top_rounded,
                title: 'Move to top',
                run: () => _move(t.key, 0),
              ),
              (
                icon: Icons.arrow_upward_rounded,
                title: 'Move up',
                run: () => _move(t.key, index - 1),
              ),
            ],
            if (index < items.length - 1) ...[
              (
                icon: Icons.arrow_downward_rounded,
                title: 'Move down',
                run: () => _move(t.key, index + 1),
              ),
              (
                icon: Icons.vertical_align_bottom_rounded,
                title: 'Move to bottom',
                run: () => _move(t.key, items.length - 1),
              ),
            ],
          ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: ctrl,
    builder: (context, _) {
      final cs = Theme.of(context).colorScheme;
      final items = ctrl.queueItems;
      final current = _currentIndex;
      _extent = math.max(58, MediaQuery.textScalerOf(context).scale(36) + 18);
      if (_pendingFocus != null) _restoreFocus();
      if (!_showedCurrent && current >= 0) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted || _showedCurrent || !_scroll.hasClients) return;
          _showedCurrent = true;
          _scrollToCurrent(animate: false);
        });
      }
      final total = items.fold<int>(
        0,
        (sum, s) => sum + math.max(0, s.seconds),
      );
      return Column(
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '${items.length} ${items.length == 1 ? 'track' : 'tracks'}'
                  ' · ${formatClock(total * 1000)}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
                ),
              ),
              IconButton(
                tooltip: 'Scroll to playing',
                icon: const Icon(Icons.my_location_rounded, size: 18),
                onPressed: current < 0 ? null : _scrollToCurrent,
              ),
              IconButton(
                tooltip: 'Save queue to playlist',
                icon: const Icon(Icons.playlist_add_rounded, size: 20),
                onPressed: items.isEmpty ? null : _save,
              ),
              IconButton(
                tooltip: 'Clear queue',
                icon: const Icon(Icons.delete_sweep_outlined, size: 20),
                onPressed: items.isEmpty || ctrl.queueLocked ? null : _clear,
              ),
              IconButton.filledTonal(
                tooltip: ctrl.queueLocked ? 'Unlock queue' : 'Lock queue',
                icon: Icon(
                  ctrl.queueLocked
                      ? Icons.lock_rounded
                      : Icons.lock_open_rounded,
                  size: 18,
                ),
                onPressed: () => ctrl.send('queueLock ${!ctrl.queueLocked}'),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Expanded(
            child: items.isEmpty
                ? Center(
                    child: Text(
                      ctrl.label('top_playlist_empty', 'Queue is empty'),
                      style: TextStyle(color: cs.onSurfaceVariant),
                    ),
                  )
                : ReorderableListView.builder(
                    scrollController: _scroll,
                    buildDefaultDragHandles: false,
                    itemExtent: _extent,
                    itemCount: items.length,
                    onReorder: (from, to) =>
                        _move(items[from].key, to > from ? to - 1 : to),
                    itemBuilder: (context, i) => _row(context, i, i == current),
                  ),
          ),
        ],
      );
    },
  );

  Widget _row(BuildContext context, int index, bool current) {
    final cs = Theme.of(context).colorScheme;
    final t = ctrl.queueItems[index];
    final radius = BorderRadius.circular(14);
    return CallbackShortcuts(
      key: ValueKey(t.key),
      bindings: {
        const SingleActivator(LogicalKeyboardKey.arrowUp, alt: true): () =>
            _moveFocused(t.key, index - 1),
        const SingleActivator(LogicalKeyboardKey.arrowDown, alt: true): () =>
            _moveFocused(t.key, index + 1),
        const SingleActivator(LogicalKeyboardKey.home, alt: true): () =>
            _moveFocused(t.key, 0),
        const SingleActivator(LogicalKeyboardKey.end, alt: true): () =>
            _moveFocused(t.key, ctrl.queueItems.length - 1),
        const SingleActivator(LogicalKeyboardKey.delete): () =>
            _removeFocused(index),
      },
      child: MediaMenuTarget(
        open: (point) => _menu(point, t),
        child: Padding(
          padding: const EdgeInsets.only(bottom: 2),
          child: AnimatedContainer(
            duration: MetrolistMotion.duration(
              context,
              MetrolistMotion.fastEffectsIn,
            ),
            curve: MetrolistMotion.fastEffectsCurve,
            decoration: BoxDecoration(
              color: current
                  ? cs.primaryContainer.withValues(alpha: 0.55)
                  : Colors.transparent,
              borderRadius: radius,
            ),
            child: Material(
              color: Colors.transparent,
              borderRadius: radius,
              child: Row(
                children: [
                  Expanded(
                    child: InkWell(
                      focusNode: _focus.putIfAbsent(t.key, FocusNode.new),
                      borderRadius: radius,
                      onTap: current ? ctrl.togglePlay : () => _play(t),
                      onLongPress: () {
                        final box = context.findRenderObject() as RenderBox;
                        _menu(
                          box.localToGlobal(box.size.center(Offset.zero)),
                          t,
                        );
                      },
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        child: Row(
                          children: [
                            MetrolistArtwork(url: t.art, size: 40, radius: 8),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    t.title,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600,
                                      color: current
                                          ? cs.primary
                                          : cs.onSurface,
                                    ),
                                  ),
                                  Text(
                                    t.seconds > 0
                                        ? '${t.artist} · ${formatClock(t.seconds * 1000)}'
                                        : t.artist,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: cs.onSurfaceVariant,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            if (current)
                              Icon(
                                ctrl.playing
                                    ? Icons.graphic_eq_rounded
                                    : Icons.pause_rounded,
                                size: 16,
                                color: cs.primary,
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  if (!ctrl.queueLocked) ...[
                    IconButton(
                      tooltip: 'Remove from queue',
                      visualDensity: VisualDensity.compact,
                      iconSize: 18,
                      onPressed: () => _remove(t.key),
                      icon: const Icon(Icons.close_rounded),
                    ),
                    ReorderableDragStartListener(
                      index: index,
                      child: MouseRegion(
                        cursor: SystemMouseCursors.grab,
                        child: Padding(
                          padding: const EdgeInsets.all(8),
                          child: Icon(
                            Icons.drag_handle_rounded,
                            size: 18,
                            color: cs.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SaveQueueDialog extends StatefulWidget {
  const _SaveQueueDialog();

  @override
  State<_SaveQueueDialog> createState() => _SaveQueueDialogState();
}

class _SaveQueueDialogState extends State<_SaveQueueDialog> {
  String _name = '';

  void _submit() {
    if (_name.trim().isNotEmpty) Navigator.pop(context, _name.trim());
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Save queue to playlist'),
    content: SizedBox(
      width: 360,
      child: TextField(
        autofocus: true,
        decoration: const InputDecoration(labelText: 'Playlist name'),
        onChanged: (value) => setState(() => _name = value),
        onSubmitted: (_) => _submit(),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      TextButton(
        onPressed: _name.trim().isEmpty ? null : _submit,
        child: const Text('Save'),
      ),
    ],
  );
}
