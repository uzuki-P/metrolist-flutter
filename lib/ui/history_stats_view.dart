import 'package:flutter/material.dart';
import 'package:metrolist_flutter/ui/collection_menu.dart';
import 'package:metrolist_flutter/models/models.dart';
import 'package:metrolist_flutter/ui/motion.dart';
import 'package:metrolist_flutter/services/backend_ipc.dart';
import 'package:metrolist_flutter/ui/widgets.dart';

const _kSummaryCountUpDuration = Duration(milliseconds: 850);
const _kSummaryCountUpCurve = Cubic(0.16, 1.0, 0.3, 1.0);

class HistoryView extends StatefulWidget {
  const HistoryView({super.key, required this.ctrl});
  final MetrolistController ctrl;

  @override
  State<HistoryView> createState() => _HistoryViewState();
}

class _HistoryViewState extends State<HistoryView> {
  final TextEditingController _searchCtrl = TextEditingController();
  String _filter = '';
  bool _asc = false;

  @override
  void dispose() {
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
    final today = DateTime(now.year, now.month, now.day);
    final t = DateTime.fromMillisecondsSinceEpoch(ms).toLocal();
    final day = DateTime(t.year, t.month, t.day);
    final diffDays = today.difference(day).inDays;
    if (diffDays <= 0) return widget.ctrl.label('today', 'Today');
    if (diffDays == 1) return widget.ctrl.label('yesterday', 'Yesterday');
    if (diffDays < 7) return widget.ctrl.label('this_week', 'This week');
    if (diffDays < 14) return widget.ctrl.label('last_week', 'Last week');
    return formatLocalDate(ms);
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final reducedMotion = MetrolistMotion.isReducedMotion(context);
    final entries = (widget.ctrl.page?.history ?? const <HistoryEntry>[])
        .where(
          (e) =>
              _filter.isEmpty ||
              '${e.title} ${e.artist} ${e.album}'.toLowerCase().contains(
                _filter.toLowerCase(),
              ),
        )
        .toList();
    if (_asc) {
      entries.sort((a, b) => a.playedAt.compareTo(b.playedAt));
    }

    final groups = <(String, List<HistoryEntry>)>[];
    for (final e in entries) {
      final lbl = _dayLabel(e.playedAt);
      if (groups.isEmpty || groups.last.$1 != lbl) {
        groups.add((lbl, [e]));
      } else {
        groups.last.$2.add(e);
      }
    }

    return Column(
      children: [
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 620),
            child: Container(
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
                      onChanged: (v) => setState(() => _filter = v.trim()),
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
                    transitionBuilder: (child, anim) => reducedMotion
                        ? child
                        : FadeTransition(
                            opacity: anim,
                            child: ScaleTransition(scale: anim, child: child),
                          ),
                    child: _filter.isNotEmpty
                        ? IconButton(
                            key: const ValueKey('clear'),
                            visualDensity: VisualDensity.compact,
                            iconSize: 18,
                            onPressed: () {
                              _searchCtrl.clear();
                              setState(() => _filter = '');
                            },
                            icon: const Icon(Icons.close_rounded),
                            tooltip: widget.ctrl.label('clear_search', 'Clear'),
                          )
                        : const SizedBox.shrink(key: ValueKey('empty')),
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 10),
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 620),
            child: Row(
              children: [
                _HistorySplitSortButton(
                  label: 'Date listened',
                  ascending: _asc,
                  onToggleDirection: () => setState(() => _asc = !_asc),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 8),
        Expanded(
          child: groups.isEmpty
              ? Center(
                  child: Text(
                    widget.ctrl.status.isNotEmpty
                        ? widget.ctrl.status
                        : 'No listening history yet',
                    style: TextStyle(color: cs.onSurfaceVariant),
                  ),
                )
              : ListView(
                  padding: const EdgeInsets.only(bottom: 24),
                  children: [
                    for (final (label, list) in groups)
                      Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 620),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Padding(
                                padding: const EdgeInsets.fromLTRB(6, 12, 6, 6),
                                child: Text(
                                  label,
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                    color: cs.primary,
                                  ),
                                ),
                              ),
                              for (var i = 0; i < list.length; i++) ...[
                                _songMenu(
                                  widget.ctrl,
                                  context,
                                  list[i].key,
                                  _HistoryGroupedCard(
                                    entry: list[i],
                                    isFirst: i == 0,
                                    isLast: i == list.length - 1,
                                    isCurrent:
                                        list[i].id.isNotEmpty &&
                                        list[i].id == widget.ctrl.track.id,
                                    relativeTime: _relative(list[i].playedAt),
                                    exactTime: list[i].playedAt > 0
                                        ? formatLocalDateTime(list[i].playedAt)
                                        : '',
                                    onTap: () {
                                      if (list[i].key >= 0) {
                                        widget.ctrl.send(
                                          'play ${widget.ctrl.requestId} ${list[i].key}',
                                        );
                                      }
                                    },
                                  ),
                                ),
                                const SizedBox(height: 3),
                              ],
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
        ),
      ],
    );
  }
}

class _HistorySplitSortButton extends StatefulWidget {
  const _HistorySplitSortButton({
    required this.label,
    required this.ascending,
    required this.onToggleDirection,
  });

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
        Container(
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
    required this.entry,
    required this.isFirst,
    required this.isLast,
    required this.isCurrent,
    required this.relativeTime,
    required this.exactTime,
    required this.onTap,
  });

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
    final bg = widget.isCurrent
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

class StatsView extends StatelessWidget {
  const StatsView({super.key, required this.ctrl});
  final MetrolistController ctrl;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final reducedMotion = MetrolistMotion.isReducedMotion(context);
    final st = ctrl.page?.stats;
    final activePeriod = ctrl.activeStatsPeriod;
    final periodLabel = _statsPeriods
        .firstWhere(
          (e) => e.$1 == activePeriod,
          orElse: () => _statsPeriods.first,
        )
        .$2;
    final isRefreshing = ctrl.pageLoading && st != null;

