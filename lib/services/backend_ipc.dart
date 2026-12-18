import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart' show mapEquals;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:metrolist_flutter/models/models.dart';
import 'package:metrolist_flutter/services/prefs_store.dart';
import 'package:metrolist_flutter/theme/metrolist_theme.dart';

class SleepTimerState {
  const SleepTimerState({
    this.active = false,
    this.endOfSong = false,
    this.finish = false,
    this.fade = false,
    this.live = false,
    this.guest = false,
    this.defaultFinish = false,
    this.defaultFade = false,
    this.remainingMs = 0,
    this.defaultMinutes = 15,
  });
  final bool active;
  final bool endOfSong;
  final bool finish;
  final bool fade;
  final bool live;
  final bool guest;
  final bool defaultFinish;
  final bool defaultFade;
  final int remainingMs;
  final int defaultMinutes;
  factory SleepTimerState.fromJson(Map<String, dynamic> data) =>
      SleepTimerState(
        active: data['active'] == true,
        endOfSong: data['endOfSong'] == true,
        finish: data['finish'] == true,
        fade: data['fade'] == true,
        live: data['live'] == true,
        guest: data['guest'] == true,
        defaultFinish: data['defaultFinish'] == true,
        defaultFade: data['defaultFade'] == true,
        remainingMs: data['remainingMs'] as int? ?? 0,
        defaultMinutes: (data['defaultMinutes'] as int? ?? 15).clamp(1, 1439),
      );
}

class NavEntry {
  const NavEntry(this.path, this.title);
  final String path;
  final String title;
}

class MetrolistController extends ChangeNotifier {
  MetrolistController() {
    prefs = PrefsStore.load();
    themeMode = prefs.themeMode;
    dynamicColor = prefs.dynamicColor;
    railCollapsed = prefs.railCollapsed;
    libraryTab = prefs.libraryTab;
    searchHistory = List<String>.from(prefs.searchHistory);
  }

  late UserPrefs prefs;

  // Theme
  String themeMode = 'system';
  bool dynamicColor = true;
  ColorScheme lightScheme = ColorScheme.fromSeed(
    seedColor: MetrolistTheme.defaultSeed,
    brightness: Brightness.light,
  );
  ColorScheme darkScheme = ColorScheme.fromSeed(
    seedColor: MetrolistTheme.defaultSeed,
    brightness: Brightness.dark,
  );
  String _lastArtUrl = '';

  // Navigation & UI state
  bool railCollapsed = true;
  String route = 'home';
  String heading = 'Home';
  String libraryTab = 'playlists';
  bool librarySortDesc = false;
  String query = '';
  String playlistQuery = '';
  String get filterQuery =>
      isDetailRoute() || const {'cached', 'uploaded', 'top100'}.contains(route)
      ? playlistQuery
      : query;

  void setPlaylistQuery(String value) {
    playlistQuery = value;
    notifyListeners();
  }

  List<String> searchHistory = [];
  String sideSheet = ''; // '', 'queue', 'lyrics'

  final List<NavEntry> _backStack = [];
  final List<NavEntry> _forwardStack = [];
  bool get canBack => _backStack.isNotEmpty || isPanel(route);
  bool get canForward => _forwardStack.isNotEmpty;
  String _lastMainPath = 'home';
  String _lastMainTitle = 'Home';

  // Backend data
  Map<String, String> labels = {};
  int requestId = 0;
  String status = 'Loading...';
  bool pageLoading = false;
  Timer? _homeRetry;
  int _emptyHomeRetries = 0;
  PageData? page;
  List<Song> songs = [];
  List<Song> downloads = [];
  Map<String, String> downloadStates = {};
  Map<String, int> downloadProgress = {};
  List<PlaylistInfo> playlists = [];
  List<Song> queueItems = [];
  List<LyricLine> lyrics = [];
  List<LyricLine> sheetLyrics = [];
  bool sheetLyricsWaiting = false;
  final activeLyric = ValueNotifier<int>(-1);
  int get activeLyricIndex => activeLyric.value;
  set activeLyricIndex(int value) => activeLyric.value = value;

  // Playback state
  Song track = const Song();
  bool playing = false;
  bool loading = false;
  bool surprisePinned = false;
  bool reconnecting = false;
  bool liked = false;
  bool shuffle = false;
  bool autoplay = false;
  final sleepTimer = ValueNotifier(const SleepTimerState());

  void setSleepTimer(
    int minutes, {
    required bool fade,
    required bool finish,
    bool saveDefault = false,
  }) {
    final timer = sleepTimer.value;
    if (timer.guest || minutes < 0 || minutes > 1439) return;
    if (minutes == 0 && (saveDefault || timer.live)) return;
    final action = saveDefault ? 'default' : 'start';
    send('sleepTimer $action $minutes $fade $finish');
  }

  void cancelSleepTimer() {
    send('sleepTimer cancel');
  }

  bool queueLocked = true;
  bool fullscreen = false;
  final queueRemoval = ValueNotifier<int?>(null);
  final queueSaveResult = ValueNotifier<bool?>(null);

  Future<void> toggleFullscreen() async {
    fullscreen =
        await _tray.invokeMethod<bool>('fullscreen', !fullscreen) ?? fullscreen;
    notifyListeners();
  }

  Future<void> toggleCaption() async {
    showCaption = !showCaption;
    send('preference caption $showCaption');
    notifyListeners();
  }

  void clearQueue() {
    if (!queueLocked && queueItems.isNotEmpty) send('queueClear');
  }

  void saveQueue(String name) {
    if (name.trim().isEmpty || queueItems.isEmpty) return;
    queueSaveResult.value = null;
    send('queueSave ${name.trim()}');
  }

  String repeat = 'OFF';
  double volume = 1.0;
  double _unmutedVolume = 1.0;
  int positionMs = 0;
  int durationMs = 0;
  bool draggingSeek = false;
  final progress = ValueNotifier<double>(0);
  double get seekFraction => progress.value;
  set seekFraction(double value) => progress.value = value;
  Map<String, dynamic>? _lastPlaybackState;
  String error = '';

  // Account
  bool signedIn = false;
  bool signing = false;
  Map<String, dynamic> advanced = const {};
  bool archiveBusy = false;
  String? archiveMessage;

  void transferArchive(String path, {required bool restore}) {
    if (archiveBusy ||
        path.trim().isEmpty ||
        path.contains(RegExp(r'[\r\n]'))) {
      return;
    }
    archiveBusy = true;
    archiveMessage = restore ? 'Checking backup…' : 'Creating backup…';
    send('${restore ? "restoreFile" : "backupFile"} $path');
    notifyListeners();
  }

  bool authFailed = false;
  String account = '';
  String authStatus = '';

  bool get supportsInteractiveAuth => Platform.isWindows;

  bool get hasActiveDownloads => downloads.any(
    (d) =>
        d.state.isNotEmpty &&
        d.state != 'DOWNLOADED' &&
        d.state != 'FAILED' &&
        d.state != 'NOT_DOWNLOADED',
  );

