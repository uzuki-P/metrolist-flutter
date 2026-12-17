import 'dart:io';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:metrolist_flutter/models/models.dart';
import 'package:metrolist_flutter/services/backend_ipc.dart';
import 'package:metrolist_flutter/services/library_prefs.dart';
import 'package:metrolist_flutter/ui/library_view.dart';

class _Recorder extends MetrolistController {
  final commands = <String>[];
  @override
  void send(String command) => commands.add(command);
  @override
  bool get supportsTray => false;
}

void main() {
  late Directory dir;
  late File file;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('phase16');
    file = File('${dir.path}/library.json');
    LibraryPrefs.instance = LibraryPrefs(file);
  });
  tearDown(() => dir.deleteSync(recursive: true));

  _Recorder controller({bool grid = false}) {
    final ctrl = _Recorder()
      ..route = 'playlists'
      ..libraryTab = 'playlists'
      ..prefs.playlistGrid = grid
      ..showLiked = false
      ..showDownloads = false
      ..showTop = false
      ..showCached = false
      ..showUploaded = false
      ..playlists = const [
        PlaylistInfo(index: 0, id: 'a', title: 'Alpha', count: 2),
        PlaylistInfo(index: 1, id: 'b', title: 'Beta', count: 1),
        PlaylistInfo(index: 2, id: 'c', title: 'Gamma', count: 1),
      ];
    addTearDown(ctrl.dispose);
    return ctrl;
  }

  Future<void> pump(
    WidgetTester tester,
    _Recorder ctrl, {
    Size size = const Size(1200, 800),
  }) async {
    tester.view.physicalSize = size;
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

  double top(WidgetTester tester, String text) =>
      tester.getTopLeft(find.text(text)).dy;

  Future<void> menu(WidgetTester tester, String title) async {
    await tester.tap(find.text(title), buttons: kSecondaryMouseButton);
    await tester.pumpAndSettle();
  }

  Future<void> choose(WidgetTester tester, String action) async {
    await tester.ensureVisible(find.text(action));
    await tester.tap(find.text(action));
    await tester.pumpAndSettle();
  }

  test('order, pins, hidden items and grid size survive a reload', () {
    LibraryPrefs.instance
      ..move('playlists', ['p:a', 'p:b', 'p:c'], 'p:c', 'p:a')
      ..togglePin('album:x')
      ..hide('artist:x', 'Someone')
      ..setGridSize(9999);
    final loaded = LibraryPrefs(file);
    expect(loaded.order('playlists'), ['p:c', 'p:a', 'p:b']);
    expect(loaded.isPinned('album:x'), isTrue);
    expect(loaded.isPinned('artist:x'), isFalse);
    expect(loaded.hidden, {'artist:x': 'Someone'});
    expect(loaded.gridSize, LibraryPrefs.maxGridSize);
  });

  test('moving keeps the places of items that are not shown', () {
    final prefs = LibraryPrefs.instance
      ..move('all', ['a', 'b', 'c'], 'c', 'a')
      ..move('all', ['c', 'b'], 'b', 'c');
    expect(prefs.order('all'), ['b', 'c', 'a']);
  });

  testWidgets('manual order follows a drag and Alt arrows', (tester) async {
    LibraryPrefs.instance.setTabSort('playlists', LibrarySort.manual, false);
    final ctrl = controller();
    await pump(tester, ctrl);
    await tester.timedDrag(
      find.text('Gamma'),
      Offset(0, top(tester, 'Alpha') - top(tester, 'Gamma')),
      const Duration(milliseconds: 300),
    );
    await tester.pumpAndSettle();
    expect(top(tester, 'Gamma'), lessThan(top(tester, 'Alpha')));
    expect(ctrl.commands, isEmpty);
    expect(LibraryPrefs(file).order('playlists'), [
      'playlist:c',
      'playlist:a',
      'playlist:b',
    ]);

    Focus.of(tester.element(find.text('Gamma'))).requestFocus();
    await tester.pump();
    await tester.sendKeyDownEvent(LogicalKeyboardKey.altLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.altLeft);
    await tester.pumpAndSettle();
    expect(top(tester, 'Alpha'), lessThan(top(tester, 'Gamma')));
  });

  testWidgets('pin floats a card, hide removes it until restored', (
    tester,
  ) async {
    await pump(tester, controller());
    await menu(tester, 'Gamma');
    await choose(tester, 'Pin to top');
    expect(top(tester, 'Gamma'), lessThan(top(tester, 'Alpha')));

    await menu(tester, 'Beta');
    await choose(tester, 'Hide from library');
    expect(find.text('Beta'), findsNothing);

    await tester.tap(find.text('1 hidden'));
    await tester.pumpAndSettle();
    await choose(tester, 'Restore');
    await choose(tester, 'Close');
    expect(find.text('Beta'), findsOneWidget);
    expect(find.text('1 hidden'), findsNothing);
  });

  testWidgets('playlist card queues and downloads by playlist ID', (
    tester,
  ) async {
    final ctrl = controller();
    await pump(tester, ctrl);
    for (final action in ['Play next', 'Add to queue', 'Download']) {
      await menu(tester, 'Beta');
      await choose(tester, action);
    }
    await menu(tester, 'Beta');
    await choose(tester, 'Remove downloads');
    expect(ctrl.commands.length, 3, reason: 'removal waits for confirmation');
    await tester.tap(find.widgetWithText(FilledButton, 'Remove downloads'));
    await tester.pumpAndSettle();
    expect(ctrl.commands, [
      'playlistNext b',
      'playlistQueue b',
      'playlistDownload b',
      'playlistRemoveDownloads b',
    ]);
  });

  testWidgets('album card downloads through the collection command', (
    tester,
  ) async {
    final ctrl = controller()
      ..route = 'library_albums'
      ..libraryTab = 'albums'
      ..requestId = 4
      ..page = const PageData(
        shelves: [
          Shelf(
            items: [CardItem(kind: 'album', id: 'x', title: 'Record')],
          ),
        ],
      );
    await pump(tester, ctrl);
    await menu(tester, 'Record');
    await choose(tester, 'Download');
    expect(ctrl.commands, ['collection 4 download album x']);
  });

  testWidgets('zoom button and Ctrl wheel resize grid tiles', (tester) async {
    await pump(tester, controller(grid: true));
    double width() =>
        tester.getSize(find.byKey(const ValueKey('playlist:a'))).width;
    final before = width();
    await tester.tap(find.byTooltip('Larger tiles'));
    await tester.pumpAndSettle();
    final larger = width();
    expect(larger, greaterThan(before));

    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    final mouse = TestPointer(1, PointerDeviceKind.mouse)
      ..hover(tester.getCenter(find.text('Alpha')));
    for (var i = 0; i < 3; i++) {
      await tester.sendEventToBinding(mouse.scroll(const Offset(0, 100)));
      await tester.pumpAndSettle();
    }
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    expect(width(), lessThan(larger));
  });

  testWidgets('a new playlist opens once the engine publishes it', (
    tester,
  ) async {
    final ctrl = controller();
    await pump(tester, ctrl);
    await tester.tap(find.text('New playlist'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField), 'Road');
    await choose(tester, 'Create');
    ctrl.handleEvent({
      'playlists': [
        {'id': 'r', 'title': 'Road'},
        {'id': 'a', 'title': 'Alpha'},
      ],
    });
    await tester.pump();
    expect(ctrl.route, 'playlist 0');
  });

  testWidgets('narrow toolbar with every control does not overflow', (
    tester,
  ) async {
    LibraryPrefs.instance.hide('playlist:c', 'Gamma');
    final ctrl = controller(grid: true)..labels = {'desktopSettings': 'true'};
    await pump(tester, ctrl, size: const Size(420, 700));
    expect(tester.takeException(), isNull);
    await tester.tap(find.byTooltip('Import playlist'));
    expect(ctrl.commands, ['settings playlistImport']);
  });
}
