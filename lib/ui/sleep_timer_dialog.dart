import 'package:flutter/material.dart';
import 'package:metrolist_flutter/services/backend_ipc.dart';

Future<void> showSleepTimerDialog(
  BuildContext context,
  MetrolistController ctrl,
) => showDialog<void>(
  context: context,
  builder: (_) => SleepTimerDialog(ctrl: ctrl),
);

String sleepTimerStatus(MetrolistController ctrl, SleepTimerState state) {
  if (!state.active) return ctrl.label('sleep_timer', 'Sleep timer');
  if (state.endOfSong) return 'Stops at the end of the song';
  final total = (state.remainingMs / 1000).ceil().clamp(0, 359999);
  final h = total ~/ 3600;
  final m = (total ~/ 60 % 60).toString().padLeft(2, '0');
  final s = (total % 60).toString().padLeft(2, '0');
  return '${h > 0 ? '$h:' : ''}$m:$s remaining';
}

/// Guests follow the host, so they only see the entry to stop their own timer.
bool sleepTimerAvailable(SleepTimerState state) => !state.guest || state.active;

/// Toolbar entry that stays highlighted while a timer runs.
class SleepTimerButton extends StatelessWidget {
  const SleepTimerButton({super.key, required this.ctrl, this.iconSize});

  final MetrolistController ctrl;
  final double? iconSize;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<SleepTimerState>(
    valueListenable: ctrl.sleepTimer,
    builder: (context, state, _) {
      if (!sleepTimerAvailable(state)) return const SizedBox.shrink();
      return IconButton(
        tooltip: sleepTimerStatus(ctrl, state),
        isSelected: state.active,
        iconSize: iconSize,
        icon: const Icon(Icons.bedtime_outlined),
        selectedIcon: const Icon(Icons.bedtime_rounded),
        onPressed: () => showSleepTimerDialog(context, ctrl),
      );
    },
  );
}

/// v14 SleepTimerDialog.kt: duration, end of song, options and saved defaults.
class SleepTimerDialog extends StatefulWidget {
  const SleepTimerDialog({super.key, required this.ctrl});

  final MetrolistController ctrl;

  @override
  State<SleepTimerDialog> createState() => _SleepTimerDialogState();
}

class _SleepTimerDialogState extends State<SleepTimerDialog> {
  late int _hours;
  late int _minutes;
  late bool _finish;
  late bool _fade;
  (int, bool, bool)? _saved;

  int get _total => _hours * 60 + _minutes;

  @override
  void initState() {
    super.initState();
    _loadDefaults();
  }

  void _loadDefaults() {
    final state = widget.ctrl.sleepTimer.value;
    final total = state.defaultMinutes.clamp(0, 1439);
    _hours = total ~/ 60;
    _minutes = total % 60;
    _finish = state.defaultFinish;
    _fade = state.defaultFade;
  }

  void _close() => Navigator.pop(context);

  void _start(int minutes, SleepTimerState state) {
    widget.ctrl.setSleepTimer(
      minutes,
      fade: _fade,
      finish: minutes > 0 && _finish && !state.live,
    );
    _close();
  }

  Widget _field(
    String label,
    int value,
    int count,
    ValueChanged<int> onChanged,
  ) {
    final text = Theme.of(context).textTheme;
    return Expanded(
      child: InputDecorator(
        decoration: InputDecoration(
          labelText: label,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(16)),
        ),
        child: DropdownButtonHideUnderline(
          child: DropdownButton<int>(
            key: ValueKey('sleep-$label'),
            value: value,
            isExpanded: true,
            itemHeight: null,
            menuMaxHeight: 320,
            style: text.headlineMedium,
            items: [
              for (var i = 0; i < count; i++)
                DropdownMenuItem(
                  value: i,
                  child: Center(child: Text(i.toString().padLeft(2, '0'))),
                ),
            ],
            onChanged: (v) => setState(() => onChanged(v!)),
          ),
        ),
      ),
    );
  }

  List<Widget> _setup(SleepTimerState state) {
    final selection = (_total, _finish, _fade);
    final saved = _saved == selection;
    return [
      Row(
        children: [
          _field('Hours', _hours, 24, (v) => _hours = v),
          const SizedBox(width: 12),
          _field('Minutes', _minutes, 60, (v) => _minutes = v),
        ],
      ),
      const SizedBox(height: 12),
      FilledButton.tonal(
        onPressed: state.live || widget.ctrl.track.id.isEmpty
            ? null
            : () => _start(0, state),
        child: const Text('End of song'),
      ),
      CheckboxListTile(
        contentPadding: EdgeInsets.zero,
        title: const Text('Finish current song'),
        subtitle: state.live
            ? const Text('Not available for live streams')
            : null,
        value: _finish && !state.live,
        onChanged: state.live ? null : (v) => setState(() => _finish = v!),
      ),
      CheckboxListTile(
        contentPadding: EdgeInsets.zero,
        title: const Text('Fade out'),
        value: _fade,
        onChanged: (v) => setState(() => _fade = v!),
      ),
      OutlinedButton.icon(
        onPressed: _total == 0 || saved
            ? null
            : () {
                widget.ctrl.setSleepTimer(
                  _total,
                  fade: _fade,
                  finish: _finish,
                  saveDefault: true,
                );
                setState(() => _saved = selection);
              },
        icon: Icon(saved ? Icons.check_rounded : Icons.save_outlined),
        label: Text(saved ? 'Saved' : 'Set as default'),
      ),
    ];
  }

  List<Widget> _running(SleepTimerState state) => [
    Semantics(
      liveRegion: state.endOfSong,
      child: Text(
        sleepTimerStatus(widget.ctrl, state),
        textAlign: TextAlign.center,
        style: Theme.of(context).textTheme.headlineSmall,
      ),
    ),
    if (state.finish)
      const Text('Finishes the current song', textAlign: TextAlign.center),
    if (state.fade) const Text('Fade out enabled', textAlign: TextAlign.center),
  ];

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<SleepTimerState>(
    valueListenable: widget.ctrl.sleepTimer,
    builder: (context, state, _) {
      final blocked = state.guest && !state.active;
      return AlertDialog(
        scrollable: true,
        insetPadding: const EdgeInsets.all(16),
        icon: const Icon(Icons.bedtime_outlined),
        title: Text(widget.ctrl.label('sleep_timer', 'Sleep timer')),
        content: SizedBox(
          width: 360,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: state.active
                ? _running(state)
                : blocked
                ? const [Text('The host controls playback for this session.')]
                : _setup(state),
          ),
        ),
        actions: [
          if (!state.active && !blocked)
            TextButton(
              onPressed: () => setState(_loadDefaults),
              child: const Text('Reset'),
            ),
          TextButton(
            onPressed: _close,
            child: Text(state.active || blocked ? 'Close' : 'Cancel'),
          ),
          if (state.active)
            FilledButton(
              onPressed: () {
                widget.ctrl.cancelSleepTimer();
                _close();
              },
              child: const Text('Cancel timer'),
            )
          else if (!blocked)
            FilledButton(
              onPressed: _total == 0 ? null : () => _start(_total, state),
              child: const Text('Start'),
            ),
        ],
      );
    },
  );
}
