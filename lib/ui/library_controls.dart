import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:metrolist_flutter/services/backend_ipc.dart';
import 'package:metrolist_flutter/services/library_prefs.dart';

const _fitSize = 184.0;

void _zoom(int steps) {
  final prefs = LibraryPrefs.instance;
  prefs.setGridSize(
    (prefs.gridSize ?? _fitSize) + steps * LibraryPrefs.gridStep,
  );
}

class GridSizeButtons extends StatelessWidget {
  const GridSizeButtons({super.key});

  @override
  Widget build(BuildContext context) {
    final size = LibraryPrefs.instance.gridSize ?? _fitSize;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton(
          tooltip: 'Smaller tiles',
          icon: const Icon(Icons.zoom_out_rounded),
          onPressed: size > LibraryPrefs.minGridSize ? () => _zoom(-1) : null,
        ),
        IconButton(
          tooltip: 'Larger tiles',
          icon: const Icon(Icons.zoom_in_rounded),
          onPressed: size < LibraryPrefs.maxGridSize ? () => _zoom(1) : null,
        ),
      ],
    );
  }
}

/// Trackpad pinch resizes the grid.
class GridPinch extends StatefulWidget {
  const GridPinch({super.key, required this.size, required this.child});
  final double size;
  final Widget child;

  @override
  State<GridPinch> createState() => _GridPinchState();
}

class _GridPinchState extends State<GridPinch> {
  double _start = _fitSize;

  @override
  Widget build(BuildContext context) => Listener(
    onPointerPanZoomStart: (_) => _start = widget.size,
    onPointerPanZoomUpdate: (event) {
      if ((event.scale - 1).abs() > 0.05) {
        LibraryPrefs.instance.setGridSize(_start * event.scale);
      }
    },
    child: widget.child,
  );
}

/// Ctrl + wheel over a tile resizes the grid instead of scrolling it. The tile
/// sits below the scroll view, so it claims the signal first.
class GridZoomTarget extends StatelessWidget {
  const GridZoomTarget({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => Listener(
    onPointerSignal: (event) {
      if (event is! PointerScrollEvent ||
          !HardwareKeyboard.instance.isControlPressed ||
          event.scrollDelta.dy == 0) {
        return;
      }
      GestureBinding.instance.pointerSignalResolver.register(
        event,
        (_) => _zoom(event.scrollDelta.dy < 0 ? 1 : -1),
      );
    },
    child: child,
  );
}

/// Drag a card onto another, or press Alt with an arrow key, to reorder.
class ReorderTile extends StatelessWidget {
  const ReorderTile({
    super.key,
    required this.id,
    required this.label,
    required this.onMove,
    required this.onStep,
    required this.child,
  });

  final String id, label;
  final ValueChanged<String> onMove;
  final ValueChanged<int> onStep;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return CallbackShortcuts(
      bindings: {
        for (final (key, delta) in const [
          (LogicalKeyboardKey.arrowUp, -1),
          (LogicalKeyboardKey.arrowLeft, -1),
          (LogicalKeyboardKey.arrowDown, 1),
          (LogicalKeyboardKey.arrowRight, 1),
        ])
          SingleActivator(key, alt: true): () => onStep(delta),
      },
      child: DragTarget<String>(
        onWillAcceptWithDetails: (drag) => drag.data != id,
        onAcceptWithDetails: (drag) => onMove(drag.data),
        builder: (context, incoming, _) => Draggable<String>(
          data: id,
          dragAnchorStrategy: pointerDragAnchorStrategy,
          feedback: Material(
            elevation: 6,
            color: cs.secondaryContainer,
            borderRadius: BorderRadius.circular(12),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Text(label),
            ),
          ),
          childWhenDragging: Opacity(opacity: 0.4, child: child),
          child: AnimatedOpacity(
            duration: const Duration(milliseconds: 100),
            opacity: incoming.isEmpty ? 1 : 0.55,
            child: child,
          ),
        ),
      ),
    );
  }
}

Future<void> showHiddenLibraryItems(BuildContext context) => showDialog<void>(
  context: context,
  builder: (dialog) => ListenableBuilder(
    listenable: LibraryPrefs.instance,
    builder: (context, _) {
      final hidden = LibraryPrefs.instance.hidden;
      return AlertDialog(
        title: const Text('Hidden library items'),
        content: SizedBox(
          width: 420,
          child: hidden.isEmpty
              ? const Text('Nothing is hidden.')
              : ListView(
                  shrinkWrap: true,
                  children: [
                    for (final entry in hidden.entries)
                      ListTile(
                        key: ValueKey(entry.key),
                        title: Text(entry.value),
                        subtitle: Text(entry.key.split(':').first),
                        trailing: TextButton(
                          onPressed: () =>
                              LibraryPrefs.instance.restore(entry.key),
                          child: const Text('Restore'),
                        ),
                      ),
                  ],
                ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog),
            child: const Text('Close'),
          ),
        ],
      );
    },
  ),
);

/// Creates a playlist and opens it once the engine publishes it, unless the
/// user has moved on.
void createPlaylistAndOpen(MetrolistController ctrl, String name) {
  final clean = name.replaceAll(RegExp(r'[\r\n]+'), ' ').trim();
  if (clean.isEmpty) return;
  final existing = {for (final p in ctrl.playlists) p.id};
  final route = ctrl.route;
  Timer? expiry;
  late final VoidCallback listener;
  void stop() {
    expiry?.cancel();
    ctrl.removeListener(listener);
  }

  listener = () {
    if (ctrl.route != route) return stop();
    final created = ctrl.playlists
        .where((p) => !existing.contains(p.id) && p.title == clean)
        .firstOrNull;
    if (created == null) return;
    stop();
    ctrl.open('playlist ${created.index}', created.title);
  };
  ctrl.addListener(listener);
  expiry = Timer(const Duration(seconds: 10), stop);
  ctrl.createPlaylist(clean);
}
