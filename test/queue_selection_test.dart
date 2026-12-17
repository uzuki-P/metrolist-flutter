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

  void publish(List<Song> items) {
    queueItems = items;
    notifyListeners();
  }
}

const _queue = [
  Song(id: 'a', key: 10, title: 'Twice'),
  Song(id: 'a', key: 11, title: 'Twice'),
  Song(id: 'b', key: 12, title: 'Once', liked: true),
  Song(id: 'c', key: 13, title: 'Saved', state: 'DOWNLOADED'),
];

Future<_Controller> _pump(
  WidgetTester tester, {
  double width = 420,
  bool locked = false,
}) async {
  final ctrl = _Controller()
    ..queueLocked = locked
    ..queueItems = _queue
    ..playlists = [
      PlaylistInfo.fromJson(const {
        'id': 'p1',
        'title': 'Road trip',
        'editable': true,
      }, 0),
    ];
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
  return ctrl;
}

Future<void> _select(WidgetTester tester, Finder row) async {
  await tester.tap(row, buttons: kSecondaryMouseButton);
  await tester.pumpAndSettle();
  await tester.tap(find.text('Select'));
  await tester.pumpAndSettle();
}

Future<void> _action(WidgetTester tester, String name) async {
  await tester.tap(find.byTooltip('Selection actions'));
  await tester.pumpAndSettle();
  await tester.tap(find.text(name));
  await tester.pumpAndSettle();
}

Future<void> _selectAll(WidgetTester tester) async {
  await _select(tester, find.text('Once'));
  await tester.tap(find.byTooltip('Select all'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('selects one duplicate and removes only that occurrence', (
    tester,
  ) async {
    final ctrl = await _pump(tester, width: 280);
    await _select(tester, find.text('Twice').last);
    expect(find.text('1 selected'), findsOneWidget);
    await tester.tap(find.text('Once'));
    await tester.pump();
    expect(find.text('2 selected'), findsOneWidget);
    await tester.tap(find.byTooltip('Remove selected'));
    await tester.pumpAndSettle();
    expect(ctrl.commands, ['queueRemove 11,12']);
    expect(find.byTooltip('Clear selection'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('select all, clear and Escape', (tester) async {
    final ctrl = await _pump(tester);
    await _selectAll(tester);
    expect(find.text('4 selected'), findsOneWidget);
    await tester.tap(find.byTooltip('Clear selection'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Clear queue'), findsOneWidget);
    await _select(tester, find.text('Once'));
    Focus.of(tester.element(find.text('Once'))).requestFocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump();
    expect(find.text('1 selected'), findsNothing);
    expect(ctrl.commands, isEmpty);
  });

  testWidgets('rows that leave the queue leave the selection', (tester) async {
    final ctrl = await _pump(tester);
    await _selectAll(tester);
    ctrl.publish(_queue.sublist(2));
    await tester.pumpAndSettle();
    expect(find.text('2 selected'), findsOneWidget);
  });

  testWidgets('lock blocks removal', (tester) async {
    final ctrl = await _pump(tester, locked: true);
    await _select(tester, find.text('Once'));
    Focus.of(tester.element(find.text('Once'))).requestFocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.delete);
    await tester.tap(find.byTooltip('Remove selected'));
    await tester.pumpAndSettle();
    expect(ctrl.commands, isEmpty);
    expect(find.text('1 selected'), findsOneWidget);
  });

  testWidgets('like, download and add act once per selected song', (
    tester,
  ) async {
    final ctrl = await _pump(tester);
    await _selectAll(tester);
    await _action(tester, 'Like');
    expect(ctrl.commands, ['songAction 0 a like', 'songAction 0 c like']);
    ctrl.commands.clear();

    await _selectAll(tester);
    await _action(tester, 'Download');
    expect(ctrl.commands, ['queueDownload 11', 'queueDownload 12']);
    ctrl.commands.clear();

    await _selectAll(tester);
    await _action(tester, 'Add to playlist');
    await tester.tap(find.text('Road trip'));
    await tester.pumpAndSettle();
    expect(ctrl.commands, ['queueAddToPlaylist p1 10,11,12,13']);
  });
}
