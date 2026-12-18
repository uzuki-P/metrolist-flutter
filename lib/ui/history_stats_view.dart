import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:metrolist_flutter/ui/collection_menu.dart';
import 'package:metrolist_flutter/models/models.dart';
import 'package:metrolist_flutter/ui/motion.dart';
import 'package:metrolist_flutter/ui/stats_charts.dart';
import 'package:metrolist_flutter/services/backend_ipc.dart';
import 'package:metrolist_flutter/ui/widgets.dart';

const _kSummaryCountUpDuration = Duration(milliseconds: 850);
const _kSummaryCountUpCurve = Cubic(0.16, 1.0, 0.3, 1.0);

bool _loadFailed(MetrolistController ctrl) =>
    !ctrl.pageLoading &&
    ctrl.status == ctrl.label('error_unknown', 'Failed to load');

class _RetryBanner extends StatelessWidget {
  const _RetryBanner({required this.ctrl});
  final MetrolistController ctrl;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Wrap(
      alignment: WrapAlignment.center,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 12,
      children: [
        Text(
          ctrl.status,
          style: TextStyle(color: Theme.of(context).colorScheme.error),
        ),
        TextButton(
          onPressed: ctrl.refresh,
          child: Text(ctrl.label('retry', 'Retry')),
        ),
      ],
    ),
  );
}

class HistoryView extends StatefulWidget {
  const HistoryView({super.key, required this.ctrl});
  final MetrolistController ctrl;

  @override
  State<HistoryView> createState() => _HistoryViewState();
}

enum _HistorySort {
  date('Date listened'),
  title('Title'),
  artist('Artist'),
  listening('Listening time');

  const _HistorySort(this.label);
  final String label;
}

class _HistoryViewState extends State<HistoryView> {
  final TextEditingController _searchCtrl = TextEditingController();
  final Set<int> _selected = {};
  String _filter = '';
  _HistorySort _sort = _HistorySort.date;
  bool _asc = false;
  bool _busy = false;
  Timer? _debounce;

  MetrolistController get _ctrl => widget.ctrl;
  List<HistoryEntry> get _all => _ctrl.page?.history ?? const [];

  @override
  void dispose() {
    _debounce?.cancel();
    _searchCtrl.dispose();
    super.dispose();
  }

  String _relative(int ms) {
    if (ms <= 0) return '';
    final d = DateTime.now().difference(
      DateTime.fromMillisecondsSinceEpoch(ms),
    );
    if (d.inMinutes < 1) return 'Just now';
    if (d.inHours < 1) return '${d.inMinutes} min ago';
    if (d.inDays < 1) return '${d.inHours}h ago';
    if (d.inDays < 7) return '${d.inDays}d ago';
    return formatLocalDate(ms);
  }

  String _dayLabel(int ms) {
    if (ms <= 0) return 'Earlier';
    final now = DateTime.now();
    final today = DateTime.utc(now.year, now.month, now.day);
    final t = DateTime.fromMillisecondsSinceEpoch(ms).toLocal();
    final day = DateTime.utc(t.year, t.month, t.day);
    final diffDays = today.difference(day).inDays;
    if (diffDays <= 0) return _ctrl.label('today', 'Today');
    if (diffDays == 1) return _ctrl.label('yesterday', 'Yesterday');
    if (diffDays < 7) return _ctrl.label('this_week', 'This week');
    if (diffDays < 14) return _ctrl.label('last_week', 'Last week');
    return formatLocalDate(ms);
  }

  void _reload() {
    _debounce?.cancel();
    _ctrl.filterHistory(_filter, _sort.name, _asc);
  }

