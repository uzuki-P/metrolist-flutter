import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:metrolist_flutter/services/backend_ipc.dart';
import 'package:metrolist_flutter/ui/settings_view.dart';

class _Controller extends MetrolistController {
  final commands = <String>[];
  @override
  void send(String command) => commands.add(command);
}

void main() {
  Future<_Controller> open(WidgetTester t, {bool desktop = true}) async {
    final c = _Controller()..labels = {'desktopSettings': '$desktop'};
    addTearDown(c.dispose);
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(body: SettingsView(ctrl: c)),
      ),
    );
    return c;
  }

  Future<void> search(WidgetTester t, String query) async {
    await t.enterText(find.byType(TextField), query);
    await t.pumpAndSettle();
  }

  Future<void> choose(WidgetTester t, Finder current, String value) async {
    await t.ensureVisible(current);
    await t.tap(current);
    await t.pumpAndSettle();
    await t.tap(find.text(value).last);
    await t.pumpAndSettle();
  }

  testWidgets(
    'Advanced audio choices use the shared engine and follow its state',
    (t) async {
      final c = await open(t);
      c.advanced = {'audioQuality': 'AUTO', 'varispeed': false};
      await search(t, 'varispeed');
      await choose(t, find.text('Automatic'), 'High');
      await t.tap(find.text('Varispeed'));
      expect(c.commands, [
        'preference audioQuality HIGH',
        'preference varispeed true',
      ]);
      c.advanced = {'audioQuality': 'HIGH', 'varispeed': true};
      await search(t, 'pitch');
      expect(find.text('High'), findsOneWidget);
      expect(find.text('Pitch'), findsNothing);
    },
  );

  testWidgets('Content filters have one explicit mode and dependent values', (
    t,
  ) async {
    final c = await open(t);
    c.advanced = {'explicitFilter': 'ALL', 'hideShortSongs': true};
    await search(t, 'explicit');
    await choose(t, find.text('Show all'), 'Explicit only');
    expect(find.text('Minimum duration'), findsOneWidget);
    expect(c.commands, ['preference explicitFilter ONLY']);
  });

  testWidgets('Provider order and the empty provider set use v14 values', (
    t,
  ) async {
    final c = await open(t);
    c.advanced = {
      'lyricsProviderOrder': 'LYPRIO,LRCLIB',
      'lyricsEnabledProviders': 'LYPRIO',
    };
    await search(t, 'lrclib');
    await t.tap(find.byTooltip('Move down').first);
    await t.tap(find.byType(Switch).first);
    expect(c.commands, [
      'preference lyricsProviderOrder LRCLIB,LYPRIO',
      'preference lyricsEnabledProviders NONE',
    ]);
  });

  testWidgets('Queue, lyric window and backup settings fit a compact window', (
    t,
  ) async {
    await t.binding.setSurfaceSize(const Size(430, 650));
    addTearDown(() => t.binding.setSurfaceSize(null));
    final c = await open(t);
    c.advanced = {
      'persistentQueue': true,
      'resumeOnOpenMode': 'ASK',
      'floatingLyricsEnabled': true,
    };
    await search(t, 'resume');
    await choose(t, find.text('Ask'), 'Continue');
    await search(t, 'opacity');
    await t.drag(find.text('Show floating lyrics'), const Offset(0, -210));
    await t.pumpAndSettle();
    expect(find.text('45%'), findsOneWidget);
    await t.tap(find.text('Show floating lyrics'));
    await search(t, 'backup');
    expect(find.text('Restore full backup'), findsOneWidget);
    expect(c.commands, [
      'preference resumeOnOpenMode CONTINUE',
      'preference floatingLyricsEnabled false',
    ]);
  });

  test(
    'Full restore and backup are exclusive and preserve spaces in paths',
    () {
      final c = _Controller();
      addTearDown(c.dispose);
      c.transferArchive('file\nrestoreFile other', restore: false);
      c.transferArchive('a b.backup', restore: true);
      c.transferArchive('other', restore: false);
      expect(c.commands, ['restoreFile a b.backup']);
      c.handleEvent({'archiveSuccess': false});
      expect(c.archiveBusy, isFalse);
      expect(c.archiveMessage, contains('failed'));
      c.transferArchive('b c.zip', restore: false);
      c.handleEvent({'archiveSuccess': true});
      expect(c.commands.last, 'backupFile b c.zip');
      expect(c.archiveMessage, 'Backup saved.');
    },
  );

  testWidgets('Search opens both original v14 settings windows', (t) async {
    final c = await open(t);
    await search(t, 'Discord');
    await t.tap(find.text('Integrations'));
    await t.pumpAndSettle();
    await t.tap(find.text('Advanced settings'));
    await t.pumpAndSettle();
    expect(c.commands, ['settings integrations', 'settings desktop']);
  });

  testWidgets('Legacy engines hide desktop actions', (t) async {
    await open(t, desktop: false);
    await search(t, 'account');
    expect(find.text('Integrations'), findsNothing);
    expect(find.text('Advanced settings'), findsNothing);
    expect(find.text('Restore from backup'), findsOneWidget);
  });

  testWidgets('Pure black uses a distinct v14 theme', (t) async {
    final c = await open(t);
    await choose(t, find.text('System'), 'Pure black');
    expect(c.commands, ['preference theme pure_black']);
  });

  testWidgets('Synced lyrics and active captions align independently', (
    t,
  ) async {
    final c = await open(t);
    await search(t, 'alignment');
    await choose(t, find.text('Center').first, 'Left');
    await choose(t, find.text('Center').last, 'Right');
    expect(c.commands, [
      'preference lyricsPosition LEFT',
      'preference captionPosition RIGHT',
    ]);
  });

  testWidgets('Quick settings use v14 preference ranges', (t) async {
    final c = await open(t);
    await search(t, 'line spacing');
    final choices = t
        .widgetList<DropdownButton<num>>(find.byType(DropdownButton<num>))
        .toList();
    expect(choices.first.items!.first.value, 10);
    expect(choices.first.items!.last.value, 40);
    expect(choices.last.items!.last.value, 250);
    choices.last.onChanged!(250);
    await search(t, 'seek interval');
    await choose(t, find.text('10 s'), '25 s');
    expect(c.commands, [
      'preference lineSpacing 2.5',
      'preference seekSeconds 25',
    ]);
  });
}
