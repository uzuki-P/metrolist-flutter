import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:metrolist_flutter/models/models.dart';
import 'package:metrolist_flutter/services/backend_ipc.dart';
import 'package:metrolist_flutter/ui/desktop_shortcuts.dart';
import 'package:metrolist_flutter/ui/history_stats_view.dart';

class _Ctrl extends MetrolistController {
  final sent = <String>[];
  final opened = <String>[];
  final changes = <String>[];
  int refreshes = 0;

  @override
  void send(String command) => sent.add(command);

  @override
  void open(String path, String title, {bool fromHistory = false}) {
    opened.add(path);
    route = path;
    notifyListeners();
  }

  @override
  void refresh() => refreshes++;

  @override
  Future<bool> changeHistory(
    String action,
    List<int> ids, {
    String title = '',
    String artist = '',
    String album = '',
    bool remote = false,
  }) async {
    changes.add(action);
    return true;
  }
}

StatsSong _song(int key, String title) => StatsSong(
  key: key,
  id: title,
  title: title,
  artist: 'Someone',
  art: '',
  playCount: 2,
  playTimeMs: 0,
);

_Ctrl _controller(String route, PageData? page, {String status = ''}) {
  final ctrl = _Ctrl()
    ..route = route
    ..page = page
    ..status = status
    ..requestId = 4;
  addTearDown(ctrl.dispose);
  return ctrl;
}

Future<void> _pump(WidgetTester tester, _Ctrl ctrl, Widget Function() view) {
  tester.view.physicalSize = const Size(900, 2000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  return tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: ListenableBuilder(listenable: ctrl, builder: (_, __) => view()),
      ),
    ),
  );
}

int _ms(int year, int month, int day) =>
    DateTime(year, month, day).millisecondsSinceEpoch;

void main() {
  testWidgets('calendar mode requests whole calendar periods as ranges', (
    tester,
  ) async {
    final ctrl = _controller('stats week', null);
    await _pump(
      tester,
      ctrl,
      () => StatsView(ctrl: ctrl, now: () => DateTime(2026, 1, 15, 13)),
    );
    final until = _ms(2026, 1, 16) - 1;

    await tester.tap(find.byTooltip('Period mode'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Calendar').last);
    await tester.pumpAndSettle();
    // en_US weeks start on Sunday.
    expect(ctrl.opened.last, 'stats range ${_ms(2026, 1, 11)} $until');

    // In January these three presets cover the same dates.
    for (final label in ['1 month', '3 months', '1 year']) {
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
    }
    expect(ctrl.opened.length, 2);
    expect(ctrl.opened.last, 'stats range ${_ms(2026, 1, 1)} $until');

    await tester.tap(find.text('Lifetime'));
    await tester.pumpAndSettle();
    expect(ctrl.opened.last, 'stats all');
    await tester.tap(find.byTooltip('Period mode'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Continuous').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('6 months'));
    await tester.pumpAndSettle();
    expect(ctrl.opened.last, 'stats 6months');
  });

  testWidgets('play all keeps rank order and see all lists every entry', (
    tester,
  ) async {
    final ctrl = _controller(
      'stats all',
      PageData(
        stats: StatsData(
          plays: 9,
          trackCount: 60,
          songs: [
            _song(-1, 'Imported'),
            for (var i = 0; i < 59; i++) _song(i, 'Song $i'),
          ],
        ),
      ),
    );
    await _pump(tester, ctrl, () => StatsView(ctrl: ctrl));

    await tester.tap(find.text('Play all'));
    expect(ctrl.sent, ['play 4 0']);

    await tester.tap(find.byKey(const ValueKey('see_all_tracks')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('3. Song 1'));
    expect(ctrl.sent.last, 'play 4 1');
    await tester.scrollUntilVisible(find.text('60. Song 58'), 600);

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.text('Play all'), findsOneWidget);
    expect(find.text('60 tracks'), findsOneWidget);
  });

  testWidgets('failed history and statistics loads retry inline', (
    tester,
  ) async {
    final history = _controller('history', null, status: 'Failed to load');
    await _pump(tester, history, () => HistoryView(ctrl: history));
    expect(find.text('No listening history yet'), findsNothing);
    await tester.tap(find.text('Retry'));
    expect(history.refreshes, 1);

    final stats = _controller('stats week', null, status: 'Failed to load');
    await _pump(tester, stats, () => StatsView(ctrl: stats));
    expect(find.text('Failed to load'), findsOneWidget);
    await tester.tap(find.text('Retry'));
    expect(stats.refreshes, 1);
  });

  testWidgets('history header pins and unpins to Speed dial', (tester) async {
    final ctrl = _controller(
      'history',
      const PageData(details: {'pinned': false}),
    );
    await _pump(tester, ctrl, () => HistoryView(ctrl: ctrl));

    Future<void> choose(String item) async {
      await tester.tap(find.byTooltip('More options'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(item));
      await tester.pumpAndSettle();
    }

    await choose('Pin to Speed dial');
    ctrl.page = const PageData(details: {'pinned': true});
    ctrl.notifyListeners();
    await tester.pump();
    await choose('Unpin from Speed dial');
    expect(ctrl.changes, ['pin', 'unpin']);
  });

  testWidgets('shortcuts filter by action or key', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => showDesktopShortcuts(context),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), 'mute');
    await tester.pump();
    expect(find.text('Volume'), findsOneWidget);
    expect(find.text('Mute'), findsOneWidget);
    expect(find.text('Play or pause'), findsNothing);

    await tester.enterText(find.byType(TextField), 'f10');
    await tester.pump();
    expect(find.text('Context menu'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'zzz');
    await tester.pump();
    expect(find.text('No shortcuts matching "zzz"'), findsOneWidget);

    await tester.tap(find.byTooltip('Clear'));
    await tester.pump();
    expect(find.text('Play or pause'), findsOneWidget);
  });
}
