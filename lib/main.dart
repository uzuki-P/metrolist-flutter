import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:metrolist_flutter/services/backend_ipc.dart';
import 'package:metrolist_flutter/theme/metrolist_theme.dart';
import 'package:metrolist_flutter/ui/app_shell.dart';

String? _findBackendExecutable() {
  final exeDir = File(Platform.resolvedExecutable).parent.path;
  final home = Platform.environment['HOME'] ?? '';
  final candidates = [
    if (Platform.isWindows) '$exeDir\\backend\\Metrolist.exe',
    if (!Platform.isWindows) '$exeDir/backend/bin/Metrolist',
    if (!Platform.isWindows) '$exeDir/backend/Metrolist',
    if (!Platform.isWindows && home.isNotEmpty)
      '$home/.local/metrolist-mygo/backend/bin/Metrolist',
  ];
  for (final path in candidates) {
    if (File(path).existsSync()) return path;
  }
  return null;
}

Future<void> main() async {
  // When launched directly by the user (not as child of the Kotlin backend),
  // spawn the Kotlin backend with METROLIST_MYGO pointing back to this binary.
  final env = Platform.environment;
  if ((env['METROLIST_MYGO'] ?? '').isEmpty &&
      (env['METROLIST_STANDALONE'] ?? '').isEmpty) {
    final backend = _findBackendExecutable();
    if (backend != null) {
      final dataHome = Platform.isWindows
          ? env['LOCALAPPDATA']
          : env['XDG_DATA_HOME'] ?? '${env['HOME']}/.local/share';
      final profile = Directory('$dataHome/Metrolist Flutter/profile');
      await profile.create(recursive: true);
      await File('${profile.path}/portable.txt').create();
      await Process.start(
        backend,
        const [],
        environment: {
          ...env,
          'APPIMAGE': '${profile.path}/player',
          'METROLIST_MYGO': Platform.resolvedExecutable,
        },
        mode: ProcessStartMode.detached,
      );
      exit(0);
    }
  }

  WidgetsFlutterBinding.ensureInitialized();
  final ctrl = MetrolistController()..startIpc();
  runApp(MetrolistApp(ctrl: ctrl));
}

class MetrolistApp extends StatelessWidget {
  const MetrolistApp({super.key, required this.ctrl});
  final MetrolistController ctrl;

  ThemeMode _themeMode(String mode) {
    switch (mode) {
      case 'light':
        return ThemeMode.light;
      case 'dark':
        return ThemeMode.dark;
      default:
        return ThemeMode.system;
    }
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: ctrl,
      builder: (context, _) {
        return MaterialApp(
          title: 'Metrolist+ · Flutter 14.2.12',
          debugShowCheckedModeBanner: false,
          themeMode: _themeMode(ctrl.themeMode),
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          supportedLocales: [
            const Locale('en'),
            ...kMaterialSupportedLanguages
                .where((tag) => tag != 'en')
                .map(Locale.new),
          ],
          locale: ctrl.labels['locale'] == null
              ? null
              : Locale.fromSubtags(
                  languageCode: ctrl.labels['locale']!.split('-').first,
                  countryCode: ctrl.labels['locale']!.split('-').length > 1
                      ? ctrl.labels['locale']!.split('-').last
                      : null,
                ),
          theme: MetrolistTheme.build(ctrl.lightScheme, ctrl.fontFamily),
          darkTheme: MetrolistTheme.build(
            ctrl.pureBlack
                ? ctrl.darkScheme.copyWith(
                    surface: Colors.black,
                    surfaceContainer: Colors.black,
                  )
                : ctrl.darkScheme,
            ctrl.fontFamily,
          ),
          builder: (context, child) {
            final media = MediaQuery.of(context);
            return FittedBox(
              fit: BoxFit.fill,
              child: SizedBox.fromSize(
                size: media.size / ctrl.density,
                child: MediaQuery(
                  data: media.copyWith(
                    size: media.size / ctrl.density,
                    devicePixelRatio: media.devicePixelRatio * ctrl.density,
                    disableAnimations:
                        ctrl.prefs.reduceMotion ||
                        MediaQuery.disableAnimationsOf(context),
                  ),
                  child: child!,
                ),
              ),
            );
          },
          home: AppShell(ctrl: ctrl),
        );
      },
    );
  }
}
