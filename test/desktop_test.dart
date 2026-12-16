import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:metrolist_flutter/main.dart';
import 'package:metrolist_flutter/models/models.dart';
import 'package:metrolist_flutter/services/backend_ipc.dart';
import 'package:metrolist_flutter/ui/widgets.dart';

void main() {
  testWidgets('Changing lyric settings updates tap to seek on the same song', (
    tester,
  ) async {
    int? target;
    Widget lyrics(bool enabled) => MaterialApp(
      home: Scaffold(
        body: SyncedLyricsList(
          lines: const [LyricLine(index: 0, timeMs: 9200, text: 'First line')],
          activeIndex: 0,
          waiting: false,
          trackKey: 'song',
          loadingLabel: 'Loading',
          emptyLabel: 'Empty',
          autoScroll: enabled,
          tapSeek: enabled,
          onSeek: (ms) => target = ms,
        ),
      ),
    );
    await tester.pumpWidget(lyrics(false));
    await tester.pumpAndSettle();
    expect(find.text('Sync lyrics').hitTestable(), findsNothing);
    await tester.tap(find.text('First line'));
    expect(target, isNull);
    await tester.pumpWidget(lyrics(true));
    await tester.pumpAndSettle();
    await tester.tap(find.text('First line'));
    expect(target, 9200);
  });

  for (final width in [520.0, 800.0, 1280.0]) {
    testWidgets('Desktop routes and player at width $width', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 720);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final controller = MetrolistController()
        ..railCollapsed = true
        ..track = const Song(id: 'track', title: 'Test track', artist: 'Artist')
        ..durationMs = 180000
        ..searchHistory = ['Past search']
        ..page = const PageData(
          shelves: [
            Shelf(
              style: 'SPEED_DIAL',
              title: 'Speed dial',
              items: [
                CardItem(
                  kind: 'song',
                  title: 'First track',
                  id: 'track',
                  key: 0,
                ),
              ],
            ),
          ],
        );
      addTearDown(controller.dispose);
      await tester.pumpWidget(MetrolistApp(ctrl: controller));
      expect(find.byType(Scaffold), findsWidgets);
      await tester.tap(find.byTooltip('Play random from Speed dial'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 180));
      await tester.pump(const Duration(milliseconds: 320));
      for (final path in [
        'playlists',
        'history',
        'stats week',
        'settings',
        'now_playing',
      ]) {
        controller.open(path, path);
        if (path.startsWith('stats')) {
          controller.page = const PageData(
            stats: StatsData(plays: 30, timeMs: 450000),
          );
        }
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 110));
        await tester.pump(const Duration(seconds: 1));
      }
      controller.sheetLyrics = List.generate(
        25,
        (i) => LyricLine(index: i, timeMs: i * 1000, text: 'Line $i'),
      );
      controller.activeLyricIndex = 9;
      controller.toggleSheet('lyrics');
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 160));
      controller.closeSheet();
      controller.goBack();
      expect(controller.route, 'stats week');
      for (final sheet in ['queue', 'lyrics']) {
        controller.toggleSheet(sheet, compact: width < 900);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 120));
        await tester.pump(const Duration(milliseconds: 500));
      }
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }
}
