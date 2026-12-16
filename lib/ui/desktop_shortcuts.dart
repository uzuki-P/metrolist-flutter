import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

const desktopShortcuts = [
  ('Play or pause', 'Space'),
  ('Previous or next track', 'P / N'),
  ('Previous or next track', 'Ctrl+Left / Right'),
  ('Seek backward or forward', 'Left / Right'),
  ('Seek to 0% through 90%', '0 to 9'),
  ('Volume', 'Up / Down or + / -'),
  ('Mute', 'M'),
  ('Shuffle or repeat', 'S / R'),
  ('Queue or lyrics', 'Q / L'),
  ('Now playing', 'T'),
  ('Lyrics on artwork', 'C'),
  ('Music video', 'V'),
  ('Fullscreen', 'F'),
  ('Focus search', 'Ctrl+F, Ctrl+K or /'),
  ('Refresh', 'F5'),
  ('Settings', 'Ctrl+,'),
  ('Application logs', 'Ctrl+Shift+L'),
  ('Show shortcuts', 'Ctrl+/ or Ctrl+`'),
  ('Dismiss or go back', 'Esc'),
  ('Move queue item', 'Alt+Up / Down'),
  ('Move to start or end', 'Alt+Home / End'),
  ('Remove queue item', 'Delete'),
  ('Copy selected lyrics', 'Ctrl+C'),
  ('Context menu', 'Shift+F10'),
];

void showDesktopShortcuts(BuildContext context) {
  showDialog<void>(
    context: context,
    builder: (context) {
      void close() => Navigator.pop(context);
      final theme = Theme.of(context);
      return CallbackShortcuts(
        bindings: {
          const SingleActivator(LogicalKeyboardKey.slash, control: true): close,
          const SingleActivator(LogicalKeyboardKey.backquote, control: true):
              close,
        },
        child: AlertDialog(
          title: const Text('Keyboard shortcuts'),
          content: SizedBox(
            width: 480,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (final (action, keys) in desktopShortcuts)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 5),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              action,
                              style: theme.textTheme.bodyMedium,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Flexible(
                            child: DecoratedBox(
                              decoration: ShapeDecoration(
                                color:
                                    theme.colorScheme.surfaceContainerHighest,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(10),
                                ),
                              ),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 6,
                                ),
                                child: Text(
                                  keys,
                                  style: theme.textTheme.labelLarge,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ),
          actions: [
            FilledButton(
              autofocus: true,
              onPressed: close,
              child: const Text('Done'),
            ),
          ],
        ),
      );
    },
  );
}
