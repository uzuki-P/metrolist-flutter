import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:metrolist_flutter/models/models.dart';
import 'package:metrolist_flutter/services/backend_ipc.dart';
import 'package:metrolist_flutter/ui/bottom_player.dart';
import 'package:metrolist_flutter/ui/now_playing_view.dart';
import 'package:metrolist_flutter/ui/queue_panel.dart';
import 'package:metrolist_flutter/ui/sleep_timer_dialog.dart';
import 'package:metrolist_flutter/ui/speed_dialog.dart';

class _Controller extends MetrolistController {
  final calls = <String>[];

  @override
  void setSleepTimer(
    int minutes, {
    required bool fade,
    required bool finish,
    bool saveDefault = false,
  }) => calls.add('$minutes fade=$fade finish=$finish default=$saveDefault');

  @override
  void cancelSleepTimer() => calls.add('cancel');

  @override
  void send(String command) => calls.add(command);
}

SleepTimerState _state({
  bool active = false,
  bool endOfSong = false,
  bool live = false,
  bool guest = false,
  int remainingMs = 0,
}) => SleepTimerState(
  active: active,
  endOfSong: endOfSong,
  finish: false,
  fade: false,
  live: live,
  guest: guest,
  defaultFinish: true,
  defaultFade: false,
  remainingMs: remainingMs,
  defaultMinutes: 75,
);

Future<_Controller> _pump(
  WidgetTester tester,
  Widget Function(_Controller) build, {
  double width = 1280,
  SleepTimerState? state,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = Size(width, 720);
  addTearDown(tester.view.reset);
  final ctrl = _Controller()
    ..track = const Song(id: 'track', title: 'Title', artist: 'Artist');
  ctrl.sleepTimer.value = state ?? _state();
  addTearDown(ctrl.dispose);
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: ListenableBuilder(
          listenable: ctrl,
          builder: (_, _) => build(ctrl),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return ctrl;
}

Future<_Controller> _openDialog(
  WidgetTester tester, {
  double width = 1280,
  SleepTimerState? state,
}) async {
  final ctrl = await _pump(
    tester,
    (c) => Center(child: SleepTimerButton(ctrl: c)),
    width: width,
    state: state,
  );
  await tester.tap(find.byType(SleepTimerButton));
  await tester.pumpAndSettle();
  return ctrl;
}

Future<void> _tapText(WidgetTester tester, String text) async {
  await tester.ensureVisible(find.text(text));
  await tester.tap(find.text(text));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('saves defaults, resets the selection and starts', (
    tester,
  ) async {
    final ctrl = await _openDialog(tester, width: 320);
    expect(find.text('01'), findsOneWidget);
    expect(find.text('15'), findsOneWidget);

    await _tapText(tester, 'Fade out');
    await _tapText(tester, 'Set as default');
    expect(find.text('Saved'), findsOneWidget);
    await _tapText(tester, 'Reset');
    await _tapText(tester, 'Start');

    expect(ctrl.calls, [
      '75 fade=true finish=true default=true',
      '75 fade=false finish=true default=false',
    ]);
    expect(find.byType(SleepTimerDialog), findsNothing);
  });

  testWidgets('end of song sends zero minutes', (tester) async {
    final ctrl = await _openDialog(tester);
    await _tapText(tester, 'End of song');
    expect(ctrl.calls, ['0 fade=false finish=false default=false']);
  });

  testWidgets('live streams cannot wait for the song to end', (tester) async {
    final ctrl = await _openDialog(tester, state: _state(live: true));
    await _tapText(tester, 'End of song');
    expect(ctrl.calls, isEmpty);
    await _tapText(tester, 'Start');
    expect(ctrl.calls, ['75 fade=false finish=false default=false']);
  });

  testWidgets('counts down and cancels an active timer', (tester) async {
    final ctrl = await _openDialog(
      tester,
      state: _state(active: true, remainingMs: 3723000),
    );
    expect(find.text('1:02:03 remaining'), findsOneWidget);
    ctrl.sleepTimer.value = _state(active: true, remainingMs: 59000);
    await tester.pump();
    expect(find.text('00:59 remaining'), findsOneWidget);
    await _tapText(tester, 'Cancel timer');
    expect(ctrl.calls, ['cancel']);
  });

  testWidgets('guests get no entry without a running timer', (tester) async {
    await _pump(
      tester,
      (c) => SleepTimerButton(ctrl: c),
      state: _state(guest: true),
    );
    expect(find.byType(IconButton), findsNothing);
  });

  testWidgets('queue and expanded player open the timer', (tester) async {
    for (final build in <Widget Function(_Controller)>[
      (c) => QueuePanel(ctrl: c),
      (c) => NowPlayingView(ctrl: c, compact: true),
    ]) {
      await _pump(tester, build, width: 360);
      await tester.tap(find.byTooltip('Sleep timer'));
      await tester.pumpAndSettle();
      expect(find.byType(SleepTimerDialog), findsOneWidget);
      await _tapText(tester, 'Cancel');
    }
  });

  for (final width in [360.0, 700.0, 1280.0]) {
    testWidgets('bottom player overflow opens timer and speed at $width', (
      tester,
    ) async {
      final ctrl = await _pump(
        tester,
        (c) => Align(
          alignment: Alignment.bottomCenter,
          child: BottomPlayer(ctrl: c, compact: width < 900),
        ),
        width: width,
      );
      ctrl.advanced = const {'playbackSpeed': 1.25};
      // Any controller change rebuilds the bar with the engine preferences.
      ctrl.sleepTimer.value = _state(active: true, endOfSong: true);
      await tester.pumpAndSettle();
      final more = find.byTooltip(width < 600 ? 'More controls' : 'More');

      await tester.tap(more);
      await tester.pumpAndSettle();
      await _tapText(tester, 'Stops at the end of the song');
      expect(find.byType(SleepTimerDialog), findsOneWidget);
      await _tapText(tester, 'Close');

      await tester.tap(more);
      await tester.pumpAndSettle();
      await _tapText(tester, 'Speed and pitch');
      expect(find.byType(SpeedDialog), findsOneWidget);
      expect(find.text('125%'), findsOneWidget);
      await _tapText(tester, 'Varispeed');
      expect(ctrl.calls, ['preference varispeed true']);
    });
  }
}
