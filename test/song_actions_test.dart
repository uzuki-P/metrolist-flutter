import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:metrolist_flutter/models/models.dart';
import 'package:metrolist_flutter/services/backend_ipc.dart';
import 'package:metrolist_flutter/ui/widgets.dart';

const _song = Song(id: 'a', title: 'First', artist: 'Artist', artistId: 'UC1');

class _Controller extends MetrolistController {
  final queried = <String>[];
  final changes = <(String, Map<String, dynamic>?)>[];
  Completer<Map<String, dynamic>> reply = Completer();

  @override
  Future<Map<String, dynamic>> songState(Song song) {
    queried.add(song.id);
    return reply.future;
  }

  @override
  Future<bool> changeSong(
    Song song,
    String action, [
    Map<String, dynamic>? payload,
  ]) async {
    changes.add((action, payload));
    return true;
  }
}

Future<_Controller> _open(WidgetTester tester) async {
  tester.view.physicalSize = const Size(900, 1400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final ctrl = _Controller();
  addTearDown(ctrl.dispose);
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () =>
                showSongContextMenu(context, Offset.zero, ctrl, _song),
            child: const Text('open'),
          ),
        ),
      ),
    ),
  );
  expect(ctrl.queried, isEmpty);
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
  return ctrl;
}

void main() {
  testWidgets('menu paints before the song state arrives, then fills in', (
    tester,
  ) async {
    final ctrl = await _open(tester);
    expect(ctrl.queried, ['a']);
    await tester.tap(find.text('Pin to Speed Dial'));
    await tester.pump();
    expect(ctrl.changes, isEmpty);

    ctrl.reply.complete({
      'pinned': true,
      'canLibrary': true,
      'inLibrary': true,
      'disliked': false,
      'artistId': 'UC1',
      'artistBlocked': true,
    });
    await tester.pumpAndSettle();
    expect(find.text('Remove from library'), findsOneWidget);
    expect(find.text('Unblock artist'), findsOneWidget);
    await tester.tap(find.text('Unpin from Speed Dial'));
    await tester.pumpAndSettle();
    expect(ctrl.changes.single.$1, 'unpin');
  });

  testWidgets('dislike offers undo', (tester) async {
    final ctrl = await _open(tester);
    ctrl.reply.complete({'canLibrary': false, 'artistId': ''});
    await tester.pumpAndSettle();
    expect(find.text('Add to library'), findsNothing);
    expect(find.text('Block artist'), findsNothing);
    await tester.tap(find.text('Dislike song'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(ctrl.changes.map((c) => c.$1), ['dislike', 'undislike']);
  });

  testWidgets('edit sends the trimmed title and artist', (tester) async {
    final ctrl = await _open(tester);
    ctrl.reply.complete({'title': 'Stored', 'artist': 'Someone'});
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Edit'));
    await tester.tap(find.text('Edit'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'Title'), ' New ');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(ctrl.changes.single.$1, 'edit');
    expect(ctrl.changes.single.$2, {'title': 'New', 'artist': 'Someone'});
    expect(find.text('Edit song'), findsNothing);
  });
}
