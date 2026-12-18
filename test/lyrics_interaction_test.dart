import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:metrolist_flutter/models/models.dart';
import 'package:metrolist_flutter/ui/widgets.dart';

void main() {
  final lines = List.generate(
    40,
    (i) => LyricLine(index: i, timeMs: i * 1000, text: 'Line $i'),
  );
  late String? copied;
  String? shared;
  late int? sought;
  late int closed, played;

  setUp(() {
    copied = null;
    sought = null;
    closed = 0;
    played = 0;
  });

  Future<void> pump(WidgetTester tester, {int active = 0}) async {
    // Tall enough that the selection bar never covers the tapped lines.
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(800, 1000);
    addTearDown(tester.view.reset);
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          copied = (call.arguments as Map)['text'] as String;
        }
        return null;
      },
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CallbackShortcuts(
            bindings: {
              const SingleActivator(LogicalKeyboardKey.escape): () => closed++,
              const SingleActivator(LogicalKeyboardKey.space): () => played++,
            },
            child: Focus(
              autofocus: true,
              child: SyncedLyricsList(
                onShare: (value) => shared = value,
                lines: lines,
                activeIndex: active,
                waiting: false,
                trackKey: 'song',
                loadingLabel: 'Loading',
                emptyLabel: 'Empty',
                onSeek: (ms) => sought = ms,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('translated text preserves the original line and seek time', (
    tester,
  ) async {
    final original = lines[1];
    addTearDown(() => lines[1] = original);
    lines[1] = LyricLine.fromJson({
      'text': 'Line 1',
      'translation': 'Baris satu',
      'time': 1000,
    }, 1);
    await pump(tester);
    expect(find.text('Line 1'), findsOneWidget);
    await tester.tap(find.text('Baris satu'));
    await tester.pumpAndSettle();
    expect(sought, 1000);
  });

  Future<void> rightClick(WidgetTester tester, String text) async {
    await tester.tap(find.text(text), buttons: kSecondaryButton);
    await tester.pumpAndSettle();
  }

  Future<void> key(WidgetTester tester, LogicalKeyboardKey k) async {
    await tester.sendKeyEvent(k);
    await tester.pumpAndSettle();
  }

  testWidgets(
    'Lyric transitions across paint boundaries preserve fading and seek targets',
    (tester) async {
      final index = ValueNotifier(7);
      addTearDown(index.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ValueListenableBuilder<int>(
              valueListenable: index,
              builder: (_, active, _) => SyncedLyricsList(
                lines: lines,
                activeIndex: active,
                waiting: false,
                trackKey: 'song',
                loadingLabel: 'Loading',
                emptyLabel: 'Empty',
                onSeek: (value) => sought = value,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final neighbor = find.text('Line 9');
      double opacity() => tester.widget<Text>(neighbor).style!.color!.a;
      expect(opacity(), closeTo(.48, .001));
      index.value = 8;
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 48));
      expect(opacity(), inExclusiveRange(.48, .64));
      await tester.pumpAndSettle();
      expect(opacity(), closeTo(.64, .001));
      await tester.tap(find.text('Line 7'));
      expect(sought, 7000);
    },
  );

  testWidgets('Right click selects, click extends, Copy keeps line order', (
    tester,
  ) async {
    await pump(tester);
    await rightClick(tester, 'Line 2');
    await tester.tap(find.text('Line 1'));
    await tester.pumpAndSettle();
    expect(sought, isNull);
    expect(find.text('2/5 selected'), findsOneWidget);
    await tester.tap(find.byTooltip('Share lyrics'));
    await tester.pumpAndSettle();
    expect(shared, 'Line 1\nLine 2');
    expect(copied, isNull);
    await tester.tap(find.text('Copy'));
    await tester.pumpAndSettle();
    expect(copied, 'Line 1\nLine 2');
    expect(find.text('Cancel'), findsNothing);
  });

  testWidgets('Escape cancels the selection before closing the page', (
    tester,
  ) async {
    await pump(tester);
    await rightClick(tester, 'Line 1');
    await key(tester, LogicalKeyboardKey.escape);
    expect(find.text('Cancel'), findsNothing);
    expect(closed, 0);
    await key(tester, LogicalKeyboardKey.escape);
    expect(closed, 1);
  });

  testWidgets('Selection stops at five lines', (tester) async {
    await pump(tester);
    for (var i = 0; i < 6; i++) {
      await rightClick(tester, 'Line $i');
    }
    expect(find.text('You can select up to 5 lines'), findsOneWidget);
  });

  testWidgets('Keyboard moves between lines, selects and copies', (
    tester,
  ) async {
    await pump(tester);
    await key(tester, LogicalKeyboardKey.tab);
    await key(tester, LogicalKeyboardKey.arrowDown);
    await key(tester, LogicalKeyboardKey.space);
    expect(played, 0);
    await key(tester, LogicalKeyboardKey.arrowDown);
    await key(tester, LogicalKeyboardKey.space);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await key(tester, LogicalKeyboardKey.keyC);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    expect(copied, 'Line 1\nLine 2');
  });

  testWidgets('Manual scroll holds position until resumed', (tester) async {
    await pump(tester, active: 2);
    final position = tester
        .state<ScrollableState>(find.byType(Scrollable).first)
        .position;
    final pointer = TestPointer(1, PointerDeviceKind.mouse)
      ..hover(tester.getCenter(find.byType(SyncedLyricsList)));
    await tester.sendEventToBinding(pointer.scroll(const Offset(0, 400)));
    await tester.pumpAndSettle();
    final held = position.pixels;
    await pump(tester, active: 3);
    expect(position.pixels, held);
    await tester.tap(find.text('Sync lyrics'));
    await tester.pumpAndSettle();
    expect(position.pixels, lessThan(held));
  });
}
