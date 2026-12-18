class Song {
  const Song({
    this.id = '',
    this.key = -1,
    this.title = '',
    this.artist = '',
    this.art = '',
    this.album = '',
    this.state = '',
    this.artistId = '',
    this.artistLinks = const {},
    this.albumId = '',
    this.bytes = 0,
    this.seconds = 0,
    this.year = 0,
    this.listeningMs = 0,
    this.addedAt = 0,
    this.trackNumber = 0,

    this.cannotDownload = false,
    this.liked = false,
  });

  final String id;
  final int key;
  final String title;
  final String artist;
  final String art;
  final String album;
  final String state;
  final String artistId;
  final Map<String, String> artistLinks;
  final String albumId;
  final int bytes;
  final int seconds;
  final int year;
  final int listeningMs;
  final int addedAt;
  final int trackNumber;

  final bool cannotDownload;
  final bool liked;

  factory Song.fromJson(Map<String, dynamic> j, {int? fallbackKey}) {
    return Song(
      id: (j['id'] ?? '').toString(),
      key: (j['key'] is num) ? (j['key'] as num).toInt() : (fallbackKey ?? -1),
      title: (j['title'] ?? '').toString(),
      artist: (j['artist'] ?? '').toString(),
      art: (j['art'] ?? '').toString(),
      album: (j['album'] ?? '').toString(),
      state: (j['state'] ?? '').toString(),
      artistId: (j['artistId'] ?? '').toString(),
      artistLinks:
          (j['artistLinks'] as Map?)?.cast<String, String>() ?? const {},
      albumId: (j['albumId'] ?? '').toString(),
      bytes: (j['bytes'] as num?)?.toInt() ?? 0,
      seconds: (j['seconds'] is num) ? (j['seconds'] as num).toInt() : 0,
      year: (j['year'] as num?)?.toInt() ?? 0,
      listeningMs: (j['listeningMs'] as num?)?.toInt() ?? 0,
      addedAt: (j['addedAt'] as num?)?.toInt() ?? 0,
      trackNumber: (j['trackNumber'] as num?)?.toInt() ?? 0,
      cannotDownload: j['cannotDownload'] == true,
      liked: j['liked'] == true,
    );
  }
}

class PlaylistInfo {
  const PlaylistInfo({
    required this.index,
    this.id = '',
    this.title = '',
    this.art = '',
    this.count = 0,
    this.editable = true,
  });

  final int index;
  final String id;
  final String title;
  final String art;
  final int count;
  final bool editable;

  factory PlaylistInfo.fromJson(Map<String, dynamic> j, int index) {
    return PlaylistInfo(
      index: index,
      id: (j['id'] ?? '').toString(),
      title: (j['title'] ?? '').toString(),
      art: (j['art'] ?? '').toString(),
      count: (j['count'] is num) ? (j['count'] as num).toInt() : 0,
      editable: j['editable'] != false,
    );
  }
}

class LyricLine {
  final String translation;
  const LyricLine({
    this.translation = '',
    this.words = const [],
    required this.index,
    required this.timeMs,
    required this.text,
  });

  final List<({int start, int end, int from, int to})> words;
  final int index;
  final int timeMs;
  final String text;

  factory LyricLine.fromJson(Map<String, dynamic> j, int index) {
    final text = (j['text'] ?? '').toString();
    final words = <({int start, int end, int from, int to})>[];
    var cursor = 0;
    for (final word in (j['words'] as List? ?? const []).whereType<Map>()) {
      final token = (word['text'] as String? ?? '').trim();
      final from = text.indexOf(token, cursor);
      if (from < 0 || token.isEmpty) continue;
      cursor = from + token.length;
      words.add((
        start: word['time'] as int,
        end: word['end'] as int,
        from: from,
        to: cursor,
      ));
    }
    return LyricLine(
      translation: j['translation'] as String? ?? '',
      words: words,
      index: index,
      timeMs: (j['time'] is num) ? (j['time'] as num).toInt() : -1,
      text: text,
    );
  }
}

