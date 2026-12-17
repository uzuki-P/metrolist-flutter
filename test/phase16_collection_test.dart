import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:metrolist_flutter/models/models.dart';
import 'package:metrolist_flutter/services/backend_ipc.dart';
import 'package:metrolist_flutter/services/library_prefs.dart';
import 'package:metrolist_flutter/ui/library_view.dart';

class _Recorder extends MetrolistController {
  final commands = <String>[];
  final queries = <String>[];
  final blocks = <(String, bool)>[];
  @override
  void send(String command) => commands.add(command);
  @override
  bool get supportsTray => false;
  @override
  Future<Map<String, dynamic>> libraryIndex(String query) async {
    queries.add(query);
    return {
      'matches': query == 'deep cut' ? ['playlist:b'] : <String>[],
      'plays': {'playlist:b': 2, 'playlist:c': 9},
    };
  }

  @override
  Future<bool> setArtistBlocked(
    String id,
    String name,
    String art,
    bool blocked,
  ) async {
    blocks.add((id, blocked));
    return true;
  }
}

void main() {
  setUp(() => LibraryPrefs.instance = LibraryPrefs());

  _Recorder controller(String route, String tab) {
    final ctrl = _Recorder()
      ..route = route
      ..libraryTab = tab
      ..requestId = 7
      ..prefs.playlistGrid = false
      ..showLiked = false
      ..showDownloads = false
      ..showTop = false
      ..showCached = false
      ..showUploaded = false
      ..playlists = const [
        PlaylistInfo(index: 0, id: 'a', title: 'Alpha', editable: true),
        PlaylistInfo(index: 1, id: 'b', title: 'Beta', editable: true),
        PlaylistInfo(index: 2, id: 'c', title: 'Gamma', editable: true),
      ];
    addTearDown(ctrl.dispose);
    return ctrl;
  }

  Future<void> pump(WidgetTester tester, _Recorder ctrl) async {
    tester.view.physicalSize = const Size(1200, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ListenableBuilder(
            listenable: ctrl,
            builder: (_, _) => LibraryView(ctrl: ctrl, compact: false),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> choose(WidgetTester tester, String text) async {
    await tester.ensureVisible(find.text(text).last);
    await tester.tap(find.text(text).last);
    await tester.pumpAndSettle();
  }

  Future<void> menu(WidgetTester tester, String title) async {
    await tester.tap(find.text(title), buttons: kSecondaryMouseButton);
    await tester.pumpAndSettle();
  }

  testWidgets('search also finds a collection by a song inside it', (
    tester,
  ) async {
    final ctrl = controller('playlists', 'playlists');
    await pump(tester, ctrl);
    ctrl.setQuery('Deep Cut');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();
    expect(ctrl.queries, ['deep cut']);
    expect(find.text('Beta'), findsOneWidget);
    expect(find.text('Alpha'), findsNothing);
  });

  testWidgets('play count sort orders by plays inside each collection', (
    tester,
  ) async {
    LibraryPrefs.instance.setTabSort('playlists', LibrarySort.playCount, true);
    final ctrl = controller('playlists', 'playlists');
    await pump(tester, ctrl);
    double top(String text) => tester.getTopLeft(find.text(text)).dy;
    expect(top('Gamma'), lessThan(top('Beta')));
    expect(top('Beta'), lessThan(top('Alpha')));
  });

  testWidgets('album menu adds the album to a chosen playlist', (tester) async {
    final ctrl = controller('library_albums', 'albums')
      ..page = const PageData(
        shelves: [
          Shelf(
            items: [CardItem(kind: 'album', id: 'x', title: 'Record')],
          ),
        ],
      );
    await pump(tester, ctrl);
    await menu(tester, 'Record');
    await choose(tester, 'Add to playlist');
    await choose(tester, 'Beta');
    expect(ctrl.commands, ['collection 7 add:b album x']);
  });

  testWidgets('artist menu blocks the artist and undo restores it', (
    tester,
  ) async {
    final ctrl = controller('library_artists', 'artists')
      ..page = const PageData(
        shelves: [
          Shelf(
            items: [CardItem(kind: 'artist', id: 'UC1', title: 'Someone')],
          ),
        ],
      );
    await pump(tester, ctrl);
    await menu(tester, 'Someone');
    await choose(tester, 'Block artist');
    await choose(tester, 'Undo');
    expect(ctrl.blocks, [('UC1', true), ('UC1', false)]);
  });
}
