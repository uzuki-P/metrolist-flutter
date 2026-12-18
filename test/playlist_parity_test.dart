import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:metrolist_flutter/models/models.dart';
import 'package:metrolist_flutter/services/backend_ipc.dart';
import 'package:metrolist_flutter/ui/home_view.dart';
import 'package:metrolist_flutter/ui/playlist_controls.dart';
import 'package:metrolist_flutter/ui/playlist_editor.dart';

void main() {
  const songs = [
    Song(key: 0, id: 'b', title: 'Beta', album: 'Y', year: 2001, addedAt: 2),
    Song(key: 1, id: 'a', title: 'Alpha', listeningMs: 90, addedAt: 3),
    Song(key: 2, id: 'b', title: 'Gamma', album: 'X', year: 1999, addedAt: 1),
  ];

  List<int> keys(PlaylistSort sort, {bool descending = false}) =>
      sortPlaylistSongs(songs, sort, descending).map((s) => s.key).toList();

  Future<_Recorder> pump(WidgetTester tester, {bool editable = true}) async {
    tester.view.physicalSize = const Size(1200, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final ctrl = _Recorder()
      ..route = editable ? 'playlist 0' : 'album x'
      ..requestId = 7
      ..page = const PageData(title: 'Road')
      ..playlists = const [PlaylistInfo(index: 0, id: 'road')]
      ..songs = List.of(songs);
    addTearDown(ctrl.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ListenableBuilder(
            listenable: ctrl,
            builder: (_, _) => DetailTracksView(ctrl: ctrl, compact: false),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return ctrl;
  }

  Future<void> swipe(WidgetTester tester, String title, double dx) async {
    await tester.drag(find.text(title), Offset(dx, 0));
    await tester.pumpAndSettle();
  }

  test('date added, year and listening time sorts', () {
    expect(keys(PlaylistSort.dateAdded), [2, 0, 1]);
    expect(keys(PlaylistSort.dateAdded, descending: true), [1, 0, 2]);
    expect(keys(PlaylistSort.year), [2, 0, 1]);
    expect(keys(PlaylistSort.year, descending: true), [0, 2, 1]);
    expect(keys(PlaylistSort.album, descending: true), [0, 2, 1]);
    expect(keys(PlaylistSort.listeningTime, descending: true), [1, 0, 2]);
    const unstamped = [Song(key: 0), Song(key: 1, addedAt: 1)];
    expect(
      sortPlaylistSongs(
        unstamped,
        PlaylistSort.dateAdded,
        true,
      ).map((s) => s.key),
      [1, 0],
    );
  });

  test('album menu leaves out shared fields', () {
    expect(playlistSortsFor(album: true), [
      PlaylistSort.original,
      PlaylistSort.title,
      PlaylistSort.artist,
      PlaylistSort.duration,
      PlaylistSort.listeningTime,
    ]);
    expect(playlistSortsFor(album: false), hasLength(8));
  });

  testWidgets('locked by default, unlocking adds drag and blocks sorting', (
    tester,
  ) async {
    final ctrl = await pump(tester);
    expect(find.byIcon(Icons.drag_handle_rounded), findsNothing);
    expect(find.byType(ReorderableListView), findsNothing);
    expect(find.text('Suggestions'), findsOneWidget);

    await tester.tap(find.byTooltip('Search songs'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'bet');
    await tester.pumpAndSettle();
    expect(find.text('Suggestions'), findsNothing);

    await tester.tap(find.text('Reorder'));
    await tester.pumpAndSettle();
    expect(ctrl.playlistEditLock, isFalse);
    expect(ctrl.playlistQuery, '');
    expect(find.text('bet'), findsNothing);
    expect(find.byIcon(Icons.drag_handle_rounded), findsNWidgets(3));
    expect(find.text('Suggestions'), findsOneWidget);
    await tester.tap(find.byTooltip('Sort by'));
    await tester.pumpAndSettle();
    expect(find.text('Title'), findsNothing);

    await tester.tap(find.text('Lock'));
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.drag_handle_rounded), findsNothing);
  });

  testWidgets('recommendations play by ID and only insert absent songs', (
    tester,
  ) async {
    final ctrl = await pump(tester);
    await tester.tap(find.text('Suggestions'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Recommended'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Recommended'));
    await tester.tap(find.byTooltip('Add to playlist').last);
    expect(
      ctrl.commands,
      containsAllInOrder([
        'suggestionPlay rec',
        'playlistInsert 7 road {"recommended":true,"song":"rec"}',
      ]),
    );
    ctrl.commands.clear();
    ctrl.insertRecommendation(songs.first);
    expect(ctrl.commands, isEmpty);
    ctrl
      ..hidePlaylistRecommendations = true
      ..setPlaylistQuery('');
    await tester.pumpAndSettle();
    expect(find.text('Suggestions'), findsNothing);
  });

  testWidgets('remote editing requires permission and reports engine failure', (
    tester,
  ) async {
    final ctrl = await pump(tester, editable: false);
    ctrl
      ..route = 'remote playlist'
      ..setPlaylistQuery('');
    await tester.pumpAndSettle();
    expect(find.text('Edit playlist'), findsNothing);
    ctrl
      ..page = const PageData(
        title: 'Road',
        details: {'editableRemoteId': 'remoteId'},
      )
      ..setPlaylistQuery('');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Edit playlist'));
    await tester.pumpAndSettle();
    expect(ctrl.route, 'remote playlist');
    expect(ctrl.openingRemote, isFalse);
    expect(ctrl.status, contains('Could not open'));
  });

  testWidgets('album has no lock or suggestions', (tester) async {
    await pump(tester, editable: false);
    expect(find.text('Reorder'), findsNothing);
    expect(find.text('Suggestions'), findsNothing);
  });

  testWidgets('swipes do nothing while both preferences are off', (
    tester,
  ) async {
    await pump(tester);
    expect(find.byType(Dismissible), findsNothing);
  });

  testWidgets('swipe queues and plays next by occurrence', (tester) async {
    final ctrl = await pump(tester);
    ctrl
      ..swipeToSong = true
      ..setPlaylistQuery('');
    await tester.pump();
    await swipe(tester, 'Gamma', 500);
    await swipe(tester, 'Gamma', -500);
    expect(ctrl.commands, [
      'collection 7 next shelf 2',
      'collection 7 queue shelf 2',
    ]);
    expect(find.text('Gamma'), findsOneWidget);
  });

  testWidgets('remove preference alone only removes, leftwards', (
    tester,
  ) async {
    final ctrl = await pump(tester);
    ctrl
      ..swipeToRemoveSong = true
      ..setPlaylistQuery('');
    await tester.pump();
    await swipe(tester, 'Gamma', 500);
    expect(ctrl.commands, isEmpty);
    await swipe(tester, 'Gamma', -500);
    expect(ctrl.commands, ['playlistBatch 7 remove road 2']);
  });

  testWidgets('remove preference falls back to nothing on an album', (
    tester,
  ) async {
    final ctrl = await pump(tester, editable: false);
    ctrl
      ..swipeToRemoveSong = true
      ..setPlaylistQuery('');
    await tester.pump();
    expect(find.byType(Dismissible), findsNothing);
  });

  test('local files and supported music artwork can become covers', () {
    expect(localArtworkPath('/music/a.PNG'), '/music/a.PNG');
    final local = Platform.isWindows ? r'C:\music\a b.jpg' : '/music/a b.jpg';
    expect(localArtworkPath(Uri.file(local).toString()), local);
    expect(localArtworkPath(r'C:\art\a.jpeg'), r'C:\art\a.jpeg');
    expect(localArtworkPath('https://i.ytimg.com/a.jpg'), isNull);
    expect(localArtworkPath('/music/a.webp'), isNull);
    expect(localArtworkPath(''), isNull);
    expect(
      artworkCoverChoices(const [
        Song(key: 0, title: 'One', art: '/m/a.png'),
        Song(key: 1, title: 'Two', art: '/m/a.png'),
        Song(key: 2, title: 'Three', art: 'https://x/y.jpg'),
        Song(key: 3, title: 'Four', art: '/m/b.jpg'),
        Song(key: 4, title: 'Five', art: 'https://i.ytimg.com/a.jpg'),
      ]).map((s) => s.title),
      ['One', 'Four', 'Five'],
    );
  });

  testWidgets('song artwork becomes the cover, remove still clears it', (
    tester,
  ) async {
    final ctrl = await pump(tester);
    expect(find.byTooltip('Edit playlist'), findsOneWidget);
    await tester.tap(find.byTooltip('Edit playlist'));
    await tester.pumpAndSettle();
    expect(find.text('Use song artwork'), findsNothing);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    ctrl.songs = [
      const Song(key: 0, id: 'l', title: 'Local', art: '/m/cover one.png'),
      const Song(key: 1, id: 'r', title: 'Remote', art: 'https://x/y.jpg'),
    ];
    ctrl.setPlaylistQuery('');
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Edit playlist'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Use song artwork'));
    await tester.pumpAndSettle();
    expect(
      find.descendant(
        of: find.byType(AlertDialog).last,
        matching: find.text('Remote'),
      ),
      findsNothing,
    );
    await tester.tap(
      find.descendant(
        of: find.byType(AlertDialog).last,
        matching: find.text('Local'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('cover one.png'), findsOneWidget);
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(ctrl.commands.single, contains('"cover":"/m/cover one.png"'));

    ctrl.commands.clear();
    await tester.tap(find.byTooltip('Edit playlist'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Use song artwork'));
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byType(AlertDialog).last,
        matching: find.text('Local'),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Remove cover'));
    await tester.pumpAndSettle();
    expect(find.text('Cover will be removed'), findsOneWidget);
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(ctrl.commands.single, contains('"cover":""'));
  });

  testWidgets('swipes are off while the playlist is unlocked', (tester) async {
    final ctrl = await pump(tester);
    ctrl
      ..swipeToSong = true
      ..swipeToRemoveSong = true
      ..playlistEditLock = false
      ..setPlaylistQuery('x');
    await tester.pump();
    ctrl.setPlaylistQuery('');
    await tester.pump();
    expect(find.byType(Dismissible), findsNothing);
  });

  testWidgets('left swipe removes only when the preference is on', (
    tester,
  ) async {
    final ctrl = await pump(tester);
    ctrl
      ..swipeToSong = true
      ..setPlaylistQuery('');
    await tester.pump();
    await swipe(tester, 'Gamma', -500);
    expect(ctrl.commands, ['collection 7 queue shelf 2']);
    ctrl.commands.clear();
    ctrl
      ..swipeToRemoveSong = true
      ..setPlaylistQuery('');
    await tester.pump();
    await swipe(tester, 'Gamma', -500);
    expect(ctrl.commands, ['playlistBatch 7 remove road 2']);
  });

  testWidgets('menu remove stays available beside swipes', (tester) async {
    final ctrl = await pump(tester);
    removeSelection(ctrl, [songs.last]);
    expect(ctrl.commands, ['playlistBatch 7 remove road 2']);
  });
}

class _Recorder extends MetrolistController {
  final commands = <String>[];
  @override
  Future<List<Song>> playlistRecommendations() async => const [
    Song(id: "rec", title: "Recommended"),
  ];

  @override
  void send(String command) => commands.add(command);
}
