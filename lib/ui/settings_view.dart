import 'package:metrolist_flutter/ui/storage_settings.dart';
import 'package:metrolist_flutter/ui/desktop_shortcuts.dart';
import 'package:file_selector/file_selector.dart';
import 'package:metrolist_flutter/ui/motion.dart';
import 'package:flutter/material.dart';
import 'package:metrolist_flutter/services/backend_ipc.dart';

class SettingsView extends StatefulWidget {
  const SettingsView({super.key, required this.ctrl, this.shortcuts = false});
  final bool shortcuts;
  final MetrolistController ctrl;

  @override
  State<SettingsView> createState() => _SettingsViewState();
}

class _SettingsViewState extends State<SettingsView> {
  late String _section = widget.shortcuts ? 'about' : 'appearance';
  String _query = '';

  static const _groups = {
    'appearance': 'Interface',
    'layout': 'Interface',
    'playback': 'Playback',
    'sound': 'Playback',
    'queue': 'Playback',
    'lyrics': 'Lyrics',
    'floating': 'Lyrics',
    'sources': 'Lyrics',
    'translation': 'Lyrics',
    'content': 'Privacy & security',
    'storage': 'Storage & data',
    'account': 'Storage & data',
    'about': 'Application',
  };

  static const _sections = [
    (
      'appearance',
      Icons.palette_outlined,
      'Appearance',
      'Theme and artwork colors',
    ),
    (
      'layout',
      Icons.dashboard_outlined,
      'Layout and library',
      'Density, navigation, titles, playlists and search',
    ),
    (
      'playback',
      Icons.play_arrow_rounded,
      'Player and audio',
      'Autoplay, shuffle, repeat, queue, seek and taskbar',
    ),
    (
      'sound',
      Icons.tune_rounded,
      'Audio and transitions',
      'Quality, speed, pitch, normalization, silence and crossfade',
    ),
    (
      'queue',
      Icons.queue_music_rounded,
      'Queue behavior',
      'Resume, duplicates, shuffle and playback errors',
    ),
    (
      'lyrics',
      Icons.lyrics_outlined,
      'Lyrics',
      'Text size, spacing, auto-scroll, tap to seek and captions',
    ),
    (
      'floating',
      Icons.subtitles_outlined,
      'Lyric timing and window',
      'Offset, sources and floating lyrics',
    ),
    (
      'sources',
      Icons.playlist_play_rounded,
      'Lyrics providers',
      'Order and enable lyric sources',
    ),
    (
      'translation',
      Icons.translate_rounded,
      'Lyrics translation',
      'Provider, target language, trigger and mode',
    ),
    (
      'content',
      Icons.manage_search_rounded,
      'Content and privacy',
      'Explicit content, short songs, history, cache and downloads',
    ),
    (
      'storage',
      Icons.storage_rounded,
      'Storage',
      'Downloads, cache limits, blocked artists and songs',
    ),
    (
      'account',
      Icons.person_outline_rounded,
      'Account & backup',
      'YouTube session and backup restore',
    ),
    (
      'about',
      Icons.info_outline_rounded,
      'About',
      'Version and keyboard shortcuts',
    ),
  ];

  String _sectionTitle(String id) {
    for (final s in _sections) {
      if (s.$1 == id) return s.$3;
    }
    return 'Settings';
  }

  String _repeatLabel(MetrolistController c) {
    switch (c.repeat) {
      case 'ALL':
        return c.label('repeat_mode_all', 'Repeat all');
      case 'ONE':
        return c.label('repeat_mode_one', 'Repeat one');
      default:
        return c.label('repeat_mode_off', 'Off');
    }
  }

  String _authSubtitle(MetrolistController c) {
    if (c.signing) return 'Signing in...';
    if (c.authFailed) {
      return c.label('error_unknown', 'Authentication failed');
    }
    switch (c.authStatus) {
      case 'checking':
        return 'Verifying YouTube session...';
      case 'verified':
        return 'Session verified';
      case 'unverified':
        return 'Signed in (session could not be verified)';
      case 'expired':
        return c.label(
          'youtube_session_expired_message',
          'YouTube session expired',
        );
      case 'missing':
        return 'Restore a backup archive to sign in';
      default:
        return c.signedIn ? 'Signed in' : 'Signed-out playback';
    }
  }

