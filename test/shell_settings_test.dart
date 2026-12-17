import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:metrolist_flutter/main.dart';
import 'package:metrolist_flutter/services/backend_ipc.dart';
import 'package:metrolist_flutter/ui/bottom_player.dart';

void main() {
  testWidgets('Ctrl+comma opens native settings even with a desktop engine', (
    t,
  ) async {
    final c = MetrolistController()..labels = {'desktopSettings': 'true'};
    addTearDown(c.dispose);
    await t.pumpWidget(MetrolistApp(ctrl: c));
    await t.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await t.sendKeyEvent(LogicalKeyboardKey.comma);
    await t.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await t.pumpAndSettle();
    expect(find.text('Search settings'), findsOneWidget);
    await t.tap(find.byTooltip('Close settings'));
    await t.pumpAndSettle();
    expect(find.text('Search settings'), findsNothing);
  });

  testWidgets('Navigation keeps the theme and changes to density still apply', (
    t,
  ) async {
    final c = MetrolistController();
    addTearDown(c.dispose);
    await t.pumpWidget(MetrolistApp(ctrl: c));
    final app = t.widget<MaterialApp>(find.byType(MaterialApp));
    c.open('settings', 'Settings');
    await t.pumpAndSettle();
    expect(find.text('Search settings'), findsOneWidget);
    expect(t.widget<MaterialApp>(find.byType(MaterialApp)), same(app));
    c.density = 1.25;
    c.refresh();
    await t.pumpAndSettle();
    expect(
      MediaQuery.sizeOf(t.element(find.text('Search settings'))).width,
      640,
    );
  });

  testWidgets(
    'Stage and Canvas use the same English player at different positions',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1280, 800);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final ctrl = MetrolistController()
        ..labels = {
          'locale': 'id-ID',
          'home': 'Home',
          'statistics': 'Statistics',
        }
        ..bottomNav = true
        ..topPlayer = true
        ..density = 1.25;
      addTearDown(ctrl.dispose);
      await tester.pumpWidget(MetrolistApp(ctrl: ctrl));
      await tester.pump();
      final player = find.byType(BottomPlayer);
      expect(find.byType(NavigationBar), findsOneWidget);
      expect(find.text('Home'), findsOneWidget);
      expect(Localizations.localeOf(tester.element(player)).languageCode, 'en');
      expect(tester.getTopLeft(player).dy, lessThan(150));
      ctrl.topPlayer = false;
      ctrl.bottomNav = false;
      ctrl.refresh();
      await tester.pump();
      expect(tester.getTopLeft(player).dy, greaterThan(500));
      expect(find.byType(NavigationBar), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets('Playback shortcuts leave search text alone', (tester) async {
    final ctrl = MetrolistController()..volume = .5;
    addTearDown(ctrl.dispose);
    await tester.pumpWidget(MetrolistApp(ctrl: ctrl));
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    expect(ctrl.volume, closeTo(.6, .001));
    await tester.tap(find.byType(TextField).first);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyQ);
    expect(ctrl.volume, closeTo(.6, .001));
    expect(ctrl.sideSheet, isEmpty);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
