import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:metrolist_flutter/services/backend_ipc.dart';
import 'package:metrolist_flutter/ui/storage_settings.dart';

class _Ctrl extends MetrolistController {
  final calls = <String>[];
  final payloads = <Map<String, dynamic>>[];
  List<Map<String, dynamic>> artists = [
    {'id': 'a1', 'name': 'Blocked Band', 'art': ''},
  ];
  List<Map<String, dynamic>> blocked = [
    {'id': 's1', 'title': 'Bad Song', 'artist': 'Someone', 'art': ''},
  ];
  bool fail = false;

  @override
  Future<Map<String, dynamic>> storageAction(
    String action,
    Map<String, dynamic> data,
  ) async {
    calls.add(action);
    payloads.add(data);
    if (fail) return const {'success': false};
    if (action == 'unblockArtist') artists = [];
    if (action == 'unblockAllSongs') blocked = [];
    return {
      'success': true,
      'downloadBytes': 5 * 1024 * 1024,
      'songBytes': 300 * 1024 * 1024,
      'imageBytes': 1024,
      'animatedBytes': 0,
      'songLimitMb': 1024,
      'imageLimitMb': 512,
      'animatedLimitMb': 2048,
      'directory': '/music',
      'blockedArtists': artists,
      'blockedSongs': blocked,
    };
  }
}

Future<_Ctrl> _pump(WidgetTester tester, {bool fail = false}) async {
  final ctrl = _Ctrl()..fail = fail;
  addTearDown(ctrl.dispose);
  tester.view.physicalSize = const Size(1000, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(body: SingleChildScrollView(child: storageSettings(ctrl))),
    ),
  );
  await tester.pumpAndSettle();
  return ctrl;
}

void main() {
  test('formatBytes', () {
    expect(formatBytes(512), '512 B');
    expect(formatBytes(1536), '1.5 KB');
    expect(formatBytes(300 * 1024 * 1024), '300 MB');
  });

  testWidgets('shows usage, limits and blocked lists', (tester) async {
    final ctrl = await _pump(tester);
    expect(ctrl.calls, ['overview']);
    expect(find.text('300 MB of 1 GB'), findsOneWidget);
    expect(find.text('300 MB used', findRichText: true), findsOneWidget);
    expect(
      tester.getTopRight(find.text('3.5 GB in total')).dx,
      closeTo(
        tester.getTopRight(find.byType(LinearProgressIndicator).first).dx,
        1,
      ),
    );
    expect(find.text('3.5 GB in total'), findsOneWidget);
    final meters = tester
        .widgetList<LinearProgressIndicator>(
          find.byType(LinearProgressIndicator),
        )
        .toList();
    expect(meters, hasLength(5));
    expect(
      meters.first.value,
      (300 * 1024 * 1024 + 1024) / (3584 * 1024 * 1024),
    );
    expect(meters[2].value, 300 / 1024);
    expect(find.text('Music video cache'), findsNothing);
    expect(find.text('Blocked Band'), findsOneWidget);
    expect(find.text('Bad Song'), findsOneWidget);
  });

  testWidgets('clearing a cache needs confirmation', (tester) async {
    final ctrl = await _pump(tester);
    await tester.tap(find.byTooltip('Clear song cache'));
    await tester.pumpAndSettle();
    expect(ctrl.calls, ['overview']);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(ctrl.calls, ['overview']);

    await tester.tap(find.byTooltip('Clear song cache'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Clear'));
    await tester.pumpAndSettle();
    expect(ctrl.calls.last, 'clear');
    expect(ctrl.payloads.last, {'target': 'songs'});
  });

  testWidgets('lowering a limit below usage confirms first', (tester) async {
    final ctrl = await _pump(tester);
    await tester.tap(find.byKey(const ValueKey('limit-songs')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('128 MB').last);
    await tester.pumpAndSettle();
    expect(ctrl.calls, ['overview']);
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    expect(ctrl.calls.last, 'setLimit');
    expect(ctrl.payloads.last, {'target': 'songs', 'mb': 128});
  });

  testWidgets('unblocks an artist directly and all songs after confirm', (
    tester,
  ) async {
    final ctrl = await _pump(tester);
    await tester.tap(find.byTooltip('Unblock').first);
    await tester.pumpAndSettle();
    expect(ctrl.calls.last, 'unblockArtist');
    expect(ctrl.payloads.last, {'id': 'a1'});
    expect(find.text('No blocked artists'), findsOneWidget);

    await tester.tap(find.text('Unblock all songs'));
    await tester.pumpAndSettle();
    expect(ctrl.calls.last, 'unblockArtist');
    await tester.tap(find.text('Unblock all'));
    await tester.pumpAndSettle();
    expect(ctrl.calls.last, 'unblockAllSongs');
    expect(find.text('No blocked songs'), findsOneWidget);
  });

  testWidgets('reports a failed action', (tester) async {
    await _pump(tester, fail: true);
    expect(find.text('Storage action failed'), findsOneWidget);
  });
}
