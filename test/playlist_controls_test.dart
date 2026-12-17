import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:metrolist_flutter/models/models.dart';
import 'package:metrolist_flutter/services/backend_ipc.dart';
import 'package:metrolist_flutter/ui/home_view.dart';
import 'package:metrolist_flutter/ui/playlist_controls.dart';

void main() {
  const songs = [
    Song(key: 0, id: 'b', title: 'Beta', seconds: 30),
    Song(key: 1, id: 'a', title: 'alpha', seconds: 20),
    Song(key: 2, id: 'b', title: 'Beta', seconds: 30),
  ];

  _Recorder controller() => _Recorder()
    ..route = 'playlist 0'
    ..requestId = 7
    ..page = const PageData(title: 'Road', description: 'Long drives')
    ..playlists = const [PlaylistInfo(index: 0, id: 'road')]
    ..songs = List.of(songs);

  test('sorting keeps occurrence keys and leaves playlist order alone', () {
    expect(sortPlaylistSongs(songs, PlaylistSort.original, false), same(songs));
    expect(
      sortPlaylistSongs(songs, PlaylistSort.title, false).map((s) => s.key),
      [1, 0, 2],
    );
    expect(
      sortPlaylistSongs(songs, PlaylistSort.duration, true).map((s) => s.key),
      [0, 2, 1],
    );
  });

  test('queue uses keys and batch removal targets the chosen occurrence', () {
    final ctrl = controller();
    addTearDown(ctrl.dispose);
    queueSelection(ctrl, ctrl.songs, next: true);
    queueSelection(ctrl, [ctrl.songs[2]], next: false);
    expect(ctrl.commands, [
      'collection 7 next shelf 0,1,2',
      'collection 7 queue shelf 2',
    ]);
    ctrl.commands.clear();
    removeSelection(ctrl, [ctrl.songs[2]]);
    expect(ctrl.commands, ['playlistBatch 7 remove road 2']);
    playSelection(ctrl, [ctrl.songs[2], ctrl.songs[0]], start: 1);
    expect(ctrl.commands.last, 'collection 7 play:1 shelf 2,0');
  });

  testWidgets('editing and inserting keep the loaded playlist identity', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final ctrl = controller();
    addTearDown(ctrl.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: DetailTracksView(ctrl: ctrl, compact: false)),
      ),
    );
    await tester.tap(find.byTooltip('Edit playlist'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).first, 'Road two');
    await tester.enterText(find.byType(TextFormField).last, 'On the road');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(
      ctrl.commands.last,
      'playlistEdit 7 road {"name":"Road two","description":"On the road"}',
    );
    await tester.tap(find.byTooltip('Add song'));
    await tester.pump(const Duration(milliseconds: 400));
    ctrl.handleEvent({
      'candidateId': 1,
      'choices': [
        {'id': 'x', 'title': 'New song'},
      ],
    });
    await tester.pumpAndSettle();
    expect(ctrl.songs.length, 3);
    await tester.tap(find.text('New song'));
    await tester.pumpAndSettle();
    expect(
      ctrl.commands.last,
      'playlistInsert 7 road {"candidate":1,"song":"x"}',
    );
  });

  testWidgets('selection is per occurrence and blocks reordering', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final ctrl = controller()..playlistEditLock = false;
    addTearDown(ctrl.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: DetailTracksView(ctrl: ctrl, compact: false)),
      ),
    );
    expect(find.text('Long drives'), findsOneWidget);
    expect(find.byType(ReorderableListView), findsOneWidget);

    await tester.longPress(find.text('Beta').last);
    await tester.pumpAndSettle();
    expect(find.text('1 selected'), findsOneWidget);
    expect(find.byType(ReorderableListView), findsNothing);
    await tester.tap(find.byTooltip('Add to queue'));
    expect(ctrl.commands, ['collection 7 queue shelf 2']);

    await tester.tap(find.byTooltip('Done'));
    await tester.pumpAndSettle();
    expect(find.byType(ReorderableListView), findsOneWidget);

    ctrl.playlistEditLock = true;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: DetailTracksView(ctrl: ctrl, compact: false)),
      ),
    );
    await tester.tap(find.byTooltip('Sort by'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Title').last);
    await tester.pumpAndSettle();
    expect(find.byType(ReorderableListView), findsNothing);
    expect(
      tester.getTopLeft(find.text('alpha')).dy,
      lessThan(tester.getTopLeft(find.text('Beta').first).dy),
    );
    expect(tester.takeException(), isNull);
  });
}

class _Recorder extends MetrolistController {
  final commands = <String>[];

  @override
  void send(String command) => commands.add(command);
}