  String get activeStatsPeriod {
    if (route.startsWith('stats ')) {
      final p = route.substring('stats '.length).trim();
      if (p.isNotEmpty) return p;
    }
    return page?.stats?.period ?? 'week';
  }

  Song? get firstPlayableVisibleSong {
    final list = visibleSongs;
    if (list.isEmpty) return null;
    if (route == 'downloads') {
      for (final s in list) {
        if (s.state == 'DOWNLOADED') return s;
      }
      return null;
    }
    return list.first;
  }

  bool _connected = false;
  bool get connected => _connected;
  StreamSubscription<String>? _stdinSub;

  String label(String key, [String fallback = '']) {
    final v = labels[key];
    return (v != null && v.isNotEmpty)
        ? v
        : (fallback.isNotEmpty ? fallback : key);
  }

  bool isPanel(String p) =>
      p == 'lyrics' || p == 'queue' || p == 'now_playing' || p == 'settings';

  bool isLibraryRoute([String? p]) {
    final r = p ?? route;
    return r == 'playlists' ||
        r == 'library' ||
        r == 'liked' ||
        r == 'downloads' ||
        r == 'library_all' ||
        r == 'library_albums' ||
        r == 'library_artists';
  }

  bool isShelfRoute([String? p]) {
    final r = p ?? route;
    final mode = r.split(' ').first;
    return mode == 'home' ||
        mode == 'browse' ||
        mode == 'artist' ||
        mode == 'search' ||
        mode == 'library_all' ||
        mode == 'library_albums' ||
        mode == 'library_artists';
  }

  bool isDetailRoute([String? p]) {
    final r = p ?? route;
    final mode = r.split(' ').first;
    return mode == 'playlist' || mode == 'album' || mode == 'remote';
  }

  bool movingSong = false;

  PlaylistInfo? get editablePlaylist => playlists
      .where(
        (p) => p.editable && p.id.isNotEmpty && route == 'playlist ${p.index}',
      )
      .firstOrNull;

  void movePlaylistSong(int from, int insertion) {
    final playlist = editablePlaylist;
    if (playlist == null ||
        playlistEditLock ||
        movingSong ||
        playlistQuery.trim().isNotEmpty ||
        from < 0 ||
        from >= songs.length ||
        insertion < 0 ||
        insertion > songs.length) {
      return;
    }
    final to = insertion > from ? insertion - 1 : insertion;
    if (from == to) return;
    movingSong = true;
    final reordered = List<Song>.of(songs);
    reordered.insert(to, reordered.removeAt(from));
    songs = reordered;
    send('playlistMove $requestId $from $to ${playlist.id}');
    notifyListeners();
  }

  List<Song>? _visibleSongsCache;
  List<Song>? _visibleSongsBase;
  int _visibleSongsBaseLength = -1;
  String _visibleSongsRoute = '';
  String _visibleSongsQuery = '';
  bool _visibleSongsSortDesc = false;

  List<Song> get visibleSongs {
    final base = route == 'downloads' ? downloads : songs;
    if (_visibleSongsCache != null &&
        identical(base, _visibleSongsBase) &&
        base.length == _visibleSongsBaseLength &&
        route == _visibleSongsRoute &&
        filterQuery == _visibleSongsQuery &&
        librarySortDesc == _visibleSongsSortDesc) {
      return _visibleSongsCache!;
    }
    final q = filterQuery.trim().toLowerCase();
    final List<Song> list;
    if (route.startsWith('search ') || q.isEmpty) {
      list = List<Song>.from(base);
    } else if (q.contains(' ')) {
      list = [
        for (final t in base)
          if ('${t.title} ${t.artist}'.toLowerCase().contains(q)) t,
      ];
    } else {
      list = [
        for (final t in base)
          if (t.title.toLowerCase().contains(q) ||
              t.artist.toLowerCase().contains(q))
            t,
      ];
    }
    if ((route == 'library' || route == 'liked' || route == 'downloads') &&
        librarySortDesc &&
        list.length > 1) {
      final keyed = [for (final s in list) (s.title.toLowerCase(), s)];
      keyed.sort((a, b) => b.$1.compareTo(a.$1));
      for (var i = 0; i < keyed.length; i++) {
        list[i] = keyed[i].$2;
      }
    }
    _visibleSongsBase = base;
    _visibleSongsBaseLength = base.length;
    _visibleSongsRoute = route;
    _visibleSongsQuery = filterQuery;
    _visibleSongsSortDesc = librarySortDesc;
    _visibleSongsCache = list;
    return list;
  }

  static const _tray = MethodChannel('metrolist/tray');
  bool get supportsTray => Platform.isWindows;
  bool trayAvailable = true;

  Future<void> _configureTray() async {
    final flags =
        (prefs.closeToTray ? 1 : 0) |
        (prefs.minimizeToTray ? 2 : 0) |
        (prefs.trayToggle ? 4 : 0);
    final ready = await _tray.invokeMethod<bool>('configure', flags) ?? false;
    if (trayAvailable != ready && !_disposed) {
      trayAvailable = ready;
      notifyListeners();
    }
  }

  void updateAppearance(void Function(UserPrefs) update, {bool tray = false}) {
    final oldWave = prefs.wavySeek;
    update(prefs);
    if (oldWave != prefs.wavySeek) send('preference wave ${prefs.wavySeek}');
    if (tray) _sendTrayPreferences();
    _savePrefs();
    if (tray && supportsTray) unawaited(_configureTray());
    notifyListeners();
  }

  bool get hasDesktopSettings => labels['desktopSettings'] == 'true';
  bool topPlayer = false, bottomNav = false, floatingSearch = false;
  bool playlistEditLock = true;
  bool swipeToSong = false;
  bool swipeToRemoveSong = false;
  bool hidePlaylistRecommendations = false;
  bool openingRemote = false;

  void setPlaylistEditLock(bool locked) {
    playlistEditLock = locked;
    send('preference playlistEditLock $locked');
    notifyListeners();
  }

  void shareLyrics(String text) {
    if (track.id.isEmpty || text.trim().isEmpty) return;
    send('shareLyrics ${jsonEncode({'id': track.id, 'text': text})}');
  }

  void loadMoreHome() {
    if (pageLoading ||
        route.split(' ').first != 'home' ||
        page?.hasMore != true) {
      return;
    }
    pageLoading = true;
    send('homeMore $requestId');
    notifyListeners();
  }

  Future<void> openEditableRemote() async {
    final id = page?.details['editableRemoteId'];
    if (openingRemote || !route.startsWith('remote ') || id is! String) return;
    final initial = requestId;
    openingRemote = true;
    notifyListeners();
    final reply = await _media(id, 'openEditable');
    openingRemote = false;
    if (_disposed) return;
    if (initial != requestId) {
      notifyListeners();
      return;
    }
    final target = playlists
        .where((p) => p.id == reply['stored'] && p.editable)
        .firstOrNull;
    if (target != null) {
      open('playlist ${target.index}', target.title);
    } else {
      status =
          'Could not open this playlist for editing. Check your account and try again.';
      notifyListeners();
    }
  }

