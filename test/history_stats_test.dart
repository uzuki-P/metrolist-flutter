import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:metrolist_flutter/models/models.dart';
import 'package:metrolist_flutter/services/backend_ipc.dart';
import 'package:metrolist_flutter/ui/history_stats_view.dart';

HistoryEntry _entry(int id, String title, {bool remote = false}) =>
    HistoryEntry(
      key: -1,
      id: 'song$id',
      title: title,
      artist: 'Artist $id',
      album: '',
      art: '',
      playedAt: 1000 * id,
      seconds: 60,
      eventId: id,
      remote: remote,
    );

class _Ctrl extends MetrolistController {
  final changes = <String>[];
  final searches = <String>[];
  bool result = true;
  int more = 0;
  final filters = <String>[];

  @override
  void filterHistory(String query, String sort, bool ascending) {
    filters.add('$query|$sort|$ascending');
    if (query == 'zzz') show([]);
    notifyListeners();
  }

  @override
  Future<bool> changeHistory(
    String action,
    List<int> ids, {
    String title = '',
    String artist = '',
    String album = '',
    bool remote = false,
  }) async {
    changes.add('$action $ids $title|$artist|$album $remote');
    return result;
  }

  @override
  void loadMoreHistory() => more++;

  @override
  void submitSearch(String raw) => searches.add(raw);

  void show(List<HistoryEntry> entries, {bool historyMore = false}) {
    page = PageData(history: entries, historyMore: historyMore);
    notifyListeners();
  }
}

_Ctrl _controller(List<HistoryEntry> entries, {bool historyMore = false}) {
  final ctrl = _Ctrl()
    ..route = 'history'
    ..status = '';
  ctrl.show(entries.reversed.toList(), historyMore: historyMore);
  addTearDown(ctrl.dispose);
  return ctrl;
}

Future<void> _pump(WidgetTester tester, _Ctrl ctrl, Widget Function() view) =>
    tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ListenableBuilder(listenable: ctrl, builder: (_, __) => view()),
        ),
      ),
    );

Future<void> _menu(WidgetTester tester, String title, String item) async {
  await tester.tap(find.text(title), buttons: kSecondaryMouseButton);
  await tester.pumpAndSettle();
  await tester.tap(find.text(item));
  await tester.pumpAndSettle();
}

