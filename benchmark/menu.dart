import 'dart:developer' show Timeline;
import 'dart:io';
import 'dart:ui' show FrameTiming, FramePhase;
import 'package:flutter/material.dart';
import 'package:metrolist_flutter/main.dart' show MetrolistApp;
import 'package:metrolist_flutter/models/models.dart';
import 'package:metrolist_flutter/services/backend_ipc.dart';
import 'package:metrolist_flutter/ui/widgets.dart';

Future<void> main() async {
  try {
    await runBenchmark();
  } catch (error, stack) {
    final path = Platform.environment['MENU_TIMINGS'];
    if (path != null && path.isNotEmpty) {
      File('$path.error').writeAsStringSync('$error\n$stack');
    }
    exit(1);
  }
}

Future<void> runBenchmark() async {
  final binding = WidgetsFlutterBinding.ensureInitialized();
  final ctrl = MetrolistController()
    ..route = 'playlist 0'
    ..page = const PageData(title: 'Road trips')
    ..status = ''
    ..heading = 'Road trips'
    ..playlists = List.generate(
      100,
      (i) => PlaylistInfo(index: i, id: 'p$i', title: 'Playlist $i'),
    )
    ..songs = List.generate(
      1500,
      (i) => Song(
        id: 't$i',
        key: i,
        title: 'Track number $i',
        artist: 'Example Artist',
        album: 'Album',
        artistId: 'artist',
        albumId: 'album',
        seconds: 200,
      ),
    );
  runApp(MetrolistApp(ctrl: ctrl));
  final outputPath = Platform.environment['MENU_TIMINGS'];
  final output = outputPath != null && outputPath.isNotEmpty
      ? File(outputPath)
      : null;
  output?.writeAsStringSync(
    'trial,first_frame_us,build_us,raster_us,build_start_us,raster_finish_us\n',
  );
  final frames = <FrameTiming>[];
  binding.addTimingsCallback(frames.addAll);
  Future<void> wait(int ms) => Future.delayed(Duration(milliseconds: ms));
  await wait(2200);
  final nav = binding.rootElement!.findNav();
  final firstFrames = <int>[];
  final warmBuilds = <int>[];
  final warmRasters = <int>[];
  var firstOpenBuilds = <int>[];
  var firstOpenRasters = <int>[];

  for (var n = 1; n <= 12; n++) {
    frames.clear();
    final start = Timeline.now;
    final watch = Stopwatch()..start();
    if (!nav.mounted) throw StateError('Navigator disposed');
    final menu = showSongContextMenu(
      nav.overlay!.context,
      const Offset(830, 260),
      ctrl,
      ctrl.songs.first,
      inLocalPlaylist: true,
      playlistIndex: '0',
    );
    await binding.endOfFrame;
    final first = watch.elapsedMicroseconds;
    if ((Timeline.now - start - first).abs() > 5000) {
      throw StateError('Frame clocks disagree in trial $n');
    }
    if (!nav.canPop()) throw StateError('Menu did not open');
    firstFrames.add(first);
    await wait(1250);
    frames.removeWhere(
      (f) => f.timestampInMicroseconds(FramePhase.buildStart) < start,
    );
    if (frames.isEmpty) throw StateError('No frame timings');
    if (n == 1) {
      firstOpenBuilds = [
        for (final f in frames) f.buildDuration.inMicroseconds,
      ];
      firstOpenRasters = [
        for (final f in frames) f.rasterDuration.inMicroseconds,
      ];
    } else {
      warmBuilds.addAll(frames.map((f) => f.buildDuration.inMicroseconds));
      warmRasters.addAll(frames.map((f) => f.rasterDuration.inMicroseconds));
    }
    output?.writeAsStringSync(
      frames
          .map(
            (f) =>
                '$n,$first,${f.buildDuration.inMicroseconds},${f.rasterDuration.inMicroseconds},'
                '${f.timestampInMicroseconds(FramePhase.buildStart) - start},'
                '${f.timestampInMicroseconds(FramePhase.rasterFinish) - start}\n',
          )
          .join(),
      mode: FileMode.append,
    );
    nav.pop();
    await menu;
    await wait(900);
  }

  int median(List<int> values) {
    if (values.isEmpty) return 0;
    final sorted = List<int>.of(values)..sort();
    return sorted[sorted.length ~/ 2];
  }

  int maximum(List<int> values) =>
      values.isEmpty ? 0 : values.reduce((a, b) => a > b ? a : b);

  final warmFirsts = firstFrames.skip(1).toList();
  stdout.writeln(
    'MENU_BENCHMARK '
    'first_open_us=${firstFrames.first} '
    'first_frames=${firstOpenBuilds.length} '
    'first_max_build_us=${maximum(firstOpenBuilds)} '
    'first_max_raster_us=${maximum(firstOpenRasters)} '
    'warm_median_first_us=${median(warmFirsts)} '
    'warm_frames=${warmBuilds.length} '
    'warm_median_build_us=${median(warmBuilds)} '
    'warm_max_build_us=${maximum(warmBuilds)} '
    'warm_median_raster_us=${median(warmRasters)} '
    'warm_max_raster_us=${maximum(warmRasters)}',
  );
  exit(0);
}

extension on Element {
  NavigatorState findNav() {
    NavigatorState? result;
    void scan(Element e) {
      if (e is StatefulElement && e.state is NavigatorState) {
        result = e.state as NavigatorState;
        return;
      }
      e.visitChildren(scan);
    }

    scan(this);
    return result!;
  }
}
