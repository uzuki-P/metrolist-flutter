import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:metrolist_flutter/main.dart';
import 'package:metrolist_flutter/models/models.dart';
import 'package:metrolist_flutter/services/backend_ipc.dart';
import 'package:metrolist_flutter/ui/queue_panel.dart';
import 'package:metrolist_flutter/ui/widgets.dart';

class _Controller extends MetrolistController {
  final commands = <String>[];
  @override
  void send(String command) => commands.add(command);
}

void main() {
  testWidgets('Shortcut dialog, player panes, fullscreen and Escape priority', (
    t,
  ) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(1280, 800);
    addTearDown(t.view.reset);
    final ctrl = _Controller()
      ..track = const Song(id: 'one', key: 13, title: 'One')
      ..durationMs = 100000;
    addTearDown(ctrl.dispose);
    const channel = MethodChannel('metrolist/tray');
    final calls = <bool>[];
    final foreground = <int>[];
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'allowForeground') {
        foreground.add(call.arguments as int);
      }
      if (call.method != 'fullscreen') return null;
      calls.add(call.arguments as bool);
      return calls.last;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    await t.pumpWidget(MetrolistApp(ctrl: ctrl));
    Future<void> key(LogicalKeyboardKey k) async {
      await t.sendKeyEvent(k);
      await t.pump();
      await t.pump(const Duration(milliseconds: 600));
      await t.pump();
    }

    for (final k in [LogicalKeyboardKey.slash, LogicalKeyboardKey.backquote]) {
      await t.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await key(k);
      expect(find.text('Keyboard shortcuts'), findsOneWidget);
      await key(k);
      await t.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      expect(find.text('Keyboard shortcuts'), findsNothing);
    }
    await key(LogicalKeyboardKey.numpad7);
    expect(ctrl.commands.last, 'seek 70000');
    await key(LogicalKeyboardKey.keyC);
    expect(ctrl.commands.last, 'preference caption false');
    ctrl.labels = {'enginePid': '123'};
    await key(LogicalKeyboardKey.keyV);
    if (ctrl.supportsTray) expect(foreground, [123]);
    expect(ctrl.commands.last, 'video');
    await key(LogicalKeyboardKey.keyT);
    expect(ctrl.route, 'now_playing');
    await key(LogicalKeyboardKey.keyF);
    await key(LogicalKeyboardKey.keyQ);
    expect(find.byType(QueuePanel), findsOneWidget);
    await key(LogicalKeyboardKey.keyL);
    expect(find.byType(SyncedLyricsList), findsOneWidget);
    await key(LogicalKeyboardKey.escape);
    expect(ctrl.sideSheet, isEmpty);
    expect(ctrl.fullscreen, isTrue);
    await key(LogicalKeyboardKey.escape);
    expect(calls, [true, false]);
    expect(ctrl.route, 'now_playing');
    await key(LogicalKeyboardKey.escape);
    expect(ctrl.route, 'home');
    await t.pumpWidget(const SizedBox.shrink());
  });

  test('Queue commands guard lock and preserve playback on save response', () {
    final ctrl = _Controller()
      ..queueItems = const [Song(id: 'one', key: 123)]
      ..playing = true;
    addTearDown(ctrl.dispose);
    ctrl.clearQueue();
    ctrl.saveQueue('  ');
    expect(ctrl.commands, isEmpty);
    ctrl.saveQueue('  Test playlist  ');
    ctrl.handleEvent({'queueSaved': true});
    expect(ctrl.playing, isTrue);
    expect(ctrl.queueSaveResult.value, isTrue);
    ctrl.queueLocked = false;
    ctrl.clearQueue();
    expect(ctrl.commands, ['queueSave Test playlist', 'queueClear']);
  });
}
