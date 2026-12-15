import 'package:flutter/material.dart';
import 'package:metrolist_flutter/models/models.dart';
import 'package:metrolist_flutter/services/backend_ipc.dart';
import 'package:metrolist_flutter/ui/widgets.dart';

class HistoryView extends StatefulWidget {
  const HistoryView({super.key, required this.ctrl});
  final MetrolistController ctrl;

  @override
  State<HistoryView> createState() => _HistoryViewState();
}

class _HistoryViewState extends State<HistoryView> {
  String _filter = '';
  bool _asc = false;

  String _relative(int ms) {
    if (ms <= 0) return '';
    final d = DateTime.now().difference(DateTime.fromMillisecondsSinceEpoch(ms));
    if (d.inMinutes < 1) return 'Just now';
    if (d.inHours < 1) return '${d.inMinutes}m ago';
    if (d.inDays < 1) return '${d.inHours}h ago';
    if (d.inDays < 7) return '${d.inDays}d ago';
    final t = DateTime.fromMillisecondsSinceEpoch(ms).toLocal();
    return '${t.year}-${t.month.toString().padLeft(2, '0')}-${t.day.toString().padLeft(2, '0')}';
  }

  String _dayLabel(int ms) {
    if (ms <= 0) return 'Earlier';
    final now = DateTime.now();
    final t = DateTime.fromMillisecondsSinceEpoch(ms).toLocal();
    if (now.year == t.year && now.month == t.month && now.day == t.day) return 'Today';
    final yest = now.subtract(const Duration(days: 1));
    if (yest.year == t.year && yest.month == t.month && yest.day == t.day) return 'Yesterday';
    return '${t.year}-${t.month.toString().padLeft(2, '0')}-${t.day.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final entries = (widget.ctrl.page?.history ?? const <HistoryEntry>[])
        .where((e) =>
            _filter.isEmpty ||
            '${e.title} ${e.artist} ${e.album}'.toLowerCase().contains(_filter.toLowerCase()))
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
                  Icon(Icons.search_rounded, size: 18, color: cs.onSurfaceVariant),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextField(
                      onChanged: (v) => setState(() => _filter = v.trim()),
                      decoration: const InputDecoration(
                        hintText: 'Search history',
                        border: InputBorder.none,
                        isDense: true,
                      ),
                    ),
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
                ActionChip(
                  label: const Text('Date listened'),
                  avatar: Icon(
                    _asc ? Icons.arrow_upward_rounded : Icons.arrow_downward_rounded,
                    size: 16,
                  ),
                  onPressed: () => setState(() => _asc = !_asc),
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
                    widget.ctrl.status.isNotEmpty ? widget.ctrl.status : 'No listening history yet',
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
                                _historyCard(context, cs, list[i], i, list.length),
                                const SizedBox(height: 2),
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

  Widget _historyCard(
    BuildContext context,
    ColorScheme cs,
    HistoryEntry e,
    int i,
    int len,
  ) {
    final BorderRadius br;
    if (len == 1) {
      br = BorderRadius.circular(16);
    } else if (i == 0) {
      br = const BorderRadius.vertical(top: Radius.circular(16), bottom: Radius.circular(4));
    } else if (i == len - 1) {
      br = const BorderRadius.vertical(top: Radius.circular(4), bottom: Radius.circular(16));
    } else {
      br = BorderRadius.circular(4);
    }
    return Material(
      color: cs.surfaceContainer,
      borderRadius: br,
      child: InkWell(
        borderRadius: br,
        onTap: () => widget.ctrl.send('play ${widget.ctrl.requestId} ${e.key}'),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            children: [
              MetrolistArtwork(url: e.art, size: 48, radius: 10),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      e.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: cs.onSurface),
                    ),
                    Text(
                      e.album.isNotEmpty ? '${e.artist} · ${e.album}' : e.artist,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
                    ),
                    Text(
                      _relative(e.playedAt),
                      style: TextStyle(fontSize: 11, color: cs.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
            ],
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
    final st = ctrl.page?.stats;
    final activePeriod = st?.period ?? 'week';
    final periodLabel = _statsPeriods
        .firstWhere((e) => e.$1 == activePeriod, orElse: () => _statsPeriods.first)
        .$2;

    return ListView(
      padding: const EdgeInsets.only(bottom: 24),
      children: [
        Text('Statistics', style: TextStyle(fontSize: 28, fontWeight: FontWeight.bold, color: cs.onSurface)),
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
                onPressed: () => ctrl.send('shuffleAll ${ctrl.requestId}'),
                icon: const Icon(Icons.shuffle_rounded),
                label: const Text('Shuffle'),
              ),
            ),
          const SizedBox(height: 14),
        ],
        SizedBox(
          height: 38,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: _statsPeriods.length,
            separatorBuilder: (_, __) => const SizedBox(width: 8),
            itemBuilder: (context, i) {
              final (id, lbl) = _statsPeriods[i];
              final picked = id == activePeriod;
              return ChoiceChip(
                label: Text(lbl),
                selected: picked,
                showCheckmark: false,
                selectedColor: cs.primary,
                labelStyle: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: picked ? cs.onPrimary : cs.onSurfaceVariant,
                ),
                onSelected: (_) => ctrl.open('stats $id', 'Statistics'),
              );
            },
          ),
        ),
        const SizedBox(height: 18),
        if (st == null)
          Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Text(ctrl.status.isNotEmpty ? ctrl.status : 'Loading...'),
            ),
          )
        else ...[
          if (st.songs.isNotEmpty) ...[
            Text('${st.trackCount} tracks',
                style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: cs.primary)),
            const SizedBox(height: 10),
            SizedBox(
              height: 204,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: st.songs.length,
                separatorBuilder: (_, __) => const SizedBox(width: 12),
                itemBuilder: (context, i) {
                  final s = st.songs[i];
                  return InkWell(
                    borderRadius: BorderRadius.circular(16),
                    onTap: () => ctrl.send('play ${ctrl.requestId} ${s.key}'),
                    child: SizedBox(
                      width: 148,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          MetrolistArtwork(url: s.art, size: 148, radius: 16),
                          const SizedBox(height: 6),
                          Text('${i + 1}. ${s.title}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                          Text(
                            s.playTimeMs > 0
                                ? '${s.playCount} times · ${formatClock(s.playTimeMs)}'
                                : '${s.playCount} times',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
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
            Text('${st.albumCount} albums',
                style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: cs.primary)),
            const SizedBox(height: 10),
            SizedBox(
              height: 204,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: st.albums.length,
                separatorBuilder: (_, __) => const SizedBox(width: 12),
                itemBuilder: (context, i) {
                  final a = st.albums[i];
                  return InkWell(
                    borderRadius: BorderRadius.circular(16),
                    onTap: a.id.isNotEmpty ? () => ctrl.open('album ${a.id}', a.title) : null,
                    child: SizedBox(
                      width: 148,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          MetrolistArtwork(url: a.art, size: 148, radius: 16),
                          const SizedBox(height: 6),
                          Text('${i + 1}. ${a.title}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                          Text('${a.playCount} plays · ${a.artist}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant)),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 18),
          ],
          if (st.artists.isNotEmpty) ...[
            Text('${st.artistCount} artists',
                style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: cs.primary)),
            const SizedBox(height: 10),
            SizedBox(
              height: 184,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: st.artists.length,
                separatorBuilder: (_, __) => const SizedBox(width: 14),
                itemBuilder: (context, i) {
                  final a = st.artists[i];
                  return InkWell(
                    borderRadius: BorderRadius.circular(16),
                    onTap: a.id.isNotEmpty ? () => ctrl.open('artist ${a.id}', a.title) : null,
                    child: SizedBox(
                      width: 132,
                      child: Column(
                        children: [
                          MetrolistArtwork(url: a.art, size: 124, circle: true),
                          const SizedBox(height: 6),
                          Text('${i + 1}. ${a.title}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              textAlign: TextAlign.center,
                              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                          Text('${a.playCount} plays',
                              style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant)),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ],
      ],
    );
  }
}
