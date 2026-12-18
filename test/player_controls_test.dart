import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:metrolist_flutter/models/models.dart';
import 'package:metrolist_flutter/services/backend_ipc.dart';
import 'package:metrolist_flutter/ui/bottom_player.dart';
import 'package:metrolist_flutter/ui/now_playing_view.dart';
import 'package:metrolist_flutter/ui/queue_panel.dart';
import 'package:metrolist_flutter/ui/widgets.dart';

class _Controller extends MetrolistController {
  final opened = <String>[];
  var fullscreenToggles = 0;
  var captionToggles = 0;

  @override
  void open(String path, String title, {bool fromHistory = false}) =>
      opened.add(path);

  @override
  Future<void> toggleFullscreen() async => fullscreenToggles++;

  @override
  Future<void> toggleCaption() async => captionToggles++;
}

_Controller _controller() => _Controller()
  ..track = const Song(
    id: 'track',
    title: 'Test track',
    artist: 'Test artist',
    artistId: 'artist-id',
    album: 'Test album',
    albumId: 'album-id',
  )
  ..durationMs = 180000;

Future<void> _pump(
  WidgetTester tester,
  _Controller ctrl,
  double width,
  Widget Function() build,
) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = Size(width, 720);
  addTearDown(tester.view.reset);
  addTearDown(ctrl.dispose);
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: ListenableBuilder(listenable: ctrl, builder: (_, _) => build()),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  for (final width in [520.0, 1280.0]) {
    testWidgets('Now Playing controls and panes at width $width', (
      tester,
    ) async {
      final ctrl = _controller();
      await _pump(
        tester,
        ctrl,
        width,
        () => NowPlayingView(ctrl: ctrl, compact: width < 900),
      );

      await tester.tap(find.byTooltip('Fullscreen'));
      await tester.tap(find.byTooltip('Hide lyrics on artwork'));
      expect(ctrl.fullscreenToggles, 1);
      expect(ctrl.captionToggles, 1);

      await tester.tap(find.text('Test artist'));
      await tester.tap(find.text('Test album'));
      expect(ctrl.opened, ['artist artist-id', 'album album-id']);

      await tester.ensureVisible(find.byTooltip('Queue'));
      await tester.tap(find.byTooltip('Queue'));
      await tester.pumpAndSettle();
      expect(ctrl.sideSheet, 'queue');
      expect(find.byType(QueuePanel), findsOneWidget);
      if (width > 1000) {
        expect(
          tester.getCenter(find.byType(QueuePanel)).dx,
          greaterThan(width / 2),
        );
      }
      if (width < 600) {
        final pane = tester.getRect(find.byType(QueuePanel));
        expect(pane.top, lessThan(100));
        expect(pane.height, greaterThanOrEqualTo(240));
        expect(
          pane.bottom,
          lessThan(tester.getTopLeft(find.byTooltip('Queue')).dy),
        );
      }

      await tester.ensureVisible(find.byTooltip('Lyrics'));
      await tester.tap(find.byTooltip('Lyrics'));
      await tester.pumpAndSettle();
      expect(find.byType(QueuePanel), findsNothing);
      expect(find.byType(SyncedLyricsList), findsOneWidget);
    });
  }

  for (final width in [520.0, 700.0, 800.0, 960.0, 1280.0]) {
    testWidgets('Docked player exposes fullscreen at width $width', (
      tester,
    ) async {
      final ctrl = _controller();
      await _pump(
        tester,
        ctrl,
        width,
        () => Align(
          alignment: Alignment.bottomCenter,
          child: BottomPlayer(ctrl: ctrl, compact: width < 900),
        ),
      );

      await tester.tap(find.text('Test artist'));
      expect(ctrl.opened, ['artist artist-id']);

      if (width < 960) {
        await tester.tap(
          find.byTooltip(width < 600 ? 'More controls' : 'More'),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Fullscreen'));
      } else {
        await tester.tap(find.byTooltip('Fullscreen'));
      }
      // Menu items run their callback after the menu has closed.
      await tester.pumpAndSettle();
      expect(ctrl.fullscreenToggles, 1);
    });
  }
}
