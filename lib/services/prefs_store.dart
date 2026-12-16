import 'dart:convert';
import 'dart:io';

class UserPrefs {
  UserPrefs({
    this.migrateSettings = false,
    this.closeToTray = false,
    this.minimizeToTray = true,
    this.trayToggle = true,
    this.wavySeek = true,
    this.reduceMotion = false,
    this.themeMode = 'system',
    this.dynamicColor = true,
    this.railCollapsed = true,
    this.playlistGrid = false,
    this.libraryTab = 'playlists',
    this.searchHistory = const [],
  });

  bool migrateSettings;
  bool closeToTray;
  bool minimizeToTray;
  bool trayToggle;
  bool wavySeek;
  bool reduceMotion;
  String themeMode;
  bool dynamicColor;
  bool railCollapsed;
  bool playlistGrid;
  String libraryTab;
  List<String> searchHistory;

  factory UserPrefs.fromJson(Map<String, dynamic> j) {
    final mode = (j['themeMode'] ?? 'system').toString();
    return UserPrefs(
      migrateSettings: j['engineSettings'] != true,
      closeToTray: j['closeToTray'] == true,
      minimizeToTray: j['minimizeToTray'] != false,
      trayToggle: j['trayToggle'] != false,
      wavySeek: j['wavySeek'] != false,
      reduceMotion: j['reduceMotion'] == true,
      themeMode: (mode == 'light' || mode == 'dark') ? mode : 'system',
      dynamicColor: j['dynamicColor'] != false,
      railCollapsed: j['railCollapsed'] != false,
      playlistGrid: j['playlistGrid'] == true,
      libraryTab: (j['libraryTab'] ?? 'playlists').toString(),
      searchHistory: (j['searchHistory'] is List)
          ? (j['searchHistory'] as List).map((e) => e.toString()).toList()
          : const [],
    );
  }

  Map<String, dynamic> toJson() => {
    'engineSettings': !migrateSettings,
    'closeToTray': closeToTray,
    'minimizeToTray': minimizeToTray,
    'trayToggle': trayToggle,
    'wavySeek': wavySeek,
    'reduceMotion': reduceMotion,
    'themeMode': themeMode,
    'dynamicColor': dynamicColor,
    'railCollapsed': railCollapsed,
    'playlistGrid': playlistGrid,
    'libraryTab': libraryTab,
    'searchHistory': searchHistory,
  };
}

class PrefsStore {
  static File? _file() {
    if (Platform.isWindows) {
      final appData = Platform.environment['LOCALAPPDATA'];
      if (appData == null || appData.isEmpty) return null;
      return File('$appData\\Metrolist Flutter\\prefs.json');
    }
    final xdg = Platform.environment['XDG_CONFIG_HOME'];
    final home = Platform.environment['HOME'];
    final base = (xdg != null && xdg.isNotEmpty)
        ? xdg
        : (home != null && home.isNotEmpty ? '$home/.config' : null);
    if (base == null) return null;
    return File('$base/metrolist-flutter/prefs.json');
  }

  static UserPrefs load() {
    try {
      final f = _file();
      if (f == null || !f.existsSync()) return UserPrefs();
      final decoded = jsonDecode(f.readAsStringSync());
      if (decoded is Map<String, dynamic>) {
        return UserPrefs.fromJson(decoded);
      }
    } catch (_) {}
    return UserPrefs();
  }

  static void save(UserPrefs prefs) {
    try {
      final f = _file();
      if (f == null) return;
      f.parent.createSync(recursive: true);
      f.writeAsStringSync(
        const JsonEncoder.withIndent('  ').convert(prefs.toJson()),
      );
    } catch (_) {}
  }
}
