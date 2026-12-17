import 'package:flutter/material.dart';
import 'package:metrolist_flutter/services/backend_ipc.dart';

Future<void> showSpeedDialog(BuildContext context, MetrolistController ctrl) =>
    showDialog<void>(
      context: context,
      builder: (_) => SpeedDialog(ctrl: ctrl),
    );

/// Shortcut to the speed, varispeed and pitch preferences in Sound settings.
class SpeedDialog extends StatelessWidget {
  const SpeedDialog({super.key, required this.ctrl});

  final MetrolistController ctrl;

  Widget _percent(String key, String label) {
    final raw = ctrl.advanced[key];
    final value = raw is num ? (raw * 100).round() : 100;
    final options = {for (var i = 50; i <= 200; i += 5) i, value}.toList()
      ..sort();
    return ListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(label),
      trailing: DropdownButton<int>(
        key: ValueKey(key),
        value: value,
        menuMaxHeight: 320,
        items: [
          for (final v in options)
            DropdownMenuItem(value: v, child: Text('$v%')),
        ],
        // As in v14, the host's speed applies while following a session.
        onChanged: key == 'playbackSpeed' && ctrl.sleepTimer.value.guest
            ? null
            : (v) => ctrl.send('preference $key ${v! / 100}'),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: ctrl,
    builder: (context, _) {
      final varispeed = ctrl.advanced['varispeed'] == true;
      return AlertDialog(
        scrollable: true,
        insetPadding: const EdgeInsets.all(16),
        icon: const Icon(Icons.speed_rounded),
        title: Text(varispeed ? 'Playback speed' : 'Speed and pitch'),
        content: SizedBox(
          width: 360,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _percent('playbackSpeed', 'Speed'),
              if (!varispeed) _percent('playbackPitch', 'Pitch'),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Varispeed'),
                subtitle: const Text('Change pitch with playback speed'),
                value: varispeed,
                onChanged: (v) => ctrl.send('preference varispeed $v'),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Done'),
          ),
        ],
      );
    },
  );
}