  Future<List<Song>> playlistRecommendations() async {
    final p = editablePlaylist;
    if (p == null || hidePlaylistRecommendations) return const [];
    final initial = requestId;
    final items = (await _media(p.id, 'recommendations'))['choices'];
    if (initial != requestId || items is! List) return const [];
    return items.whereType<Map<String, dynamic>>().map(Song.fromJson).toList();
  }

  void insertRecommendation(Song song) {
    final p = editablePlaylist;
    if (p == null || songs.any((s) => s.id == song.id)) return;
    send(
      'playlistInsert $requestId ${p.id} ${jsonEncode({'recommended': true, 'song': song.id})}',
    );
  }

  bool showTop = true, showCached = true, showUploaded = true;
  bool multiline = false, showLiked = true, showDownloads = true;
  bool focusStartupSearch = false, neutralLyrics = false, captionTop = false;
  TextAlign captionAlign = TextAlign.center;
  double density = 1, queueWidth = 360, lyricsWidth = 360;
  String? fontFamily;
  String _fontKey = '';
  bool taskbarProgress = false;
  (String, int, bool, bool)? _lastProgress;
  bool pauseSearch = false;

  void _publishProgress() {
    if (!supportsTray) return;
    final duration = durationMs > 0 ? durationMs : track.seconds * 1000;
    final update = switch ((taskbarProgress && track.id.isNotEmpty, duration)) {
      (false, _) => ('clear', 0),
      (_, <= 0) => (loading ? 'loading' : 'clear', 0),
      _ => (
        playing ? 'playing' : 'paused',
        (positionMs * 100 ~/ duration).clamp(0, 100),
      ),
    };
    final snapshot = (update.$1, update.$2, track.id.isNotEmpty, playing);
    if (snapshot == _lastProgress) return;
    _lastProgress = snapshot;
    unawaited(
      _tray.invokeMethod<void>('progress', [
        update.$1,
        update.$2,
        snapshot.$3,
        snapshot.$4,
      ]),
    );
  }

  Future<void> _loadFont(Map<String, dynamic> settings) async {
    final path = settings['fontPath'] as String? ?? '';
    final key = '${settings['font']}-${settings['fontRevision']}';
    if (_fontKey == key) return;
    _fontKey = key;
    fontFamily = null;
    if (path.isEmpty) return;
    try {
      final loader = FontLoader(key);
      for (final style in ['Regular', 'Bold']) {
        final file = File('$path/$style.ttf');
        if (style == 'Bold' && !await file.exists()) continue;
        loader.addFont(
          file.readAsBytes().then((bytes) => ByteData.sublistView(bytes)),
        );
      }
      await loader.load();
      if (!_disposed && key == _fontKey) {
        fontFamily = key;
        notifyListeners();
      }
    } on Exception catch (e) {
      debugPrint('Font unavailable: $e');
    }
  }

  void openStartupTab() {
    final tab = labels['startupTab']?.toLowerCase();
    switch (tab) {
      case 'favorites':
        openLibraryTab('liked');
      case 'library':
        openLibraryTab(libraryTab);
      case 'tracks':
      case 'playlists':
      case 'artists':
      case 'albums':
      case 'downloads':
        openLibraryTab(tab!);
      default:
        focusStartupSearch = tab == 'search';
        open('home', label('home', 'Home'));
    }
  }

  bool hideRecent = false;
  int seekSeconds = 10;
  bool lyricsAutoScroll = true, tapSeek = true, showCaption = true;
  double lyricsScale = 1, lyricsSpacing = 1.3;
  TextAlign lyricsAlign = TextAlign.center;

  Future<void> showDesktopSettings(String kind) =>
      _openEngineWindow('settings $kind');

  Future<void> toggleVideo() => _openEngineWindow('video');

  Future<void> _openEngineWindow(String command) async {
    final pid = int.tryParse(labels['enginePid'] ?? '');
    if (supportsTray && pid != null) {
      await _tray.invokeMethod<void>('allowForeground', pid);
    }
    if (!_disposed) send(command);
  }

  void skipSeconds(int direction) {
    if (durationMs > 0) {
      send(
        'seek ${(positionMs + direction * seekSeconds * 1000).clamp(0, durationMs)}',
      );
    }
  }

  double trackThickness = 5;
  bool pureBlack = false;
  Color _seed = MetrolistTheme.defaultSeed;

  void _sendTrayPreferences() {
    send('preference close ${prefs.closeToTray}');
    send('preference minimize ${prefs.minimizeToTray}');
    send('preference toggle ${prefs.trayToggle}');
  }

  void _syncSettings(Map<String, dynamic> settings) {
    advanced = settings['advanced'] as Map<String, dynamic>? ?? const {};
    final storedWave = prefs.wavySeek;
    final oldTheme = (themeMode, _seed, dynamicColor);
    final trayChanged =
        prefs.closeToTray != settings['close'] ||
        prefs.minimizeToTray != settings['minimize'] ||
        prefs.trayToggle != settings['toggle'];
    prefs.closeToTray = settings['close'] == true;
    prefs.minimizeToTray = settings['minimize'] == true;
    prefs.trayToggle = settings['toggle'] == true;
    if (trayChanged && supportsTray) unawaited(_configureTray());
    density = (settings['density'] as num? ?? 1).toDouble().clamp(0.65, 2);
    topPlayer = settings['topPlayer'] == true;
    bottomNav = settings['bottomNav'] == true;
    floatingSearch = settings['floatingSearch'] == true;
    multiline = settings['multiline'] == true;
    playlistEditLock = settings['playlistEditLock'] != false;
    swipeToSong = settings['swipeToSong'] == true;
    swipeToRemoveSong = settings['swipeToRemoveSong'] == true;
    hidePlaylistRecommendations =
        settings['hidePlaylistRecommendations'] == true;
    showTop = settings['showTop'] != false;
    showCached = settings['showCached'] != false;
    showUploaded = settings['showUploaded'] != false;
    showLiked = settings['showLiked'] != false;
    showDownloads = settings['showDownloads'] != false;
    neutralLyrics = settings['neutralLyrics'] == true;
    captionTop = settings['captionTop'] == true;
    captionAlign = switch (settings['captionPosition']) {
      'LEFT' || 'START' => TextAlign.start,
      'RIGHT' || 'END' => TextAlign.end,
      _ => TextAlign.center,
    };
    queueWidth = (settings['queueWidth'] as num? ?? 360).toDouble();
    lyricsWidth = (settings['lyricsWidth'] as num? ?? 360).toDouble();
    taskbarProgress = settings['taskbar'] == true;
    _publishProgress();
    unawaited(_loadFont(settings));
    pauseSearch = settings['pauseSearch'] == true;
    hideRecent = settings['hideRecent'] == true;
    seekSeconds = settings['seekSeconds'] as int? ?? 10;
    lyricsAutoScroll = settings['autoScroll'] != false;
    tapSeek = settings['tapSeek'] != false;
    showCaption = settings['caption'] != false;
    lyricsScale = ((settings['lyricsSize'] as num? ?? 36) / 36).clamp(
      10 / 36,
      40 / 36,
    );
    lyricsSpacing = (settings['lineSpacing'] as num? ?? 1.3).toDouble().clamp(
      0.8,
      3,
    );
    lyricsAlign = switch (settings['lyricsPosition']) {
      'LEFT' || 'START' => TextAlign.start,
      'RIGHT' || 'END' => TextAlign.end,
      _ => TextAlign.center,
    };
    pureBlack = settings['theme'] == 'PURE_BLACK';
    themeMode = switch (settings['theme']) {
      'LIGHT' => 'light',
      'DARK' || 'PURE_BLACK' => 'dark',
      _ => 'system',
    };
    prefs.wavySeek = const [
      'SQUIGGLY',
      'WAVY',
      'LINEAR_WAVY',
    ].contains(settings['slider']);
    trackThickness = settings['slider'] == 'SLIM'
        ? 2
        : (settings['thickness'] as num).toDouble().clamp(2, 10);
    final seed = settings['seed'] as int;
    _seed = settings['material'] == true || seed == 0
        ? MetrolistTheme.defaultSeed
        : Color(seed);
    final useDynamic = settings['dynamic'] == true;
    final waveChanged = prefs.wavySeek != storedWave;
    if (!prefs.migrateSettings &&
        !trayChanged &&
        !waveChanged &&
        oldTheme == (themeMode, _seed, useDynamic)) {
      notifyListeners();
      return;
    }
    prefs.migrateSettings = false;
    setDynamicColor(useDynamic, fromEngine: true);
  }

