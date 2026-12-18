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
  Future<_Controller> open(WidgetTester t, Map<String, dynamic> prefs) async {
    final c = _Controller()
      ..labels = {'desktopSettings': 'true'}
      ..advanced = prefs;
    addTearDown(c.dispose);
    await t.binding.setSurfaceSize(const Size(1200, 900));
    addTearDown(() => t.binding.setSurfaceSize(null));
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(body: SettingsView(ctrl: c)),
      ),
    );
    await t.enterText(find.byType(TextField), 'translation');
    await t.pumpAndSettle();
    return c;
  }

  Future<void> show(
    WidgetTester t,
    _Controller c,
    Map<String, dynamic> prefs,
  ) async {
    c.advanced = prefs;
    await t.enterText(find.byType(TextField), 'translat');
    await t.pumpAndSettle();
  }

  Future<void> choose(WidgetTester t, Finder current, String value) async {
    await t.ensureVisible(current);
    await t.tap(current);
    await t.pumpAndSettle();
    await t.tap(find.text(value).last);
    await t.pumpAndSettle();
  }

  const languages = [
    {'id': 'en', 'label': 'English'},
    {'id': 'id', 'label': 'Indonesia'},
  ];

  testWidgets('Translation controls send v14 preference values', (t) async {
    final prefs = {
      'lyricsAiTranslationEnabled': false,
      'lyricsAiActivationMode': 'Automatic',
      'lyricsAiTranslationMode': 'Literal',
      'lyricsAiTargetLanguage': 'device',
      'lyricsAiProvider': 'OpenRouter',
      'lyricsAiConfigured': true,
      'lyricsTranslationLanguages': languages,
    };
    final c = await open(t, prefs);
    expect(find.text('Trigger'), findsNothing);
    await t.tap(find.text('Translate lyrics'));
    await show(t, c, {...prefs, 'lyricsAiTranslationEnabled': true});
    await choose(t, find.text('Automatic'), 'Manual');
    await choose(t, find.text('Literal'), 'Transcribed');
    await choose(t, find.text('Device language'), 'Indonesia');
    await choose(t, find.text('OpenRouter'), 'Groq');
    expect(c.commands, [
      'preference lyricsAiTranslationEnabled true',
      'preference lyricsAiActivationMode Manual',
      'preference lyricsAiTranslationMode Transcribed',
      'preference lyricsAiTargetLanguage id',
      'preference lyricsAiProvider Groq',
    ]);
  });

  testWidgets(
    'Direct providers hide mode and credentials, DeepL adds formality',
    (t) async {
      final c = await open(t, {
        'lyricsAiTranslationEnabled': true,
        'lyricsAiProvider': 'Google Translate',
        'lyricsTranslationLanguages': languages,
      });
      expect(find.text('Mode'), findsNothing);
      expect(find.text('Credentials'), findsNothing);
      expect(find.text('Formality'), findsNothing);
      await show(t, c, {
        'lyricsAiTranslationEnabled': true,
        'lyricsAiProvider': 'DeepL',
        'lyricsDeepLFormality': 'default',
        'lyricsAiConfigured': false,
        'lyricsTranslationLanguages': languages,
      });
      expect(find.text('Formality'), findsOneWidget);
      expect(
        find.text('Required. Enter it in Advanced settings'),
        findsOneWidget,
      );
      await choose(t, find.text('Default').last, 'More formal');
      expect(c.commands, ['preference lyricsDeepLFormality prefer_more']);
    },
  );

  testWidgets(
    'Skip languages saves a selection without changing the app locale',
    (t) async {
      final c = await open(t, {
        'lyricsAiTranslationEnabled': true,
        'lyricsAiProvider': 'Google Translate',
        'lyricsTranslationLanguages': languages,
      });
      await t.ensureVisible(find.text('Skip languages'));
      await t.tap(find.text('Skip languages'));
      await t.pumpAndSettle();
      await t.ensureVisible(find.text('English'));
      await t.tap(find.text('English'));
      expect(c.commands, ['preference lyricsAiSkipLanguages en']);
    },
  );

  testWidgets('Secrets and endpoints are not exposed', (t) async {
    await open(t, {
      'lyricsAiTranslationEnabled': true,
      'lyricsAiProvider': 'OpenAI-compatible',
      'lyricsAiApiKey': 'sk-secret',
      'lyricsAiBaseUrl': 'https://example.invalid/v1',
      'lyricsAiSkipLanguages': 'ja',
      'lyricsAiConfigured': true,
    });
    expect(find.textContaining('sk-secret'), findsNothing);
    expect(find.textContaining('example.invalid'), findsNothing);
    expect(find.text('Configured'), findsOneWidget);
  });
}
