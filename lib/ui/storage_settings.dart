import 'package:flutter/material.dart';
import 'package:metrolist_flutter/services/backend_ipc.dart';

Widget storageSettings(MetrolistController ctrl) =>
    StorageSettings(key: const ValueKey('storage-settings'), ctrl: ctrl);

class StorageSettings extends StatefulWidget {
  const StorageSettings({super.key, required this.ctrl});
  final MetrolistController ctrl;

  @override
  State<StorageSettings> createState() => _StorageSettingsState();
}

String formatBytes(num bytes) {
  if (bytes < 1024) return '${bytes.toInt()} B';
  const units = ['KB', 'MB', 'GB', 'TB'];
  var value = bytes / 1024;
  var unit = 0;
  while (value >= 1024 && unit < units.length - 1) {
    value /= 1024;
    unit++;
  }
  final text = value >= 100 || value == value.roundToDouble()
      ? value.toStringAsFixed(0)
      : value.toStringAsFixed(1);
  return '$text ${units[unit]}';
}

class _Cache {
  const _Cache(
    this.target,
    this.title,
    this.bytesKey,
    this.limitKey,
    this.icon,
  );
  final String target;
  final String title;
  final String bytesKey;
  final String? limitKey;
  final IconData icon;
}

const _caches = [
  _Cache(
    'downloads',
    'Downloads',
    'downloadBytes',
    null,
    Icons.download_rounded,
  ),
  _Cache(
    'songs',
    'Song cache',
    'songBytes',
    'songLimitMb',
    Icons.music_note_rounded,
  ),
  _Cache(
    'images',
    'Image cache',
    'imageBytes',
    'imageLimitMb',
    Icons.image_outlined,
  ),
  _Cache(
    'animated',
    'Animated artwork cache',
    'animatedBytes',
    'animatedLimitMb',
    Icons.animation_rounded,
  ),
];

const _limitsMb = [0, 128, 256, 512, 1024, 2048, 4096, 8192, 16384];