  bool _disposed = false;
  void startIpc() {
    if (supportsTray) {
      _tray.setMethodCallHandler((call) async {
        switch (call.method) {
          case 'toggle':
            togglePlay();
          case 'previous':
          case 'next':
            send(call.method);
        }
      });
      unawaited(_configureTray());
    }
    if (Platform.environment['METROLIST_MYGO'] == null ||
        Platform.environment['METROLIST_MYGO']!.isEmpty) {
      status = 'Start via `just dev` or the Metrolist backend launcher.';
      notifyListeners();
      return;
    }
    _connected = true;
    var firstLine = true;
    _stdinSub = stdin
        .transform(utf8.decoder)
        .transform(const LineSplitter())
        .listen(
          (line) {
            if (line.trim().isEmpty) return;
            try {
              final decoded = jsonDecode(line);
              if (decoded is! Map<String, dynamic>) return;
              if (firstLine) {
                firstLine = false;
                labels = decoded.map((k, v) => MapEntry(k, v.toString()));
                openStartupTab();
                if (hasDesktopSettings) {
                  if (prefs.migrateSettings) {
                    send('preference theme $themeMode');
                    send('preference dynamic $dynamicColor');
                    send('preference wave ${prefs.wavySeek}');
                    _sendTrayPreferences();
                  }
                  send('preferencesReady');
                  send('onboarding');
                }
                return;
              }
              _handleEvent(decoded);
            } catch (_) {}
          },
          onDone: () {
            exit(0);
          },
        );
  }

  void send(String command) {
    if (!_connected) return;
    final clean = command.replaceAll(RegExp(r'[\r\n]+'), ' ').trim();
    if (clean.isEmpty) return;
    stdout.writeln(clean);
  }

  void _savePrefs() {
    prefs
      ..themeMode = themeMode
      ..dynamicColor = dynamicColor
      ..railCollapsed = railCollapsed
      ..libraryTab = libraryTab
      ..searchHistory = searchHistory;
    PrefsStore.save(prefs);
  }

  void setThemeMode(String mode) {
    send('preference theme $mode');
    themeMode = mode;
    _savePrefs();
    notifyListeners();
  }

  void setDynamicColor(bool on, {bool fromEngine = false}) {
    if (!fromEngine) send('preference dynamic $on');
    dynamicColor = on;
    _savePrefs();
    if (!on || _lastArtUrl.isEmpty) {
      lightScheme = ColorScheme.fromSeed(
        seedColor: _seed,
        brightness: Brightness.light,
      );
      darkScheme = ColorScheme.fromSeed(
        seedColor: _seed,
        brightness: Brightness.dark,
      );
      notifyListeners();
    } else {
      notifyListeners();
      if (_lastArtUrl.isNotEmpty) _extractThemeFromArt(_lastArtUrl);
    }
  }

  void toggleRail() {
    railCollapsed = !railCollapsed;
    _savePrefs();
    notifyListeners();
  }

  void togglePlaylistGrid() {
    prefs.playlistGrid = !prefs.playlistGrid;
    _savePrefs();
    notifyListeners();
  }

  void toggleLibrarySort() {
    librarySortDesc = !librarySortDesc;
    notifyListeners();
  }

  void setQuery(String q) {
    query = q;
    notifyListeners();
  }

  void submitSearch(String raw) {
    final q = raw.trim().replaceAll(RegExp(r'\s+'), ' ');
    if (q.isEmpty) return;
    if (!pauseSearch) {
      searchHistory = [
        q,
        ...searchHistory.where((e) => e.toLowerCase() != q.toLowerCase()),
      ].take(12).toList();
    }
    _savePrefs();
    open('search -1 $q', q);
    query = q;
    notifyListeners();
  }

  int _candidateId = 0;
  Completer<List<Song>>? _candidates;

  Future<List<Song>> playlistCandidates(String text) {
    final previous = _candidates;
    if (previous != null && !previous.isCompleted) previous.complete(const []);
    final pending = _candidates = Completer<List<Song>>();
    send('playlistCandidates $requestId ${++_candidateId} ${text.trim()}');
    return pending.future.timeout(
      const Duration(seconds: 12),
      onTimeout: () => const [],
    );
  }

  void insertCandidate(Song song, {bool allowDuplicate = false}) {
    final playlist = editablePlaylist;
    if (playlist == null) return;
    final payload = jsonEncode({
      'candidate': _candidateId,
      'song': song.id,
      if (allowDuplicate) 'allowDuplicate': true,
    });
    send('playlistInsert $requestId ${playlist.id} $payload');
  }

  void editPlaylist(String name, String description, {String? cover}) {
    final playlist = editablePlaylist;
    if (playlist == null || name.trim().isEmpty) return;
    final payload = jsonEncode({
      'name': name.trim(),
      'description': description.trim(),
      if (cover != null) 'cover': cover,
    });
    send('playlistEdit $requestId ${playlist.id} $payload');
  }

  final _mediaRequests = <int, Completer<Map<String, dynamic>>>{};
  int _mediaId = 0;

