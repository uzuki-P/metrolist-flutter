import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:metrolist_flutter/models/models.dart';
import 'package:metrolist_flutter/services/backend_ipc.dart';
import 'package:metrolist_flutter/ui/widgets.dart';

class _Player extends MetrolistController {
  final commands = <String>[];
  @override
  void send(String command) => commands.add(command);
}

void main() {
  testWidgets('choose a credited artist by id', (tester) async {
    final player = _Player();
    addTearDown(player.dispose);
    final song = Song.fromJson({
      'artistId': 'one',
      'artistLinks': {'one': 'First', 'two': 'Second'},
    });
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => openSongArtist(context, player, song),
            child: const Text('Credits'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Credits'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Second'));
    await tester.pumpAndSettle();
    expect(player.route, 'artist two');
  });

  test(
    'timer events only notify the timer and guard live streams and guests',
    () {
      final player = _Player();
      addTearDown(player.dispose);
      var rebuilds = 0;
      player.addListener(() => rebuilds++);
      player.handleEvent({
        'sleepTimer': {'active': true, 'remainingMs': 5000, 'live': true},
      });
      expect(player.sleepTimer.value.remainingMs, 5000);
      player.setSleepTimer(0, fade: true, finish: false);
      player.setSleepTimer(1440, fade: true, finish: false);
      player.setSleepTimer(15, fade: true, finish: false, saveDefault: true);
      player.setSleepTimer(1, fade: false, finish: false);
      player.handleEvent({
        'sleepTimer': {'guest': true, 'active': true},
      });
      player.setSleepTimer(2, fade: true, finish: false);
      player.cancelSleepTimer();
      expect(rebuilds, 0);
      expect(player.commands, [
        'sleepTimer default 15 true false',
        'sleepTimer start 1 false false',
        'sleepTimer cancel',
      ]);
    },
  );

  testWidgets('lyrics tools request the currently playing track', (
    tester,
  ) async {
    final player = _Player()
      ..labels = {'desktopSettings': 'true'}
      ..track = const Song(id: 'example');
    addTearDown(player.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: LyricsToolsButton(ctrl: player)),
      ),
    );
    await tester.tap(find.byTooltip('Lyrics tools'));
    expect(player.commands, ['lyricsTools example']);
  });
}
