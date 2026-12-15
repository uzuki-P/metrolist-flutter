import 'package:flutter/material.dart';
import 'package:metrolist_flutter/services/backend_ipc.dart';

class SettingsView extends StatefulWidget {
  const SettingsView({super.key, required this.ctrl});
  final MetrolistController ctrl;

  @override
  State<SettingsView> createState() => _SettingsViewState();
}

class _SettingsViewState extends State<SettingsView> {
  String _section = 'appearance';

  static const _sections = [
    ('appearance', Icons.palette_outlined, 'Appearance', 'Theme mode and dynamic color'),
    ('playback', Icons.play_arrow_rounded, 'Player and audio', 'Autoplay, queue lock, shuffle, repeat'),
    ('account', Icons.person_outline_rounded, 'Account & backup', 'YouTube session status'),
    ('about', Icons.info_outline_rounded, 'About', 'Version and keyboard shortcuts'),
  ];

  @override
  Widget build(BuildContext context) {
    final c = widget.ctrl;
    final cs = Theme.of(context).colorScheme;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 240,
          child: ListView(
            children: [
              for (final (id, icon, title, sub) in _sections)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Material(
                    color: _section == id ? cs.secondaryContainer : cs.surfaceContainer,
                    borderRadius: BorderRadius.circular(14),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(14),
                      onTap: () => setState(() => _section = id),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                        child: Row(
                          children: [
                            Icon(
                              icon,
                              size: 20,
                              color: _section == id ? cs.onSecondaryContainer : cs.onSurfaceVariant,
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    title,
                                    style: TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w600,
                                      color: _section == id
                                          ? cs.onSecondaryContainer
                                          : cs.onSurface,
                                    ),
                                  ),
                                  Text(
                                    sub,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(fontSize: 11, color: cs.onSurfaceVariant),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(width: 20),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.only(bottom: 24),
            children: [
              if (_section == 'appearance') ...[
                Text('Appearance', style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: cs.onSurface)),
                const SizedBox(height: 12),
                _card(context, 'Theme', [
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Theme mode'),
                    subtitle: const Text('Follow system appearance or lock light / dark'),
                    trailing: SegmentedButton<String>(
                      segments: const [
                        ButtonSegment(value: 'system', label: Text('System')),
                        ButtonSegment(value: 'light', label: Text('Light')),
                        ButtonSegment(value: 'dark', label: Text('Dark')),
                      ],
                      selected: {c.themeMode},
                      onSelectionChanged: (s) => c.setThemeMode(s.first),
                    ),
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Colors from song artwork'),
                    subtitle: const Text('Tint the app chrome using Material You from the current track'),
                    value: c.dynamicColor,
                    onChanged: c.setDynamicColor,
                  ),
                ]),
              ] else if (_section == 'playback') ...[
                Text('Player and audio', style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: cs.onSurface)),
                const SizedBox(height: 12),
                _card(context, 'Playback', [
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Autoplay'),
                    subtitle: const Text('Automatically queue similar tracks at the end'),
                    value: c.autoplay,
                    onChanged: (_) => c.send('autoplay'),
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Lock queue'),
                    subtitle: const Text('Prevent accidental queue reordering or removal'),
                    value: c.queueLocked,
                    onChanged: (v) => c.send('queueLock $v'),
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Shuffle'),
                    value: c.shuffle,
                    onChanged: (_) => c.send('shuffle'),
                  ),
                ]),
              ] else if (_section == 'account') ...[
                Text('Account & backup', style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: cs.onSurface)),
                const SizedBox(height: 12),
                _card(context, 'YouTube Music', [
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(c.account.isNotEmpty ? c.account : 'Not signed in'),
                    subtitle: Text(c.authStatus.isNotEmpty ? 'Session status: ${c.authStatus}' : 'Signed-out playback'),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (c.signedIn) ...[
                          FilledButton.tonal(
                            onPressed: () => c.send('validate'),
                            child: const Text('Verify'),
                          ),
                          const SizedBox(width: 8),
                          FilledButton.tonal(
                            onPressed: () => c.send('logout'),
                            child: const Text('Sign out'),
                          ),
                        ],
                      ],
                    ),
                  ),
                ]),
              ] else ...[
                Text('About', style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: cs.onSurface)),
                const SizedBox(height: 12),
                _card(context, 'Metrolist Flutter', [
                  const ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text('Metrolist Flutter 14.2.0'),
                    subtitle: Text('Flutter 3.32.8 Material 3 Desktop · Metrolist+ v14 Kotlin IPC backend · GPL-3.0'),
                  ),
                ]),
                const SizedBox(height: 12),
                _card(context, 'Keyboard Shortcuts', const [
                  ListTile(dense: true, contentPadding: EdgeInsets.zero, title: Text('Focus search'), trailing: Text('Ctrl+K')),
                  ListTile(dense: true, contentPadding: EdgeInsets.zero, title: Text('Play / Pause'), trailing: Text('Ctrl+P')),
                  ListTile(dense: true, contentPadding: EdgeInsets.zero, title: Text('Previous / Next track'), trailing: Text('Ctrl+Left / Ctrl+Right')),
                  ListTile(dense: true, contentPadding: EdgeInsets.zero, title: Text('Mute / Unmute'), trailing: Text('Ctrl+M')),
                ]),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _card(BuildContext context, String title, List<Widget> children) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      constraints: const BoxConstraints(maxWidth: 760),
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
      decoration: BoxDecoration(
        color: cs.surfaceContainer,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: cs.primary)),
          const SizedBox(height: 6),
          ...children,
        ],
      ),
    );
  }
}