  Future<Map<String, dynamic>> _media(
    String id,
    String action, [
    Map<String, dynamic>? payload,
  ]) async {
    if (!_connected || _disposed || id.isEmpty || id.contains(RegExp(r'\s'))) {
      return const {};
    }
    final serial = ++_mediaId;
    final pending = _mediaRequests[serial] = Completer<Map<String, dynamic>>();
    try {
      send('media $serial $id $action ${jsonEncode(payload ?? const {})}');
      return await pending.future.timeout(
        const Duration(seconds: 25),
        onTimeout: () => const {},
      );
    } finally {
      _mediaRequests.remove(serial);
    }
  }

  String _historyOptions = '{}';

  void filterHistory(String query, String sort, bool ascending) {
    if (route != 'history') return;
    _historyOptions = jsonEncode({
      'query': query,
      'sort': sort,
      'asc': ascending,
    });
    _requestHistory(200);
  }

  void loadMoreHistory() {
    if (route != 'history' || pageLoading || page?.historyMore != true) return;
    _requestHistory(page!.history.length + 200);
  }

  void _requestHistory(int count) {
    pageLoading = true;
    status = '';
    send('view ${++requestId} history $count $_historyOptions');
    notifyListeners();
  }

  Future<bool> changeHistory(
    String action,
    List<int> ids, {
    String title = '',
    String artist = '',
    String album = '',
    bool remote = false,
  }) async {
    if (!const {'edit', 'delete', 'sync', 'pin', 'unpin'}.contains(action)) {
      return false;
    }
    final reply = await _media('history', '${action}History', {
      'ids': ids,
      'title': title,
      'artist': artist,
      'album': album,
      'remote': remote,
    });
    if (reply['success'] != true) return false;
    if (!_disposed && route == 'history') {
      final count = page?.history.length ?? 0;
      _requestHistory(count < 200 ? 200 : count);
    }
    return true;
  }

  Future<Map<String, dynamic>> storageAction(
    String action,
    Map<String, dynamic> data,
  ) => _media('local', 'storage', {'action': action, 'data': data});

  Future<Map<String, dynamic>> libraryIndex(String query) =>
      _media('local', 'libraryIndex', {'query': query});

  Future<bool> setArtistBlocked(
    String id,
    String name,
    String art,
    bool blocked,
  ) async {
    final reply = await _media(
      id,
      blocked ? 'blockArtistCard' : 'unblockArtistCard',
      {'name': name, 'art': art},
    );
    if (reply['success'] != true) return false;
    if (!_disposed) refresh();
    return true;
  }

  Future<Map<String, dynamic>> songFormat(Song song) =>
      _media(song.id, 'format');

  Future<PlaylistInfo?> createPlaylistForPicker(String name) async {
    final reply = await _media('local', 'newPlaylist', {'name': name.trim()});
    return playlists.where((p) => p.id == reply['stored']).firstOrNull;
  }

  Future<Map<String, dynamic>> songState(Song song) => _media(song.id, 'state');

  Future<bool> changeSong(
    Song song,
    String action, [
    Map<String, dynamic>? payload,
  ]) async {
    final original = requestId;
    final reply = await _media(song.id, action, payload);
    if (reply['success'] != true) return false;
    if (!_disposed &&
        original == requestId &&
        (route.startsWith('home') ||
            isLibraryRoute() ||
            action == 'edit' ||
            action == 'refetch' ||
            action == 'resetMetadata' ||
            action.endsWith('Artist'))) {
      refresh();
    }
    return true;
  }

  Future<bool> saveCollection(String id, bool desired) async {
    final original = requestId;
    final reply = await _media(id, desired ? 'save' : 'unsave');
    if (reply['success'] != true) return false;
    if (!_disposed && requestId == original && page?.details['id'] == id) {
      page = page!.copyWith(details: {...page!.details, 'saved': desired});
      notifyListeners();
    }
    return true;
  }

  List<CardItem> searchRecommendations = const [];
  int _suggestionId = 0;
  Completer<List<String>>? _suggestions;

  Future<List<String>> suggestSearch(String query) {
    searchRecommendations = const [];
    final previous = _suggestions;
    if (previous != null && !previous.isCompleted) previous.complete(const []);
    final q = query.trim();
    final id = ++_suggestionId;
    if (q.length < 2) return Future.value(const []);
    final pending = _suggestions = Completer<List<String>>();
    send('suggest $id $q');
    return pending.future.timeout(
      const Duration(seconds: 6),
      onTimeout: () => const [],
    );
  }

  void removeSearchHistory(String query) {
    searchHistory = searchHistory.where((q) => q != query).toList();
    _savePrefs();
    notifyListeners();
  }

  bool get canLoadMoreBrowse =>
      route.startsWith('browse ') && page?.hasMore == true;

  void browseMore() {
    if (pageLoading || !canLoadMoreBrowse) return;
    pageLoading = true;
    send('browseMore $requestId');
    notifyListeners();
  }

  void leaveSearch() {
    while (_backStack.isNotEmpty &&
        _backStack.last.path.startsWith('search ')) {
      _backStack.removeLast();
    }
    if (_backStack.isEmpty) {
      open('home', label('home', 'Home'), fromHistory: true);
    } else {
      goBack();
    }
  }

  void loadMoreSearch() {
    if (pageLoading || !route.startsWith('search ') || page?.hasMore != true) {
      return;
    }
    pageLoading = true;
    send('searchMore $requestId');
    notifyListeners();
  }

  void clearSearchHistory() {
    searchHistory = [];
    _savePrefs();
    notifyListeners();
  }

  void open(String path, String title, {bool fromHistory = false}) {
    _homeRetry?.cancel();
    if (path != 'home' || !fromHistory) _emptyHomeRetries = 0;
    if (isPanel(path) && !fromHistory) {
      if (route == path) {
        path = _lastMainPath;
        title = _lastMainTitle;
      } else if (!isPanel(route)) {
        _lastMainPath = route;
        _lastMainTitle = heading;
      }
    }
    if (!fromHistory && route != path && !isPanel(path) && !isPanel(route)) {
      _backStack.add(NavEntry(route, heading));
      if (_backStack.length > 50) _backStack.removeAt(0);
      _forwardStack.clear();
    }
    if (path == 'history' && route != 'history') _historyOptions = '{}';
    final sameStatsFamily =
        route.startsWith('stats') && path.startsWith('stats');
    final sameHomeFamily =
        (route == 'home' || route.startsWith('home ')) &&
        (path == 'home' || path.startsWith('home '));
    final keepPage = (sameStatsFamily || sameHomeFamily) && page != null;

    movingSong = false;
    requestId++;
    if (keepPage) {
      if (sameHomeFamily) {
        final chipIdx = path.startsWith('home ')
            ? (int.tryParse(path.substring('home '.length).trim()) ?? -1)
            : -1;
        page = page!.copyWith(selected: chipIdx);
      }
    } else {
      page = null;
    }
    songs = [];
    lyrics = [];
    activeLyricIndex = -1;
    query = '';
    playlistQuery = '';
    heading = title;
    route = path;
    final instantRoute =
        path == 'playlists' ||
        path == 'now_playing' ||
        path == 'downloads' ||
        path == 'settings';
    pageLoading = !instantRoute;
    if (instantRoute) {
      status = '';
    } else {
      status = keepPage ? '' : label('loading', 'Loading...');
    }
    notifyListeners();
    if (path != 'settings') {
      if (path == 'history') {
        send('view $requestId history 200 $_historyOptions');
      } else {
        send('view $requestId $path');
      }
    }
  }

