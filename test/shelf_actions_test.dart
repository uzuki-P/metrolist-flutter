import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:metrolist_flutter/models/models.dart';
import 'package:metrolist_flutter/services/backend_ipc.dart';
import 'package:metrolist_flutter/ui/home_view.dart';

class _Recorder extends MetrolistController {
  final commands = <String>[];
  @override
  void send(String command) => commands.add(command);
  @override
  bool get supportsTray => false;
}

void main() {
  const items = [
    CardItem(kind: 'song', key: 2, id: 'third', title: 'Third'),
    CardItem(kind: 'album', id: 'abc', title: 'Album'),
    CardItem(kind: 'song', key: 0, id: 'first', title: 'First'),
  ];
  Future<_Recorder> render(WidgetTester tester, String action) async {
    final ctrl = _Recorder()
      ..route = 'home'
      ..requestId = 3
      ..page = PageData(
        shelves: [
          Shelf(
            action: action,
            destination: 'b2',
            title: 'My shelf',
            items: items,
          ),
        ],
      );
    addTearDown(ctrl.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: HomeBrowseView(ctrl: ctrl, compact: false)),
      ),
    );
    return ctrl;
  }

  testWidgets('browse uses the shelf endpoint instead of the first song', (
    tester,
  ) async {
    final c = await render(tester, 'BROWSE');
    await tester.tap(find.byTooltip('View all'));
    expect(c.commands, ['view 4 browse b2']);
  });
  testWidgets('local shelf opens all items without starting playback', (
    tester,
  ) async {
    final c = await render(tester, 'LOCAL');
    await tester.tap(find.text('My shelf'));
    await tester.pumpAndSettle();
    expect(c.commands, isEmpty);
    expect(find.byType(AlertDialog), findsOneWidget);
    await tester.tap(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text('Album'),
      ),
    );
    expect(c.commands, ['view 4 album abc']);
  });
  testWidgets('shuffle excludes other shelves and non-songs', (tester) async {
    final c = await render(tester, 'SHUFFLE');
    await tester.tap(find.text('Shuffle'));
    expect(c.commands, ['collection 3 shuffle shelf 2,0']);
  });
  test(
    'stale suggestion responses and duplicate continuation requests are ignored',
    () async {
      final c = _Recorder()
        ..route = 'search 0 river'
        ..pageLoading = false
        ..page = const PageData(hasMore: true)
        ..requestId = 9;
      addTearDown(c.dispose);
      final old = c.suggestSearch('ri');
      final current = c.suggestSearch('river');
      c.handleEvent({
        'suggestionId': 1,
        'suggestions': ['old'],
      });
      c.handleEvent({
        'suggestionId': 2,
        'suggestions': ['river runs'],
      });
      expect(await old, isEmpty);
      expect(await current, ['river runs']);
      c.loadMoreSearch();
      c.loadMoreSearch();
      expect(c.commands, ['suggest 1 ri', 'suggest 2 river', 'searchMore 9']);
    },
  );
}
