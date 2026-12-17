import 'dart:developer' show Timeline;
import 'dart:io';
import 'dart:ui' show FramePhase, FrameTiming;
import 'package:flutter/material.dart';
import 'package:metrolist_flutter/models/models.dart';
import 'package:metrolist_flutter/ui/widgets.dart';

Future<void> main() async {
  final output = File(Platform.environment['MENU_TIMINGS']!);
  try {
    final binding = WidgetsFlutterBinding.ensureInitialized();
    final frames = <FrameTiming>[];
    binding.addTimingsCallback(frames.addAll);
    final index = ValueNotifier(10);
    final lines = List.generate(
      60,
      (i) => LyricLine(
        index: i,
        timeMs: i * 700,
        text: 'Line $i in a song with synchronized lyrics',
      ),
    );
    final rendered = <int>{};
    runApp(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 480,
              height: 560,
              child: ValueListenableBuilder<int>(
                valueListenable: index,
                builder: (_, active, _) {
                  rendered.add(active);
                  return SyncedLyricsList(
                    lines: lines,
                    activeIndex: active,
                    waiting: false,
                    trackKey: 'test',
                    loadingLabel: 'Loading',
                    emptyLabel: 'Empty',
                    onSeek: (_) {},
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
    await Future<void>.delayed(const Duration(milliseconds: 2400));
    final starts = <int>[];
    for (var i = 1; i <= 12; i++) {
      starts.add(Timeline.now);
      index.value = 10 + i;
      await Future<void>.delayed(const Duration(milliseconds: 700));
    }
    starts.add(Timeline.now);
    await Future<void>.delayed(const Duration(milliseconds: 1200));
    final rows = StringBuffer(
      'trial,build_us,raster_us,build_start_us,raster_finish_us\n',
    );
    for (var i = 0; i < 12; i++) {
      final start = starts[i];
      var count = 0;
      for (final frame in frames) {
        final build = frame.timestampInMicroseconds(FramePhase.buildStart);
        if (build < start || build >= starts[i + 1]) continue;
        final end = frame.timestampInMicroseconds(FramePhase.rasterFinish);
        rows.writeln(
          '${i + 1},${frame.buildDuration.inMicroseconds},${frame.rasterDuration.inMicroseconds},${build - start},${end - start}',
        );
        count++;
      }
      if (count < 2 || !rendered.contains(i + 11)) {
        throw StateError('Missing transition ${i + 1}');
      }
    }
    output.writeAsStringSync(rows.toString());
    exit(0);
  } catch (error, stack) {
    File('${output.path}.error').writeAsStringSync('$error\n$stack');
    exit(1);
  }
}
