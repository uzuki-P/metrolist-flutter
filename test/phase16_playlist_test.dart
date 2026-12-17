import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:metrolist_flutter/models/models.dart';
import 'package:metrolist_flutter/services/backend_ipc.dart';
import 'package:metrolist_flutter/ui/home_view.dart';
import 'package:metrolist_flutter/ui/playlist_controls.dart';
import 'package:metrolist_flutter/ui/playlist_editor.dart';

class _Recorder extends MetrolistController {
  final commands = <String>[];
  final added = <(String, bool)>[];
  @override
  void send(String command) => commands.add(command);
  @override
  bool get supportsTray => false;
  @override
  Future<List<Song>> playlistCandidates(String text) async => const [
    Song(id: 'aaaaaaaaaaa', title: 'Known'),
    Song(id: 'bbbbbbbbbbb', title: 'Fresh'),
  ];
  @override
  void insertCandidate(Song song, {bool allowDuplicate = false}) =>
      added.add((song.id, allowDuplicate));
}

_Recorder _controller() {
  final c = _Recorder()
    ..route = 'playlist 0'
    ..requestId = 4
    ..pageLoading = false
    ..status = ''
    ..page = const PageData(title: 'Road')
    ..playlists = const [PlaylistInfo(index: 0, id: 'road', title: 'Road')]
    ..songs = const [Song(key: 0, id: 'aaaaaaaaaaa', title: 'Known')];
  addTearDown(c.dispose);
  return c;
}

void main() {
  test('CSV quotes cells and M3U keeps the v14 layout', () {
    const songs = [
      Song(
        id: 'aaaaaaaaaaa',
        title: '=Sum "1"',
        artist: 'Ann',
        album: 'A, B',
        seconds: 61,
      ),
      Song(id: '/music/x.mp3', title: 'One - Two'),
    ];
    expect(
      renderPlaylist(songs, PlaylistExportFormat.csv),
      'Title,Artist,Album,URL,ID\n'
      '"\'=Sum ""1""","Ann","A, B",'
      '"https://music.youtube.com/watch?v=aaaaaaaaaaa","aaaaaaaaaaa"\n'
      '"One - Two","","","/music/x.mp3","/music/x.mp3"\n',
    );
    expect(
      renderPlaylist(songs, PlaylistExportFormat.m3u),
      '#EXTM3U\n'
      '#METROLIST:ARTIST-LENGTH:3\n'
      '#EXTINF:61,Ann - =Sum "1"\n'
      'https://music.youtube.com/watch?v=aaaaaaaaaaa\n'
      '#METROLIST:TITLE-ONLY\n'
      '#EXTINF:-1,One - Two\n'
      '/music/x.mp3\n',
    );
  });

  testWidgets('the header exports the playlist to the chosen file', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final dir = Directory.systemTemp.createTempSync('phase16');
    final previous = pickExportPath;
    String? suggested;
    pickExportPath = (name, extension) async {
      suggested = '$name.$extension';
      return '${dir.path}/out.$extension';
    };
    addTearDown(() {
      pickExportPath = previous;
      dir.deleteSync(recursive: true);
    });
    final c = _controller()
      ..playlists = const [PlaylistInfo(index: 0, id: 'road', title: 'R/1')];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: DetailTracksView(ctrl: c, compact: false)),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Export playlist'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('CSV'));
    await tester.pumpAndSettle();
    expect(suggested, 'R_1.csv');
    expect(
      File('${dir.path}/out.csv').readAsStringSync(),
      contains('"Known","","",'),
    );
    expect(find.text('Playlist exported'), findsOneWidget);
  });

  testWidgets('adding a song already in the playlist asks first', (
    tester,
  ) async {
    final c = _controller();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => addPlaylistSong(context, c),
              child: const Text('Open'),
            ),
          ),
        ),
      ),
    );
    Future<void> pick(String title, [String? answer]) async {
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(title));
      await tester.pumpAndSettle();
      if (answer != null) {
        await tester.tap(find.text(answer));
        await tester.pumpAndSettle();
      }
    }

    await pick('Fresh');
    await pick('Known', 'Cancel');
    expect(c.added, [('bbbbbbbbbbb', false)]);
    await pick('Known', 'Add anyway');
    expect(c.added.last, ('aaaaaaaaaaa', true));
  });

  testWidgets('a Browse page of songs plays and shuffles every section', (
    tester,
  ) async {
    CardItem song(int key) =>
        CardItem(kind: 'song', id: 's$key', title: 'Song $key', key: key);
    final c = _controller()
      ..route = 'browse x'
      ..page = PageData(
        shelves: [
          Shelf(title: 'A', items: [song(0)]),
          Shelf(title: 'B', items: [song(1)]),
        ],
      );
    Future<void> pump() async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: HomeBrowseView(ctrl: c, compact: false)),
        ),
      );
      await tester.pumpAndSettle();
    }

    await pump();
    await tester.tap(find.text('Play all'));
    await tester.tap(find.text('Shuffle'));
    expect(c.commands, [
      'collection 4 play shelf 0,1',
      'collection 4 shuffle shelf 0,1',
    ]);

    c.page = const PageData(
      shelves: [
        Shelf(
          title: 'C',
          items: [CardItem(kind: 'album', id: 'al', title: 'Al')],
        ),
      ],
    );
    await tester.pumpWidget(const SizedBox());
    await pump();
    expect(find.text('Play all'), findsNothing);
  });
}