  void goBack() {
    if (isPanel(route)) {
      open(_lastMainPath, _lastMainTitle, fromHistory: true);
      return;
    }
    if (_backStack.isEmpty) return;
    _forwardStack.add(NavEntry(route, heading));
    final prev = _backStack.removeLast();
    open(prev.path, prev.title, fromHistory: true);
    if (prev.path.startsWith('search ')) {
      query = prev.title;
      notifyListeners();
    }
  }

  void goForward() {
    if (_forwardStack.isEmpty) return;
    _backStack.add(NavEntry(route, heading));
    final next = _forwardStack.removeLast();
    open(next.path, next.title, fromHistory: true);
    if (next.path.startsWith('search ')) {
      query = next.title;
      notifyListeners();
    }
  }

  void refresh() => open(route, heading, fromHistory: true);

  void openLibraryTab(String tab) {
    libraryTab = tab;
    _savePrefs();
    switch (tab) {
      case 'all':
        open('library_all', 'All');
      case 'playlists':
        open('playlists', label('playlists', 'Playlists'));
      case 'artists':
        open('library_artists', label('artists', 'Artists'));
      case 'albums':
        open('library_albums', label('albums', 'Albums'));
      case 'downloads':
        open('downloads', label('downloads', 'Downloads'));
      case 'liked':
        open('liked', label('liked_songs', 'Liked'));
      default:
        open('library', label('songs', 'Tracks'));
    }
  }

  void toggleSheet(String kind, {bool compact = false}) {
    if (compact && route == kind) {
      goBack();
      return;
    }
    if (sideSheet == kind) {
      sideSheet = '';
      send('sheet none');
    } else {
      sideSheet = kind;
      send('sheet $kind');
    }
    notifyListeners();
  }

  void closeSheet() {
    if (sideSheet.isEmpty) return;
    sideSheet = '';
    send('sheet none');
    notifyListeners();
  }

  void playSong(Song t) {
    if (route == 'downloads') {
      if (t.state == 'DOWNLOADED') send('playDownload ${t.id}');
      return;
    }
    send('play $requestId ${t.key}');
  }

  void playCard(CardItem c) {
    if (c.id.contains('\n') || c.id.contains('\r')) return;
    switch (c.kind) {
      case 'local':
      case 'song':
        if (c.key >= 0) send('play $requestId ${c.key}');
      case 'playlist':
        if (c.id.trim().isNotEmpty) open('remote ${c.id.trim()}', c.title);
      case 'album':
      case 'artist':
      case 'browse':
        if (c.id.trim().isNotEmpty) open('${c.kind} ${c.id.trim()}', c.title);
    }
  }

  void downloadSong(Song t) {
    if (route == 'downloads' || t.cannotDownload || t.key < 0) return;
    send('download $requestId ${t.key}');
  }

  void downloadAll() {
    if (route == 'downloads' || songs.isEmpty) return;
    send('downloadAll $requestId');
  }

  void deleteDownload(String id) {
    if (id.trim().isEmpty) return;
    send('deleteDownload ${id.trim()}');
  }

  void retryDownload(String id) {
    if (id.trim().isEmpty) return;
    send('retryDownload ${id.trim()}');
  }

  void stopDownloads() => send('stopDownloads');

  void createPlaylist(String name) {
    final clean = name.replaceAll(RegExp(r'[\r\n]+'), ' ').trim();
    if (clean.isEmpty) return;
    send('createPlaylist $clean');
  }

  void renamePlaylist(int index, String name) {
    final clean = name.replaceAll(RegExp(r'[\r\n]+'), ' ').trim();
    if (clean.isEmpty) return;
    send('renamePlaylist $index $clean');
  }

  void deletePlaylist(int index) => send('deletePlaylist $index');

  void validateAccount() {
    authFailed = false;
    send('validate');
    notifyListeners();
  }

  void signIn() {
    if (!supportsInteractiveAuth || signing) return;
    authFailed = false;
    send('login');
    notifyListeners();
  }

  void signOut() {
    if (signing) return;
    authFailed = false;
    send('logout');
    notifyListeners();
  }

  void restoreAccount(String path) {
    final clean = path.replaceAll(RegExp(r'[\r\n]+'), '').trim();
    if (clean.isEmpty || signing) return;
    authFailed = false;
    send('restore $clean');
    notifyListeners();
  }

  void selectChip(int i) {
    final idx = (page != null && page!.selected == i) ? -1 : i;
    if (route.startsWith('search ')) {
      final q = heading;
      open('search $idx $q', q);
      query = q;
      notifyListeners();
    } else if (idx < 0) {
      open('home', label('home', 'Home'));
    } else {
      open('home $idx', label('home', 'Home'));
    }
  }

  void togglePlay() {
    if (track.id.isEmpty) {
      final first = firstPlayableVisibleSong;
      if (first != null) playSong(first);
      return;
    }
    send('toggle');
  }

  void toggleMute() {
    if (volume == 0) {
      send('volume $_unmutedVolume');
    } else {
      _unmutedVolume = volume;
      send('volume 0');
    }
  }

  void setVolume(double v) {
    volume = v.clamp(0.0, 1.0);
    send('volume $volume');
    notifyListeners();
  }

  void previewSeekFraction(double f) {
    seekFraction = f.clamp(0.0, 1.0);
  }

  void seekToFraction(double f) {
    seekFraction = f.clamp(0.0, 1.0);
    if (durationMs > 0) {
      send('seek ${(seekFraction * durationMs).round()}');
    }
    notifyListeners();
  }

  @visibleForTesting
  void handleEvent(Map<String, dynamic> event) => _handleEvent(event);