  void _search(String value) {
    setState(() {
      _filter = value.trim();
      _selected.clear();
    });
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 200), _reload);
  }

  Future<void> _change(
    String action,
    List<int> ids,
    String failure, {
    String title = '',
    String artist = '',
    String album = '',
    bool remote = false,
  }) async {
    if (_busy) return;
    final messenger = ScaffoldMessenger.maybeOf(context);
    setState(() => _busy = true);
    var ok = false;
    try {
      ok = await _ctrl.changeHistory(
        action,
        ids,
        title: title,
        artist: artist,
        album: album,
        remote: remote,
      );
    } catch (_) {
      ok = false;
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      if (ok && action == 'delete') _selected.removeAll(ids);
    });
    if (!ok) messenger?.showSnackBar(SnackBar(content: Text(failure)));
  }

  bool _stillPresent(List<int> ids) {
    if (!mounted || _ctrl.route != 'history') return false;
    final present = {for (final e in _all) e.eventId};
    if (ids.every(present.contains)) return true;
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
      const SnackBar(content: Text('History changed. Nothing was modified.')),
    );
    return false;
  }

  Future<void> _delete(List<HistoryEntry> targets) async {
    if (targets.isEmpty || _busy) return;
    final ids = [for (final e in targets) e.eventId];
    final canRemote = targets.any((e) => e.remote);
    var remote = false;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, update) => AlertDialog(
          scrollable: true,
          title: Text(
            targets.length == 1
                ? 'Delete from history?'
                : 'Delete ${targets.length} history entries?',
          ),
          content: SizedBox(
            width: 360,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  targets.length == 1
                      ? '"${targets.single.title}" will be removed. This cannot be undone.'
                      : 'This cannot be undone.',
                ),
                if (canRemote)
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    controlAffinity: ListTileControlAffinity.leading,
                    title: const Text('Also delete from YouTube'),
                    value: remote,
                    onChanged: (v) => update(() => remote = v ?? false),
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Delete'),
            ),
          ],
        ),
      ),
    );
    if (confirmed != true || !_stillPresent(ids)) return;
    await _change(
      'delete',
      ids,
      'Could not delete from history',
      remote: remote,
    );
  }

  Future<void> _edit(HistoryEntry entry) async {
    if (_busy) return;
    final values = await showDialog<(String, String, String)>(
      context: context,
      builder: (_) => _EditHistoryDialog(entry: entry),
    );
    if (values == null || !_stillPresent([entry.eventId])) return;
    await _change(
      'edit',
      [entry.eventId],
      'Could not save changes',
      title: values.$1,
      artist: values.$2,
      album: values.$3,
    );
  }

  void _toggle(int id) => setState(() {
    if (!_selected.remove(id)) _selected.add(id);
  });

  void _play(HistoryEntry e) {
    if (_ctrl.pageLoading || !_all.contains(e)) return;
    if (e.key >= 0) {
      _ctrl.send('play ${_ctrl.requestId} ${e.key}');
    } else {
      _ctrl.submitSearch('${e.title} ${e.artist}');
    }
  }

  void _openMenu(Offset position, HistoryEntry e) {
    final song = e.key >= 0 && e.key < _ctrl.songs.length
        ? _ctrl.songs[e.key]
        : null;
    showMediaMenu(
      context,
      position,
      title: e.title,
      subtitle: e.artist,
      art: e.art,
      primary: [
        (icon: Icons.play_arrow_rounded, title: 'Play', run: () => _play(e)),
        (
          icon: Icons.search_rounded,
          title: 'Search',
          run: () => _ctrl.submitSearch('${e.title} ${e.artist}'),
        ),
      ],
      groups: [
        [
          if (song != null)
            (
              icon: Icons.more_horiz_rounded,
              title: 'Song actions',
              run: () => showSongContextMenu(context, position, _ctrl, song),
            ),
        ],
        if (e.eventId > 0)
          [
            (icon: Icons.edit_outlined, title: 'Edit', run: () => _edit(e)),
            (
              icon: Icons.check_circle_outline_rounded,
              title: _selected.contains(e.eventId) ? 'Deselect' : 'Select',
              run: () => _toggle(e.eventId),
            ),
            (
              icon: Icons.delete_outline_rounded,
              title: 'Delete',
              run: () => _delete([e]),
            ),
          ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final reducedMotion = MetrolistMotion.isReducedMotion(context);
    final entries = _all;
    final shown = {
      for (final e in entries)
        if (e.eventId > 0) e.eventId,
    };
    _selected.retainAll(shown);
    final more = _ctrl.page?.historyMore ?? false;
    final failed = _loadFailed(_ctrl);
    final pinned = _ctrl.page?.details['pinned'];

    final rows = <Object>[];
    String? group;
    for (var i = 0; i < entries.length; i++) {
      final e = entries[i];
      final grouped = _sort == _HistorySort.date;
      final label = grouped ? _dayLabel(e.playedAt) : null;
      final first = i == 0 || label != group;
      if (first && label != null) rows.add(label);
      group = label;
      final last =
          i == entries.length - 1 ||
          (grouped && _dayLabel(entries[i + 1].playedAt) != label);
      rows.add((e, first, last));
    }

    Widget bounded(Widget child) => Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 620),
        child: child,
      ),
    );

    Widget pinMenu(bool pinned) => PopupMenuButton<String>(
      tooltip: 'More options',
      enabled: !_busy,
      onSelected: (action) =>
          _change(action, const [], 'Could not update Speed dial'),
      itemBuilder: (_) => [
        PopupMenuItem(
          value: pinned ? 'unpin' : 'pin',
          child: Text(pinned ? 'Unpin from Speed dial' : 'Pin to Speed dial'),
        ),
      ],
    );
    if (rows.isEmpty && _filter.isEmpty && !failed && !more) {
      return Column(
        children: [
          SizedBox(
            height: 52,
            child: pinned is bool
                ? Align(alignment: Alignment.topRight, child: pinMenu(pinned))
                : null,
          ),
          Expanded(
            child: Center(
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.history_rounded,
                      size: 48,
                      color: cs.onSurfaceVariant.withValues(alpha: 0.3),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      _ctrl.label('history_empty', 'No play history yet'),
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        color: cs.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 8),
                    IconButton.filledTonal(
                      tooltip: _ctrl.label(
                        'history_refresh',
                        'Refresh history',
                      ),
                      onPressed: _ctrl.refresh,
                      icon: const Icon(Icons.refresh_rounded),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      );
    }

    return Column(
      children: [
        bounded(
          Container(
            height: 44,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            decoration: BoxDecoration(
              color: cs.surfaceContainerHigh,
              borderRadius: BorderRadius.circular(22),
            ),
            child: Row(
              children: [
                Icon(
                  Icons.search_rounded,
                  size: 18,
                  color: cs.onSurfaceVariant,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextField(
                    controller: _searchCtrl,
                    onChanged: _search,
                    decoration: const InputDecoration(
                      hintText: 'Search history',
                      border: InputBorder.none,
                      isDense: true,
                    ),
                  ),
                ),
                AnimatedSwitcher(
                  duration: reducedMotion
                      ? Duration.zero
                      : MetrolistMotion.fastEffectsDuration,
                  child: _filter.isNotEmpty
                      ? IconButton(
                          key: const ValueKey('clear'),
                          visualDensity: VisualDensity.compact,
                          iconSize: 18,
                          onPressed: () {
                            _searchCtrl.clear();
                            _search('');
                          },
                          icon: const Icon(Icons.close_rounded),
                          tooltip: _ctrl.label('clear_search', 'Clear'),
                        )
                      : const SizedBox.shrink(key: ValueKey('empty')),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 10),
        bounded(
          _selected.isEmpty
              ? Row(
                  children: [
                    _HistorySplitSortButton(
                      label: _sort.label,
                      ascending: _asc,
                      onSelect: (sort) {
                        _sort = sort;
                        _asc =
                            sort == _HistorySort.artist ||
                            sort == _HistorySort.title;
                        _reload();
                      },
                      onToggleDirection: () {
                        _asc = !_asc;
                        _reload();
                      },
                    ),
                    const Spacer(),
                    IconButton(
                      tooltip: 'Sync history',
                      onPressed: _busy
                          ? null
                          : () => _change(
                              'sync',
                              const [],
                              'Could not sync history',
                            ),
                      icon: const Icon(Icons.sync_rounded),
                    ),
                    if (pinned is bool) pinMenu(pinned),
                  ],
                )
              : Row(
                  children: [
                    IconButton(
                      tooltip: 'Clear selection',
                      onPressed: () => setState(_selected.clear),
                      icon: const Icon(Icons.close_rounded),
                    ),
                    Expanded(child: Text('${_selected.length} selected')),
                    TextButton(
                      onPressed: () => setState(() => _selected.addAll(shown)),
                      child: const Text('Select all'),
                    ),
                    IconButton(
                      tooltip: 'Delete selected',
                      onPressed: _busy
                          ? null
                          : () => _delete([
                              for (final e in entries)
                                if (_selected.contains(e.eventId)) e,
                            ]),
                      icon: const Icon(Icons.delete_outline_rounded),
                    ),
                  ],
                ),
        ),
        SizedBox(
          height: 8,
          child: _busy && !reducedMotion
              ? const LinearProgressIndicator()
              : null,
        ),
        if (failed) _RetryBanner(ctrl: _ctrl),
        Expanded(
          child: rows.isEmpty && failed
              ? const SizedBox.shrink()
              : rows.isEmpty && !more
              ? Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        _filter.isNotEmpty
                            ? 'No matching history'
                            : _ctrl.status.isNotEmpty
                            ? _ctrl.status
                            : 'No listening history yet',
                        style: TextStyle(color: cs.onSurfaceVariant),
                      ),
                      if (_filter.isNotEmpty)
                        TextButton(
                          onPressed: () => _ctrl.submitSearch(_filter),
                          child: const Text('Search online'),
                        ),
                    ],
                  ),
                )
              : ListView.builder(
                  padding: const EdgeInsets.only(bottom: 24),
                  itemCount: rows.length + (more ? 1 : 0),
                  itemBuilder: (context, i) {
                    if (i == rows.length) {
                      return Center(
                        child: TextButton(
                          onPressed: _ctrl.pageLoading
                              ? null
                              : _ctrl.loadMoreHistory,
                          child: const Text('Load more'),
                        ),
                      );
                    }
                    final row = rows[i];
                    if (row is String) {
                      return bounded(
                        Align(
                          alignment: Alignment.centerLeft,
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(6, 12, 6, 6),
                            child: Text(
                              row,
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: cs.primary,
                              ),
                            ),
                          ),
                        ),
                      );
                    }
                    final (e, first, last) = row as (HistoryEntry, bool, bool);
                    final manageable = e.eventId > 0;
                    final selected = _selected.contains(e.eventId);
                    return bounded(
                      Padding(
                        padding: const EdgeInsets.only(bottom: 3),
                        child: MediaMenuTarget(
                          open: (pos) => _openMenu(pos, e),
                          child: _HistoryGroupedCard(
                            key: ValueKey(
                              manageable ? e.eventId : '${e.id} ${e.playedAt}',
                            ),
                            entry: e,
                            isFirst: first,
                            isLast: last,
                            isCurrent:
                                e.id.isNotEmpty && e.id == _ctrl.track.id,
                            selected: selected,
                            relativeTime: _relative(e.playedAt),
                            exactTime: e.playedAt > 0
                                ? formatLocalDateTime(e.playedAt)
                                : '',
                            onTap: _selected.isNotEmpty && manageable
                                ? () => _toggle(e.eventId)
                                : () => _play(e),
                            onLongPress: manageable
                                ? () => _toggle(e.eventId)
                                : null,
                            trailing: MenuOverflow(
                              open: (pos) => _openMenu(pos, e),
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }
}

class _EditHistoryDialog extends StatefulWidget {
  const _EditHistoryDialog({required this.entry});
  final HistoryEntry entry;

  @override
  State<_EditHistoryDialog> createState() => _EditHistoryDialogState();
}

class _EditHistoryDialogState extends State<_EditHistoryDialog> {
  late final _title = TextEditingController(text: widget.entry.title);
  late final _artist = TextEditingController(text: widget.entry.artist);
  late final _album = TextEditingController(text: widget.entry.album);

  @override
  void dispose() {
    _title.dispose();
    _artist.dispose();
    _album.dispose();
    super.dispose();
  }

  bool get _valid =>
      _title.text.trim().isNotEmpty && _artist.text.trim().isNotEmpty;

  void _save() {
    if (!_valid) return;
    Navigator.pop(context, (
      _title.text.trim(),
      _artist.text.trim(),
      _album.text.trim(),
    ));
  }

  Widget _field(String label, TextEditingController controller) => TextField(
    controller: controller,
    decoration: InputDecoration(labelText: label),
    onChanged: (_) => setState(() {}),
    onSubmitted: (_) => _save(),
  );

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Edit history entry'),
    content: SizedBox(
      width: 360,
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _field('Title', _title),
            _field('Artist', _artist),
            _field('Album', _album),
          ],
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      TextButton(onPressed: _valid ? _save : null, child: const Text('Save')),
    ],
  );
}

class _HistorySplitSortButton extends StatefulWidget {
  const _HistorySplitSortButton({
    required this.label,
    required this.ascending,
    required this.onSelect,
    required this.onToggleDirection,
  });

  final ValueChanged<_HistorySort> onSelect;
  final String label;
  final bool ascending;
  final VoidCallback onToggleDirection;

  @override
  State<_HistorySplitSortButton> createState() =>
      _HistorySplitSortButtonState();
}

class _HistorySplitSortButtonState extends State<_HistorySplitSortButton> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final reducedMotion = MetrolistMotion.isReducedMotion(context);
    final trailingRadius = BorderRadius.horizontal(
      left: Radius.circular(_pressed ? 10 : 5),
      right: const Radius.circular(18),
    );

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        PopupMenuButton<_HistorySort>(
          tooltip: 'Sort by',
          onSelected: widget.onSelect,
          itemBuilder: (_) => [
            for (final sort in _HistorySort.values)
              PopupMenuItem(value: sort, child: Text(sort.label)),
          ],
          child: Container(
            height: 36,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            decoration: BoxDecoration(
              color: cs.secondaryContainer,
              borderRadius: const BorderRadius.horizontal(
                left: Radius.circular(18),
                right: Radius.circular(5),
              ),
            ),
            alignment: Alignment.center,
            child: Text(
              widget.label,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w500,
                color: cs.onSecondaryContainer,
              ),
            ),
          ),
        ),
        const SizedBox(width: 3),
        AnimatedContainer(
          duration: reducedMotion
              ? Duration.zero
              : MetrolistMotion.fastSpatialDuration,
          curve: MetrolistMotion.fastSpatialCurve,
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: cs.secondaryContainer,
            borderRadius: trailingRadius,
          ),
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              borderRadius: trailingRadius,
              onHighlightChanged: (v) {
                if (_pressed != v) setState(() => _pressed = v);
              },
              onTap: widget.onToggleDirection,
              child: Center(
                child: AnimatedRotation(
                  turns: widget.ascending ? 0.5 : 0.0,
                  duration: reducedMotion
                      ? Duration.zero
                      : MetrolistMotion.fastSpatialDuration,
                  curve: MetrolistMotion.fastSpatialCurve,
                  child: Icon(
                    Icons.keyboard_arrow_down_rounded,
                    size: 20,
                    color: cs.onSecondaryContainer,
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _HistoryGroupedCard extends StatefulWidget {
  const _HistoryGroupedCard({
    super.key,
    required this.selected,
    required this.onLongPress,
    required this.trailing,
    required this.entry,
    required this.isFirst,
    required this.isLast,
    required this.isCurrent,
    required this.relativeTime,
    required this.exactTime,
    required this.onTap,
  });

  final bool selected;
  final VoidCallback? onLongPress;
  final Widget trailing;
  final HistoryEntry entry;
  final bool isFirst;
  final bool isLast;
  final bool isCurrent;
  final String relativeTime;
  final String exactTime;
  final VoidCallback onTap;

  @override
  State<_HistoryGroupedCard> createState() => _HistoryGroupedCardState();
}

class _HistoryGroupedCardState extends State<_HistoryGroupedCard> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final reducedMotion = MetrolistMotion.isReducedMotion(context);
    final top = widget.isCurrent
        ? 28.0
        : ((widget.isFirst || _pressed) ? 20.0 : 5.0);
    final bottom = widget.isCurrent
        ? 28.0
        : ((widget.isLast || _pressed) ? 20.0 : 5.0);
    final br = BorderRadius.vertical(
      top: Radius.circular(top),
      bottom: Radius.circular(bottom),
    );
    final bg = widget.selected
        ? cs.secondaryContainer
        : widget.isCurrent
        ? cs.primaryContainer
        : (_pressed ? cs.surfaceContainerHighest : cs.surfaceContainerHigh);
    final titleColor = widget.isCurrent ? cs.onPrimaryContainer : cs.onSurface;
    final subColor = widget.isCurrent
        ? cs.onPrimaryContainer
        : cs.onSurfaceVariant;
    final e = widget.entry;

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
          onLongPress: widget.onLongPress,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Row(
              children: [
                MetrolistArtwork(
                  url: e.art,
                  size: 48,
                  radius: widget.isCurrent ? 24 : 10,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        e.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: titleColor,
                        ),
                      ),
                      Text(
                        e.album.isNotEmpty
                            ? '${e.artist} · ${e.album}'
                            : e.artist,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 12, color: subColor),
                      ),
                      if (widget.relativeTime.isNotEmpty)
                        Tooltip(
                          message: widget.exactTime,
                          child: Text(
                            widget.relativeTime,
                            style: TextStyle(fontSize: 11, color: subColor),
                          ),
                        ),
                    ],
                  ),
                ),
                if (widget.selected)
                  Icon(
                    Icons.check_circle_rounded,
                    color: cs.primary,
                    semanticLabel: 'Selected',
                  ),
                widget.trailing,
              ],
            ),
          ),
        ),
      ),
    );
  }
}

