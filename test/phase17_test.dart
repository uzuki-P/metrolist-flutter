import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:metrolist_flutter/models/models.dart';
import 'package:metrolist_flutter/services/backend_ipc.dart';
import 'package:metrolist_flutter/ui/widgets.dart';

void main() {
  test('compact queue and lyrics preserve the current request', () {
    final c = MetrolistController();
    addTearDown(c.dispose);
    c.open('album test', 'Album');
    final request = c.requestId;
    c.toggleSheet('queue', compact: true);
    c.toggleSheet('lyrics', compact: true);
    expect(c.sideSheet, 'lyrics');
    c.closeSheet();
    expect(c.requestId, request);
    expect(c.route, 'album test');
  });

  test('clearing filtered search returns to the previous screen', () {
    final c = MetrolistController();
    addTearDown(c.dispose);
    c.open('album test', 'Album');
    c.open('search 0 hello', 'hello');
    c.open('search 1 hello', 'hello');
    c.leaveSearch();
    expect(c.route, 'album test');
  });

  testWidgets('timed words follow playback and preserve punctuation', (
    tester,
  ) async {
    final line = LyricLine.fromJson({
      'time': 0,
      'text': 'Hey, hey!',
      'words': [
        {'text': 'Hey', 'time': 0, 'end': 500},
        {'text': 'hey', 'time': 500, 'end': 1000},
      ],
    }, 0);
    final progress = ValueNotifier(0.1);
    addTearDown(progress.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SyncedLyricsList(
            lines: [line],
            activeIndex: 0,
            waiting: false,
            trackKey: 'test',
            loadingLabel: 'Loading',
            emptyLabel: 'Empty',
            onSeek: (_) {},
            progress: progress,
            position: () => (progress.value * 1000).round(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    String? highlighted() {
      final text = tester
          .widgetList<Text>(find.byType(Text))
          .firstWhere((t) => t.textSpan?.toPlainText() == line.text);
      return ((text.textSpan as TextSpan).children![1] as TextSpan).text;
    }

    expect(highlighted(), 'Hey');
    progress.value = .6;
    await tester.pump();
    expect(highlighted(), 'hey');
  });
}
