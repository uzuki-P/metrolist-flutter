import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

/// Orders for library tabs and track lists that the IPC data can back.
enum LibrarySort {
  added('Default order'),
  name('Name'),
  artist('Artist'),
  album('Album'),
  duration('Duration'),
  songCount('Song count');

  const LibrarySort(this.label);
  final String label;
}

typedef SavedSort = ({String sort, bool descending});

/// Sort choices, kept in library.json next to prefs.json.
/// Tests never touch the user's file unless they pass one in.
class LibraryPrefs extends ChangeNotifier {
  LibraryPrefs([this.file]) {
    try {
      final f = file;
      if (f == null || !f.existsSync()) return;
      final json = jsonDecode(f.readAsStringSync()) as Map<String, dynamic>;
      for (final entry in (json['sorts'] as Map<String, dynamic>).entries) {
        final value = entry.value;
        if (value is! Map<String, dynamic>) continue;
        _sorts[entry.key] = (
          sort: value['sort'].toString(),
          descending: value['descending'] == true,
        );
      }
    } catch (_) {}
  }

  static LibraryPrefs instance = LibraryPrefs(defaultFile());

  static File? defaultFile() {
    final env = Platform.environment;
    if (env.containsKey('FLUTTER_TEST')) return null;
    if (Platform.isWindows) {
      final appData = env['LOCALAPPDATA'];
      if (appData == null || appData.isEmpty) return null;
      return File('$appData\\Metrolist Flutter\\library.json');
    }
    final xdg = env['XDG_CONFIG_HOME'];
    final home = env['HOME'];
    final base = (xdg != null && xdg.isNotEmpty)
        ? xdg
        : (home != null && home.isNotEmpty ? '$home/.config' : null);
    return base == null ? null : File('$base/metrolist-flutter/library.json');
  }

  final File? file;
  final Map<String, SavedSort> _sorts = {};

  SavedSort? saved(String key) => _sorts[key];

  void save(String key, String sort, bool descending) {
    _sorts[key] = (sort: sort, descending: descending);
    try {
      file?.parent.createSync(recursive: true);
      file?.writeAsStringSync(
        jsonEncode({
          'sorts': {
            for (final e in _sorts.entries)
              e.key: {'sort': e.value.sort, 'descending': e.value.descending},
          },
        }),
      );
    } catch (_) {}
    notifyListeners();
  }

  /// The sort of a library tab. Collections of names start alphabetical.
  (LibrarySort, bool) tabSort(String tab) {
    final value = _sorts['tab:$tab'];
    final fallback = const {'playlists', 'artists', 'albums'}.contains(tab)
        ? LibrarySort.name
        : LibrarySort.added;
    return (
      LibrarySort.values.asNameMap()[value?.sort] ?? fallback,
      value?.descending ?? false,
    );
  }

  void setTabSort(String tab, LibrarySort sort, bool descending) =>
      save('tab:$tab', sort.name, descending);
}

/// Library tab that a route shows, or null outside the library.
String? libraryTabOfRoute(String route) => const {
  'library_all': 'all',
  'playlists': 'playlists',
  'library_artists': 'artists',
  'library_albums': 'albums',
  'downloads': 'downloads',
  'liked': 'liked',
  'library': 'tracks',
}[route];