const _statsPeriods = [
  ('week', '1 week'),
  ('month', '1 month'),
  ('3months', '3 months'),
  ('6months', '6 months'),
  ('year', '1 year'),
  ('all', 'Lifetime'),
];

/// Calendar mode and the preset behind each calendar range route. Ranges alone
/// are ambiguous: in January the month and year ranges are identical.
class _StatsChoices {
  bool calendar = false;
  final periods = <String, String>{};
}

final _statsChoices = Expando<_StatsChoices>();

enum _StatsDetail { tracks, albums, artists }

class StatsView extends StatefulWidget {
  const StatsView({
    super.key,
    required this.ctrl,
    this.savePng = savePngFile,
    this.now = DateTime.now,
  });
  final MetrolistController ctrl;
  final PngSaver savePng;
  final DateTime Function() now;

  @override
  State<StatsView> createState() => _StatsViewState();
}

class _StatsViewState extends State<StatsView> {
  _StatsDetail? _detail;

  MetrolistController get ctrl => widget.ctrl;
  PngSaver get savePng => widget.savePng;
  _StatsChoices get _choices => _statsChoices[ctrl] ??= _StatsChoices();

  String get _activePeriod =>
      _choices.periods[ctrl.route] ?? ctrl.activeStatsPeriod;

  bool get _calendar {
    if (_choices.periods.containsKey(ctrl.route)) return true;
    final period = ctrl.activeStatsPeriod;
    final rolling = period != 'all' && _statsPeriods.any((p) => p.$1 == period);
    return !rolling && _choices.calendar;
  }

