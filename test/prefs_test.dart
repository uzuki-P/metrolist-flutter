import 'package:flutter_test/flutter_test.dart';
import 'package:metrolist_flutter/services/prefs_store.dart';

void main() {
  test('Existing preferences inherit v14 Windows tray defaults', () {
    final prefs = UserPrefs.fromJson({'themeMode': 'dark'});
    expect(prefs.closeToTray, isFalse);
    expect(prefs.minimizeToTray, isTrue);
    expect(prefs.trayToggle, isTrue);
    expect(prefs.themeMode, 'dark');
    expect(prefs.migrateSettings, isTrue);
  });

  test('Window behavior and motion preferences survive a restart', () {
    final prefs = UserPrefs(
      closeToTray: true,
      minimizeToTray: false,
      trayToggle: false,
      reduceMotion: true,
      wavySeek: false,
    );
    final saved = UserPrefs.fromJson(prefs.toJson());
    expect(saved.closeToTray, isTrue);
    expect(saved.migrateSettings, isFalse);
    expect(saved.minimizeToTray, isFalse);
    expect(saved.trayToggle, isFalse);
    expect(saved.reduceMotion, isTrue);
    expect(saved.wavySeek, isFalse);
  });
}
