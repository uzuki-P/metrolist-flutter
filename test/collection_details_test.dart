import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:metrolist_flutter/models/models.dart';
import 'package:metrolist_flutter/services/backend_ipc.dart';
import 'package:metrolist_flutter/ui/phase4_header.dart';

class _Controller extends MetrolistController {
  final sent = <String>[];
  @override
  void send(String command) => sent.add(command);
  @override
  Future<bool> saveCollection(String id, bool desired) async {
    sent.add('save $id $desired');
    return true;
  }
}

void main() {
  test('Artist release shelf shows the v14 label', () {
    expect(Shelf.fromJson({'title': 'latest_release'}).title, 'Latest release');
    expect(Shelf.fromJson({'title': 'Singles'}).title, 'Singles');
  });

  Future<_Controller> show(WidgetTester tester, String kind) async {
    final ctrl = _Controller()
      ..route = '$kind browse'
      ..requestId = 7
      ..page = PageData.fromJson({
        'title': 'Example',
        'details': {
          'id': 'canonical',
          'saved': kind == 'artist',
          'artists': [
            {'id': 'abc', 'title': 'Artist name'},
          ],
          'versions': [
            {'id': 'def', 'title': 'Deluxe', 'year': '2026'},
          ],
          'about': 'About text',
        },
      });
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(width: 240, child: Phase4Header(ctrl: ctrl)),
        ),
      ),
    );
    return ctrl;
  }

  testWidgets(
    'Album favorite uses canonical ID and version picker opens the selected release',
    (tester) async {
      final ctrl = await show(tester, 'album');
      await tester.tap(find.text('Favorite'));
      await tester.pumpAndSettle();
      expect(ctrl.sent.single, 'save canonical true');
      await tester.tap(find.text('Other versions'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Deluxe'));
      await tester.pumpAndSettle();
      expect(ctrl.route, 'album def');
    },
  );
  testWidgets('Album credit opens the artist', (tester) async {
    final ctrl = await show(tester, 'album');
    await tester.tap(find.text('Artist name'));
    await tester.pumpAndSettle();
    expect(ctrl.route, 'artist abc');
  });
  testWidgets('Artist subscription, mix and About', (tester) async {
    final ctrl = await show(tester, 'artist');
    await tester.tap(find.text('Subscribed'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Mix'));
    await tester.tap(find.text('About'));
    await tester.pumpAndSettle();
    expect(ctrl.sent, [
      'save canonical false',
      'collection 7 play mix canonical',
    ]);
    expect(find.text('About text'), findsOneWidget);
  });
  test('Automatic playlist titles and filters are scoped to the playlist', () {
    final ctrl = _Controller();
    for (final route in ['top100', 'cached', 'uploaded', 'album abc']) {
      ctrl.open(route, route);
      ctrl.handleEvent({
        'request': ctrl.requestId,
        'page': {'title': route},
        'results': [
          {'id': 'a', 'title': 'Sea'},
          {'id': 'b', 'title': 'Land'},
        ],
      });
      ctrl.setPlaylistQuery('Sea');
      expect(ctrl.visibleSongs.single.id, 'a');
    }
  });
}
