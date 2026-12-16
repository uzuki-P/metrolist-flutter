import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:metrolist_flutter/main.dart';
import 'package:metrolist_flutter/models/models.dart';
import 'package:metrolist_flutter/services/backend_ipc.dart';
import 'package:metrolist_flutter/ui/app_shell.dart';
import 'package:metrolist_flutter/ui/bottom_player.dart';
import 'package:metrolist_flutter/ui/home_view.dart';
import 'package:metrolist_flutter/ui/library_view.dart';
import 'package:metrolist_flutter/ui/now_playing_view.dart';
import 'package:metrolist_flutter/ui/widgets.dart';

class _RecordingController extends MetrolistController {
  // Widget tests have no native Windows runner or method channel.
  @override
  bool get supportsTray => false;

  final List<String> commands = <String>[];

  @override
  void send(String command) => commands.add(command);
}

Map<String, dynamic> _playbackSnapshot({
  required int positionMs,
  int durationMs = 180000,
  String trackId = 'track-001',
  String title = 'Baseline Track',
  String artist = 'Baseline Artist',
  bool playing = true,
  bool liked = false,
  double volume = 0.8,
}) {
  return <String, dynamic>{
    'track': <String, dynamic>{
      'id': trackId,
      'key': 1,
      'title': title,
      'artist': artist,
      'art': '',
      'album': 'Baseline Album',
      'state': 'DOWNLOADED',
      'artistId': 'artist-1',
      'albumId': 'album-1',
      'seconds': durationMs ~/ 1000,
      'cannotDownload': false,
      'liked': liked,
    },
    'playing': playing,
    'loading': false,
    'error': '',
    'liked': liked,
    'shuffle': false,
    'repeat': 'OFF',
    'queueLocked': true,
    'autoplay': false,
    'signedIn': true,
    'signing': false,
    'account': 'tester@example.com',
    'authStatus': 'verified',
    'volume': volume,
    'duration': durationMs,
    'position': positionMs,
  };
}

List<Song> _makeSongs(int count) {
  return List<Song>.generate(
    count,
    (i) => Song(
      id: 'song-$i',
      key: i,
      title: 'Track ${(i * 37) % count} - Song $i',
      artist: 'Artist ${i % 50}',
      album: 'Album ${i % 30}',
      seconds: 180 + (i % 90),
      state: i % 3 == 0 ? 'DOWNLOADED' : '',
    ),
  );
}

List<PlaylistInfo> _makePlaylists(int count) {
  return List<PlaylistInfo>.generate(
    count,
    (i) => PlaylistInfo(
      index: i,
      id: 'pl-$i',
      title: 'Playlist $i',
      count: 25 + (i % 40),
      editable: true,
    ),
  );
}

List<LyricLine> _makeLyrics(int count) {
  return List<LyricLine>.generate(
    count,
    (i) => LyricLine(index: i, timeMs: i * 1000, text: 'Lyric line $i'),
  );
}

