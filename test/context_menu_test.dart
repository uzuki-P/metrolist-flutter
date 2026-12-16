import "package:flutter/services.dart";
import "package:metrolist_flutter/ui/widgets.dart";
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:metrolist_flutter/models/models.dart';
import 'package:metrolist_flutter/services/backend_ipc.dart';
import 'package:metrolist_flutter/ui/home_view.dart';

void main() {
  testWidgets('right click opens one bounded menu even with 100 playlists', (
    tester,
  ) async {
    final ctrl = MetrolistController()
      ..route = 'playlist 0'
      ..songs = const [
        Song(id: 'test', key: 0, title: 'A song', artist: 'Artist'),
      ]
      ..playlists = List.generate(
        100,
        (i) =>
            PlaylistInfo(index: i, title: 'Destination $i', editable: i != 0),
      );
    addTearDown(ctrl.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: DetailTracksView(ctrl: ctrl, compact: false)),
      ),
    );
    await tester.tap(
      find.text('A song'),
      buttons: kSecondaryMouseButton,
      kind: PointerDeviceKind.mouse,
    );
    await tester.pumpAndSettle();
    expect(find.text('Add to playlist'), findsOneWidget);
    expect(find.textContaining('Destination'), findsNothing);
    expect(find.text('Remove from playlist'), findsNothing);
    expect(find.text('Play next'), findsOneWidget);
    await tester.tap(find.text('Add to playlist'));
    await tester.pumpAndSettle();
    expect(find.text('Destination 0'), findsNothing);
    expect(find.text('Destination 1'), findsOneWidget);
  });
  testWidgets(
    'menu stays inside the viewport, dismisses and targets the clicked song',
    (tester) async {
      final ctrl = _RecordingController()
        ..route = 'playlist 0'
        ..requestId = 7
        ..playlists = const [
          PlaylistInfo(index: 0, id: 'stable', title: 'Mix'),
        ];
      addTearDown(ctrl.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (ctx) => MediaMenuTarget(
                open: (pos) => showSongContextMenu(
                  ctx,
                  pos,
                  ctrl,
                  const Song(id: 'second', key: 1, title: 'Second'),
                  inLocalPlaylist: true,
                  playlistIndex: '0',
                ),
                child: const SizedBox.expand(),
              ),
            ),
          ),
        ),
      );
      for (final pos in [const Offset(2, 2), const Offset(798, 598)]) {
        await tester.tapAt(
          pos,
          buttons: kSecondaryMouseButton,
          kind: PointerDeviceKind.mouse,
        );
        await tester.pumpAndSettle();
        final rect = tester.getRect(find.byType(SingleChildScrollView));
        expect(rect.left, greaterThanOrEqualTo(8));
        expect(rect.top, greaterThanOrEqualTo(8));
        expect(rect.right, lessThanOrEqualTo(792));
        expect(rect.bottom, lessThanOrEqualTo(592));
        expect(find.text('Remove from playlist'), findsOneWidget);
        if (pos.dx < 10) {
          await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        } else {
          await tester.tap(find.text('Play next'));
        }
        await tester.pumpAndSettle();
        expect(find.text('Play next'), findsNothing);
      }
      expect(ctrl.commands, ['songAction 7 second next']);
    },
  );

  testWidgets(
    'wide playlists split the cover from tracks and compact ones stack them',
    (tester) async {
      final ctrl = MetrolistController()
        ..route = 'playlist 0'
        ..status = ''
        ..page = const PageData(title: 'Road trips')
        ..songs = const [Song(id: 'a', title: 'First song', key: 0)];
      addTearDown(ctrl.dispose);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      for (final width in [1120.0, 520.0]) {
        tester.view.physicalSize = Size(width, width > 840 ? 336 : 720);
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: DetailTracksView(ctrl: ctrl, compact: width < 600),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final title = tester.getRect(find.text('Road trips'));
        final track = tester.getRect(find.text('First song'));
        if (width > 840) {
          expect(title.right, lessThan(track.left));
          expect(find.text('Play').hitTestable(), findsOneWidget);
          expect(find.text('Shuffle').hitTestable(), findsOneWidget);
        } else {
          expect(title.bottom, lessThan(track.top));
        }
        expect(find.text('Search in playlist'), findsOneWidget);
      }
    },
  );
}

class _RecordingController extends MetrolistController {
  final commands = <String>[];
  @override
  void send(String command) => commands.add(command);
}
