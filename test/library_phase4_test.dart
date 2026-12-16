import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:metrolist_flutter/models/models.dart';
import 'package:metrolist_flutter/services/backend_ipc.dart';
import 'package:metrolist_flutter/services/library_prefs.dart';
import 'package:metrolist_flutter/ui/home_view.dart';
import 'package:metrolist_flutter/ui/library_view.dart';
import 'package:metrolist_flutter/ui/playlist_editor.dart';

void main() {
  late Directory dir;
  late File file;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('library_prefs');
    file = File('${dir.path}/library.json');
    LibraryPrefs.instance = LibraryPrefs(file);
  });
  tearDown(() => dir.deleteSync(recursive: true));

  _Recorder controller(String route) {
    final ctrl = _Recorder()
      ..route = route
      ..prefs.playlistGrid = false
      ..requestId = 7
      ..page = const PageData(title: 'Road')
      ..playlists = const [PlaylistInfo(index: 0, id: 'road', title: 'Road')]
      ..songs = const [
        Song(key: 0, id: 'b', title: 'Beta'),
        Song(key: 1, id: 'a', title: 'Alpha'),
      ];
    addTearDown(ctrl.dispose);
    return ctrl;
  }

  Future<void> pump(WidgetTester tester, Widget child) async {
    tester.view.physicalSize = const Size(1200, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: child)));
    await tester.pumpAndSettle();
  }

  double top(WidgetTester tester, String text) =>
      tester.getTopLeft(find.text(text)).dy;

  test('tests never write the real preference file', () {
    expect(LibraryPrefs.defaultFile(), isNull);
  });

  testWidgets('All tab mixes automatic playlists, playlists and albums', (
    tester,
  ) async {
    final ctrl = controller('library_all')
      ..libraryTab = 'all'
      ..songs = []
      ..page = const PageData(
        shelves: [
          Shelf(
            items: [CardItem(kind: 'album', id: 'x', title: 'Night album')],
          ),
        ],
      );
    await pump(tester, LibraryView(ctrl: ctrl, compact: false));
    for (final title in ['My Top 100', 'Cached', 'Uploaded', 'Night album']) {
      expect(find.text(title), findsOneWidget);
    }
    await tester.tap(find.text('My Top 100'));
    expect(ctrl.route, 'top100');
    expect(ctrl.commands.last, 'view 8 top100');
  });

  testWidgets('track tab sort persists and applies in grid and list', (
    tester,
  ) async {
    final ctrl = controller('library')..libraryTab = 'tracks';
    await pump(tester, LibraryView(ctrl: ctrl, compact: false));
    expect(top(tester, 'Beta'), lessThan(top(tester, 'Alpha')));
    await tester.tap(find.byTooltip('Sort by'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Name').last);
    await tester.pumpAndSettle();
    expect(top(tester, 'Alpha'), lessThan(top(tester, 'Beta')));
    expect(LibraryPrefs(file).tabSort('tracks'), (LibrarySort.name, false));

    ctrl.prefs.playlistGrid = true;
    await pump(
      tester,
      LibraryView(key: UniqueKey(), ctrl: ctrl, compact: false),
    );
    expect(
      tester.getTopLeft(find.text('Alpha')).dx,
      lessThan(tester.getTopLeft(find.text('Beta')).dx),
    );
  });

  testWidgets('detail sort is saved by playlist ID and restored', (
    tester,
  ) async {
    final ctrl = controller('playlist 0');
    await pump(tester, DetailTracksView(ctrl: ctrl, compact: false));
    await tester.tap(find.byTooltip('Sort by'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Title').last);
    await tester.pumpAndSettle();
    expect(LibraryPrefs(file).saved('playlist:road')?.sort, 'title');

    LibraryPrefs.instance = LibraryPrefs(file);
    await pump(
      tester,
      DetailTracksView(key: UniqueKey(), ctrl: ctrl, compact: false),
    );
    expect(top(tester, 'Alpha'), lessThan(top(tester, 'Beta')));
  });

  testWidgets('Top 100 opens as a playlist whose ranking can be flipped', (
    tester,
  ) async {
    final ctrl = controller('top100');
    await pump(tester, DetailTracksView(ctrl: ctrl, compact: false));
    await tester.tap(find.byTooltip('Ascending'));
    await tester.pumpAndSettle();
    expect(top(tester, 'Alpha'), lessThan(top(tester, 'Beta')));
    await tester.tap(find.text('Alpha'));
    expect(ctrl.commands.last, 'collection 7 play:0 shelf 1,0');
  });

  testWidgets('edit dialog sends or clears the cover on save', (tester) async {
    final picker = pickCoverImage;
    pickCoverImage = () async => '/pictures/my cover.png';
    addTearDown(() => pickCoverImage = picker);
    final ctrl = controller('playlist 0');
    await pump(tester, DetailTracksView(ctrl: ctrl, compact: false));

    Future<void> edit(String button) async {
      await tester.tap(find.byTooltip('Edit playlist'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(button));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
    }

    await edit('Choose cover');
    expect(
      ctrl.commands,
      contains(contains('"cover":"/pictures/my cover.png"')),
    );
    ctrl.commands.clear();
    await edit('Remove cover');
    expect(ctrl.commands.single, contains('"cover":""'));
  });
}

class _Recorder extends MetrolistController {
  final commands = <String>[];

  @override
  void send(String command) => commands.add(command);
}