class CardItem {
  const CardItem({
    this.id = '',
    this.title = '',
    this.artist = '',
    this.art = '',
    this.kind = '',
    this.key = -1,
  });

  final String id;
  final String title;
  final String artist;
  final String art;
  final String kind;
  final int key;

  factory CardItem.fromJson(Map<String, dynamic> j) {
    return CardItem(
      id: (j['id'] ?? '').toString(),
      title: (j['title'] ?? '').toString(),
      artist: (j['artist'] ?? '').toString(),
      art: (j['art'] ?? '').toString(),
      kind: (j['kind'] ?? '').toString(),
      key: (j['key'] is num) ? (j['key'] as num).toInt() : -1,
    );
  }
}

class Shelf {
  const Shelf({
    this.style = '',
    this.action = '',
    this.destination = '',
    this.title = '',
    this.items = const [],
  });

  final String style;
  final String action;
  final String destination;
  final String title;
  final List<CardItem> items;

  factory Shelf.fromJson(Map<String, dynamic> j) {
    final raw = j['items'];
    final items = raw is List
        ? raw.whereType<Map<String, dynamic>>().map(CardItem.fromJson).toList()
        : <CardItem>[];
    return Shelf(
      style: (j['style'] ?? '').toString(),
      action: (j['action'] ?? '').toString(),
      destination: (j['destination'] ?? '').toString(),
      title: j['title'] == 'latest_release'
          ? 'Latest release'
          : (j['title'] ?? '').toString(),
      items: items,
    );
  }
}

class HistoryEntry {
  const HistoryEntry({
    required this.key,
    required this.id,
    required this.title,
    required this.artist,
    required this.album,
    required this.art,
    required this.playedAt,
    required this.seconds,
    this.eventId = 0,
    this.remote = false,
  });

  /// Database id of this listen. Zero means it cannot be edited or deleted.
  final int eventId;

  /// Whether this listen can also be removed from YouTube history.
  final bool remote;
  final int key;
  final String id;
  final String title;
  final String artist;
  final String album;
  final String art;
  final int playedAt;
  final int seconds;

  factory HistoryEntry.fromJson(Map<String, dynamic> j) {
    return HistoryEntry(
      eventId: (j['eventId'] is num) ? (j['eventId'] as num).toInt() : 0,
      remote: j['remote'] == true,
      key: (j['key'] is num) ? (j['key'] as num).toInt() : -1,
      id: (j['id'] ?? '').toString(),
      title: (j['title'] ?? '').toString(),
      artist: (j['artist'] ?? '').toString(),
      album: (j['album'] ?? '').toString(),
      art: (j['art'] ?? '').toString(),
      playedAt: (j['playedAt'] is num) ? (j['playedAt'] as num).toInt() : 0,
      seconds: (j['seconds'] is num) ? (j['seconds'] as num).toInt() : 0,
    );
  }
}

class StatsSong {
  const StatsSong({
    required this.key,
    required this.id,
    required this.title,
    required this.artist,
    required this.art,
    required this.playCount,
    required this.playTimeMs,
  });

  final int key;
  final String id;
  final String title;
  final String artist;
  final String art;
  final int playCount;
  final int playTimeMs;

  factory StatsSong.fromJson(Map<String, dynamic> j) {
    return StatsSong(
      key: (j['key'] is num) ? (j['key'] as num).toInt() : -1,
      id: (j['id'] ?? '').toString(),
      title: (j['title'] ?? '').toString(),
      artist: (j['artist'] ?? '').toString(),
      art: (j['art'] ?? '').toString(),
      playCount: (j['playCount'] is num) ? (j['playCount'] as num).toInt() : 0,
      playTimeMs: (j['playTimeMs'] is num)
          ? (j['playTimeMs'] as num).toInt()
          : 0,
    );
  }
}

