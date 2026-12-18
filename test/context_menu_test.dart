import 'dart:async';
import 'package:flutter/services.dart';
import 'package:metrolist_flutter/ui/motion.dart';
import 'package:metrolist_flutter/ui/widgets.dart';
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
        ..playlistEditLock = false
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
      await tester.ensureVisible(find.text(pair.$1).last);
      await tester.tap(find.text(pair.$1).last);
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
          expect(find.text('Play all').hitTestable(), findsOneWidget);
          expect(find.text('Shuffle').hitTestable(), findsOneWidget);
        } else {
          expect(title.bottom, lessThan(track.top));
        }
        expect(find.byTooltip('Search songs'), findsOneWidget);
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
        ..playlistEditLock = false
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
            name == '_MenuTile' ||
            name == '_MenuGroupCard' ||
            name == '_MenuPrimaryRow' ||
            name == '_MenuHeader' ||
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
      expect(ctrl.commands, [
        'songAction 5 kbd radio',
        'songAction 5 kbd queue',
      ]);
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

  testWidgets(
    'Benchmark: song menu frame-1, transition and songState update build counts',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1280, 800);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      Completer<Map<String, dynamic>>? pendingState;
      final ctrl =
          _BenchController(
              onSongState: () {
                final c = Completer<Map<String, dynamic>>();
                pendingState = c;
                return c.future;
              },
            )
            ..route = 'playlist 0'
            ..requestId = 1
            ..playlists = List.generate(
              100,
              (i) => PlaylistInfo(index: i, id: 'p$i', title: 'Playlist $i'),
            )
            ..songs = List.generate(
              1500,
              (i) => Song(
                id: 't$i',
                key: i,
                title: 'Track number $i',
                artist: 'Example Artist',
                album: 'Album',
                artistId: 'artist',
                albumId: 'album',
                seconds: 200,
              ),
            );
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
                  ctrl.songs.first,
                  inLocalPlaylist: true,
                  playlistIndex: '0',
                ),
                child: const SizedBox.expand(),
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      int countElements(Element root) {
        var total = 1;
        void visit(Element e) {
          total++;
          e.visitChildren(visit);
        }

        root.visitChildren(visit);
        return total;
      }

      int countRenderObjects(Element root) {
        var total = 0;
        void visit(Element e) {
          if (e is RenderObjectElement) total++;
          e.visitChildren(visit);
        }

        visit(root);
        return total;
      }

      final frame1Types = <String, int>{};
      var frame1Builds = 0;
      final prevHook = debugOnRebuildDirtyWidget;
      debugOnRebuildDirtyWidget = (e, builtOnce) {
        frame1Builds++;
        final name = e.widget.runtimeType.toString();
        frame1Types[name] = (frame1Types[name] ?? 0) + 1;
        prevHook?.call(e, builtOnce);
      };

      final swFrame1 = Stopwatch()..start();
      try {
        await tester.tapAt(
          const Offset(830, 260),
          buttons: kSecondaryMouseButton,
          kind: PointerDeviceKind.mouse,
        );
        await tester.pump();
      } finally {
        swFrame1.stop();
        debugOnRebuildDirtyWidget = prevHook;
      }
      expect(find.text('Play next'), findsOneWidget);

      final scrollEl = tester.element(find.byType(SingleChildScrollView));
      final popupElements = countElements(scrollEl);
      final popupRenderObjects = countRenderObjects(scrollEl);

      var transitionBuilds = 0;
      final transitionTypes = <String, int>{};
      debugOnRebuildDirtyWidget = (e, builtOnce) {
        transitionBuilds++;
        final name = e.widget.runtimeType.toString();
        transitionTypes[name] = (transitionTypes[name] ?? 0) + 1;
        prevHook?.call(e, builtOnce);
      };
      try {
        for (var i = 0; i < 10; i++) {
          await tester.pump(const Duration(milliseconds: 16));
        }
      } finally {
        debugOnRebuildDirtyWidget = prevHook;
      }

      var stateBuilds = 0;
      debugOnRebuildDirtyWidget = (e, builtOnce) {
        stateBuilds++;
        prevHook?.call(e, builtOnce);
      };
      try {
        pendingState!.complete({
          'pinned': true,
          'canLibrary': true,
          'inLibrary': true,
          'disliked': false,
          'artistId': 'artist',
          'artistBlocked': false,
        });
        await tester.pump();
        await tester.pump();
      } finally {
        debugOnRebuildDirtyWidget = prevHook;
      }
      expect(find.text('Unpin from Speed Dial'), findsOneWidget);
      expect(find.text('Remove from library'), findsOneWidget);

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();

      // Warm open timings (11 trials, matching benchmark/menu.dart count).
      final warmUs = <int>[];
      for (var i = 0; i < 11; i++) {
        final sw = Stopwatch()..start();
        await tester.tapAt(
          const Offset(830, 260),
          buttons: kSecondaryMouseButton,
          kind: PointerDeviceKind.mouse,
        );
        await tester.pump();
        sw.stop();
        warmUs.add(sw.elapsedMicroseconds);
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pumpAndSettle();
      }
      warmUs.sort();
      final warmMedianUs = warmUs[warmUs.length ~/ 2];

      final topFrame1 =
          (frame1Types.entries.toList()
                ..sort((a, b) => b.value.compareTo(a.value)))
              .take(8)
              .map((e) => '${e.key}=${e.value}')
              .join(',');
      final topTrans =
          (transitionTypes.entries.toList()
                ..sort((a, b) => b.value.compareTo(a.value)))
              .take(6)
              .map((e) => '${e.key}=${e.value}')
              .join(',');

      // ignore: avoid_print
      print(
        'PERF_MENU_FIXTURE: frame1Builds=$frame1Builds '
        'popupElements=$popupElements popupRenderObjects=$popupRenderObjects '
        'transitionBuilds=$transitionBuilds stateBuilds=$stateBuilds '
        'frame1Us=${swFrame1.elapsedMicroseconds} warmMedianUs=$warmMedianUs '
        'topFrame1=[$topFrame1] topTrans=[$topTrans]',
      );
      expect(stateBuilds, lessThan(80));
    },
  );

  testWidgets(
    'keyboard traverses newly enabled songState rows after state resolves and wraps on Tab',
    (tester) async {
      final stateReply = Completer<Map<String, dynamic>>();
      final ctrl = _BenchController(onSongState: () => stateReply.future)
        ..route = 'library'
        ..requestId = 8;
      addTearDown(ctrl.dispose);
      const song = Song(
        id: 'async-track',
        key: 0,
        title: 'Async track',
        artist: 'Artist',
        artistId: 'ar1',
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
        const Offset(100, 100),
        buttons: kSecondaryMouseButton,
        kind: PointerDeviceKind.mouse,
      );
      await tester.pump();
      await tester.pumpAndSettle();

      // Move focus to first interactive item before songState completes.
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();

      stateReply.complete({
        'pinned': false,
        'canLibrary': true,
        'inLibrary': false,
        'disliked': false,
        'artistId': 'ar1',
        'artistBlocked': false,
      });
      await tester.pump();
      await tester.pump();
      expect(find.text('Pin to Speed Dial'), findsOneWidget);

      // Tab from Start radio (0) -> Add to playlist (1) -> Share (2) ->
      // Like (3) -> Play (4) -> Play next (5) -> Add to queue (6) ->
      // Pin to Speed Dial (7).
      for (var i = 0; i < 7; i++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pump();
      }
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(ctrl.changes, ['pin']);
      expect(find.text('Pin to Speed Dial'), findsNothing);
    },
  );

  test(
    'motion tokens pace side-pane exit and distance-scaled lyric scrolls',
    () {
      // Reverse curve for CurvedAnimation evaluates t from 1.0 -> 0.0; by 25%
      // into exit (t = 0.75) it should already have moved past halfway instead
      // of stalling in the flat tail.
      expect(MetrolistMotion.sidePaneExit.transform(0.75), lessThan(0.5));
      expect(MetrolistMotion.sidePaneExit.transform(0.0), closeTo(0.0, 1e-6));
      expect(MetrolistMotion.sidePaneExit.transform(1.0), closeTo(1.0, 1e-6));

      final shortStep = MetrolistMotion.lyricScrollDurationFor(48, 600);
      final longJump = MetrolistMotion.lyricScrollDurationFor(500, 600);
      expect(shortStep.inMilliseconds, 280);
      expect(
        longJump.inMilliseconds,
        MetrolistMotion.lyricScrollDuration.inMilliseconds,
      );
      expect(shortStep, lessThan(longJump));
    },
  );

  testWidgets(
    'SyncedLyricsList scopes active-line rebuilds and honors reduced-motion jumps',
    (tester) async {
      final lines = List.generate(
        60,
        (i) => LyricLine(index: i, timeMs: i * 1000, text: 'Lyric line $i'),
      );
      final active = ValueNotifier<int>(0);
      addTearDown(active.dispose);

      Widget buildApp({required bool reduced}) => MediaQuery(
        data: MediaQueryData(
          size: const Size(420, 600),
          disableAnimations: reduced,
        ),
        child: MaterialApp(
          home: Scaffold(
            body: ValueListenableBuilder<int>(
              valueListenable: active,
              builder: (_, idx, _) => SyncedLyricsList(
                lines: lines,
                activeIndex: idx,
                waiting: false,
                trackKey: 'song-1',
                loadingLabel: 'Loading',
                emptyLabel: 'Empty',
                onSeek: (_) {},
              ),
            ),
          ),
        ),
      );

      await tester.pumpWidget(buildApp(reduced: false));
      await tester.pumpAndSettle();

      var builds = 0;
      final types = <String, int>{};
      final prev = debugOnRebuildDirtyWidget;
      debugOnRebuildDirtyWidget = (e, builtOnce) {
        builds++;
        final name = e.widget.runtimeType.toString();
        types[name] = (types[name] ?? 0) + 1;
        prev?.call(e, builtOnce);
      };
      try {
        for (var i = 1; i < 60; i++) {
          active.value = i;
          await tester.pump();
        }
      } finally {
        debugOnRebuildDirtyWidget = prev;
      }

      final top =
          (types.entries.toList()..sort((a, b) => b.value.compareTo(a.value)))
              .take(6)
              .map((e) => '${e.key}=${e.value}')
              .join(',');
      // ignore: avoid_print
      print('PERF_LYRICS_59_TICKS: totalBuilds=$builds top=[$top]');
      expect(types['InkWell'] ?? 0, 0);
      expect(types['SingleChildScrollView'] ?? 0, 0);

      // Far jump under reduced motion settles in a single frame.
      await tester.pumpWidget(buildApp(reduced: true));
      await tester.pump();
      final pos = tester
          .state<ScrollableState>(find.byType(Scrollable).first)
          .position;
      active.value = 50;
      await tester.pump();
      final afterFirst = pos.pixels;
      await tester.pump(const Duration(milliseconds: 500));
      expect(pos.pixels, afterFirst);
      expect(afterFirst, greaterThan(500));
    },
  );
}

class _BenchController extends _RecordingController {
  _BenchController({required this.onSongState});
  final Future<Map<String, dynamic>> Function() onSongState;
  final changes = <String>[];

  @override
  Future<Map<String, dynamic>> songState(Song song) => onSongState();

  @override
  Future<bool> changeSong(
    Song song,
    String action, [
    Map<String, dynamic>? payload,
  ]) async {
    changes.add(action);
    return true;
  }
}

class _RecordingController extends MetrolistController {
  final commands = <String>[];
  @override
  void send(String command) => commands.add(command);
}