    return Column(
      children: [
        // Slim refresh bar matching v14 StatisticsRefreshIndicator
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
                Text(
                  'Statistics',
                  style: TextStyle(
                    fontSize: 28,
                    fontWeight: FontWeight.bold,
                    color: cs.onSurface,
                  ),
                ),
                const SizedBox(height: 6),
                if (st != null) ...[
                  Text(
                    '$periodLabel: ${st.plays} plays, ${formatListeningTime(st.timeMs)} of listening.',
                    style: TextStyle(fontSize: 14, color: cs.onSurfaceVariant),
                  ),
                  const SizedBox(height: 14),
                  if (st.songs.isNotEmpty)
                    SizedBox(
                      height: 46,
                      child: FilledButton.icon(
                        onPressed: ctrl.pageLoading
                            ? null
                            : () => ctrl.send('shuffleAll ${ctrl.requestId}'),
                        icon: const Icon(Icons.shuffle_rounded),
                        label: Text(ctrl.label('shuffle', 'Shuffle')),
                      ),
                    ),
                  const SizedBox(height: 14),
                ],
                // Connected segmented period ButtonGroup matching v14 PeriodButtons
                SizedBox(
                  height: 40,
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
                          if (id != activePeriod) {
                            ctrl.open('stats $id', 'Statistics');
                          }
                        },
                      );
                    },
                  ),
                ),
                const SizedBox(height: 18),
                if (st == null)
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
                  if (st.songs.isNotEmpty) ...[
                    Text(
                      '${st.trackCount} tracks',
                      style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.bold,
                        color: cs.primary,
                      ),
                    ),
                    const SizedBox(height: 10),
                    SizedBox(
                      height: 204,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        itemCount: st.songs.length,
                        separatorBuilder: (_, __) => const SizedBox(width: 12),
                        itemBuilder: (context, i) {
                          final s = st.songs[i];
                          return _songMenu(
                            ctrl,
                            context,
                            s.key,
                            _StatsCardTile(
                              width: 148,
                              onTap: s.key >= 0
                                  ? () => ctrl.send(
                                      'play ${ctrl.requestId} ${s.key}',
                                    )
                                  : null,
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
                                        ? '${s.playCount} times · ${formatStatsDuration(s.playTimeMs)}'
                                        : '${s.playCount} times',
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
                  if (st.albums.isNotEmpty) ...[
                    Text(
                      '${st.albumCount} albums',
                      style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.bold,
                        color: cs.primary,
                      ),
                    ),
                    const SizedBox(height: 10),
                    SizedBox(
                      height: 204,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        itemCount: st.albums.length,
                        separatorBuilder: (_, __) => const SizedBox(width: 12),
                        itemBuilder: (context, i) {
                          final a = st.albums[i];
                          final canOpen =
                              a.id.trim().isNotEmpty &&
                              !a.id.contains(RegExp(r'\s'));
                          final tile = _StatsCardTile(
                            width: 148,
                            onTap: canOpen
                                ? () => ctrl.open('album ${a.id}', a.title)
                                : () => ctrl.submitSearch(a.title),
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
                                      ? '${a.playCount} plays · ${a.artist}'
                                      : '${a.playCount} plays',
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
                          if (!canOpen) return tile;
                          return MediaMenuTarget(
                            open: (pos) => showCollectionMenu(
                              context,
                              pos,
                              ctrl,
                              CardItem(
                                kind: 'album',
                                id: a.id,
                                title: a.title,
                                art: a.art,
                              ),
                            ),
                            child: tile,
                          );
                        },
                      ),
                    ),
                    const SizedBox(height: 18),
                  ],
                  if (st.artists.isNotEmpty) ...[
                    Text(
                      '${st.artistCount} artists',
                      style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.bold,
                        color: cs.primary,
                      ),
                    ),
                    const SizedBox(height: 10),
                    SizedBox(
                      height: 184,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        itemCount: st.artists.length,
                        separatorBuilder: (_, __) => const SizedBox(width: 14),
                        itemBuilder: (context, i) {
                          final a = st.artists[i];
                          final canOpen =
                              a.id.trim().isNotEmpty &&
                              !a.id.contains(RegExp(r'\s'));
                          final tile = _StatsCardTile(
                            width: 132,
                            onTap: canOpen
                                ? () => ctrl.open('artist ${a.id}', a.title)
                                : () => ctrl.submitSearch(a.title),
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
                                  '${a.playCount} plays',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: cs.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                          );
                          if (!canOpen) return tile;
                          return MediaMenuTarget(
                            open: (pos) => showCollectionMenu(
                              context,
                              pos,
                              ctrl,
                              CardItem(
                                kind: 'artist',
                                id: a.id,
                                title: a.title,
                                art: a.art,
                              ),
                            ),
                            child: tile,
                          );
                        },
                      ),
                    ),
                    const SizedBox(height: 22),
                  ],
                  // Overview count-up summary grid matching v14 StatisticsScreen.SummaryGrid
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
                ],
              ],
            ),
          ),
        ),
      ],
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

/// 2x2 Summary Grid matching v14 StatisticsScreen.SummaryGrid
/// with 850ms ease-out count-up animation (Cubic(0.16, 1.0, 0.3, 1.0)).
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
                        'Listening time',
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
  Widget child,
) {
  if (key < 0 || key >= ctrl.songs.length) return child;
  final song = ctrl.songs[key];
  return MediaMenuTarget(
    open: (pos) => showSongContextMenu(context, pos, ctrl, song),
    child: child,
  );
}
