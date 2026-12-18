import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:metrolist_flutter/models/models.dart';
import 'package:metrolist_flutter/services/backend_ipc.dart';
import 'package:metrolist_flutter/ui/history_stats_view.dart';
import 'package:metrolist_flutter/ui/stats_charts.dart';

class _Engine extends MetrolistController {
  final sent = <String>[];

  @override
  void send(String command) => sent.add(command);
}

void main() {
  test('history keeps the query across pages and discards older replies', () {
    final engine = _Engine()..open('history', 'History');
    addTearDown(engine.dispose);
    final initial = engine.requestId;
    engine.filterHistory('A "quoted" song', 'listening', false);
    final options = jsonEncode({
      'query': 'A "quoted" song',
      'sort': 'listening',
      'asc': false,
    });
    expect(engine.sent.last, 'view ${initial + 1} history 200 $options');
    engine.handleEvent({
      'request': initial,
      'results': [],
      'page': {'history': []},
    });
    expect(engine.pageLoading, isTrue);
    engine.handleEvent({
      'request': initial + 1,
      'results': [],
      'page': {
        'historyMore': true,
        'history': List.generate(200, (i) => {'eventId': i + 1}),
      },
    });
    engine.loadMoreHistory();
    engine.loadMoreHistory();
    expect(engine.sent.last, 'view ${initial + 2} history 400 $options');
    engine.open('home', 'Home');
    engine.open('history', 'History');
    expect(engine.sent.last, endsWith('history 200 {}'));
  });

  testWidgets('calendar includes quiet days between listens', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: ActivityCalendar(
            days: [
              StatsBucket(label: '2026-09-05', plays: 1),
              StatsBucket(label: '2026-09-07', plays: 4),
            ],
          ),
        ),
      ),
    );
    expect(find.byTooltip('Sun, 06 Sep 2026: 0 plays'), findsOneWidget);
  });

  testWidgets(
    'desktop Wrapped opens the shared report and custom dates can be cancelled',
    (tester) async {
      final engine = _Engine()
        ..labels = {'desktopSettings': 'true'}
        ..route = 'stats week'
        ..page = const PageData(stats: StatsData());
      addTearDown(engine.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: StatsView(ctrl: engine)),
        ),
      );
      await tester.tap(find.text('Metrolist Wrapped'));
      expect(engine.sent, ['settings wrapped']);
      await tester.tap(find.byTooltip('Period mode'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Choose dates').last);
      await tester.pumpAndSettle();
      expect(find.byType(DateRangePickerDialog), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(engine.sent, ['settings wrapped']);
    },
  );
}