class _StorageSettingsState extends State<StorageSettings> {
  Map<String, dynamic> _data = const {};
  bool _loading = true;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _run('overview', const {}, quiet: true);
  }

  Future<void> _run(
    String action,
    Map<String, dynamic> payload, {
    bool quiet = false,
  }) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    Map<String, dynamic> reply = const {};
    try {
      reply = await widget.ctrl.storageAction(action, payload);
    } catch (_) {}
    if (!mounted) return;
    setState(() {
      _busy = false;
      _loading = false;
      if (reply['success'] == true) {
        _data = reply;
      } else if (!quiet || _data.isEmpty) {
        _error = 'Storage action failed';
      }
    });
  }

  Future<bool> _confirm(String title, String message, String label) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(label),
          ),
        ],
      ),
    );
    return ok == true;
  }

  Future<void> _clear(String target, String title) async {
    if (await _confirm(
      'Clear ${title.toLowerCase()}?',
      target == 'downloads'
          ? 'This permanently deletes every downloaded song from this device.'
          : 'Cached data is removed and will be fetched again when needed.',
      'Clear',
    )) {
      await _run('clear', {'target': target});
    }
  }

  Future<void> _limit(_Cache cache, int mb) async {
    final used = (_data[cache.bytesKey] as num?) ?? 0;
    if (mb >= 0 && used > mb * 1024 * 1024) {
      final ok = await _confirm(
        'Reduce ${cache.title.toLowerCase()} limit?',
        '${cache.title} currently uses ${formatBytes(used)}. '
            'Older entries are removed to fit ${_limitLabel(mb)}.',
        'Continue',
      );
      if (!ok) return;
    }
    await _run('setLimit', {'target': cache.target, 'mb': mb});
  }

  Future<void> _unblockAll(String kind, String label) async {
    if (await _confirm(
      'Unblock all $label?',
      'Every blocked $label entry is removed and may appear again.',
      'Unblock all',
    )) {
      await _run(
        kind == 'artists' ? 'unblockAllArtists' : 'unblockAllSongs',
        const {},
      );
    }
  }

  String _limitLabel(num mb) {
    if (mb < 0) return 'Unlimited';
    if (mb == 0) return 'Disabled';
    return formatBytes(mb * 1024 * 1024);
  }

  List<Map<String, dynamic>> _list(String key) => [
    for (final e in (_data[key] as List? ?? const []))
      if (e is Map) Map<String, dynamic>.from(e),
  ];

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final artists = _list('blockedArtists');
    final songs = _list('blockedSongs');

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (_busy || _loading)
          const Padding(
            padding: EdgeInsets.only(bottom: 8),
            child: LinearProgressIndicator(),
          ),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(_error!, style: TextStyle(color: cs.error)),
          ),
        if (_data.isNotEmpty) _summary(cs),
        for (var i = 0; i < _caches.length; i++)
          _row(
            first: i == 0,
            last: i == _caches.length - 1,
            title: _caches[i].title,
            subtitle: _loading ? 'Calculating...' : _cacheSubtitle(_caches[i]),
            icon: _caches[i].icon,
            meter: _data.isEmpty
                ? null
                : _meter(_used(_caches[i]), _capacity(_caches[i])),

            onTap: _busy
                ? null
                : () => _clear(_caches[i].target, _caches[i].title),
            trailing: [
              if (_caches[i].limitKey != null && !_loading)
                _limitMenu(_caches[i]),
              _trash(
                _busy
                    ? null
                    : () => _clear(_caches[i].target, _caches[i].title),
                'Clear ${_caches[i].title.toLowerCase()}',
              ),
            ],
          ),
        if ((_data['directory'] as String?)?.isNotEmpty ?? false) ...[
          const SizedBox(height: 4),
          _row(
            first: true,
            last: true,
            title: 'Download location',
            subtitle: _data['directory'] as String,
            icon: Icons.folder_outlined,
          ),
        ],
        const SizedBox(height: 20),
        _header(cs, 'Blocked artists'),
        if (artists.isEmpty)
          _row(
            first: true,
            last: true,
            title: 'No blocked artists',
            subtitle: _loading ? '' : 'Artists you block are hidden everywhere',
          )
        else ...[
          for (var i = 0; i < artists.length; i++)
            _row(
              first: i == 0,
              title: '${artists[i]['name'] ?? artists[i]['id']}',
              icon: Icons.person_off_outlined,
              trailing: [
                _action(
                  'Unblock',
                  Icons.undo_rounded,
                  _busy
                      ? null
                      : () => _run('unblockArtist', {'id': artists[i]['id']}),
                ),
              ],
            ),
          _row(
            last: true,
            title: 'Unblock all artists',
            icon: Icons.delete_sweep_outlined,
            onTap: _busy ? null : () => _unblockAll('artists', 'artists'),
          ),
        ],
        const SizedBox(height: 20),
        _header(cs, 'Blocked songs'),
        if (songs.isEmpty)
          _row(
            first: true,
            last: true,
            title: 'No blocked songs',
            subtitle: _loading
                ? ''
                : 'Disliked songs are hidden from mixes and radio',
          )
        else ...[
          for (var i = 0; i < songs.length; i++)
            _row(
              first: i == 0,
              title: '${songs[i]['title'] ?? songs[i]['id']}',
              subtitle: '${songs[i]['artist'] ?? ''}',
              icon: Icons.music_off_outlined,
              trailing: [
                _action(
                  'Unblock',
                  Icons.undo_rounded,
                  _busy
                      ? null
                      : () => _run('unblockSong', {'id': songs[i]['id']}),
                ),
              ],
            ),
          _row(
            last: true,
            title: 'Unblock all songs',
            icon: Icons.delete_sweep_outlined,
            onTap: _busy ? null : () => _unblockAll('songs', 'songs'),
          ),
        ],
      ],
    );
  }

  int _used(_Cache cache) => (_data[cache.bytesKey] as num?)?.toInt() ?? 0;

  int _capacity(_Cache cache) {
    if (cache.limitKey == null) {
      return (_data['capacityBytes'] as num?)?.toInt() ?? 0;
    }
    return ((_data[cache.limitKey] as num?)?.toInt() ?? 0) * 1024 * 1024;
  }

  Widget _meter(int used, int capacity, {double height = 4}) =>
      LinearProgressIndicator(
        value: capacity <= 0 ? 0 : (used / capacity).clamp(0.0, 1.0),
        minHeight: height,
        borderRadius: BorderRadius.circular(height / 3),
      );

  Widget _summary(ColorScheme cs) {
    // v14 excludes downloads and uses the largest song preset for unlimited.
    var used = 0, capacity = 0;
    for (final cache in _caches.where((c) => c.limitKey != null)) {
      used += _used(cache);
      final limit = _capacity(cache);
      capacity += limit < 0 ? _limitsMb.last * 1024 * 1024 : limit;
    }
    final parts = formatBytes(used).split(' ');
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 760),
      child: Padding(
        padding: const EdgeInsets.only(bottom: 16),
        child: Column(
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text.rich(
                      TextSpan(
                        children: [
                          TextSpan(
                            text: parts.first,
                            style: TextStyle(fontSize: 56, color: cs.onSurface),
                          ),
                          TextSpan(text: ' ${parts.last} used'),
                        ],
                      ),
                    ),
                  ),
                ),
                Flexible(
                  child: Text(
                    '${formatBytes(capacity)} in total',
                    textAlign: TextAlign.end,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            _meter(used, capacity, height: 36),
          ],
        ),
      ),
    );
  }

  String _cacheSubtitle(_Cache cache) {
    final used = formatBytes((_data[cache.bytesKey] as num?) ?? 0);
    final limit = cache.limitKey == null ? null : _data[cache.limitKey] as num?;
    return limit == null ? used : '$used of ${_limitLabel(limit)}';
  }

  Widget _limitMenu(_Cache cache) {
    final current = ((_data[cache.limitKey] as num?) ?? 0).toInt();
    final options = {
      if (current < 0) current,
      ..._limitsMb.where((mb) => cache.target != 'images' || mb <= 8192),
      if (current >= 0) current,
    }.toList()..sort();
    return PopupMenuButton<int>(
      key: ValueKey('limit-${cache.target}'),
      tooltip: '${cache.title} limit',
      enabled: !_busy,
      icon: const Icon(Icons.tune_rounded),
      initialValue: current,
      onSelected: (mb) => _limit(cache, mb),
      itemBuilder: (context) => [
        for (final mb in options)
          PopupMenuItem(value: mb, child: Text(_limitLabel(mb))),
      ],
    );
  }

  Widget _trash(VoidCallback? onPressed, String tooltip) => IconButton(
    tooltip: tooltip,
    onPressed: onPressed,
    icon: const Icon(Icons.delete_outline_rounded),
  );

  Widget _action(String tooltip, IconData icon, VoidCallback? onPressed) =>
      IconButton(tooltip: tooltip, onPressed: onPressed, icon: Icon(icon));

  Widget _header(ColorScheme cs, String title) => Padding(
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

  Widget _row({
    required String title,
    String? subtitle,
    IconData? icon,
    Widget? meter,
    bool first = false,
    bool last = false,
    VoidCallback? onTap,
    List<Widget> trailing = const [],
  }) {
    final cs = Theme.of(context).colorScheme;
    final radius = BorderRadius.vertical(
      top: Radius.circular(first ? 20 : 5),
      bottom: Radius.circular(last ? 20 : 5),
    );
    final content = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
      child: Row(
        children: [
          if (icon != null) ...[
            Icon(icon, size: 22, color: cs.onSurfaceVariant),
            const SizedBox(width: 12),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w500,
                    color: cs.onSurface,
                  ),
                ),
                if (subtitle != null && subtitle.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 13, color: cs.onSurfaceVariant),
                  ),
                ],
                if (meter != null) ...[const SizedBox(height: 9), meter],
              ],
            ),
          ),
          ...trailing,
        ],
      ),
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Align(
        alignment: Alignment.centerLeft,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: Material(
            color: cs.surfaceContainerHigh,
            borderRadius: radius,
            clipBehavior: Clip.antiAlias,
            child: onTap == null
                ? content
                : InkWell(onTap: onTap, child: content),
          ),
        ),
      ),
    );
  }
}