class StatsGroup {
  const StatsGroup({
    required this.id,
    required this.title,
    required this.artist,
    required this.art,
    required this.playCount,
  });

  final String id;
  final String title;
  final String artist;
  final String art;
  final int playCount;

  factory StatsGroup.fromJson(Map<String, dynamic> j) {
    return StatsGroup(
      id: (j['id'] ?? '').toString(),
      title: (j['title'] ?? '').toString(),
      artist: (j['artist'] ?? '').toString(),
      art: (j['art'] ?? '').toString(),
      playCount: (j['playCount'] is num) ? (j['playCount'] as num).toInt() : 0,
    );
  }
}

/// One day or hour of listening activity.
class StatsBucket {
  const StatsBucket({required this.label, this.plays = 0});

  final String label;
  final int plays;

  factory StatsBucket.fromJson(Map<String, dynamic> j) => StatsBucket(
    label: (j['label'] ?? '').toString(),
    plays: (j['plays'] is num) ? (j['plays'] as num).toInt() : 0,
  );

  static List<StatsBucket> listFromJson(Object? raw) => raw is List
      ? raw.whereType<Map<String, dynamic>>().map(StatsBucket.fromJson).toList()
      : const [];
}

class StatsData {
  const StatsData({
    this.period = 'week',
    this.plays = 0,
    this.timeMs = 0,
    this.trackCount = 0,
    this.albumCount = 0,
    this.artistCount = 0,
    this.songs = const [],
    this.albums = const [],
    this.artists = const [],
    this.daily = const [],
    this.hourly = const [],
  });

  final List<StatsBucket> daily;
  final List<StatsBucket> hourly;

  final String period;
  final int plays;
  final int timeMs;
  final int trackCount;
  final int albumCount;
  final int artistCount;
  final List<StatsSong> songs;
  final List<StatsGroup> albums;
  final List<StatsGroup> artists;

  factory StatsData.fromJson(Map<String, dynamic> j) {
    return StatsData(
      daily: StatsBucket.listFromJson(j['daily']),
      hourly: StatsBucket.listFromJson(j['hourly']),
      period: (j['period'] ?? 'week').toString(),
      plays: (j['plays'] is num) ? (j['plays'] as num).toInt() : 0,
      timeMs: (j['timeMs'] is num) ? (j['timeMs'] as num).toInt() : 0,
      trackCount: (j['trackCount'] is num)
          ? (j['trackCount'] as num).toInt()
          : 0,
      albumCount: (j['albumCount'] is num)
          ? (j['albumCount'] as num).toInt()
          : 0,
      artistCount: (j['artistCount'] is num)
          ? (j['artistCount'] as num).toInt()
          : 0,
      songs: (j['songs'] is List)
          ? (j['songs'] as List)
                .whereType<Map<String, dynamic>>()
                .map(StatsSong.fromJson)
                .toList()
          : const [],
      albums: (j['albums'] is List)
          ? (j['albums'] as List)
                .whereType<Map<String, dynamic>>()
                .map(StatsGroup.fromJson)
                .toList()
          : const [],
      artists: (j['artists'] is List)
          ? (j['artists'] as List)
                .whereType<Map<String, dynamic>>()
                .map(StatsGroup.fromJson)
                .toList()
          : const [],
    );
  }
}

class PageData {
  const PageData({
    this.details = const {},
    this.description = '',
    this.hasMore = false,
    this.title = '',
    this.subtitle = '',
    this.art = '',
    this.chips = const [],
    this.selected = -1,
    this.shelves = const [],
    this.history = const [],
    this.historyMore = false,
    this.stats,
  });

  final String description;
  final Map<String, dynamic> details;
  final bool hasMore;
  final String title;
  final String subtitle;
  final String art;
  final List<String> chips;
  final int selected;
  final List<Shelf> shelves;
  final List<HistoryEntry> history;
  final bool historyMore;
  final StatsData? stats;

