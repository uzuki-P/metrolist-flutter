import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:metrolist_flutter/main.dart';
import 'package:metrolist_flutter/services/backend_ipc.dart';

class _Controller extends MetrolistController {
  final requests = <String, Completer<List<String>>>{};
  final submitted = <String>[];

  @override
  Future<List<String>> suggestSearch(String query) =>
      (requests[query] = Completer()).future;

  @override
  void removeSearchHistory(String query) {
    searchHistory = searchHistory.where((e) => e != query).toList();
    notifyListeners();
  }

  @override
  void submitSearch(String raw) => submitted.add(raw);
}

Future<_Controller> _pump(WidgetTester tester) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(1280, 800);
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final ctrl = _Controller()..searchHistory = ['mellow gold', 'other'];
  addTearDown(ctrl.dispose);
  await tester.pumpWidget(MetrolistApp(ctrl: ctrl));
  await tester.pump();
  return ctrl;
}

Future<void> _ctrlF(WidgetTester tester) async {
  await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
  await tester.sendKeyEvent(LogicalKeyboardKey.keyF);
  await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
  await tester.pumpAndSettle();
}

Future<void> _type(WidgetTester tester, String text) async {
  await tester.enterText(find.byType(TextField).first, text);
  await tester.pump(const Duration(milliseconds: 350));
}

void main() {
  testWidgets('Debounces, drops stale responses and leaves filters alone', (
    tester,
  ) async {
    final ctrl = await _pump(tester);
    ctrl.playlistQuery = 'local';
    await _ctrlF(tester);
    final field = find.byType(TextField).first;
    await tester.enterText(field, 'me');
    await tester.pump(const Duration(milliseconds: 100));
    await _type(tester, 'mel');
    expect(ctrl.requests.keys, ['mel']);
    await _type(tester, 'mell');
    ctrl.requests['mell']!.complete(['mellow pop']);
    ctrl.requests['mel']!.complete(['stale result']);
    await tester.pumpAndSettle();
    expect(find.text('mellow pop'), findsOneWidget);
    expect(find.text('mellow gold'), findsOneWidget);
    expect(find.text('stale result'), findsNothing);
    expect(ctrl.query, isEmpty);
    expect(ctrl.playlistQuery, 'local');
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('Arrows select, Enter submits, rows remove history', (
    tester,
  ) async {
    final ctrl = await _pump(tester);
    await _ctrlF(tester);
    await tester.tap(find.byTooltip('Remove other from search history'));
    await tester.pumpAndSettle();
    expect(ctrl.searchHistory, ['mellow gold']);
    await _type(tester, 'mel');
    ctrl.requests['mel']!.complete(['melody']);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(ctrl.submitted, ['melody']);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('Escape unwinds panel, focus, then history; mouse buttons', (
    tester,
  ) async {
    final ctrl = await _pump(tester);
    ctrl.open('history', 'History');
    await tester.pumpAndSettle();
    await _ctrlF(tester);
    expect(find.text('other'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.text('other'), findsNothing);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(ctrl.route, 'history');
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(ctrl.route, 'home');

    Future<void> click(int button) async {
      final gesture = await tester.createGesture(
        kind: PointerDeviceKind.mouse,
        buttons: button,
      );
      await gesture.down(const Offset(640, 400));
      await gesture.up();
      await tester.pumpAndSettle();
    }

    await click(kForwardMouseButton);
    expect(ctrl.route, 'history');
    await click(kBackMouseButton);
    expect(ctrl.route, 'home');
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
