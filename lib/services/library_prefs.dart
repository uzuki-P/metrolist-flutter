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
  songCount('Song count'),
  playCount('Play count'),
  manual('Manual order');

  const LibrarySort(this.label);
  final String label;
}

typedef SavedSort = ({String sort, bool descending});

/// Sort choices, manual order, pins, hidden items and grid size, kept in library.json next to prefs.json.
/// Tests never touch the user's file unless they pass one in.
class LibraryPrefs extends ChangeNotifier {
  LibraryPrefs([this.file]) {
    try {
      final f = file;
      if (f == null || !f.existsSync()) return;
      final json = jsonDecode(f.readAsStringSync()) as Map<String, dynamic>;
      if (json['sorts'] case final Map<String, dynamic> sorts) {
        for (final entry in sorts.entries) {
          final value = entry.value;
          if (value is! Map<String, dynamic>) continue;
          _sorts[entry.key] = (
            sort: value['sort'].toString(),
            descending: value['descending'] == true,
          );
        }
      }
      if (json['order'] case final Map<String, dynamic> order) {
        for (final entry in order.entries) {
          if (entry.value case final List<dynamic> keys) {
            _order[entry.key] = keys.whereType<String>().toList();
          }
        }
      }
      if (json['pinned'] case final List<dynamic> pinned) {
        _pinned.addAll(pinned.whereType<String>());
      }
      if (json['hidden'] case final Map<String, dynamic> hidden) {
        for (final entry in hidden.entries) {
          _hidden[entry.key] = entry.value.toString();
        }
      }
      if (json['gridSize'] case final num size) {
        _gridSize = size.toDouble().clamp(minGridSize, maxGridSize);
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

  final Map<String, List<String>> _order = {};
  final List<String> _pinned = [];
  final Map<String, String> _hidden = {};
  double? _gridSize;

  static const minGridSize = 104.0, maxGridSize = 288.0, gridStep = 24.0;

  /// Stable identity of a library card. IDs can repeat across types.
  static String itemKey(String type, String id) => '$type:$id';

  SavedSort? saved(String key) => _sorts[key];

  void save(String key, String sort, bool descending) {
    _sorts[key] = (sort: sort, descending: descending);
    _changed();
  }

  /// Target card width, or null to fit the window.
  double? get gridSize => _gridSize;

  void setGridSize(double? size) {
    final next = size?.clamp(minGridSize, maxGridSize);
    if (next == _gridSize) return;
    _gridSize = next;
    _changed();
  }

  bool isPinned(String key) => _pinned.contains(key);

  /// Position among pins, or -1.
  int pinIndex(String key) => _pinned.indexOf(key);

  void togglePin(String key) {
    if (!_pinned.remove(key)) _pinned.add(key);
    _changed();
  }

  /// Hidden item keys and the titles to show when restoring them.
  Map<String, String> get hidden => Map.unmodifiable(_hidden);

  bool isHidden(String key) => _hidden.containsKey(key);

  void hide(String key, String title) {
    _hidden[key] = title;
    _changed();
  }

  void restore(String key) {
    if (_hidden.remove(key) != null) _changed();
  }

  List<String> order(String tab) => List.unmodifiable(_order[tab] ?? const []);

  /// Moves [key] to where [target] is. [shown] is the current display order.
  /// Saved keys that are filtered out or hidden keep their places.
  void move(String tab, List<String> shown, String key, String target) {
    final saved = _order[tab] ?? const <String>[];
    final known = saved.toSet();
    final next = [...saved, ...shown.where((k) => !known.contains(k))];
    final from = next.indexOf(key), to = next.indexOf(target);
    if (from < 0 || to < 0 || from == to) return;
    next.insert(to, next.removeAt(from));
    _order[tab] = next;
    _changed();
  }

  void _changed() {
    try {
      file?.parent.createSync(recursive: true);
      file?.writeAsStringSync(
        jsonEncode({
          'sorts': {
            for (final e in _sorts.entries)
              e.key: {'sort': e.value.sort, 'descending': e.value.descending},
          },
          'order': _order,
          'pinned': _pinned,
          'hidden': _hidden,
          if (_gridSize != null) 'gridSize': _gridSize,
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