void main() {
  test('parses the history and stats data contract', () {
    final page = PageData.fromJson({
      'historyMore': true,
      'history': [
        {'eventId': 7, 'remote': true},
      ],
      'stats': {
        'daily': [
          {'label': '2026-09-05', 'plays': 2},
        ],
        'hourly': [
          {'label': '9', 'plays': 1},
        ],
      },
    });
    expect(page.historyMore, isTrue);
    expect(page.history.single.eventId, 7);
    expect(page.history.single.remote, isTrue);
    expect(page.stats!.daily.single.plays, 2);
    expect(page.stats!.hourly.single.label, '9');
    expect(page.copyWith().historyMore, isTrue);
  });

  testWidgets('delete confirms and offers remote only when eligible', (
    tester,
  ) async {
    final ctrl = _controller([
      _entry(1, 'Local'),
      _entry(2, 'Synced', remote: true),
    ]);
    await _pump(tester, ctrl, () => HistoryView(ctrl: ctrl));

    await _menu(tester, 'Local', 'Delete');
    expect(find.text('Also delete from YouTube'), findsNothing);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(ctrl.changes, isEmpty);

    await _menu(tester, 'Synced', 'Delete');
    await tester.tap(find.text('Also delete from YouTube'));
    await tester.tap(find.widgetWithText(TextButton, 'Delete'));
    await tester.pumpAndSettle();
    expect(ctrl.changes, ['delete [2] || true']);
  });

  testWidgets('batch delete reports failure and keeps the selection', (
    tester,
  ) async {
    final ctrl = _controller([_entry(1, 'One'), _entry(2, 'Two')])
      ..result = false;
    await _pump(tester, ctrl, () => HistoryView(ctrl: ctrl));

    await tester.longPress(find.text('One'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Select all'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Delete selected'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, 'Delete'));
    await tester.pumpAndSettle();

    expect(ctrl.changes, ['delete [2, 1] || false']);
    expect(find.text('Could not delete from history'), findsOneWidget);
    expect(find.text('2 selected'), findsOneWidget);
  });

  testWidgets('a confirmation left open over a changed list does nothing', (
    tester,
  ) async {
    final ctrl = _controller([_entry(1, 'Gone')]);
    await _pump(tester, ctrl, () => HistoryView(ctrl: ctrl));
    await _menu(tester, 'Gone', 'Delete');

    ctrl.show([_entry(2, 'New')]);
    await tester.pump();
    await tester.tap(find.widgetWithText(TextButton, 'Delete'));
    await tester.pumpAndSettle();

    expect(ctrl.changes, isEmpty);
    expect(find.text('History changed. Nothing was modified.'), findsOneWidget);
  });

  testWidgets('edit, sync, load more and search fallbacks', (tester) async {
    final ctrl = _controller([
      _entry(1, 'Banana'),
      _entry(2, 'Apple'),
    ], historyMore: true);
    await _pump(tester, ctrl, () => HistoryView(ctrl: ctrl));
    double y(String title) => tester.getTopLeft(find.text(title)).dy;

    expect(y('Apple'), lessThan(y('Banana')), reason: 'newest first');
    await tester.tap(find.byTooltip('Sort by'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Title'));
    await tester.pumpAndSettle();
    expect(ctrl.filters, ['|title|true']);

    await _menu(tester, 'Banana', 'Edit');
    await tester.enterText(find.widgetWithText(TextField, 'Album'), ' Fruit ');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Sync history'));
    await tester.pumpAndSettle();
    expect(ctrl.changes, [
      'edit [1] Banana|Artist 1|Fruit false',
      'sync [] || false',
    ]);

    await tester.tap(find.text('Load more'));
    expect(ctrl.more, 1);

    await tester.tap(find.text('Apple'));
    expect(ctrl.searches, ['Apple Artist 2']);

    ctrl.show([_entry(1, 'Banana')]);
    await tester.enterText(find.byType(TextField), 'zzz');
    await tester.pump(const Duration(milliseconds: 201));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Search online'));
    expect(ctrl.searches.last, 'zzz');
  });

  testWidgets('stats charts render and the summary saves a PNG', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(900, 2000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final ctrl = _Ctrl()
      ..route = 'stats week'
      ..page = const PageData(
        stats: StatsData(
          plays: 3,
          daily: [StatsBucket(label: '2026-09-05', plays: 3)],
          hourly: [StatsBucket(label: '17', plays: 3)],
          songs: [
            StatsSong(
              key: -1,
              id: 'x',
              title: 'Imported',
              artist: 'Someone',
              art: '',
              playCount: 1,
              playTimeMs: 0,
            ),
          ],
        ),
      );
    addTearDown(ctrl.dispose);
    late Completer<Uint8List> saved;
    await _pump(
      tester,
      ctrl,
      () => StatsView(
        ctrl: ctrl,
        savePng: (name, bytes) async {
          saved.complete(bytes);
          return '/pictures/$name';
        },
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byTooltip('Sat, 05 Sep 2026: 3 plays'), findsOneWidget);
    expect(find.byTooltip('17:00:00: 3 plays'), findsOneWidget);
    expect(find.byTooltip('00:00:00: 0 plays'), findsOneWidget);
    expect(find.text('1 play'), findsOneWidget);
    await tester.tap(find.text('1. Imported'));
    expect(ctrl.searches, ['Imported Someone']);

    await tester.tap(find.text('Summary'));
    await tester.pumpAndSettle();
    await tester.runAsync(() async {
      // Created here so it completes in the real zone.
      saved = Completer<Uint8List>();
      // Invoked directly so the engine's image futures run in the real zone.
      tester
          .widget<TextButton>(find.widgetWithText(TextButton, 'Save PNG'))
          .onPressed!();
      final bytes = await saved.future.timeout(const Duration(seconds: 10));
      expect(bytes.sublist(1, 4), 'PNG'.codeUnits);
    });
    await tester.pumpAndSettle();
    expect(
      find.text('Saved to /pictures/metrolist-statistics.png'),
      findsOneWidget,
    );
  });
}
