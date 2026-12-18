import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:metrolist_flutter/models/models.dart';
import 'package:metrolist_flutter/services/backend_ipc.dart';
import 'package:metrolist_flutter/ui/home_view.dart';

class _Recorder extends MetrolistController {
  final commands = <String>[];
  var browsePages = 0;
  var moreBrowse = false;
  @override
  void send(String command) => commands.add(command);
  @override
  bool get supportsTray => false;
  @override
  bool get canLoadMoreBrowse => moreBrowse;
  @override
  void browseMore() => browsePages++;
}

_Recorder _controller(String route, PageData page) {
  final c = _Recorder()
    ..route = route
    ..page = page
    ..pageLoading = false
    ..status = ''
    ..requestId = 8;
  addTearDown(c.dispose);
  return c;
}

Future<void> _pump(WidgetTester tester, _Recorder c) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: ListenableBuilder(
          listenable: c,
          builder: (_, _) => HomeBrowseView(ctrl: c, compact: false),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

List<CardItem> _songs(int count) => [
  for (var i = 0; i < count; i++)
    CardItem(kind: 'song', id: 's$i', title: 'Song $i', key: i),
];

void main() {
  testWidgets('overflowing Home chips scroll with arrows', (tester) async {
    final c = _controller(
      'home',
      PageData(chips: [for (var i = 0; i < 30; i++) 'Mood number $i']),
    );
    await _pump(tester, c);
    IconButton arrow(String tooltip) => tester.widget<IconButton>(
      find.ancestor(
        of: find.byTooltip(tooltip),
        matching: find.byType(IconButton),
      ),
    );
    expect(arrow('Scroll chips left').onPressed, isNull);
    await tester.tap(find.byTooltip('Scroll chips right'));
    await tester.pumpAndSettle();
    expect(find.text('Mood number 0'), findsNothing);
    expect(arrow('Scroll chips left').onPressed, isNotNull);
  });

  testWidgets('chips that fit show no arrows', (tester) async {
    await _pump(tester, _controller('home', const PageData(chips: ['Calm'])));
    expect(find.byTooltip('Scroll chips right'), findsNothing);
  });

  testWidgets('Speed dial pages in both directions at desktop tile size', (
    tester,
  ) async {
    final page = PageData(
      shelves: [
        Shelf(style: 'SPEED_DIAL', title: 'Speed dial', items: _songs(32)),
      ],
    );
    await _pump(tester, _controller('home', page));
    final dice = find.byTooltip('Play random from Speed dial');
    expect(tester.getSize(dice), const Size.square(170));
    expect(find.byTooltip('Scroll Speed dial left'), findsNothing);
    await tester.tap(find.byTooltip('Scroll Speed dial right'));
    await tester.pumpAndSettle();
    expect(dice.hitTestable(), findsNothing);
    await tester.tap(find.byTooltip('Scroll Speed dial left'));
    await tester.pumpAndSettle();
    expect(dice.hitTestable(), findsOneWidget);
  });

  testWidgets('surprise pin survives a new Speed dial', (tester) async {
    final page = PageData(
      shelves: [Shelf(style: 'SPEED_DIAL', title: 'Dial', items: _songs(2))],
    );
    Future<void> menu(String entry) async {
      await tester.tap(
        find.byTooltip('Play random from Speed dial'),
        buttons: 2,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text(entry));
      await tester.pumpAndSettle();
    }

    final first = _controller('home', page);
    await _pump(tester, first);
    await menu('Pin to Speed dial');
    expect(first.commands, contains('surprisePin true'));
    await tester.pumpWidget(const SizedBox());
    final restored = _controller('home', page)..surprisePinned = true;
    await _pump(tester, restored);
    expect(find.bySemanticsLabel('Surprise tile pinned'), findsOneWidget);
    await menu('Unpin from Speed dial');
    expect(find.bySemanticsLabel('Surprise tile pinned'), findsNothing);
    expect(restored.commands, contains('surprisePin false'));
  });

  testWidgets('search pages on scroll and waits for Retry after a failure', (
    tester,
  ) async {
    final c = _controller(
      'search 0 x',
      PageData(
        chips: const ['Songs'],
        selected: 0,
        hasMore: true,
        shelves: [Shelf(items: _songs(20))],
      ),
    );
    await _pump(tester, c);
    await tester.drag(find.byType(ListView).last, const Offset(0, -2000));
    // The progress bar never settles while the page is loading.
    await tester.pump(const Duration(seconds: 1));
    expect(c.commands, ['searchMore 8']);
    c.handleEvent({'request': 8, 'failed': true});
    await tester.pumpAndSettle();
    c.commands.clear();
    await tester.drag(find.byType(ListView).last, const Offset(0, 100));
    await tester.drag(find.byType(ListView).last, const Offset(0, -2000));
    await tester.pumpAndSettle();
    expect(c.commands, isEmpty);
    await tester.tap(find.text('Retry'));
    expect(c.commands, ['searchMore 8']);
  });

  testWidgets('browse pages on scroll and offers Retry after a failure', (
    tester,
  ) async {
    final c = _controller(
      'browse x',
      PageData(
        shelves: [
          for (var i = 0; i < 8; i++) Shelf(title: 'S$i', items: _songs(2)),
        ],
      ),
    )..moreBrowse = true;
    await _pump(tester, c);
    await tester.drag(find.byType(ListView).first, const Offset(0, -5000));
    await tester.pumpAndSettle();
    expect(c.browsePages, greaterThan(0));
    final automatic = c.browsePages;
    c.status = 'Failed to load';
    await _pump(tester, c);
    await tester.drag(find.byType(ListView).first, const Offset(0, 100));
    await tester.drag(find.byType(ListView).first, const Offset(0, -5000));
    await tester.pumpAndSettle();
    expect(c.browsePages, automatic);
    await tester.tap(find.text('Retry'));
    expect(c.browsePages, automatic + 1);
  });

  testWidgets('a browse song section plays all of its songs', (tester) async {
    final c = _controller(
      'browse x',
      PageData(
        shelves: [Shelf(title: 'Hits', items: _songs(3))],
      ),
    );
    await _pump(tester, c);
    await tester.tap(find.text('Play all'));
    expect(c.commands, ['collection 8 play shelf 0,1,2']);
  });

  testWidgets('search song rows link metadata and swipe to queue', (
    tester,
  ) async {
    final c =
        _controller(
            'search 0 x',
            PageData(
              chips: const ['Songs'],
              selected: 0,
              shelves: [Shelf(items: _songs(1))],
            ),
          )
          ..songs = const [
            Song(
              id: 's0',
              key: 0,
              title: 'Song 0',
              artist: 'Ann',
              artistId: 'a1',
              album: 'Record',
              albumId: 'b1',
            ),
          ]
          ..swipeToSong = true;
    await _pump(tester, c);
    await tester.drag(find.text('Song 0'), const Offset(500, 0));
    await tester.pumpAndSettle();
    expect(c.commands, ['collection 8 next shelf 0']);
    await tester.tap(find.text('Ann'));
    expect(c.route, 'artist a1');
  });

  testWidgets('artist search rows start a mix', (tester) async {
    final c = _controller(
      'search 0 x',
      const PageData(
        chips: ['Artists'],
        selected: 0,
        shelves: [
          Shelf(
            items: [CardItem(kind: 'artist', id: 'a1', title: 'Ann')],
          ),
        ],
      ),
    );
    await _pump(tester, c);
    await tester.tap(find.byTooltip('Mix'));
    expect(c.commands, ['collection 8 play mix a1']);
  });
}
