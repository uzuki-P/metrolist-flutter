import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:metrolist_flutter/models/models.dart';
import 'package:metrolist_flutter/services/backend_ipc.dart';
import 'package:metrolist_flutter/ui/queue_panel.dart';

class _Controller extends MetrolistController {
  final commands = <String>[];

  @override
  void send(String command) => commands.add(command);

  @override
  void clearQueue() => commands.add('clear');

  @override
  void saveQueue(String name) => commands.add('save $name');
}

/// Two occurrences of one song, the second one playing.
_Controller _controller({bool locked = false}) => _Controller()
  ..queueLocked = locked
  ..track = const Song(id: 'a', key: 11, title: 'Twice')
  ..queueItems = const [
    Song(id: 'a', key: 10, title: 'Twice'),
    Song(id: 'a', key: 11, title: 'Twice'),
    Song(id: 'b', key: 12, title: 'Once'),
  ];

Future<void> _pump(
  WidgetTester tester,
  _Controller ctrl, {
  double width = 420,
}) async {
  addTearDown(ctrl.dispose);
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: Center(
          child: SizedBox(
            width: width,
            height: 500,
            child: QueuePanel(ctrl: ctrl),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _focusRow(WidgetTester tester, Finder title) async {
  Focus.of(tester.element(title)).requestFocus();
  await tester.pump();
}

Future<void> _alt(WidgetTester tester, LogicalKeyboardKey key) async {
  await tester.sendKeyDownEvent(LogicalKeyboardKey.altLeft);
  await tester.sendKeyEvent(key);
  await tester.sendKeyUpEvent(LogicalKeyboardKey.altLeft);
  await tester.pump();
}

IconButton _button(WidgetTester tester, String tooltip) => tester.widget(
  find.ancestor(of: find.byTooltip(tooltip), matching: find.byType(IconButton)),
);

void main() {
  testWidgets('keyboard reorder and remove act on the focused occurrence', (
    tester,
  ) async {
    final ctrl = _controller();
    await _pump(tester, ctrl);
    await _focusRow(tester, find.text('Twice').last);
    await _alt(tester, LogicalKeyboardKey.arrowUp);
    await _alt(tester, LogicalKeyboardKey.end);
    await tester.sendKeyEvent(LogicalKeyboardKey.delete);
    expect(ctrl.commands, ['move 11 10', 'move 11 12', 'queueRemove 11']);
  });

  testWidgets('context menu targets the clicked duplicate', (tester) async {
    final ctrl = _controller();
    await _pump(tester, ctrl);
    await tester.tap(find.text('Twice').last, buttons: kSecondaryMouseButton);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Remove'));
    await tester.pumpAndSettle();
    expect(ctrl.commands, ['queueRemove 11']);
  });

  for (final width in [280.0, 600.0]) {
    testWidgets('lock blocks edits at width $width', (tester) async {
      final ctrl = _controller(locked: true);
      await _pump(tester, ctrl, width: width);
      expect(find.byIcon(Icons.drag_handle_rounded), findsNothing);
      expect(find.byTooltip('Remove from queue'), findsNothing);
      expect(_button(tester, 'Clear queue').onPressed, isNull);
      await _focusRow(tester, find.text('Once'));
      await _alt(tester, LogicalKeyboardKey.arrowUp);
      await tester.sendKeyEvent(LogicalKeyboardKey.delete);
      expect(ctrl.commands, isEmpty);
      await tester.tap(find.byTooltip('Unlock queue'));
      expect(ctrl.commands, ['queueLock false']);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('clear asks first and save sends the trimmed name', (
    tester,
  ) async {
    final ctrl = _controller();
    await _pump(tester, ctrl);
    await tester.tap(find.byTooltip('Clear queue'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(ctrl.commands, isEmpty);
    await tester.tap(find.byTooltip('Clear queue'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Clear'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Save queue to playlist'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '  Road trip  ');
    await tester.pump();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(ctrl.commands, ['clear', 'save Road trip']);
  });

  testWidgets('scrolls to the playing occurrence', (tester) async {
    final ctrl = _Controller()
      ..track = const Song(id: 's', key: 40)
      ..queueItems = [
        for (var i = 0; i < 60; i++) Song(id: 's', key: i, title: 'Song $i'),
      ];
    await _pump(tester, ctrl);
    expect(find.text('Song 40'), findsOneWidget);
    await tester.drag(find.text('Song 40'), const Offset(0, 3000));
    await tester.pumpAndSettle();
    expect(find.text('Song 40'), findsNothing);
    await tester.tap(find.byTooltip('Scroll to playing'));
    await tester.pumpAndSettle();
    expect(find.text('Song 40'), findsOneWidget);
  });
}