void main() {
  testWidgets('Ctrl+F still focuses search after Enter releases field focus', (
    tester,
  ) async {
    final ctrl = _RecordingController();
    addTearDown(ctrl.dispose);
    await tester.pumpWidget(MetrolistApp(ctrl: ctrl));
    await tester.pump();
    final field = find.byType(EditableText).first;
    await tester.tap(field);
    await tester.pump();
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();
    expect(tester.widget<EditableText>(field).focusNode.hasFocus, isFalse);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyF);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pump();
    expect(tester.widget<EditableText>(field).focusNode.hasFocus, isTrue);
  });

  test(
    'Benchmark: steady-state handleEvent playback snapshots (2000 ticks)',
    () {
      final ctrl = _RecordingController();
      addTearDown(ctrl.dispose);
      ctrl.handleEvent(_playbackSnapshot(positionMs: 0));

      var notifyCount = 0;
      ctrl.addListener(() => notifyCount++);

      final sw = Stopwatch()..start();
      for (var i = 1; i <= 2000; i++) {
        ctrl.handleEvent(_playbackSnapshot(positionMs: i * 250));
      }
      sw.stop();

      // ignore: avoid_print
      print(
        'PERF_HANDLE_EVENT_2000: elapsedMs=${sw.elapsedMilliseconds} '
        'elapsedUs=${sw.elapsedMicroseconds} notifyCount=$notifyCount',
      );
      expect(notifyCount, 0);
      expect(ctrl.positionMs, 2000 * 250);
    },
  );

  test('Benchmark: library visibleSongs caching, filtering, and sort order', () {
    final ctrl = _RecordingController()
      ..route = 'library'
      ..songs = _makeSongs(2000)
      ..librarySortDesc = true
      ..query = 'Track 1';
    addTearDown(ctrl.dispose);

    final first = ctrl.visibleSongs;
    final second = ctrl.visibleSongs;
    expect(identical(first, second), isTrue);
    expect(first.length, greaterThan(1));
    expect(
      first.first.title.toLowerCase().compareTo(first.last.title.toLowerCase()),
      greaterThanOrEqualTo(0),
    );

    final swSame = Stopwatch()..start();
    var totalLen = 0;
    for (var i = 0; i < 200; i++) {
      totalLen += ctrl.visibleSongs.length;
    }
    swSame.stop();

    // Invalidation checks: query (including multi-word cross-field), sort, route.
    ctrl.query = 'Song 5 Artist 5';
    final crossField = ctrl.visibleSongs;
    expect(crossField.length, 1);
    expect(crossField.single.id, 'song-5');

    ctrl.query = 'Track 1';
    ctrl.librarySortDesc = false;
    final ascList = ctrl.visibleSongs;
    expect(identical(ascList, first), isFalse);
    expect(ascList.length, first.length);

    final swCold = Stopwatch()..start();
    for (var i = 0; i < 40; i++) {
      ctrl.query = i.isEven ? 'Track 1' : 'Track 2';
      totalLen += ctrl.visibleSongs.length;
    }
    swCold.stop();

    // ignore: avoid_print
    print(
      'PERF_VISIBLE_SONGS: sameInputs200Us=${swSame.elapsedMicroseconds} '
      'coldQuery40Us=${swCold.elapsedMicroseconds} totalLen=$totalLen',
    );
    expect(totalLen, greaterThan(0));
  });

  testWidgets(
    'Benchmark: 240 playback snapshots (60 lyric transitions) avoid shell rebuilds on library',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1280, 800);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final ctrl = _RecordingController()
        ..railCollapsed = false
        ..route = 'library'
        ..libraryTab = 'tracks'
        ..librarySortDesc = true
        ..songs = _makeSongs(1500)
        ..playlists = _makePlaylists(100)
        ..sheetLyrics = _makeLyrics(60)
        ..sideSheet = 'lyrics';
      ctrl.handleEvent(_playbackSnapshot(positionMs: 0));
      addTearDown(ctrl.dispose);

      await tester.pumpWidget(MetrolistApp(ctrl: ctrl));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      var notifyCount = 0;
      ctrl.addListener(() => notifyCount++);

      final counts = <Type, int>{};
      var totalRebuilds = 0;
      final prevHook = debugOnRebuildDirtyWidget;
      debugOnRebuildDirtyWidget = (Element e, bool builtOnce) {
        totalRebuilds++;
        final t = e.widget.runtimeType;
        counts[t] = (counts[t] ?? 0) + 1;
        prevHook?.call(e, builtOnce);
      };
      addTearDown(() => debugOnRebuildDirtyWidget = prevHook);

      final sw = Stopwatch()..start();
      for (var i = 1; i <= 240; i++) {
        ctrl.handleEvent(_playbackSnapshot(positionMs: i * 250));
        await tester.pump();
      }
      sw.stop();

      // ignore: avoid_print
      print(
        'PERF_PLAYBACK_240_TICKS: elapsedMs=${sw.elapsedMilliseconds} '
        'notifyCount=$notifyCount totalWidgetRebuilds=$totalRebuilds '
        'AppShell=${counts[AppShell] ?? 0} '
        'LibraryView=${counts[LibraryView] ?? 0} '
        'DetailTracksView=${counts[DetailTracksView] ?? 0} '
        'BottomPlayer=${counts[BottomPlayer] ?? 0} '
        'SyncedLyricsList=${counts[SyncedLyricsList] ?? 0}',
      );

      expect(notifyCount, 0);
      expect(counts[AppShell] ?? 0, 0);
      expect(counts[LibraryView] ?? 0, 0);
      expect(counts[DetailTracksView] ?? 0, 0);
      expect(counts[BottomPlayer] ?? 0, 0);
      expect(counts[SyncedLyricsList] ?? 0, 59);
      expect(ctrl.activeLyricIndex, 59);
      expect(ctrl.seekFraction, closeTo(60000 / 180000, 0.001));

      // Verify track changes still trigger a full update and rebuild.
      ctrl.handleEvent(
        _playbackSnapshot(
          positionMs: 0,
          trackId: 'track-002',
          title: 'Next Track',
          liked: true,
        ),
      );
      await tester.pump();
      expect(notifyCount, 1);
      expect(counts[AppShell] ?? 0, 1);
      expect(counts[BottomPlayer] ?? 0, 1);
      expect(ctrl.track.id, 'track-002');
      expect(ctrl.liked, isTrue);

      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'Behavior: full-pane lyrics route and Now Playing stay synced on lyric ticks and seeks',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1280, 800);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final ctrl = _RecordingController()
        ..route = 'lyrics'
        ..lyrics = _makeLyrics(10);
      ctrl.handleEvent(_playbackSnapshot(positionMs: 0));
      addTearDown(ctrl.dispose);

      await tester.pumpWidget(MetrolistApp(ctrl: ctrl));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      var notifyCount = 0;
      ctrl.addListener(() => notifyCount++);

      final counts = <Type, int>{};
      final prevHook = debugOnRebuildDirtyWidget;
      debugOnRebuildDirtyWidget = (Element e, bool builtOnce) {
        final t = e.widget.runtimeType;
        counts[t] = (counts[t] ?? 0) + 1;
        prevHook?.call(e, builtOnce);
      };
      addTearDown(() => debugOnRebuildDirtyWidget = prevHook);

      ctrl.handleEvent(_playbackSnapshot(positionMs: 2500));
      await tester.pump();
      expect(notifyCount, 0);
      expect(counts[AppShell] ?? 0, 0);
      expect(counts[SyncedLyricsList] ?? 0, 1);
      expect(ctrl.activeLyricIndex, 2);

      // Seek preview does not notify controller; commit sends seek command.
      ctrl.draggingSeek = true;
      ctrl.previewSeekFraction(0.5);
      expect(ctrl.progress.value, closeTo(0.5, 0.001));
      expect(notifyCount, 0);
      ctrl.handleEvent(_playbackSnapshot(positionMs: 3000));
      expect(ctrl.progress.value, closeTo(0.5, 0.001));
      ctrl.draggingSeek = false;
      ctrl.seekToFraction(0.5);
      expect(ctrl.commands.last, 'seek 90000');
      expect(notifyCount, 1);

      // Now Playing updates lyrics without rebuilding the player.
      ctrl.open('now_playing', 'Now playing');
      ctrl.sheetLyrics = _makeLyrics(10);
      ctrl.sideSheet = 'lyrics';
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      final beforeNowPlayingNotify = notifyCount;
      final beforeNowPlayingBuilds = counts[NowPlayingView] ?? 0;

      ctrl.handleEvent(_playbackSnapshot(positionMs: 5500));
      await tester.pump();
      expect(ctrl.activeLyricIndex, 5);
      expect(
        tester
            .widgetList<SyncedLyricsList>(find.byType(SyncedLyricsList))
            .any((list) => list.activeIndex == 5),
        isTrue,
      );
      expect(notifyCount, beforeNowPlayingNotify);
      expect(counts[NowPlayingView] ?? 0, beforeNowPlayingBuilds);

      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets('Benchmark: expanded rail playlists and context menu open', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1280, 800);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final ctrl = _RecordingController()
      ..railCollapsed = false
      ..route = 'library'
      ..libraryTab = 'tracks'
      ..songs = _makeSongs(200)
      ..playlists = _makePlaylists(100);
    ctrl.handleEvent(_playbackSnapshot(positionMs: 0));
    addTearDown(ctrl.dispose);

    final swBuild = Stopwatch()..start();
    await tester.pumpWidget(MetrolistApp(ctrl: ctrl));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    swBuild.stop();

    final railMenuTargets = find.byType(MediaMenuTarget).evaluate().length;

    final swMenu = Stopwatch()..start();
    await tester.tap(
      find.textContaining('Song 0').first,
      buttons: kSecondaryMouseButton,
      kind: PointerDeviceKind.mouse,
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    swMenu.stop();

    expect(find.text('Play next'), findsOneWidget);
    // ignore: avoid_print
    print(
      'PERF_RAIL_AND_MENU: initialBuildMs=${swBuild.elapsedMilliseconds} '
      'menuOpenMs=${swMenu.elapsedMilliseconds} '
      'mountedMediaMenuTargets=$railMenuTargets',
    );

    await tester.pumpWidget(const SizedBox.shrink());
  });
}