  void _handleEvent(Map<String, dynamic> e) {
    if (e['sleepTimer'] case final Map<String, dynamic> timer) {
      sleepTimer.value = SleepTimerState.fromJson(timer);
      return;
    }
    if (e['requestLogin'] == true) {
      signIn();
      return;
    }
    if (e.containsKey('mediaId')) {
      _mediaRequests.remove(e['mediaId'])?.complete(e);
      return;
    }
    if (e.containsKey('candidateId')) {
      final pending = _candidates;
      if (e['candidateId'] == _candidateId &&
          pending != null &&
          !pending.isCompleted) {
        final rows = e['choices'];
        pending.complete(
          rows is List
              ? rows
                    .whereType<Map<String, dynamic>>()
                    .map(Song.fromJson)
                    .toList()
              : const [],
        );
      }
      return;
    }
    if (e.containsKey('suggestionId')) {
      final pending = _suggestions;
      if (pending != null &&
          !pending.isCompleted &&
          e['suggestionId'] == _suggestionId) {
        final cards = e['recommendations'];
        searchRecommendations = cards is List
            ? cards
                  .whereType<Map<String, dynamic>>()
                  .map(CardItem.fromJson)
                  .toList()
            : const [];
        final items = e['suggestions'];
        pending.complete(
          items is List ? items.whereType<String>().toList() : const [],
        );
      }
      return;
    }
    if (e.containsKey('collectionError')) {
      if (e['request'] == requestId) {
        status = switch (e['collectionError']) {
          'add' => 'Some songs could not be added to the playlist',
          'download' => 'Could not download this collection',
          'removeDownload' => 'Could not remove these downloads',
          _ => 'Could not load playable tracks',
        };
        notifyListeners();
      }
      return;
    }
    if (e['archiveSuccess'] is bool) {
      archiveBusy = false;
      archiveMessage = e['archiveSuccess'] == true
          ? 'Backup saved.'
          : 'Backup operation failed. Check the archive and file permissions.';
      notifyListeners();
      return;
    }
    if (e['queueRemoved'] case final int id) {
      queueRemoval.value = id;
      return;
    }
    if (e['queueSaved'] is bool) {
      queueSaveResult.value = e['queueSaved'] as bool;
      return;
    }
    if (e['settings'] is Map<String, dynamic>) {
      _syncSettings(e['settings'] as Map<String, dynamic>);
      return;
    }
    if (e['settingsArtist'] is String) {
      open("artist ${e['settingsArtist']}", label('artist', 'Artist'));
      return;
    }
    if (e['settingsDownloads'] == true) {
      open('downloads', label('downloads', 'Downloads'));
      return;
    }
    if (e['clearSearch'] == true) {
      clearSearchHistory();
      return;
    }
    if (e['settingsClosed'] == true) {
      if (route == 'home') open('home', heading, fromHistory: true);
      return;
    }
    if (e['raise'] == true) {
      if (supportsTray) unawaited(_tray.invokeMethod<void>('show'));
      return;
    }
    if (e['authFailed'] == true) {
      authFailed = true;
      signing = false;
      notifyListeners();
      return;
    }
    if (e['downloads'] is List) {
      final raw = e['downloads'] as List;
      final list = <Song>[];
      final states = <String, String>{};
      for (var i = 0; i < raw.length; i++) {
        if (raw[i] is Map<String, dynamic>) {
          final s = Song.fromJson(
            raw[i] as Map<String, dynamic>,
            fallbackKey: i,
          );
          list.add(s);
          states[s.id] = s.state;
        }
      }
      downloads = list;
      downloadStates = states;
      notifyListeners();
      return;
    }
    if (e['progress'] is Map) {
      downloadProgress = (e['progress'] as Map).map(
        (k, v) => MapEntry(k.toString(), (v is num) ? v.toInt() : 0),
      );
      notifyListeners();
      return;
    }
    if (e['playlistChanged'] is String) {
      if (e['request'] != requestId) return;
      if (e['moved'] == true) {
        movingSong = false;
        if (e['success'] != true) {
          songs = List.of(songs)..sort((a, b) => a.key.compareTo(b.key));
          status = 'Could not reorder playlist. Refresh and try again.';
          notifyListeners();
        } else {
          // Keep scroll position and artwork while refreshing playback indices.
          send('view ${++requestId} $route');
        }
        return;
      }
      if (e['success'] != true) {
        status =
            'Could not update playlist. Check for duplicates or sign in to edit online playlists.';
        notifyListeners();
      } else if (route.startsWith('playlist ') &&
          playlists.any(
            (p) =>
                p.id == e['playlistChanged'] && route == 'playlist ${p.index}',
          )) {
        refresh();
      }
      return;
    }
    if (e['playlists'] is List) {
      final active = playlists
          .where((p) => route == 'playlist ${p.index}')
          .firstOrNull;
      final raw = e['playlists'] as List;
      playlists = [
        for (var i = 0; i < raw.length; i++)
          if (raw[i] is Map<String, dynamic>)
            PlaylistInfo.fromJson(raw[i] as Map<String, dynamic>, i),
      ];
      if (active != null) {
        final current = playlists.where((p) => p.id == active.id).firstOrNull;
        if (current == null) {
          openLibraryTab('playlists');
          return;
        }
        route = 'playlist ${current.index}';
        heading = current.title;
      }
      notifyListeners();
      return;
    }
    if (e['queue'] is List && e['results'] == null) {
      queueItems = (e['queue'] as List)
          .whereType<Map<String, dynamic>>()
          .map(Song.fromJson)
          .toList();
      notifyListeners();
      return;
    }
    if (e['sheetLines'] is List && e['lines'] == null) {
      final raw = e['sheetLines'] as List;
      sheetLyrics = [
        for (var i = 0; i < raw.length; i++)
          if (raw[i] is Map<String, dynamic>)
            LyricLine.fromJson(raw[i] as Map<String, dynamic>, i),
      ];
      sheetLyricsWaiting = e['waiting'] == true;
      _updateActiveLyric();
      notifyListeners();
      return;
    }
    if (e['failed'] == true || e['results'] != null || e['lines'] != null) {
      var sideUpdated = false;
      if (e['queue'] is List) {
        queueItems = (e['queue'] as List)
            .whereType<Map<String, dynamic>>()
            .map(Song.fromJson)
            .toList();
        sideUpdated = true;
      }
      if (e['sheetLines'] is List) {
        final raw = e['sheetLines'] as List;
        sheetLyrics = [
          for (var i = 0; i < raw.length; i++)
            if (raw[i] is Map<String, dynamic>)
              LyricLine.fromJson(raw[i] as Map<String, dynamic>, i),
        ];
        sheetLyricsWaiting = e['waiting'] == true;
        _updateActiveLyric();
        sideUpdated = true;
      }
      final req = (e['request'] is num) ? (e['request'] as num).toInt() : -1;
      if (req != requestId) {
        if (sideUpdated) notifyListeners();
        return;
      }
      pageLoading = false;
      status = '';
      if (e['failed'] == true) {
        status = label('error_unknown', 'Failed to load');
        notifyListeners();
        return;
      }
      if (e['lines'] is List) {
        final raw = e['lines'] as List;
        lyrics = [
          for (var i = 0; i < raw.length; i++)
            if (raw[i] is Map<String, dynamic>)
              LyricLine.fromJson(raw[i] as Map<String, dynamic>, i),
        ];
        _updateActiveLyric();
        if (e['waiting'] == true) {
          status = label('loading', 'Loading...');
        } else if (lyrics.isEmpty) {
          status = label('lyrics_not_found', 'Lyrics not found');
        }
        notifyListeners();
        return;
      }
      songs = (e['results'] is List)
          ? (e['results'] as List)
                .whereType<Map<String, dynamic>>()
                .map(Song.fromJson)
                .toList()
          : [];
      page = e['page'] is Map<String, dynamic>
          ? PageData.fromJson(e['page'] as Map<String, dynamic>)
          : null;
      if (route == 'home') {
        _homeRetry?.cancel();
        if (page != null &&
            page!.shelves.isEmpty &&
            page!.chips.isEmpty &&
            !page!.hasMore &&
            songs.isEmpty) {
          // The first snapshot can arrive before v14 finishes loading its feed.
          page = null;
          if (_emptyHomeRetries < 2) {
            pageLoading = true;
            status = label('loading', 'Loading...');
            final delay = Duration(seconds: ++_emptyHomeRetries * 2);
            _homeRetry = Timer(delay, refresh);
            notifyListeners();
            return;
          }
        } else {
          _emptyHomeRetries = 0;
        }
      }
      if (isShelfRoute() && (page == null || page!.shelves.isEmpty)) {
        status = label('search_no_results', 'No results');
      } else if (songs.isEmpty &&
          !isShelfRoute() &&
          route != 'history' &&
          !route.startsWith('stats')) {
        status = label('top_playlist_empty', 'No tracks');
      }
      notifyListeners();
      return;
    }

    // Playback state snapshot (guard against unknown auxiliary events)
    if (!e.containsKey('playing') &&
        !e.containsKey('position') &&
        !e.containsKey('authStatus')) {
      return;
    }
    // The engine sends a complete snapshot every 250 ms during playback.
    // Progress and lyric position have their own listeners, including in Now Playing.
    if (_isSamePlaybackSnapshot(e)) {
      _updatePosition(e);
      return;
    }
    _lastPlaybackState = e;
    if (e['track'] is Map<String, dynamic>) {
      track = Song.fromJson(e['track'] as Map<String, dynamic>);
      if (track.art != _lastArtUrl) {
        _lastArtUrl = track.art;
        if (dynamicColor) _extractThemeFromArt(_lastArtUrl);
      }
    } else if (e['track'] == null && track.id.isNotEmpty) {
      track = const Song();
      _lastArtUrl = '';
      if (dynamicColor) {
        lightScheme = ColorScheme.fromSeed(
          seedColor: _seed,
          brightness: Brightness.light,
        );
        darkScheme = ColorScheme.fromSeed(
          seedColor: _seed,
          brightness: Brightness.dark,
        );
      }
    }
    playing = e['playing'] == true;
    loading = e['loading'] == true;
    surprisePinned = e['surprisePinned'] == true;
    reconnecting = e['reconnecting'] == true;
    error = (e['error'] ?? '').toString();
    liked = e['liked'] == true;
    shuffle = e['shuffle'] == true;
    repeat = (e['repeat'] ?? 'OFF').toString();
    queueLocked = e['queueLocked'] != false;
    autoplay = e['autoplay'] == true;
    final oldAuth = authStatus;
    signedIn = e['signedIn'] == true;
    signing = e['signing'] == true;
    if (signedIn || signing) authFailed = false;
    account = (e['account'] ?? '').toString();
    authStatus = (e['authStatus'] ?? '').toString();
    if (oldAuth != authStatus &&
        (authStatus == 'verified' || oldAuth == 'verified') &&
        route.startsWith('home')) {
      open('home', label('home', 'Home'));
    }
    final nextVolume = e['volume'] is num
        ? (e['volume'] as num).toDouble().clamp(0.0, 1.0)
        : null;
    if (nextVolume != null) {
      volume = nextVolume;
    }
    durationMs = (e['duration'] is num) ? (e['duration'] as num).toInt() : 0;
    _updatePosition(e);
    notifyListeners();
  }

