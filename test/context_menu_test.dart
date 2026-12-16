import "package:flutter/services.dart";
import "package:metrolist_flutter/ui/widgets.dart";
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:metrolist_flutter/models/models.dart';
import 'package:metrolist_flutter/services/backend_ipc.dart';
import 'package:metrolist_flutter/ui/home_view.dart';

import 'package:metrolist_flutter/ui/settings_view.dart';

void main() {
  test('global search does not overwrite the active playlist filter', () {
    final ctrl = _RecordingController()
      ..route = 'remote list'
      ..songs = const [
        Song(id: 'a', title: 'First'),
        Song(id: 'b', title: 'Second'),
      ];
    addTearDown(ctrl.dispose);
    ctrl.setQuery('unrelated');
    expect(ctrl.visibleSongs.length, 2);
    ctrl.setPlaylistQuery('second');
    expect(ctrl.visibleSongs.single.id, 'b');
    ctrl.setQuery('');
    expect(ctrl.visibleSongs.single.id, 'b');
    ctrl.open('playlist 0', 'Local');
    expect(ctrl.playlistQuery, isEmpty);
  });

  test(
    'playlist drag uses occurrence indices and prevents overlapping edits',
    () {
      final ctrl = _RecordingController()
        ..route = 'playlist 0'
        ..requestId = 12
        ..playlists = const [PlaylistInfo(index: 0, id: 'road')]
        ..songs = const [
          Song(key: 0, id: 'same'),
          Song(key: 1, id: 'same'),
          Song(key: 2, id: 'third'),
        ];
      addTearDown(ctrl.dispose);
      ctrl.setPlaylistQuery('same');
      ctrl.movePlaylistSong(0, 2);
      ctrl.setPlaylistQuery('');
      ctrl.movePlaylistSong(0, 1);
      expect(ctrl.commands, isEmpty);
      ctrl.movePlaylistSong(0, 3);
      ctrl.movePlaylistSong(1, 0);
      expect(ctrl.commands, ['playlistMove 12 0 2 road']);
      expect(ctrl.songs.map((s) => s.key), [1, 2, 0]);
    },
  );

  testWidgets('Quick settings sends layout and lyrics preferences', (
    tester,
  ) async {
    final ctrl = _RecordingController();
    addTearDown(ctrl.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: SettingsView(ctrl: ctrl)),
      ),
    );
    for (final pair in [
      ('Layout and library', 'Bottom navigation'),
      ('Lyrics', 'Auto-scroll'),
    ]) {
      await tester.ensureVisible(find.text(pair.$1).first);
      await tester.tap(find.text(pair.$1).first);
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text(pair.$2));
      await tester.tap(find.text(pair.$2));
      await tester.pumpAndSettle();
    }
    expect(ctrl.commands, [
      'preference bottomNav ${!ctrl.bottomNav}',
      'preference autoScroll ${!ctrl.lyricsAutoScroll}',
    ]);
  });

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

  testWidgets(
    'v14 song menu exposes grouped actions, descriptions, Move up/down and download states',
    (tester) async {
      final copied = <String>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, (call) async {
            if (call.method == 'Clipboard.setData') {
              copied.add((call.arguments as Map)['text'] as String);
            }
            return null;
          });
      addTearDown(
        () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(SystemChannels.platform, null),
      );

      final ctrl = _RecordingController()
        ..route = 'playlist 0'
        ..requestId = 9
        ..playlists = const [
          PlaylistInfo(index: 0, id: 'road', title: 'Road trips'),
        ]
        ..songs = const [
          Song(
            key: 0,
            id: 'first',
            title: 'First',
            artist: 'Alpha',
            album: 'One',
            artistId: 'ar1',
            albumId: 'al1',
          ),
          Song(
            key: 1,
            id: 'mid',
            title: 'Middle',
            artist: 'Beta',
            album: 'Two',
            artistId: 'ar2',
            albumId: 'al2',
            seconds: 195,
          ),
          Song(key: 2, id: 'last', title: 'Last', artist: 'Gamma'),
        ];
      addTearDown(ctrl.dispose);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (ctx) => Column(
                children: [
                  for (final song in ctrl.songs)
                    MediaMenuTarget(
                      open: (pos) => showSongContextMenu(
                        ctx,
                        pos,
                        ctrl,
                        song,
                        inLocalPlaylist: true,
                        playlistIndex: '0',
                      ),
                      child: SizedBox(height: 48, child: Text(song.title)),
                    ),
                ],
              ),
            ),
          ),
        ),
      );

      // Middle song has both Move up and Move down plus v14 descriptions.
      await tester.tap(
        find.text('Middle'),
        buttons: kSecondaryMouseButton,
        kind: PointerDeviceKind.mouse,
      );
      await tester.pumpAndSettle();
      expect(find.text('Start radio'), findsOneWidget);
      expect(find.text('Add to playlist'), findsOneWidget);
      expect(find.text('Share'), findsOneWidget);
      expect(find.text('Like'), findsOneWidget);
      expect(find.text('Play'), findsOneWidget);
      expect(find.text('Add to the top of your queue'), findsOneWidget);
      expect(find.text('Add to the bottom of your queue'), findsOneWidget);
      expect(find.text('Make available for offline playback'), findsOneWidget);
      expect(find.text('Move up'), findsOneWidget);
      expect(find.text('Move down'), findsOneWidget);
      expect(find.text('View artist'), findsOneWidget);
      expect(find.text('View album'), findsOneWidget);

      await tester.tap(find.text('Share'));
      await tester.pumpAndSettle();
      expect(copied, ['https://music.youtube.com/watch?v=mid']);

      // Move up on middle song sends playlistMove 9 1 0 road.
      await tester.tap(
        find.text('Middle'),
        buttons: kSecondaryMouseButton,
        kind: PointerDeviceKind.mouse,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Move up'));
      await tester.pumpAndSettle();
      expect(ctrl.commands, ['playlistMove 9 1 0 road']);

      // First song in playlist omits Move up and shows Downloading progress as disabled.
      ctrl
        ..movingSong = false
        ..downloadStates['mid'] = 'DOWNLOADING'
        ..downloadProgress['mid'] = 42;
      await tester.tap(
        find.text('Middle'),
        buttons: kSecondaryMouseButton,
        kind: PointerDeviceKind.mouse,
      );
      await tester.pumpAndSettle();
      expect(find.text('Move up'), findsNothing);
      expect(find.text('Move down'), findsOneWidget);
      expect(find.text('Downloading 42%'), findsOneWidget);
      // Tapping the disabled progress row must not dismiss or send a command.
      await tester.ensureVisible(find.text('Downloading 42%'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Downloading 42%'));
      await tester.pumpAndSettle();
      expect(find.text('Downloading 42%'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
    },
  );

  testWidgets(
    'menu opens immediately on frame 1 without transition rebuilds and honors reduced motion',
    (tester) async {
      final ctrl = _RecordingController()
        ..route = 'library'
        ..requestId = 4;
      addTearDown(ctrl.dispose);
      const song = Song(
        id: 'fast',
        key: 0,
        title: 'Fast track',
        artist: 'Artist',
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (ctx) => MediaMenuTarget(
                open: (pos) => showSongContextMenu(ctx, pos, ctrl, song),
                child: const SizedBox.expand(),
              ),
            ),
          ),
        ),
      );

      await tester.tapAt(
        const Offset(120, 120),
        buttons: kSecondaryMouseButton,
        kind: PointerDeviceKind.mouse,
      );
      // Visible on the very first frame with full enter opacity (no SaveLayer).
      await tester.pump();
      expect(find.text('Play next'), findsOneWidget);
      final menuFadeFinder = find.ancestor(
        of: find.byType(SingleChildScrollView),
        matching: find.byType(FadeTransition),
      );
      final fade = tester.widget<FadeTransition>(menuFadeFinder);
      expect(fade.opacity.value, 1.0);

      // Stepping animation frames should not rebuild the menu surface or items.
      var menuBuilds = 0;
      final previous = debugOnRebuildDirtyWidget;
      debugOnRebuildDirtyWidget = (element, builtOnce) {
        final name = element.widget.runtimeType.toString();
        if (name == '_MediaMenuSurface' ||
            name == '_CursorPopupBox' ||
            name == 'InkWell' ||
            name == 'Material') {
          menuBuilds++;
        }
      };
      try {
        for (var i = 0; i < 10; i++) {
          await tester.pump(const Duration(milliseconds: 16));
        }
      } finally {
        debugOnRebuildDirtyWidget = previous;
      }
      expect(menuBuilds, 0);

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.text('Play next'), findsNothing);

      // Reduced motion opens and dismisses in a single frame with no FadeTransition.
      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(
            size: Size(800, 600),
            disableAnimations: true,
          ),
          child: MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (ctx) => MediaMenuTarget(
                  open: (pos) => showSongContextMenu(ctx, pos, ctrl, song),
                  child: const SizedBox.expand(),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tapAt(
        const Offset(120, 120),
        buttons: kSecondaryMouseButton,
        kind: PointerDeviceKind.mouse,
      );
      await tester.pump();
      expect(find.text('Play next'), findsOneWidget);
      expect(menuFadeFinder, findsNothing);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pump();
      expect(find.text('Play next'), findsNothing);
    },
  );

  testWidgets(
    'keyboard opens menu with Shift+F10, traverses enabled items and activates via Enter',
    (tester) async {
      final ctrl = _RecordingController()
        ..route = 'library'
        ..requestId = 5
        ..downloadStates['kbd'] = 'DOWNLOADING'
        ..downloadProgress['kbd'] = 65;
      addTearDown(ctrl.dispose);
      final focusNode = FocusNode();
      addTearDown(focusNode.dispose);
      const song = Song(id: 'kbd', key: 0, title: 'Keyboard track');

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (ctx) => MediaMenuTarget(
                open: (pos) => showSongContextMenu(ctx, pos, ctrl, song),
                child: Focus(
                  focusNode: focusNode,
                  autofocus: true,
                  child: const SizedBox(width: 200, height: 48),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.f10);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      await tester.pumpAndSettle();
      expect(find.text('Start radio'), findsOneWidget);

      // ArrowDown focuses the first interactive tile (Start radio); Enter runs it.
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(ctrl.commands, ['songAction 5 kbd radio']);
      expect(find.text('Start radio'), findsNothing);

      // ContextMenu key opens menu; ArrowUp wraps to the last enabled item
      // (Details) and skips disabled download status rows.
      focusNode.requestFocus();
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.contextMenu);
      await tester.pumpAndSettle();
      expect(find.text('Downloading 65%'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
      await tester.pump();
      // Stepping up once more skips Downloading 65% and lands on Add to queue.
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(ctrl.commands, ['songAction 5 kbd radio', 'songAction 5 kbd queue']);
    },
  );

  testWidgets(
    'narrow viewport with scaled text stays bounded and nested targets open once',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 360);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      var outerOpens = 0;
      var innerOpens = 0;
      final ctrl = _RecordingController()
        ..route = 'playlist 0'
        ..playlists = const [
          PlaylistInfo(index: 0, id: 'pl0', title: 'Active', count: 3),
        ];
      addTearDown(ctrl.dispose);

      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(
            size: Size(320, 360),
            textScaler: TextScaler.linear(1.5),
          ),
          child: MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (ctx) => MediaMenuTarget(
                  open: (_) => outerOpens++,
                  child: MediaMenuTarget(
                    open: (pos) {
                      innerOpens++;
                      showPlaylistMenu(ctx, pos, ctrl, ctrl.playlists.first);
                    },
                    child: const SizedBox.expand(),
                  ),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tapAt(
        const Offset(300, 340),
        buttons: kSecondaryMouseButton,
        kind: PointerDeviceKind.mouse,
      );
      await tester.pumpAndSettle();
      expect(innerOpens, 1);
      expect(outerOpens, 0);
      // Open playlist is omitted when already viewing that playlist.
      expect(find.text('Open playlist'), findsNothing);
      expect(find.text('Rename playlist'), findsOneWidget);

      final rect = tester.getRect(find.byType(SingleChildScrollView));
      expect(rect.left, greaterThanOrEqualTo(8));
      expect(rect.top, greaterThanOrEqualTo(8));
      expect(rect.right, lessThanOrEqualTo(312));
      expect(rect.bottom, lessThanOrEqualTo(352));
      expect(tester.takeException(), isNull);
    },
  );
}

class _RecordingController extends MetrolistController {
  final commands = <String>[];
  @override
  void send(String command) => commands.add(command);
}