  PageData copyWith({
    Map<String, dynamic>? details,
    String? description,
    bool? hasMore,
    String? title,
    String? subtitle,
    String? art,
    List<String>? chips,
    int? selected,
    List<Shelf>? shelves,
    List<HistoryEntry>? history,
    bool? historyMore,
    StatsData? stats,
  }) {
    return PageData(
      details: details ?? this.details,
      description: description ?? this.description,
      hasMore: hasMore ?? this.hasMore,
      title: title ?? this.title,
      subtitle: subtitle ?? this.subtitle,
      art: art ?? this.art,
      chips: chips ?? this.chips,
      selected: selected ?? this.selected,
      shelves: shelves ?? this.shelves,
      history: history ?? this.history,
      historyMore: historyMore ?? this.historyMore,
      stats: stats ?? this.stats,
    );
  }

  factory PageData.fromJson(Map<String, dynamic> j) {
    return PageData(
      historyMore: j['historyMore'] == true,
      details: j['details'] is Map<String, dynamic>
          ? j['details'] as Map<String, dynamic>
          : const {},
      description: (j['description'] ?? '').toString(),
      hasMore: j['hasMore'] == true,
      title: (j['title'] ?? '').toString(),
      subtitle: (j['subtitle'] ?? '').toString(),
      art: (j['art'] ?? '').toString(),
      chips: (j['chips'] is List)
          ? (j['chips'] as List).map((e) => e.toString()).toList()
          : const [],
      selected: (j['selected'] is num) ? (j['selected'] as num).toInt() : -1,
      shelves: (j['shelves'] is List)
          ? (j['shelves'] as List)
                .whereType<Map<String, dynamic>>()
                .map(Shelf.fromJson)
                .toList()
          : const [],
      history: (j['history'] is List)
          ? (j['history'] as List)
                .whereType<Map<String, dynamic>>()
                .map(HistoryEntry.fromJson)
                .toList()
          : const [],
      stats: j['stats'] is Map<String, dynamic>
          ? StatsData.fromJson(j['stats'] as Map<String, dynamic>)
          : null,
    );
  }
}

String formatClock(int ms) {
  final sec = (ms < 0 ? 0 : ms) ~/ 1000;
  final m = sec ~/ 60;
  final s = sec % 60;
  return '$m:${s.toString().padLeft(2, '0')}';
}

String formatListeningTime(int ms) {
  final totalMin = (ms < 0 ? 0 : ms) ~/ 60000;
  if (totalMin < 60) return '${totalMin}m';
  final h = totalMin ~/ 60;
  final m = totalMin % 60;
  return m == 0 ? '${h}h' : '${h}h ${m}m';
}

String formatStatsDuration(int ms) {
  if (ms <= 0) return '0m';
  if (ms >= 3600000) return formatListeningTime(ms);
  return formatClock(ms);
}

const _weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
const _months = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

String formatLocalDate(int ms) {
  final t = DateTime.fromMillisecondsSinceEpoch(ms).toLocal();
  final wd = _weekdays[t.weekday - 1];
  final dd = t.day.toString().padLeft(2, '0');
  final mon = _months[t.month - 1];
  return '$wd, $dd $mon ${t.year}';
}

String formatLocalDateTime(int ms) {
  final t = DateTime.fromMillisecondsSinceEpoch(ms).toLocal();
  final date = formatLocalDate(ms);
  final hh = t.hour.toString().padLeft(2, '0');
  final mm = t.minute.toString().padLeft(2, '0');
  final ss = t.second.toString().padLeft(2, '0');
  return '$date $hh:$mm:$ss';
}

bool isTrustedArtUrl(String src) {
  final u = Uri.tryParse(src);
  if (u == null || u.scheme != 'https' || u.hasPort || u.userInfo.isNotEmpty) {
    return false;
  }
  final host = u.host.toLowerCase();
  return host.endsWith('.ytimg.com') ||
      host.endsWith('.googleusercontent.com') ||
      host.endsWith('.ggpht.com');
}
