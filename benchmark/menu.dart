import 'dart:io';
import 'dart:ui' show FrameTiming;
import 'package:flutter/material.dart';
import 'package:metrolist_flutter/main.dart' show MetrolistApp;
import 'package:metrolist_flutter/models/models.dart';
import 'package:metrolist_flutter/services/backend_ipc.dart';
import 'package:metrolist_flutter/ui/widgets.dart';

Future<void> main() async {
  final binding = WidgetsFlutterBinding.ensureInitialized();
  final ctrl = MetrolistController()
    ..route = 'playlist 0'
    ..page = const PageData(title: 'Road trips')
    ..status = ''
    ..heading = 'Road trips'
    ..playlists = List.generate(
      100,
      (i) => PlaylistInfo(index: i, id: "p$i", title: "Playlist $i"),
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
  final output = File(Platform.environment['MENU_TIMINGS']!);
  output.writeAsStringSync('trial,first_frame_us,build_us,raster_us\n');
  final frames = <FrameTiming>[];
  binding.addTimingsCallback(frames.addAll);
  Future<void> wait(int ms) => Future.delayed(Duration(milliseconds: ms));
  await wait(2200);
  final nav = binding.rootElement!.findNav();
  for (var n = 1; n <= 12; n++) {
    frames.clear();
    final watch = Stopwatch()..start();
    if (!nav.mounted) throw StateError("Navigator disposed");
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
    await wait(1250);
    if (frames.isEmpty) throw StateError('No frame timings');
    output.writeAsStringSync(
      frames
          .map(
            (f) =>
                '$n,$first,${f.buildDuration.inMicroseconds},${f.rasterDuration.inMicroseconds}\n',
          )
          .join(),
      mode: FileMode.append,
    );
    nav.pop();
    await menu;
    await wait(900);
  }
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
