import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

const _playback = [
  ('Play or pause', 'Space'),
  ('Previous or next track', 'P / N'),
  ('Previous or next track', 'Ctrl+Left / Right'),
  ('Seek backward or forward', 'Left / Right'),
  ('Seek to 0% through 90%', '0 to 9'),
  ('Shuffle or repeat', 'S / R'),
  ('Now playing', 'T'),
];
const _volume = [('Volume', 'Up / Down or + / -'), ('Mute', 'M')];
const _video = [
  ('Music video', 'V'),
  ('Fullscreen', 'F'),
  ('Lyrics on artwork', 'C'),
];
const _navigation = [
  ('Focus search', 'Ctrl+F, Ctrl+K or /'),
  ('Queue or lyrics', 'Q / L'),
  ('Settings', 'Ctrl+,'),
  ('Show shortcuts', 'Ctrl+/ or Ctrl+`'),
  ('Application logs', 'Ctrl+Shift+L'),
  ('Dismiss or go back', 'Esc'),
  ('Refresh', 'F5'),
];
const _lists = [
  ('Move queue item', 'Alt+Up / Down'),
  ('Move to start or end', 'Alt+Home / End'),
  ('Remove queue item', 'Delete'),
  ('Copy selected lyrics', 'Ctrl+C'),
  ('Context menu', 'Shift+F10'),
];

const _categories = [
  ('Playback', _playback),
  ('Volume', _volume),
  ('Music video', _video),
  ('Navigation and interface', _navigation),
  ('Queue, lyrics and menus', _lists),
];

const desktopShortcuts = [
  ..._playback,
  ..._volume,
  ..._video,
  ..._navigation,
  ..._lists,
];

void showDesktopShortcuts(BuildContext context) {
  showDialog<void>(context: context, builder: (_) => const _ShortcutsDialog());
}

class _ShortcutsDialog extends StatefulWidget {
  const _ShortcutsDialog();

  @override
  State<_ShortcutsDialog> createState() => _ShortcutsDialogState();
}

class _ShortcutsDialogState extends State<_ShortcutsDialog> {
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Widget _row(ThemeData theme, String action, String keys) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 5),
    child: Row(
      children: [
        Expanded(child: Text(action, style: theme.textTheme.bodyMedium)),
        const SizedBox(width: 8),
        Flexible(
          child: DecoratedBox(
            decoration: ShapeDecoration(
              color: theme.colorScheme.surfaceContainerHighest,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              child: Text(keys, style: theme.textTheme.labelLarge),
            ),
          ),
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    void close() => Navigator.pop(context);
    final theme = Theme.of(context);
    final query = _search.text.trim().toLowerCase();
    bool matches((String, String) s) =>
        s.$1.toLowerCase().contains(query) ||
        s.$2.toLowerCase().contains(query);
    final shown = [
      for (final (title, items) in _categories)
        if (items.any(matches)) (title, items.where(matches).toList()),
    ];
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
          height: 560,
          child: Column(
            children: [
              TextField(
                controller: _search,
                autofocus: true,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  hintText: 'Search shortcuts',
                  prefixIcon: const Icon(Icons.search_rounded),
                  suffixIcon: query.isEmpty
                      ? null
                      : IconButton(
                          tooltip: 'Clear',
                          onPressed: () => setState(_search.clear),
                          icon: const Icon(Icons.close_rounded),
                        ),
                ),
              ),
              const SizedBox(height: 8),
              Expanded(
                child: shown.isEmpty
                    ? Center(
                        child: Text(
                          'No shortcuts matching "${_search.text.trim()}"',
                        ),
                      )
                    : ListView(
                        children: [
                          for (final (title, items) in shown) ...[
                            Padding(
                              padding: const EdgeInsets.only(
                                top: 12,
                                bottom: 4,
                              ),
                              child: Text(
                                title,
                                style: theme.textTheme.labelLarge?.copyWith(
                                  color: theme.colorScheme.primary,
                                ),
                              ),
                            ),
                            for (final (action, keys) in items)
                              _row(theme, action, keys),
                          ],
                        ],
                      ),
              ),
            ],
          ),
        ),
        actions: [FilledButton(onPressed: close, child: const Text('Done'))],
      ),
    );
  }
}
