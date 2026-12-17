import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:metrolist_flutter/models/models.dart';
import 'package:metrolist_flutter/ui/motion.dart';

/// Saves PNG bytes and returns the written path, or null if the user cancels.
typedef PngSaver = Future<String?> Function(String name, Uint8List bytes);

Future<String?> savePngFile(String name, Uint8List bytes) async {
  final location = await getSaveLocation(
    suggestedName: name,
    acceptedTypeGroups: const [
      XTypeGroup(label: 'PNG image', extensions: ['png']),
    ],
  );
  if (location == null) return null;
  await File(location.path).writeAsBytes(bytes, flush: true);
  return location.path;
}

/// Day labels arrive as ISO dates. Anything else is shown unchanged.
String formatDayBucket(String label) {
  final day = DateTime.tryParse(label);
  if (day == null) return label;
  return formatLocalDate(
    DateTime(day.year, day.month, day.day).millisecondsSinceEpoch,
  );
}

String formatHourBucket(String label) {
  final hour = int.tryParse(label);
  return hour == null ? label : '${hour.toString().padLeft(2, '0')}:00:00';
}

/// Shows all 24 hours, so quiet hours are visible as gaps.
List<StatsBucket> fillHours(List<StatsBucket> buckets) {
  final byHour = {for (final b in buckets) int.tryParse(b.label): b};
  if (buckets.isEmpty || byHour.containsKey(null)) return buckets;
  return [for (var h = 0; h < 24; h++) byHour[h] ?? StatsBucket(label: '$h')];
}

String playCountLabel(int count) => count == 1 ? '1 play' : '$count plays';

class StatsBarChart extends StatelessWidget {
  const StatsBarChart({
    super.key,
    required this.title,
    required this.buckets,
    required this.formatLabel,
  });

  final String title;
  final List<StatsBucket> buckets;
  final String Function(String) formatLabel;