  /// Opens a preset. Calendar presets run from their first day through today.
  void _openPeriod(String id, bool calendar) {
    setState(() => _choices.calendar = calendar);
    var route = 'stats $id';
    if (calendar && id != 'all') {
      final now = widget.now();
      final firstDay = MaterialLocalizations.of(context).firstDayOfWeekIndex;
      final start = switch (id) {
        'week' => DateTime(
          now.year,
          now.month,
          now.day - (now.weekday % 7 - firstDay + 7) % 7,
        ),
        'month' => DateTime(now.year, now.month),
        '3months' => DateTime(now.year, (now.month - 1) ~/ 3 * 3 + 1),
        '6months' => DateTime(now.year, (now.month - 1) ~/ 6 * 6 + 1),
        _ => DateTime(now.year),
      };
      final until =
          DateTime(now.year, now.month, now.day + 1).millisecondsSinceEpoch - 1;
      route = 'stats range ${start.millisecondsSinceEpoch} $until';
      _choices.periods[route] = id;
    }
    if (route != ctrl.route) ctrl.open(route, 'Statistics');
  }

  void _setMode(bool calendar) {
    if (calendar == _calendar) return;
    final period = _activePeriod;
    if (_statsPeriods.any((p) => p.$1 == period)) {
      _openPeriod(period, calendar);
    } else {
      setState(() => _choices.calendar = calendar);
    }
  }