  // Each decoded IPC message is a fresh map. Track metadata is flat.
  // Compare the wire fields directly so new fields cannot be silently ignored.
  bool _isSamePlaybackSnapshot(Map<String, dynamic> event) {
    final previous = _lastPlaybackState;
    if (previous == null || event.length != previous.length) return false;
    for (final key in event.keys) {
      if (key == 'position') continue;
      final value = event[key];
      final prior = previous[key];
      if (value == prior && (value != null || previous.containsKey(key))) {
        continue;
      }
      if (key == 'track' &&
          value is Map<String, dynamic> &&
          prior is Map<String, dynamic> &&
          value.length == prior.length &&
          value.keys.every(
            (k) => k == 'artistLinks'
                ? mapEquals(value[k] as Map?, prior[k] as Map?)
                : value[k] == prior[k],
          )) {
        continue;
      }
      return false;
    }
    return true;
  }

  void _updatePosition(Map<String, dynamic> e) {
    positionMs = (e['position'] is num) ? (e['position'] as num).toInt() : 0;
    if (!draggingSeek) {
      seekFraction = durationMs > 0
          ? (positionMs / durationMs).clamp(0.0, 1.0)
          : 0.0;
    }
    _publishProgress();
    _updateActiveLyric();
  }

  void _updateActiveLyric() {
    final src =
        ((sideSheet == 'lyrics' || route == 'now_playing') &&
            sheetLyrics.isNotEmpty)
        ? sheetLyrics
        : lyrics;
    if (src.isEmpty) {
      activeLyricIndex = -1;
      return;
    }
    var idx = -1;
    for (var i = 0; i < src.length; i++) {
      if (src[i].timeMs > positionMs) break;
      if (src[i].timeMs >= 0) idx = i;
    }
    activeLyricIndex = idx;
  }

  Future<void> _extractThemeFromArt(String art) async {
    if (!isTrustedArtUrl(art)) return;
    try {
      final provider = ResizeImage(NetworkImage(art), width: 64, height: 64);
      final light = await ColorScheme.fromImageProvider(
        provider: provider,
        brightness: Brightness.light,
      );
      final dark = await ColorScheme.fromImageProvider(
        provider: provider,
        brightness: Brightness.dark,
      );
      if (art == _lastArtUrl && dynamicColor) {
        lightScheme = light;
        darkScheme = dark;
        notifyListeners();
      }
    } catch (_) {}
  }

  @override
  void dispose() {
    _disposed = true;
    _homeRetry?.cancel();
    for (final pending in _mediaRequests.values) {
      pending.complete(const {});
    }
    _mediaRequests.clear();
    if (supportsTray) _tray.setMethodCallHandler(null);
    final pending = _suggestions;
    if (pending != null && !pending.isCompleted) pending.complete(const []);
    final candidates = _candidates;
    if (candidates != null && !candidates.isCompleted) {
      candidates.complete(const []);
    }
    sleepTimer.dispose();
    queueRemoval.dispose();
    queueSaveResult.dispose();
    activeLyric.dispose();
    progress.dispose();
    _stdinSub?.cancel();
    super.dispose();
  }
}