  static const _height = 120.0;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final duration = MetrolistMotion.isReducedMotion(context)
        ? Duration.zero
        : MetrolistMotion.fastSpatialDuration;
    final peak = buckets.fold(0, (m, b) => b.plays > m ? b.plays : m);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: TextStyle(
            fontSize: 22,
            fontWeight: FontWeight.bold,
            color: cs.primary,
          ),
        ),
        const SizedBox(height: 10),
        if (peak == 0)
          Text(
            'No activity in this period',
            style: TextStyle(color: cs.onSurfaceVariant),
          )
        else ...[
          SizedBox(
            height: _height,
            child: LayoutBuilder(
              builder: (_, constraints) {
                final slot = (constraints.maxWidth / buckets.length).clamp(
                  18.0,
                  double.infinity,
                );
                return ListView.builder(
                  scrollDirection: Axis.horizontal,
                  reverse: true,
                  itemCount: buckets.length,
                  itemBuilder: (context, i) {
                    final b = buckets[buckets.length - 1 - i];
                    final detail =
                        '${formatLabel(b.label)}: ${playCountLabel(b.plays)}';
                    return Tooltip(
                      message: detail,
                      child: Semantics(
                        label: detail,
                        child: Container(
                          width: slot,
                          alignment: Alignment.bottomCenter,
                          padding: const EdgeInsets.symmetric(horizontal: 2),
                          child: AnimatedContainer(
                            width: 42,
                            duration: duration,
                            curve: MetrolistMotion.fastSpatialCurve,
                            height: b.plays == 0
                                ? 2
                                : (_height * b.plays / peak).clamp(
                                    4.0,
                                    _height,
                                  ),
                            decoration: BoxDecoration(
                              color: b.plays == 0
                                  ? cs.surfaceContainerHighest
                                  : cs.primary,
                              borderRadius: BorderRadius.circular(4),
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                );
              },
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Peak: ${playCountLabel(peak)}',
            style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
          ),
        ],
      ],
    );
  }
}

void showStatsSummary(
  BuildContext context,
  StatsData stats,
  String period,
  PngSaver save,
) {
  showDialog<void>(
    context: context,
    builder: (_) => _SummaryDialog(stats: stats, period: period, save: save),
  );
}

class _SummaryDialog extends StatefulWidget {
  const _SummaryDialog({
    required this.stats,
    required this.period,
    required this.save,
  });

  final StatsData stats;
  final String period;
  final PngSaver save;

  @override
  State<_SummaryDialog> createState() => _SummaryDialogState();
}

class _SummaryDialogState extends State<_SummaryDialog> {
  final _card = GlobalKey();
  bool _saving = false;
  String _message = '';

  Future<void> _export() async {
    setState(() {
      _saving = true;
      _message = '';
    });
    var message = '';
    try {
      final boundary =
          _card.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final image = await boundary.toImage(pixelRatio: 2);
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      final path = await widget.save(
        'metrolist-statistics.png',
        data!.buffer.asUint8List(),
      );
      if (path != null) message = 'Saved to $path';
    } catch (_) {
      message = 'Could not save the image';
    }
    if (!mounted) return;
    setState(() {
      _saving = false;
      _message = message;
    });
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final st = widget.stats;
    List<Widget> top(String heading, Iterable<String> names) => [
      if (names.isNotEmpty) ...[
        const SizedBox(height: 14),
        Text(
          heading,
          style: TextStyle(fontWeight: FontWeight.bold, color: cs.primary),
        ),
        for (final (i, name) in names.take(5).indexed)
          Text('${i + 1}. $name', maxLines: 1, overflow: TextOverflow.ellipsis),
      ],
    ];
    return AlertDialog(
      content: SizedBox(
        width: 360,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: SingleChildScrollView(
                child: RepaintBoundary(
                  key: _card,
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(20),
                    color: cs.surfaceContainer,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Your listening: ${widget.period}',
                          style: const TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          st.timeMs > 0
                              ? '${playCountLabel(st.plays)} · ${formatListeningTime(st.timeMs)} of listening'
                              : playCountLabel(st.plays),
                        ),
                        Text(
                          '${st.trackCount} tracks, ${st.artistCount} artists, '
                          '${st.albumCount} albums',
                        ),
                        ...top('Top songs', st.songs.map((s) => s.title)),
                        ...top('Top artists', st.artists.map((a) => a.title)),
                        ...top('Top albums', st.albums.map((a) => a.title)),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            if (_message.isNotEmpty) ...[
              const SizedBox(height: 8),
              SelectableText(_message),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Close'),
        ),
        TextButton(
          onPressed: _saving ? null : _export,
          child: const Text('Save PNG'),
        ),
      ],
    );
  }
}

class ActivityCalendar extends StatelessWidget {
  const ActivityCalendar({super.key, required this.days});
  final List<StatsBucket> days;

  @override
  Widget build(BuildContext context) {
    final counts = <DateTime, int>{};
    var peak = 0;
    for (final bucket in days) {
      final day = DateTime.tryParse(bucket.label);
      if (day == null) continue;
      counts[DateTime.utc(day.year, day.month, day.day)] = bucket.plays;
      if (bucket.plays > peak) peak = bucket.plays;
    }
    if (peak == 0) return const SizedBox.shrink();
    final first = counts.keys.first;
    final start = first.subtract(Duration(days: first.weekday - 1));
    final last = counts.keys.last;
    final weeks = last.difference(start).inDays ~/ 7 + 1;
    final cs = Theme.of(context).colorScheme;

    Widget cell(DateTime day) {
      if (day.isBefore(first) || day.isAfter(last)) {
        return const SizedBox.square(dimension: 18);
      }
      final plays = counts[day] ?? 0;
      final date = DateTime(day.year, day.month, day.day);
      return Tooltip(
        message:
            '${formatLocalDate(date.millisecondsSinceEpoch)}: ${playCountLabel(plays)}',
        child: Container(
          margin: const EdgeInsets.all(1),
          width: 16,
          height: 16,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(4),
            color: Color.lerp(
              cs.surfaceContainerHighest,
              cs.primary,
              plays == 0 ? 0 : 0.15 + 0.85 * plays / peak,
            ),
          ),
        ),
      );
    }

    return SizedBox(
      height: 126,
      child: Row(
        children: [
          const Column(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [Text('Mon'), Text('Wed'), Text('Fri'), Text('Sun')],
          ),
          const SizedBox(width: 8),
          Expanded(
            child: ListView.builder(
              scrollDirection: Axis.horizontal,
              reverse: true,
              itemExtent: 18,
              itemCount: weeks,
              itemBuilder: (_, index) => Column(
                children: [
                  for (var i = 0; i < 7; i++)
                    cell(
                      start.add(Duration(days: (weeks - 1 - index) * 7 + i)),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