  void _playAll(StatsData st) {
    final first = st.songs.where((s) => s.key >= 0).firstOrNull;
    if (first != null) ctrl.send('play ${ctrl.requestId} ${first.key}');
  }

  Future<void> _pickRange(BuildContext context) async {
    final now = DateTime.now();
    final range = await showDateRangePicker(
      context: context,
      firstDate: DateTime(1970),
      lastDate: now,
      helpText: 'Listening period',
    );
    if (range == null || !context.mounted) return;
    final end = range.end;
    final until =
        DateTime(end.year, end.month, end.day + 1).millisecondsSinceEpoch - 1;
    _choices.periods.remove(
      'stats range ${range.start.millisecondsSinceEpoch} $until',
    );
    ctrl.open(
      'stats range ${range.start.millisecondsSinceEpoch} $until',
      'Statistics',
    );
  }

  String _periodName(String period) {
    final range = period.split(' ');
    if (range.length == 3 && range.first == 'range') {
      return '${formatLocalDate(int.parse(range[1]))} to ${formatLocalDate(int.parse(range[2]))}';
    }
    return _statsPeriods
        .firstWhere((e) => e.$1 == period, orElse: () => _statsPeriods.first)
        .$2;
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final reducedMotion = MetrolistMotion.isReducedMotion(context);
    final st = ctrl.page?.stats;
    final activePeriod = _activePeriod;
    final calendar = _calendar;
    final failed = _loadFailed(ctrl);
    final periodLabel = _periodName(st?.period ?? activePeriod);
    final isRefreshing = ctrl.pageLoading && st != null;

    if (st != null && _detail != null) {
      return _buildDetail(context, st, _detail!);
    }

    return Column(
      children: [
        AnimatedSize(
          duration: reducedMotion
              ? Duration.zero
              : MetrolistMotion.fastSpatialDuration,
          curve: MetrolistMotion.fastSpatialCurve,
          alignment: Alignment.topCenter,
          child: AnimatedOpacity(
            duration: reducedMotion
                ? Duration.zero
                : MetrolistMotion.defaultEffectsDuration,
            curve: MetrolistMotion.defaultEffectsCurve,
            opacity: isRefreshing ? 1.0 : 0.0,
            child: isRefreshing
                ? Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: const LinearProgressIndicator(minHeight: 3),
                    ),
                  )
                : const SizedBox.shrink(),
          ),
        ),
        if (failed) _RetryBanner(ctrl: ctrl),
        Expanded(
          child: AnimatedOpacity(
            duration: reducedMotion
                ? Duration.zero
                : MetrolistMotion.defaultEffectsDuration,
            curve: MetrolistMotion.defaultEffectsCurve,
            opacity: isRefreshing ? 0.7 : 1.0,
            child: ListView(
              padding: const EdgeInsets.only(bottom: 24),
              children: [
                if (ctrl.hasDesktopSettings)
                  Align(
                    alignment: Alignment.centerRight,
                    child: FilledButton.tonal(
                      style: FilledButton.styleFrom(
                        visualDensity: VisualDensity.standard,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        minimumSize: const Size(154, 40),
                      ),
                      onPressed: () => ctrl.showDesktopSettings('wrapped'),
                      child: const Text('Metrolist Wrapped'),
                    ),
                  ),
                const SizedBox(height: 12),
                Text(
                  'Statistics',
                  style: TextStyle(
                    fontSize: 34,
                    height: 1.25,
                    fontWeight: FontWeight.w500,
                    color: cs.onSurface,
                  ),
                ),
                const SizedBox(height: 26),
                if (st != null) ...[
                  Text(
                    st.timeMs > 0
                        ? '$periodLabel: ${playCountLabel(st.plays)}, ${formatListeningTime(st.timeMs)} of listening.'
                        : '$periodLabel: ${playCountLabel(st.plays)}.',
                    style: TextStyle(fontSize: 14, color: cs.onSurfaceVariant),
                  ),
                  const SizedBox(height: 8),
                  _playButtons(st),
                  Divider(height: 33, color: cs.outlineVariant),
                  const SizedBox(height: 14),
                ],
                SizedBox(
                  height: 40,
                  child: Row(
                    children: [
                      PopupMenuButton<String>(
                        tooltip: 'Period mode',
                        onSelected: (mode) {
                          if (mode == 'dates') {
                            _pickRange(context);
                          } else {
                            _setMode(mode == 'calendar');
                          }
                        },
                        itemBuilder: (_) => const [
                          PopupMenuItem(
                            value: 'rolling',
                            child: Text('Continuous'),
                          ),
                          PopupMenuItem(
                            value: 'calendar',
                            child: Text('Calendar'),
                          ),
                          PopupMenuItem(
                            value: 'dates',
                            child: Text('Choose dates'),
                          ),
                        ],
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: cs.surfaceContainer,
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(12, 6, 8, 6),
                            child: Row(
                              children: [
                                Text(
                                  calendar ? 'Calendar' : 'Continuous',
                                  style: Theme.of(context).textTheme.labelLarge,
                                ),
                                const Icon(Icons.expand_more, size: 18),
                              ],
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: ListView.separated(
                          scrollDirection: Axis.horizontal,
                          itemCount: _statsPeriods.length,
                          separatorBuilder: (_, __) => const SizedBox(width: 2),
                          itemBuilder: (context, i) {
                            final (id, lbl) = _statsPeriods[i];
                            return _ConnectedPeriodSegment(
                              label: lbl,
                              selected: id == activePeriod,
                              isFirst: i == 0,
                              isLast: i == _statsPeriods.length - 1,
                              onTap: () {
                                if (id != activePeriod || calendar) {
                                  _openPeriod(id, calendar);
                                }
                              },
                            );
                          },
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 34),
                if (st == null && failed)
                  const SizedBox.shrink()
                else if (st == null)
                  Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(
                        ctrl.status.isNotEmpty ? ctrl.status : 'Loading...',
                        style: TextStyle(color: cs.onSurfaceVariant),
                      ),
                    ),
                  )
                else ...[
                  ...[
                    _sectionHeader(
                      cs,
                      '${st.trackCount} tracks',
                      _StatsDetail.tracks,
                    ),
                    const SizedBox(height: 10),
                    if (st.songs.isEmpty)
                      _noData(cs)
                    else
                      SizedBox(
                        height: 204,
                        child: ListView.separated(
                          scrollDirection: Axis.horizontal,
                          itemCount: st.songs.length,
                          separatorBuilder: (_, __) =>
                              const SizedBox(width: 12),
                          itemBuilder: (context, i) {
                            final s = st.songs[i];
                            return _songMenu(
                              ctrl,
                              context,
                              s.key,
                              fallback: () => _searchSong(s),
                              title: s.title,
                              _StatsCardTile(
                                width: 148,
                                onTap: () => _playSong(s),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    MetrolistArtwork(
                                      url: s.art,
                                      size: 148,
                                      radius: 16,
                                    ),
                                    const SizedBox(height: 6),
                                    Text(
                                      '${i + 1}. ${s.title}',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                    Text(
                                      s.playTimeMs > 0
                                          ? '${playCountLabel(s.playCount)} · ${formatStatsDuration(s.playTimeMs)}'
                                          : playCountLabel(s.playCount),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: cs.onSurfaceVariant,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                    const SizedBox(height: 18),
                  ],
                  ...[
                    _sectionHeader(
                      cs,
                      '${st.albumCount} albums',
                      _StatsDetail.albums,
                    ),
                    const SizedBox(height: 10),
                    if (st.albums.isEmpty)
                      _noData(cs)
                    else
                      SizedBox(
                        height: 204,
                        child: ListView.separated(
                          scrollDirection: Axis.horizontal,
                          itemCount: st.albums.length,
                          separatorBuilder: (_, __) =>
                              const SizedBox(width: 12),
                          itemBuilder: (context, i) {
                            final a = st.albums[i];
                            final tile = _StatsCardTile(
                              width: 148,
                              onTap: () => _openItem('album', a.id, a.title),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  MetrolistArtwork(
                                    url: a.art,
                                    size: 148,
                                    radius: 16,
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    '${i + 1}. ${a.title}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  Text(
                                    a.artist.isNotEmpty
                                        ? '${playCountLabel(a.playCount)} · ${a.artist}'
                                        : playCountLabel(a.playCount),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: cs.onSurfaceVariant,
                                    ),
                                  ),
                                ],
                              ),
                            );
                            return _itemMenu(
                              context,
                              'album',
                              a.id,
                              a.title,
                              a.art,
                              tile,
                            );
                          },
                        ),
                      ),
                    const SizedBox(height: 18),
                  ],
                  ...[
                    _sectionHeader(
                      cs,
                      '${st.artistCount} artists',
                      _StatsDetail.artists,
                    ),
                    const SizedBox(height: 10),
                    if (st.artists.isEmpty)
                      _noData(cs)
                    else
                      SizedBox(
                        height: 184,
                        child: ListView.separated(
                          scrollDirection: Axis.horizontal,
                          itemCount: st.artists.length,
                          separatorBuilder: (_, __) =>
                              const SizedBox(width: 14),
                          itemBuilder: (context, i) {
                            final a = st.artists[i];
                            final tile = _StatsCardTile(
                              width: 132,
                              onTap: () => _openItem('artist', a.id, a.title),
                              child: Column(
                                children: [
                                  MetrolistArtwork(
                                    url: a.art,
                                    size: 124,
                                    circle: true,
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    '${i + 1}. ${a.title}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    textAlign: TextAlign.center,
                                    style: const TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  Text(
                                    playCountLabel(a.playCount),
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: cs.onSurfaceVariant,
                                    ),
                                  ),
                                ],
                              ),
                            );
                            return _itemMenu(
                              context,
                              'artist',
                              a.id,
                              a.title,
                              a.art,
                              tile,
                            );
                          },
                        ),
                      ),
                    const SizedBox(height: 22),
                  ],
                  Text(
                    'Overview',
                    style: TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.bold,
                      color: cs.primary,
                    ),
                  ),
                  const SizedBox(height: 10),
                  _StatsSummaryGrid(stats: st),
                  const SizedBox(height: 12),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: FilledButton.tonalIcon(
                      onPressed: ctrl.pageLoading
                          ? null
                          : () => showStatsSummary(
                              context,
                              st,
                              periodLabel,
                              savePng,
                            ),
                      icon: const Icon(Icons.auto_awesome_rounded),
                      label: const Text('Summary'),
                    ),
                  ),
                  const SizedBox(height: 18),
                  if (st.daily.length > 31) ...[
                    Text(
                      'Listening calendar',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    const SizedBox(height: 10),
                    ActivityCalendar(days: st.daily),
                    const SizedBox(height: 18),
                  ],
                  StatsBarChart(
                    title: 'Activity',
                    buckets: st.daily,
                    formatLabel: formatDayBucket,
                  ),
                  const SizedBox(height: 18),
                  StatsBarChart(
                    title: 'Listening habits',
                    buckets: fillHours(st.hourly),
                    formatLabel: formatHourBucket,
                  ),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _playButtons(StatsData st) {
    final playable = st.songs.any((s) => s.key >= 0);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: 56,
          child: FilledButton.icon(
            style: FilledButton.styleFrom(
              shape: const StadiumBorder(),
              disabledBackgroundColor: Theme.of(
                context,
              ).colorScheme.onSurface.withValues(alpha: 0.10),
            ),
            onPressed: ctrl.pageLoading || !playable
                ? null
                : () => ctrl.send('shuffleAll ${ctrl.requestId}'),
            icon: const Icon(Icons.shuffle_rounded),
            label: Text(
              ctrl.label('shuffle', 'Shuffle'),
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ),
        ),
        if (playable)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Align(
              alignment: Alignment.centerLeft,
              child: FilledButton.tonalIcon(
                onPressed: ctrl.pageLoading ? null : () => _playAll(st),
                icon: const Icon(Icons.play_arrow_rounded),
                label: const Text('Play all'),
              ),
            ),
          ),
      ],
    );
  }

  Widget _noData(ColorScheme cs) => Padding(
    padding: const EdgeInsets.only(top: 3, bottom: 4),
    child: Text(
      'No data',
      style: TextStyle(fontSize: 16, color: cs.onSurfaceVariant),
    ),
  );

  Widget _sectionHeader(ColorScheme cs, String title, _StatsDetail detail) =>
      Padding(
        padding: EdgeInsets.zero,
        child: Row(
          children: [
            Expanded(
              child: Text(
                title,
                style: TextStyle(
                  fontSize: 28,
                  fontWeight: FontWeight.bold,
                  color: cs.primary,
                ),
              ),
            ),
            IconButton.filled(
              key: ValueKey('see_all_${detail.name}'),
              tooltip: 'See all',
              onPressed: () => setState(() => _detail = detail),
              icon: const Icon(Icons.chevron_right_rounded),
            ),
          ],
        ),
      );

  void _searchSong(StatsSong s) => ctrl.submitSearch('${s.title} ${s.artist}');

  void _playSong(StatsSong s) {
    if (ctrl.pageLoading) return;
    if (s.key >= 0) {
      ctrl.send('play ${ctrl.requestId} ${s.key}');
    } else {
      _searchSong(s);
    }
  }

  bool _canOpen(String id) =>
      id.trim().isNotEmpty && !id.contains(RegExp(r'\s'));

  void _openItem(String kind, String id, String title) {
    if (_canOpen(id)) {
      ctrl.open('$kind $id', title);
    } else {
      ctrl.submitSearch(title);
    }
  }

  Widget _itemMenu(
    BuildContext context,
    String kind,
    String id,
    String title,
    String art,
    Widget child,
  ) {
    if (!_canOpen(id)) return _searchMenu(context, ctrl, title, child);
    return MediaMenuTarget(
      open: (pos) => showCollectionMenu(
        context,
        pos,
        ctrl,
        CardItem(kind: kind, id: id, title: title, art: art),
      ),
      child: child,
    );
  }

  Widget _buildDetail(BuildContext context, StatsData st, _StatsDetail detail) {
    void back() => setState(() => _detail = null);
    final (title, count) = switch (detail) {
      _StatsDetail.tracks => ('Top tracks', st.songs.length),
      _StatsDetail.albums => ('Top albums', st.albums.length),
      _StatsDetail.artists => ('Top artists', st.artists.length),
    };
    Widget row(
      int i,
      String name,
      String subtitle,
      String art,
      VoidCallback onTap, {
      bool circle = false,
    }) => ListTile(
      leading: MetrolistArtwork(url: art, size: 48, circle: circle),
      title: Text(
        '${i + 1}. $name',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      subtitle: Text(subtitle, maxLines: 1, overflow: TextOverflow.ellipsis),
      onTap: onTap,
    );

    return CallbackShortcuts(
      bindings: {const SingleActivator(LogicalKeyboardKey.escape): back},
      child: Focus(
        autofocus: true,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                IconButton(
                  tooltip: 'Back to statistics',
                  onPressed: back,
                  icon: const Icon(Icons.arrow_back_rounded),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    title,
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                ),
              ],
            ),
            if (_loadFailed(ctrl)) _RetryBanner(ctrl: ctrl),
            if (detail == _StatsDetail.tracks &&
                st.songs.any((s) => s.key >= 0))
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: _playButtons(st),
              ),
            Expanded(
              child: ListView.builder(
                padding: const EdgeInsets.only(bottom: 24),
                itemCount: count,
                itemBuilder: (context, i) {
                  switch (detail) {
                    case _StatsDetail.tracks:
                      final s = st.songs[i];
                      return _songMenu(
                        ctrl,
                        context,
                        s.key,
                        fallback: () => _searchSong(s),
                        title: s.title,
                        row(
                          i,
                          s.title,
                          '${s.artist} · ${playCountLabel(s.playCount)}',
                          s.art,
                          () => _playSong(s),
                        ),
                      );
                    case _StatsDetail.albums:
                      final a = st.albums[i];
                      return _itemMenu(
                        context,
                        'album',
                        a.id,
                        a.title,
                        a.art,
                        row(
                          i,
                          a.title,
                          '${a.artist} · ${playCountLabel(a.playCount)}',
                          a.art,
                          () => _openItem('album', a.id, a.title),
                        ),
                      );
                    case _StatsDetail.artists:
                      final a = st.artists[i];
                      return _itemMenu(
                        context,
                        'artist',
                        a.id,
                        a.title,
                        a.art,
                        row(
                          i,
                          a.title,
                          playCountLabel(a.playCount),
                          a.art,
                          () => _openItem('artist', a.id, a.title),
                          circle: true,
                        ),
                      );
                  }
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ConnectedPeriodSegment extends StatefulWidget {
  const _ConnectedPeriodSegment({
    required this.label,
    required this.selected,
    required this.isFirst,
    required this.isLast,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final bool isFirst;
  final bool isLast;
  final VoidCallback onTap;

  @override
  State<_ConnectedPeriodSegment> createState() =>
      _ConnectedPeriodSegmentState();
}

class _ConnectedPeriodSegmentState extends State<_ConnectedPeriodSegment> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final reducedMotion = MetrolistMotion.isReducedMotion(context);
    final BorderRadius br;
    if (widget.selected) {
      br = BorderRadius.circular(20);
    } else if (_pressed) {
      br = BorderRadius.circular(10);
    } else if (widget.isFirst) {
      br = const BorderRadius.horizontal(
        left: Radius.circular(20),
        right: Radius.circular(5),
      );
    } else if (widget.isLast) {
      br = const BorderRadius.horizontal(
        left: Radius.circular(5),
        right: Radius.circular(20),
      );
    } else {
      br = BorderRadius.circular(5);
    }

    final bg = widget.selected ? cs.primary : cs.surfaceContainer;
    final fg = widget.selected ? cs.onPrimary : cs.onSurfaceVariant;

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
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Center(
              child: AnimatedDefaultTextStyle(
                duration: reducedMotion
                    ? Duration.zero
                    : MetrolistMotion.fastEffectsDuration,
                curve: MetrolistMotion.fastFadeCurve,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: fg,
                ),
                child: Text(widget.label, maxLines: 1, softWrap: false),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _StatsCardTile extends StatefulWidget {
  const _StatsCardTile({required this.width, required this.child, this.onTap});

  final double width;
  final Widget child;
  final VoidCallback? onTap;

  @override
  State<_StatsCardTile> createState() => _StatsCardTileState();
}

class _StatsCardTileState extends State<_StatsCardTile> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final reducedMotion = MetrolistMotion.isReducedMotion(context);
    return AnimatedScale(
      scale: (_pressed && widget.onTap != null) ? 0.96 : 1.0,
      duration: reducedMotion
          ? Duration.zero
          : MetrolistMotion.fastSpatialDuration,
      curve: MetrolistMotion.fastSpatialCurve,
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onHighlightChanged: (v) {
          if (_pressed != v) setState(() => _pressed = v);
        },
        onTap: widget.onTap,
        child: SizedBox(width: widget.width, child: widget.child),
      ),
    );
  }
}

class _StatsSummaryGrid extends StatefulWidget {
  const _StatsSummaryGrid({required this.stats});
  final StatsData stats;

  @override
  State<_StatsSummaryGrid> createState() => _StatsSummaryGridState();
}

class _StatsSummaryGridState extends State<_StatsSummaryGrid>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late final Animation<double> _progress;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: _kSummaryCountUpDuration,
    );
    _progress = CurvedAnimation(parent: _ctrl, curve: _kSummaryCountUpCurve);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_ctrl.status == AnimationStatus.dismissed) {
      _restart();
    }
  }

  @override
  void didUpdateWidget(covariant _StatsSummaryGrid oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.stats.plays != widget.stats.plays ||
        oldWidget.stats.timeMs != widget.stats.timeMs ||
        oldWidget.stats.artistCount != widget.stats.artistCount ||
        oldWidget.stats.albumCount != widget.stats.albumCount ||
        oldWidget.stats.period != widget.stats.period) {
      _restart();
    }
  }

  void _restart() {
    if (MetrolistMotion.isReducedMotion(context)) {
      _ctrl.value = 1.0;
    } else {
      _ctrl.forward(from: 0.0);
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final st = widget.stats;

    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        constraints: const BoxConstraints(maxWidth: 680),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: cs.surfaceContainer,
          borderRadius: BorderRadius.circular(20),
        ),
        child: AnimatedBuilder(
          animation: _progress,
          builder: (context, _) {
            final p = _progress.value;
            final plays = (st.plays * p).round();
            final timeMs = (st.timeMs * p).round();
            final artists = (st.artistCount * p).round();
            final albums = (st.albumCount * p).round();

            return Column(
              children: [
                Row(
                  children: [
                    Expanded(
                      child: _summaryCell(cs, 'Plays', plays.toString()),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _summaryCell(
                        cs,
                        'Time',
                        st.timeMs > 0 ? formatListeningTime(timeMs) : 'No data',
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: _summaryCell(cs, 'Artists', artists.toString()),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _summaryCell(cs, 'Albums', albums.toString()),
                    ),
                  ],
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _summaryCell(ColorScheme cs, String label, String value) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: cs.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w500,
              color: cs.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            value,
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w800,
              color: cs.onSurface,
            ),
          ),
        ],
      ),
    );
  }
}

Widget _songMenu(
  MetrolistController ctrl,
  BuildContext context,
  int key,
  Widget child, {
  required String title,
  required VoidCallback fallback,
}) {
  if (key < 0 || key >= ctrl.songs.length) {
    return _searchMenu(context, ctrl, title, child, search: fallback);
  }
  final song = ctrl.songs[key];
  return MediaMenuTarget(
    open: (pos) => showSongContextMenu(context, pos, ctrl, song),
    child: child,
  );
}

Widget _searchMenu(
  BuildContext context,
  MetrolistController ctrl,
  String title,
  Widget child, {
  VoidCallback? search,
}) => MediaMenuTarget(
  open: (pos) => showMediaMenu(
    context,
    pos,
    title: title,
    subtitle: '',
    art: '',
    primary: [
      (
        icon: Icons.search_rounded,
        title: 'Search',
        run: search ?? () => ctrl.submitSearch(title),
      ),
    ],
    groups: const [],
  ),
  child: child,
);