  Future<void> _archive({required bool restore}) async {
    const backups = XTypeGroup(
      label: 'Metrolist backup',
      extensions: ['zip', 'backup'],
    );
    try {
      final path = restore
          ? (await openFile(acceptedTypeGroups: const [backups]))?.path
          : (await getSaveLocation(
              suggestedName: 'Metrolist.backup',
              acceptedTypeGroups: const [backups],
            ))?.path;
      if (path == null || !mounted) return;
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(
            restore
                ? 'Replace your library and restart?'
                : 'Save a private backup?',
          ),
          content: Text(
            restore
                ? 'Metrolist will replace your library and restore settings from this backup. A backup without an account will sign you out. Create a backup of your current library first.'
                : 'This file can contain account credentials. Keep it private and store it in a secure folder.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(restore ? 'Restore and restart' : 'Save backup'),
            ),
          ],
        ),
      );
      if (confirmed == true && mounted) {
        widget.ctrl.transferArchive(path, restore: restore);
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not open the file picker.')),
        );
      }
    }
  }

  Future<void> _showRestoreDialog(BuildContext context) async {
    try {
      final backup = await openFile(
        acceptedTypeGroups: const [
          XTypeGroup(label: 'Metrolist backup', extensions: ['zip', 'backup']),
        ],
        confirmButtonText: 'Restore',
      );
      if (backup != null && mounted && !widget.ctrl.signing) {
        widget.ctrl.restoreAccount(backup.path);
      }
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not open the file picker.')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.ctrl;
    final cs = Theme.of(context).colorScheme;
    final reducedMotion = MetrolistMotion.isReducedMotion(context);

    final matches = _sections.where((item) {
      if (c.advanced.isEmpty &&
          const {
            'sound',
            'queue',
            'storage',
            'content',
            'floating',
            'sources',
            'translation',
          }.contains(item.$1)) {
        return false;
      }
      final extra = switch (item.$1) {
        'appearance' =>
          'system light dark pure black reduce motion animations wavy seek bar slider ${c.supportsTray ? "tray close minimize window click" : ""}',
        'playback' =>
          'seek interval track thickness lock queue taskbar progress',
        'layout' =>
          'app layout canvas stage display density bottom navigation floating search multiline titles liked songs downloads my top 100 cached uploaded pause search history hide recent searches',
        'lyrics' =>
          'alignment active lyric above artwork neutral colors click to seek line spacing',
        'storage' => 'clear unblock blocked songs artwork images',
        'sources' => 'lyprio betterlyrics lrc.red unison lrclib kugou paxsenix',
        'translation' =>
          'translate translation ai deepl google openrouter gemini anthropic provider target language formality literal transcribed automatic manual',
        'sound' => 'varispeed loudness gapless skip silence',
        'queue' => 'persistent queue legacy shuffle auto skip keep paused',
        'content' =>
          'filter listening offline ai artists video downloads liked collections',
        'floating' =>
          'youtube captions word synced opacity click through controls',
        'account' when c.hasDesktopSettings => 'advanced settings',
        _ => '',
      };
      return '${item.$3} ${item.$4} $extra'.toLowerCase().contains(_query);
    }).toList();
    String groupAt(int i) => _groups[matches[i].$1]!;
    final selected = matches.any((item) => item.$1 == _section)
        ? _section
        : matches.firstOrNull?.$1;
    final close = IconButton(
      tooltip: 'Close settings',
      icon: const Icon(Icons.close_rounded),
      onPressed: () =>
          c.route == 'settings' ? c.goBack() : Navigator.pop(context),
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        final narrow = constraints.maxWidth < 740;
        final search = TextField(
          onChanged: (value) =>
              setState(() => _query = value.trim().toLowerCase()),
          decoration: InputDecoration(
            prefixIcon: const Icon(Icons.search_rounded),
            hintText: 'Search settings',
            filled: true,
            fillColor: cs.surfaceContainerHighest,
            border: const OutlineInputBorder(
              borderSide: BorderSide.none,
              borderRadius: BorderRadius.all(Radius.circular(32)),
            ),
          ),
        );
        return Flex(
          direction: narrow ? Axis.vertical : Axis.horizontal,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (narrow) ...[
              Row(
                children: [
                  Expanded(child: search),
                  close,
                ],
              ),
              SizedBox(
                height: 56,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  children: [
                    for (final item in matches)
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: ChoiceChip(
                          label: Text(item.$3),
                          selected: selected == item.$1,
                          onSelected: (_) => setState(() => _section = item.$1),
                        ),
                      ),
                  ],
                ),
              ),
            ] else ...[
              SizedBox(
                width: (constraints.maxWidth * .32).clamp(256, 320),
                child: Column(
                  children: [
                    search,
                    const SizedBox(height: 16),
                    Expanded(
                      child: ListView(
                        children: [
                          for (var i = 0; i < matches.length; i++) ...[
                            if (i == 0 || groupAt(i) != groupAt(i - 1))
                              Padding(
                                padding: const EdgeInsets.fromLTRB(
                                  16,
                                  16,
                                  12,
                                  10,
                                ),
                                child: Text(
                                  groupAt(i),
                                  style: TextStyle(
                                    color: cs.primary,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              )
                            else
                              const SizedBox(height: 4),
                            _SettingsNavRow(
                              icon: matches[i].$2,
                              title: matches[i].$3,
                              subtitle: matches[i].$4,
                              selected: selected == matches[i].$1,
                              isFirst: i == 0 || groupAt(i) != groupAt(i - 1),
                              isLast:
                                  i == matches.length - 1 ||
                                  groupAt(i) != groupAt(i + 1),
                              onTap: () =>
                                  setState(() => _section = matches[i].$1),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 20),
            ],
            Expanded(
              child: Column(
                children: [
                  if (!narrow)
                    SizedBox(
                      height: 64,
                      child: Row(
                        children: [
                          const SizedBox(width: 30),
                          Expanded(
                            child: Text(
                              selected == null
                                  ? 'Settings'
                                  : _sectionTitle(selected),
                              style: Theme.of(context).textTheme.headlineSmall
                                  ?.copyWith(fontWeight: FontWeight.w600),
                            ),
                          ),
                          close,
                          const SizedBox(width: 8),
                        ],
                      ),
                    ),
                  Expanded(
                    child: Container(
                      padding: const EdgeInsets.fromLTRB(16, 24, 16, 0),
                      decoration: BoxDecoration(
                        color: cs.surfaceContainerLow,
                        borderRadius: BorderRadius.circular(28),
                      ),
                      child: AnimatedSwitcher(
                        duration: reducedMotion
                            ? Duration.zero
                            : MetrolistMotion.defaultEffectsDuration,
                        reverseDuration: reducedMotion
                            ? Duration.zero
                            : const Duration(milliseconds: 100),
                        switchInCurve: MetrolistMotion.emphasizedDecelerate,
                        transitionBuilder: _transition,
                        child: RepaintBoundary(
                          key: ValueKey(selected),
                          child: selected == null
                              ? const Center(
                                  child: Text('No matching settings'),
                                )
                              : _buildSectionBody(context, c, cs, selected),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  static Widget _transition(Widget child, Animation<double> animation) =>
      FadeTransition(
        opacity: animation,
        child: SlideTransition(
          position: Tween(
            begin: const Offset(0, .025),
            end: Offset.zero,
          ).animate(animation),
          child: child,
        ),
      );

  Widget _buildSectionBody(
    BuildContext context,
    MetrolistController c,
    ColorScheme cs,
    String selected,
  ) {
    Widget flag(
      String key,
      String title,
      String description,
      bool value, {
      bool first = false,
      bool last = false,
    }) => _option(
      title,
      description,
      value,
      (v) => c.send('preference $key $v'),
      first: first,
      last: last,
    );
    Widget choice(
      String key,
      String title,
      num value,
      List<num> values,
      String suffix, {
      num divisor = 1,
      bool first = false,
      bool last = false,
    }) {
      final options = {...values, value}.toList()..sort();
      return Padding(
        padding: const EdgeInsets.only(bottom: 4),
        child: _SettingsGroupedRow(
          title: title,
          isFirst: first,
          isLast: last,
          trailing: DropdownButton<num>(
            value: value,
            underline: const SizedBox.shrink(),
            items: [
              for (final v in options)
                DropdownMenuItem(value: v, child: Text('$v$suffix')),
            ],
            onChanged: (v) {
              if (v != null) {
                c.send('preference $key ${divisor == 1 ? v : v / divisor}');
              }
            },
          ),
        ),
      );
    }

    final prefs = c.advanced;
    Widget toggle(
      String key,
      String title,
      String description, {
      bool first = false,
      bool last = false,
    }) => flag(
      key,
      title,
      description,
      prefs[key] == true,
      first: first,
      last: last,
    );

    Widget select(
      String key,
      String title,
      Map<String, String> options, {
      bool first = false,
      bool last = false,
    }) => Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: _SettingsGroupedRow(
        title: title,
        isFirst: first,
        isLast: last,
        trailing: DropdownButton<String>(
          underline: const SizedBox.shrink(),
          value: options.containsKey(prefs[key]) ? prefs[key] as String : null,
          items: [
            for (final entry in options.entries)
              DropdownMenuItem(value: entry.key, child: Text(entry.value)),
          ],
          onChanged: (value) {
            if (value != null) c.send('preference $key $value');
          },
        ),
      ),
    );

    int number(String key, int fallback, [int scale = 1]) =>
        prefs[key] is num ? ((prefs[key] as num) * scale).round() : fallback;

    if (selected == 'sound') {
      return ListView(
        key: const PageStorageKey('sound'),
        children: [
          _groupHeader(cs, 'Sound'),
          select('audioQuality', 'Audio quality', const {
            'AUTO': 'Automatic',
            'LOW': 'Low',
            'HIGH': 'High',
          }, first: true),
          choice(
            'playbackSpeed',
            'Playback speed',
            number('playbackSpeed', 100, 100),
            [for (int i = 50; i <= 200; i += 5) i],
            '%',
            divisor: 100,
          ),
          toggle(
            'varispeed',
            'Varispeed',
            'Change pitch with playback speed',
            last: prefs['varispeed'] == true,
          ),
          if (prefs['varispeed'] != true)
            choice(
              'playbackPitch',
              'Pitch',
              number('playbackPitch', 100, 100),
              [for (int i = 50; i <= 200; i += 5) i],
              '%',
              divisor: 100,
              last: true,
            ),
          _groupHeader(cs, 'Volume'),
          toggle(
            'audioNormalization',
            'Normalize volume',
            'Balance loudness across songs',
            first: true,
            last: prefs['audioNormalization'] != true,
          ),
          if (prefs['audioNormalization'] == true)
            select('loudnessLevel', 'Loudness', const {
              'QUIET': 'Quiet',
              'BALANCED': 'Balanced',
              'LOUD': 'Loud',
              'AGGRESSIVE': 'Aggressive',
            }, last: true),
          _groupHeader(cs, 'Transitions'),
          toggle(
            'skipSilence',
            'Skip silence',
            'Skip quiet gaps in the track',
            first: true,
          ),
          toggle(
            'crossfadeEnabled',
            'Crossfade',
            'Blend consecutive songs',
            last: prefs['crossfadeEnabled'] != true,
          ),
          if (prefs['crossfadeEnabled'] == true) ...[
            choice(
              'crossfadeDuration',
              'Crossfade duration',
              number('crossfadeDuration', 10),
              List.generate(15, (i) => i + 1),
              ' s',
            ),
            toggle(
              'crossfadeGapless',
              'Preserve gapless playback',
              'Skip the fade between consecutive album tracks',
              last: true,
            ),
          ],
        ],
      );
    }
    if (selected == 'queue') {
      return ListView(
        key: const PageStorageKey('queue'),
        children: [
          _groupHeader(cs, 'Playback'),
          toggle(
            'persistentQueue',
            'Remember queue',
            'Keep the current queue between launches',
            first: true,
          ),
          if (prefs['persistentQueue'] == true)
            select('resumeOnOpenMode', 'Resume on open', const {
              'NOTHING': 'Do nothing',
              'CONTINUE': 'Continue',
              'ASK': 'Ask',
            }),
          toggle(
            'keepPausedOnSongChange',
            'Stay paused',
            'Keep playback paused when changing songs',
          ),
          toggle(
            'autoSkipNextOnError',
            'Skip on error',
            'Move to the next song after a playback error',
            last: true,
          ),
          _groupHeader(cs, 'Order'),
          toggle(
            'preventDuplicateTracksInQueue',
            'Prevent duplicates',
            'Avoid adding the same song twice',
            first: true,
          ),
          toggle(
            'persistentShuffleAcrossQueues',
            'Keep shuffle across queues',
            'Apply shuffle when starting another queue',
          ),
          toggle(
            'rememberShuffleAndRepeat',
            'Remember shuffle and repeat',
            'Keep both modes between launches',
          ),
          toggle(
            'useLegacyShuffle',
            'Legacy shuffle',
            'Use the original shuffle algorithm',
            last: true,
          ),
        ],
      );
    }
    if (selected == 'storage') {
      return ListView(
        key: const PageStorageKey('storage'),
        children: [storageSettings(c)],
      );
    }
    if (selected == 'content') {
      return ListView(
        key: const PageStorageKey('content'),
        children: [
          _groupHeader(cs, 'Filters'),
          select('explicitFilter', 'Explicit songs', const {
            'ALL': 'Show all',
            'HIDE': 'Hide explicit',
            'ONLY': 'Explicit only',
          }, first: true),
          toggle(
            'hideShortSongs',
            'Hide short songs',
            'Filter songs shorter than the minimum duration',
          ),
          if (prefs['hideShortSongs'] == true)
            choice(
              'minimumSongDurationSeconds',
              'Minimum duration',
              number('minimumSongDurationSeconds', 30),
              [for (int i = 15; i <= 180; i += 5) i],
              ' s',
            ),
          toggle(
            'hideVideoSongs',
            'Hide video songs',
            'Filter video results from song lists',
          ),
          toggle(
            'hideNonMusicalVideos',
            'Hide non-music videos',
            'Filter videos unrelated to music',
          ),
          toggle(
            'blockAiSlopArtists',
            'Block AI artists',
            'Filter artists on the v14 blocklist',
            last: true,
          ),
          _groupHeader(cs, 'Listening history'),
          toggle(
            'pauseListenHistory',
            'Pause listening history',
            'Stop recording new plays',
            first: true,
          ),
          if (prefs['pauseListenHistory'] != true) ...[
            choice(
              'historyDuration',
              'Minimum listening time',
              number('historyDuration', 30),
              List.generate(56, (i) => i + 5),
              ' s',
            ),
            toggle(
              'queueYouTubeHistoryWhenOffline',
              'Save offline plays',
              'Submit queued plays to YouTube Music when online',
            ),
          ],
          toggle(
            'historyPlaylistsEnabled',
            'History playlists',
            'Group listening history into playlists',
            last: true,
          ),
          _groupHeader(cs, 'Storage'),
          toggle(
            'songCacheEnabled',
            'Cache songs',
            'Reuse locally cached audio',
            first: true,
          ),
          toggle(
            'autoDownloadOnLike',
            'Download liked songs',
            'Download songs when you like them',
          ),
          toggle(
            'autoDownloadSavedCollections',
            'Download saved collections',
            'Download albums and playlists when saved',
            last: true,
          ),
        ],
      );
    }
    if (selected == 'sources') {
      final order = (prefs['lyricsProviderOrder'] as String? ?? '')
          .split(',')
          .where((s) => s.isNotEmpty)
          .toList();
      final enabled = (prefs['lyricsEnabledProviders'] as String? ?? '')
          .split(',')
          .toSet();
      void move(int from, int to) {
        final updated = [...order];
        updated.insert(to, updated.removeAt(from));
        c.send('preference lyricsProviderOrder ${updated.join(",")}');
      }

      return ListView(
        key: const PageStorageKey('sources'),
        children: [
          _groupHeader(cs, 'Provider order'),
          for (final (i, id) in order.indexed)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: _SettingsGroupedRow(
                title:
                    const {
                      'LYPRIO': 'Lyprio',
                      'BETTERLYRICS': 'BetterLyrics',
                      'LRCRED': 'lrc.red',
                      'UNISON': 'Unison',
                      'LRCLIB': 'LRCLIB',
                      'KUGOU': 'KuGou',
                      'PAXSENIX': 'Paxsenix',
                    }[id] ??
                    id,
                isFirst: i == 0,
                isLast: i == order.length - 1,
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      tooltip: 'Move up',
                      onPressed: i == 0 ? null : () => move(i, i - 1),
                      icon: const Icon(Icons.arrow_upward_rounded),
                    ),
                    IconButton(
                      tooltip: 'Move down',
                      onPressed: i == order.length - 1
                          ? null
                          : () => move(i, i + 1),
                      icon: const Icon(Icons.arrow_downward_rounded),
                    ),
                    _expressiveSwitch(
                      value: enabled.contains(id),
                      onChanged: (value) {
                        final next = order
                            .where(
                              (key) =>
                                  key == id ? value : enabled.contains(key),
                            )
                            .join(',');
                        c.send(
                          'preference lyricsEnabledProviders ${next.isEmpty ? "NONE" : next}',
                        );
                      },
                    ),
                  ],
                ),
              ),
            ),
        ],
      );
    }
    if (selected == 'translation') {
      const providers = [
        'OpenRouter',
        'OpenCodeZen',
        'OpenCodeGo',
        'Kilo',
        'Groq',
        'OpenAI',
        'Anthropic',
        'Gemini',
        'XAi',
        'Mistral',
        'Inception',
        'DeepSeek',
        'Perplexity',
        'OpenAI-compatible',
        'Anthropic-compatible',
        'Gemini-compatible',
        'DeepL',
        'DeepL (keyless)',
        'Google Translate',
      ];
      final provider = prefs['lyricsAiProvider'] as String? ?? 'OpenRouter';
      final direct =
          provider == 'DeepL (keyless)' || provider == 'Google Translate';
      final enabled = prefs['lyricsAiTranslationEnabled'] == true;
      final languages = <String, String>{'device': 'Device language'};
      for (final item
          in prefs['lyricsTranslationLanguages'] as List? ?? const []) {
        if (item is Map && item['id'] is String) {
          languages[item['id'] as String] = '${item['label'] ?? item['id']}';
        }
      }
      return ListView(
        key: const PageStorageKey('translation'),
        children: [
          _groupHeader(cs, 'Translation'),
          toggle(
            'lyricsAiTranslationEnabled',
            'Translate lyrics',
            'Translate lyrics with the selected provider',
            first: true,
            last: !enabled,
          ),
          if (enabled) ...[
            select('lyricsAiActivationMode', 'Trigger', const {
              'Automatic': 'Automatic',
              'Manual': 'Manual',
            }),
            if (!direct)
              select('lyricsAiTranslationMode', 'Mode', const {
                'Literal': 'Literal',
                'Transcribed': 'Transcribed',
              }),
            select(
              'lyricsAiTargetLanguage',
              'Target language',
              languages,
              last: true,
            ),
          ],
          _groupHeader(cs, 'Provider'),
          select(
            'lyricsAiProvider',
            'Provider',
            {for (final id in providers) id: id},
            first: true,
            last: provider != 'DeepL',
          ),
          if (provider == 'DeepL')
            select('lyricsDeepLFormality', 'Formality', const {
              'default': 'Default',
              'prefer_more': 'More formal',
              'prefer_less': 'Less formal',
            }, last: true),
          if (!direct)
            _SettingsGroupedRow(
              isFirst: true,
              isLast: true,
              title: 'Credentials',
              subtitle: prefs['lyricsAiConfigured'] == true
                  ? 'Configured'
                  : 'Required. Enter it in Advanced settings',
              trailing: Icon(
                prefs['lyricsAiConfigured'] == true
                    ? Icons.check_circle_outline_rounded
                    : Icons.info_outline_rounded,
              ),
            ),
          _groupHeader(cs, 'Display'),
          toggle(
            'lyricsShowTranslations',
            'Show translations',
            'Display translated lines under the lyrics',
            first: true,
          ),
          toggle(
            'lyricsRomanizationEnabled',
            'Romanization',
            'Show pronunciation in Latin script',
            last: true,
          ),
          if (enabled && languages.length > 1)
            _SkippedLanguages(ctrl: c, languages: languages),
          if (!direct)
            TextButton.icon(
              onPressed: () => c.showDesktopSettings('desktop'),
              icon: const Icon(Icons.open_in_new_rounded),
              label: const Text('Advanced provider settings'),
            ),
        ],
      );
    }

    if (selected == 'floating') {
      return ListView(
        key: const PageStorageKey('floating'),
        children: [
          _groupHeader(cs, 'Timing and sources'),
          choice(
            'globalLyricsOffsetMs',
            'Global lyrics offset',
            number('globalLyricsOffsetMs', 0),
            [for (int i = -10000; i <= 10000; i += 100) i],
            ' ms',
            first: true,
          ),
          toggle(
            'preferWordSyncedLyrics',
            'Prefer word timing',
            'Use word-synced lyrics when available',
          ),
          toggle(
            'lyricsYoutubeCaptionsEnabled',
            'YouTube captions',
            'Include captions as a lyrics source',
            last: true,
          ),
          _groupHeader(cs, 'Floating lyrics'),
          toggle(
            'floatingLyricsEnabled',
            'Show floating lyrics',
            'Open lyrics in a separate window',
            first: true,
            last: prefs['floatingLyricsEnabled'] != true,
          ),
          if (prefs['floatingLyricsEnabled'] == true) ...[
            choice(
              'floatingLyricsTextSize',
              'Text size',
              number('floatingLyricsTextSize', 20),
              List.generate(37, (i) => i + 12),
              ' sp',
            ),
            choice(
              'floatingLyricsBackgroundOpacity',
              'Background opacity',
              number('floatingLyricsBackgroundOpacity', 45, 100),
              [for (int i = 0; i <= 100; i += 5) i],
              '%',
            ),
            select('floatingLyricsWordAnimation', 'Word animation', const {
              'SWEEP': 'Sweep',
              'GLOW': 'Glow',
              'LIFT': 'Lift',
              'NONE': 'None',
            }),
            choice(
              'floatingLyricsActiveLinePosition',
              'Active line position',
              number('floatingLyricsActiveLinePosition', 20, 100),
              [for (int i = 5; i <= 50; i += 5) i],
              '%',
            ),
            choice(
              'floatingLyricsLineSpacing',
              'Line spacing',
              number('floatingLyricsLineSpacing', 14),
              List.generate(41, (i) => i),
              ' dp',
            ),
            choice(
              'floatingLyricsRomanizationTextSize',
              'Romanization size',
              number('floatingLyricsRomanizationTextSize', 11),
              List.generate(23, (i) => i + 8),
              ' sp',
            ),
            choice(
              'floatingLyricsTranslationTextSize',
              'Translation size',
              number('floatingLyricsTranslationTextSize', 13),
              List.generate(23, (i) => i + 8),
              ' sp',
            ),
            toggle(
              'floatingLyricsActiveLineZoom',
              'Enlarge active line',
              'Emphasize the current lyric',
            ),
            toggle(
              'floatingLyricsTextOutline',
              'Outline text',
              'Improve contrast over other windows',
            ),
            toggle(
              'floatingLyricsClickThrough',
              'Click through',
              'Send clicks to the window behind the lyrics',
            ),
            toggle(
              'floatingLyricsAlwaysShowControls',
              'Keep controls visible',
              'Show controls even when the pointer moves away',
            ),
            toggle(
              'floatingLyricsBarAtTop',
              'Controls at top',
              'Place the control bar above the lyrics',
            ),
            toggle(
              'floatingLyricsHideWhenPaused',
              'Hide when paused',
              'Hide the window until playback resumes',
              last: true,
            ),
          ],
        ],
      );
    }

    if (selected == 'layout') {
      return ListView(
        key: const PageStorageKey('layout'),
        children: [
          if (prefs.isNotEmpty)
            select(
              'appLayout',
              'App layout',
              const {'EXPRESS': 'Canvas', 'FOCUSED': 'Stage'},
              first: true,
              last: true,
            ),
          _groupHeader(cs, 'Workspace'),
          choice(
            'density',
            'Display density',
            (c.density * 100).round(),
            [75, 85, 90, 100, 110, 115, 125, 150, 175, 200],
            '%',
            divisor: 100,
            first: true,
          ),
          flag(
            'bottomNav',
            'Bottom navigation',
            'Keep navigation below the player on wide screens',
            c.bottomNav,
          ),
          flag(
            'floatingSearch',
            'Floating search',
            'Use a floating search field',
            c.floatingSearch,
          ),
          flag(
            'multiline',
            'Multiline titles',
            'Allow long song titles to wrap',
            c.multiline,
            last: true,
          ),
          _groupHeader(cs, 'Playlists'),
          flag(
            'playlistEditLock',
            'Lock playlist order',
            'Prevent accidental moves',
            c.playlistEditLock,
            first: true,
          ),
          flag(
            'swipeToSong',
            'Swipe to queue',
            'Swipe left to queue or right to play next',
            c.swipeToSong,
          ),
          flag(
            'swipeToRemoveSong',
            'Swipe to remove',
            'Swipe left to remove in editable playlists',
            c.swipeToRemoveSong,
          ),
          flag(
            'hidePlaylistRecommendations',
            'Hide playlist suggestions',
            'Hide recommended songs in editable playlists',
            c.hidePlaylistRecommendations,
            last: true,
          ),
          _groupHeader(cs, 'Library'),
          flag(
            'showLiked',
            'Liked songs',
            'Show favorites in Playlists',
            c.showLiked,
            first: true,
          ),
          flag(
            'showDownloads',
            'Downloads',
            'Show offline songs in Playlists',
            c.showDownloads,
          ),
          flag(
            'showTop',
            'My Top 100',
            'Show most played songs in Playlists',
            c.showTop,
          ),
          flag(
            'showCached',
            'Cached',
            'Show cached songs in Playlists',
            c.showCached,
          ),
          flag(
            'showUploaded',
            'Uploaded',
            'Show uploaded songs in Playlists',
            c.showUploaded,
            last: true,
          ),
          _groupHeader(cs, 'Search privacy'),
          flag(
            'pauseSearch',
            'Pause search history',
            'Stop saving new searches',
            c.pauseSearch,
            first: true,
          ),
          flag(
            'hideRecent',
            'Hide recent searches',
            'Keep past searches out of suggestions',
            c.hideRecent,
            last: true,
          ),
        ],
      );
    }
    if (selected == 'lyrics') {
      Widget alignment(String key, String title, TextAlign current) => Padding(
        padding: const EdgeInsets.only(bottom: 4),
        child: _SettingsGroupedRow(
          isFirst: false,
          isLast: false,
          title: title,
          trailing: DropdownButton<String>(
            underline: const SizedBox.shrink(),
            value: switch (current) {
              TextAlign.left || TextAlign.start => 'LEFT',
              TextAlign.right || TextAlign.end => 'RIGHT',
              _ => 'CENTER',
            },
            items: const [
              DropdownMenuItem(value: 'LEFT', child: Text('Left')),
              DropdownMenuItem(value: 'CENTER', child: Text('Center')),
              DropdownMenuItem(value: 'RIGHT', child: Text('Right')),
            ],
            onChanged: (v) {
              if (v != null) c.send('preference $key $v');
            },
          ),
        ),
      );

      return ListView(
        key: const PageStorageKey('lyrics'),
        children: [
          _groupHeader(cs, 'Synced lyrics'),
          choice(
            'lyricsSize',
            'Text size',
            (c.lyricsScale * 36).round(),
            [for (var size = 10; size <= 40; size++) size],
            ' sp',
            first: true,
          ),
          choice(
            'lineSpacing',
            'Line spacing',
            (c.lyricsSpacing * 100).round(),
            [for (var percent = 100; percent <= 250; percent += 10) percent],
            '%',
            divisor: 100,
          ),
          alignment('lyricsPosition', 'Lyrics alignment', c.lyricsAlign),
          flag(
            'autoScroll',
            'Auto-scroll',
            'Follow the current lyric',
            c.lyricsAutoScroll,
          ),
          flag('tapSeek', 'Click to seek', 'Jump to a synced line', c.tapSeek),
          flag(
            'neutralLyrics',
            'Neutral colors',
            'Use neutral text for lyrics',
            c.neutralLyrics,
            last: true,
          ),
          _groupHeader(cs, 'Now playing'),
          flag(
            'caption',
            'Show active lyric',
            'Show the current line on the player',
            c.showCaption,
            first: true,
          ),
          alignment(
            'captionPosition',
            'Active lyric alignment',
            c.captionAlign,
          ),
          flag(
            'captionTop',
            'Lyrics above artwork',
            'Move the current line above the cover',
            c.captionTop,
            last: true,
          ),
        ],
      );
    }
    if (selected == 'appearance') {
      return ListView(
        padding: const EdgeInsets.only(bottom: 24),
        children: [
          _groupHeader(cs, 'Theme'),
          _SettingsGroupedRow(
            isFirst: true,
            isLast: false,
            title: 'Theme mode',

            trailing: DropdownButton<String>(
              underline: const SizedBox.shrink(),
              icon: const Icon(Icons.expand_more),
              style: TextStyle(color: cs.primary, fontWeight: FontWeight.w600),
              value: c.pureBlack ? 'pure_black' : c.themeMode,
              items: [
                for (final mode in ['system', 'light', 'dark'])
                  DropdownMenuItem(
                    value: mode,
                    child: Text(mode[0].toUpperCase() + mode.substring(1)),
                  ),
                if (c.hasDesktopSettings || c.pureBlack)
                  const DropdownMenuItem(
                    value: 'pure_black',
                    child: Text('Pure black'),
                  ),
              ],
              onChanged: (mode) {
                if (mode == null) return;
                if (mode == 'pure_black') {
                  c.send('preference theme pure_black');
                } else {
                  c.setThemeMode(mode);
                }
              },
            ),
          ),
          const SizedBox(height: 4),
          _SettingsGroupedRow(
            isFirst: false,
            isLast: true,
            title: 'Colors from song artwork',
            subtitle: 'Use colors from the current artwork when available',
            onTap: () => c.setDynamicColor(!c.dynamicColor),
            trailing: _expressiveSwitch(
              value: c.dynamicColor,
              onChanged: c.setDynamicColor,
            ),
          ),
          const SizedBox(height: 22),
          _groupHeader(cs, 'Motion'),
          _option(
            'Reduce motion',
            'Limit transitions and animated effects',
            c.prefs.reduceMotion,
            (v) => c.updateAppearance((p) => p.reduceMotion = v),
            first: true,
          ),
          _option(
            'Wavy seek bar',
            'Animate the progress line during playback',
            c.prefs.wavySeek,
            (v) => c.updateAppearance((p) => p.wavySeek = v),
            last: true,
          ),
          if (c.supportsTray) ...[
            const SizedBox(height: 22),
            _groupHeader(cs, 'System tray'),
            if (!c.trayAvailable)
              const Text(
                'Tray unavailable. Closing the window will quit the app.',
              ),
            _option(
              'Close to tray',
              'Keep playing when you close the window. Use Quit in the tray menu to exit.',
              c.prefs.closeToTray,
              (v) => c.updateAppearance((p) => p.closeToTray = v, tray: true),
              first: true,
            ),
            _option(
              'Minimize to tray',
              'Hide the taskbar button when minimized',
              c.prefs.minimizeToTray,
              (v) =>
                  c.updateAppearance((p) => p.minimizeToTray = v, tray: true),
            ),
            _option(
              'Toggle window on tray click',
              'Click the tray icon to hide or show Metrolist',
              c.prefs.trayToggle,
              (v) => c.updateAppearance((p) => p.trayToggle = v, tray: true),
              last: true,
            ),
          ],
        ],
      );
    }

    if (selected == 'playback') {
      return ListView(
        padding: const EdgeInsets.only(bottom: 24),
        children: [
          _groupHeader(cs, 'Seek bar'),
          choice(
            'seekSeconds',
            'Seek interval',
            c.seekSeconds,
            [5, 10, 15, 20, 25, 30],
            ' s',
            first: true,
          ),
          choice(
            'thickness',
            'Track thickness',
            c.trackThickness,
            [2, 3, 4, 5, 6, 7, 8, 9, 10],
            ' dp',
            last: !c.supportsTray,
          ),
          if (c.supportsTray)
            flag(
              'taskbar',
              'Taskbar progress',
              'Show track progress on the Windows taskbar',
              c.taskbarProgress,
              last: true,
            ),
          _groupHeader(cs, 'Playback'),
          _SettingsGroupedRow(
            isFirst: true,
            isLast: false,
            title: c.label('auto_load_more', 'Autoplay'),
            subtitle: 'Automatically queue similar tracks at the end',
            onTap: () => c.send('autoplay'),
            trailing: _expressiveSwitch(
              value: c.autoplay,
              onChanged: (_) => c.send('autoplay'),
            ),
          ),
          const SizedBox(height: 4),
          _SettingsGroupedRow(
            isFirst: false,
            isLast: false,
            title: c.label('lock_queue', 'Lock queue'),
            subtitle: 'Prevent accidental queue reordering or removal',
            onTap: () => c.send('queueLock ${!c.queueLocked}'),
            trailing: _expressiveSwitch(
              value: c.queueLocked,
              onChanged: (v) => c.send('queueLock $v'),
            ),
          ),
          const SizedBox(height: 4),
          _SettingsGroupedRow(
            isFirst: false,
            isLast: false,
            title: c.label('shuffle', 'Shuffle'),
            subtitle: 'Randomize playback order in the active queue',
            onTap: () => c.send('shuffle'),
            trailing: _expressiveSwitch(
              value: c.shuffle,
              onChanged: (_) => c.send('shuffle'),
            ),
          ),
          const SizedBox(height: 4),
          _SettingsGroupedRow(
            isFirst: false,
            isLast: true,
            title: c.label('repeat', 'Repeat'),
            subtitle: _repeatLabel(c),
            onTap: () => c.send('repeat'),
            trailing: FilledButton.tonalIcon(
              onPressed: () => c.send('repeat'),
              icon: Icon(
                c.repeat == 'ONE'
                    ? Icons.repeat_one_rounded
                    : Icons.repeat_rounded,
                size: 18,
              ),
              label: Text(_repeatLabel(c)),
            ),
          ),
        ],
      );
    }

    if (selected == 'account') {
      return ListView(
        padding: const EdgeInsets.only(bottom: 24),
        children: [
          if (prefs.isNotEmpty) ...[
            _groupHeader(cs, 'Library and settings'),
            _SettingsGroupedRow(
              isFirst: true,
              isLast: false,
              title: 'Create backup',
              subtitle:
                  'Save your library, preferences and account to a private file',
              trailing: const Icon(Icons.save_alt_rounded),
              onTap: c.archiveBusy ? null : () => _archive(restore: false),
            ),
            const SizedBox(height: 4),
            _SettingsGroupedRow(
              isFirst: false,
              isLast: true,
              title: 'Restore full backup',
              subtitle: 'Replace this library and restart Metrolist',
              trailing: const Icon(Icons.restore_rounded),
              onTap: c.archiveBusy ? null : () => _archive(restore: true),
            ),
            if (c.archiveMessage != null)
              Padding(
                padding: const EdgeInsets.all(12),
                child: Text(c.archiveMessage!),
              ),
          ],
          if (c.hasDesktopSettings) ...[
            _groupHeader(cs, 'Desktop'),
            _SettingsGroupedRow(
              isFirst: true,
              isLast: true,
              title: 'Advanced settings',
              subtitle: 'Open all desktop preferences',
              trailing: const Icon(Icons.open_in_new_rounded),
              onTap: () => c.showDesktopSettings('desktop'),
            ),
            const SizedBox(height: 22),
          ],
          _groupHeader(cs, 'YouTube Music'),
          _SettingsGroupedRow(
            isFirst: true,
            isLast: false,
            title: c.account.isNotEmpty
                ? c.account
                : (c.signedIn ? 'Signed in' : 'Not signed in'),
            subtitle: _authSubtitle(c),
            subtitleColor: (c.authFailed || c.authStatus == 'expired')
                ? cs.error
                : null,
            trailing: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (c.signedIn)
                  FilledButton.tonal(
                    onPressed: c.signing ? null : c.validateAccount,
                    child: const Text('Verify'),
                  ),
                if (c.signedIn)
                  FilledButton.tonal(
                    onPressed: c.signing ? null : c.signOut,
                    child: Text(c.label('logout', 'Sign out')),
                  ),
                if (c.supportsInteractiveAuth && !c.signedIn)
                  FilledButton(
                    onPressed: c.signing ? null : c.signIn,
                    child: Text(c.label('sign_in', 'Sign in')),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 4),
          _SettingsGroupedRow(
            isFirst: false,
            isLast: true,
            title: prefs.isEmpty
                ? 'Restore from backup'
                : 'Import account only',
            subtitle:
                'Import your YouTube Music session without replacing the library',
            onTap: c.signing ? null : () => _showRestoreDialog(context),
            trailing: FilledButton.tonalIcon(
              onPressed: c.signing ? null : () => _showRestoreDialog(context),
              icon: const Icon(Icons.restore_rounded, size: 18),
              label: const Text('Restore'),
            ),
          ),
        ],
      );
    }

    const shortcuts = desktopShortcuts;
    return ListView(
      padding: const EdgeInsets.only(bottom: 24),
      children: [
        _groupHeader(cs, 'Metrolist Flutter'),
        const _SettingsGroupedRow(
          isFirst: true,
          isLast: true,
          title: 'Metrolist Flutter 14.2.37',
          subtitle:
              'Flutter 3.38.10 Material 3 Desktop · Metrolist+ v14 Kotlin IPC backend · GPL-3.0',
        ),
        const SizedBox(height: 18),
        _groupHeader(cs, 'Keyboard Shortcuts'),
        for (var i = 0; i < shortcuts.length; i++) ...[
          _SettingsGroupedRow(
            isFirst: i == 0,
            isLast: i == shortcuts.length - 1,
            title: shortcuts[i].$1,
            trailing: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: cs.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                shortcuts[i].$2,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: cs.onSurfaceVariant,
                ),
              ),
            ),
          ),
          if (i < shortcuts.length - 1) const SizedBox(height: 4),
        ],
      ],
    );
  }

  Widget _option(
    String title,
    String subtitle,
    bool value,
    ValueChanged<bool> change, {
    bool first = false,
    bool last = false,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 4),
    child: _SettingsGroupedRow(
      isFirst: first,
      isLast: last,
      title: title,
      subtitle: subtitle,
      onTap: () => change(!value),
      trailing: _expressiveSwitch(value: value, onChanged: change),
    ),
  );

  Widget _groupHeader(ColorScheme cs, String title) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(6, 0, 6, 10),
      child: Text(
        title,
        style: TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w600,
          color: cs.primary,
        ),
      ),
    );
  }

  Widget _expressiveSwitch({
    required bool value,
    required ValueChanged<bool>? onChanged,
  }) {
    return Switch(
      value: value,
      onChanged: onChanged,
      thumbIcon: WidgetStateProperty.resolveWith<Icon?>(
        (states) => states.contains(WidgetState.selected)
            ? const Icon(Icons.check_rounded, size: 16)
            : const Icon(Icons.close_rounded, size: 16),
      ),
    );
  }
}

/// Expressive grouped navigation row matching v14 SharedSettingsScreen.SettingsNavigationRow.
class _SettingsNavRow extends StatefulWidget {
  const _SettingsNavRow({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.selected,
    required this.isFirst,
    required this.isLast,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final bool selected;
  final bool isFirst;
  final bool isLast;
  final VoidCallback onTap;

  @override
  State<_SettingsNavRow> createState() => _SettingsNavRowState();
}

class _SettingsNavRowState extends State<_SettingsNavRow> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final reducedMotion = MetrolistMotion.isReducedMotion(context);
    final expanded = _pressed || widget.selected;
    final top = (widget.isFirst || expanded) ? 20.0 : 5.0;
    final bottom = (widget.isLast || expanded) ? 20.0 : 5.0;
    final br = BorderRadius.vertical(
      top: Radius.circular(top),
      bottom: Radius.circular(bottom),
    );
    final bg = widget.selected
        ? cs.primaryContainer
        : (_pressed ? cs.surfaceContainerHighest : cs.surfaceContainer);
    final iconColor = widget.selected
        ? cs.onPrimaryContainer
        : cs.onSurfaceVariant;
    final titleColor = widget.selected ? cs.onPrimaryContainer : cs.onSurface;

    return AnimatedContainer(
      duration: reducedMotion
          ? Duration.zero
          : MetrolistMotion.fastSpatialDuration,
      curve: MetrolistMotion.fastSpatialCurve,
      decoration: BoxDecoration(color: bg, borderRadius: br),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: br,
          onHighlightChanged: (v) {
            if (_pressed != v) setState(() => _pressed = v);
          },
          onTap: widget.onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 15),
            child: Row(
              children: [
                Icon(widget.icon, size: 24, color: iconColor),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        widget.title,
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          color: titleColor,
                        ),
                      ),
                      Text(
                        widget.subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13,
                          color: cs.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Expressive grouped setting row matching v14 SharedSettingsScreen.SettingsItemRow
/// + ShapeUtils.segmentedGroupShape.
class _SettingsGroupedRow extends StatefulWidget {
  const _SettingsGroupedRow({
    required this.isFirst,
    required this.isLast,
    required this.title,
    this.subtitle,
    this.subtitleColor,
    this.trailing,
    this.onTap,
  });

  final bool isFirst;
  final bool isLast;
  final String title;
  final String? subtitle;
  final Color? subtitleColor;
  final Widget? trailing;
  final VoidCallback? onTap;

  @override
  State<_SettingsGroupedRow> createState() => _SettingsGroupedRowState();
}

class _SettingsGroupedRowState extends State<_SettingsGroupedRow> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final reducedMotion = MetrolistMotion.isReducedMotion(context);
    final activePress = _pressed && widget.onTap != null;
    final top = (widget.isFirst || activePress) ? 20.0 : 5.0;
    final bottom = (widget.isLast || activePress) ? 20.0 : 5.0;
    final br = BorderRadius.vertical(
      top: Radius.circular(top),
      bottom: Radius.circular(bottom),
    );
    final bg = activePress
        ? cs.surfaceContainerHighest
        : cs.surfaceContainerHigh;

    final content = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  widget.title,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w500,
                    color: cs.onSurface,
                  ),
                ),
                if (widget.subtitle != null && widget.subtitle!.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    widget.subtitle!,
                    style: TextStyle(
                      fontSize: 13,
                      color: widget.subtitleColor ?? cs.onSurfaceVariant,
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (widget.trailing != null) ...[
            const SizedBox(width: 14),
            widget.trailing!,
          ],
        ],
      ),
    );

    return Align(
      alignment: Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 760),
        child: AnimatedContainer(
          duration: reducedMotion
              ? Duration.zero
              : MetrolistMotion.fastSpatialDuration,
          curve: MetrolistMotion.fastSpatialCurve,
          decoration: BoxDecoration(color: bg, borderRadius: br),
          child: widget.onTap != null
              ? Material(
                  color: Colors.transparent,
                  child: InkWell(
                    borderRadius: br,
                    onHighlightChanged: (v) {
                      if (_pressed != v) setState(() => _pressed = v);
                    },
                    onTap: widget.onTap,
                    child: content,
                  ),
                )
              : content,
        ),
      ),
    );
  }
}

class _SkippedLanguages extends StatelessWidget {
  const _SkippedLanguages({required this.ctrl, required this.languages});
  final MetrolistController ctrl;
  final Map<String, String> languages;

  @override
  Widget build(BuildContext context) {
    final skipped = (ctrl.advanced['lyricsAiSkipLanguages'] as String? ?? '')
        .split(',')
        .where((tag) => tag.isNotEmpty)
        .toSet();
    return ExpansionTile(
      title: const Text('Skip languages'),
      subtitle: Text(
        skipped.isEmpty
            ? 'None'
            : skipped.map((tag) => languages[tag] ?? tag).join(', '),
      ),
      children: [
        for (final entry in languages.entries)
          if (entry.key != 'device')
            CheckboxListTile(
              title: Text(entry.value),
              value: skipped.contains(entry.key),
              onChanged: (checked) {
                if (checked == true) {
                  skipped.add(entry.key);
                } else {
                  skipped.remove(entry.key);
                }
                ctrl.send(
                  'preference lyricsAiSkipLanguages ${skipped.isEmpty ? "NONE" : skipped.join(",")}',
                );
              },
            ),
      ],
    );
  }
}
