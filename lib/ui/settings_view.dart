import 'package:metrolist_flutter/ui/motion.dart';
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
    (
      'appearance',
      Icons.palette_outlined,
      'Appearance',
      'Theme mode and dynamic color',
    ),
    (
      'playback',
      Icons.play_arrow_rounded,
      'Player and audio',
      'Autoplay, queue lock, shuffle, repeat',
    ),
    (
      'account',
      Icons.person_outline_rounded,
      'Account & backup',
      'YouTube session and backup restore',
    ),
    (
      'about',
      Icons.info_outline_rounded,
      'About',
      'Version and keyboard shortcuts',
    ),
  ];

  String _sectionTitle(String id) {
    for (final s in _sections) {
      if (s.$1 == id) return s.$3;
    }
    return 'Settings';
  }

  String _repeatLabel(MetrolistController c) {
    switch (c.repeat) {
      case 'ALL':
        return c.label('repeat_mode_all', 'Repeat all');
      case 'ONE':
        return c.label('repeat_mode_one', 'Repeat one');
      default:
        return c.label('repeat_mode_off', 'Off');
    }
  }

  String _authSubtitle(MetrolistController c) {
    if (c.signing) return 'Signing in...';
    if (c.authFailed) {
      return c.label('error_unknown', 'Authentication failed');
    }
    switch (c.authStatus) {
      case 'checking':
        return 'Verifying YouTube session...';
      case 'verified':
        return 'Session verified';
      case 'unverified':
        return 'Signed in (session could not be verified)';
      case 'expired':
        return c.label(
          'youtube_session_expired_message',
          'YouTube session expired',
        );
      case 'missing':
        return 'Restore a backup archive to sign in';
      default:
        return c.signedIn ? 'Signed in' : 'Signed-out playback';
    }
  }

  Future<void> _showRestoreDialog(BuildContext context) async {
    final tc = TextEditingController();
    try {
      final path = await showDialog<String>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Restore account from backup'),
          content: TextField(
            controller: tc,
            autofocus: true,
            decoration: const InputDecoration(
              hintText: 'Path to Metrolist backup .zip',
            ),
            onSubmitted: (v) => Navigator.of(ctx).pop(v.trim()),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: Text(widget.ctrl.label('cancel', 'Cancel')),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(tc.text.trim()),
              child: const Text('Restore'),
            ),
          ],
        ),
      );
      if (path != null && path.isNotEmpty) {
        widget.ctrl.restoreAccount(path);
      }
    } finally {
      tc.dispose();
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.ctrl;
    final cs = Theme.of(context).colorScheme;
    final reducedMotion = MetrolistMotion.isReducedMotion(context);

    Widget transitionBuilder(Widget child, Animation<double> animation) {
      if (reducedMotion) return child;
      final fade = CurvedAnimation(
        parent: animation,
        curve: MetrolistMotion.fastFadeCurve,
        reverseCurve: MetrolistMotion.fastFadeCurve,
      );
      final scale = Tween<double>(begin: 0.96, end: 1.0).animate(
        CurvedAnimation(
          parent: animation,
          curve: MetrolistMotion.fastSpatialCurve,
        ),
      );
      return FadeTransition(
        opacity: fade,
        child: ScaleTransition(scale: scale, child: child),
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final narrow = constraints.maxWidth < 800;
        return Flex(
          direction: narrow ? Axis.vertical : Axis.horizontal,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (narrow)
              SizedBox(
                height: 54,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  children: [
                    for (final item in _sections)
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: ChoiceChip(
                          label: Text(item.$3),
                          selected: _section == item.$1,
                          onSelected: (_) => setState(() => _section = item.$1),
                        ),
                      ),
                  ],
                ),
              )
            else
              SizedBox(
                width: 248,
                child: ListView(
                  children: [
                    for (var i = 0; i < _sections.length; i++) ...[
                      _SettingsNavRow(
                        icon: _sections[i].$2,
                        title: _sections[i].$3,
                        subtitle: _sections[i].$4,
                        selected: _section == _sections[i].$1,
                        isFirst: i == 0,
                        isLast: i == _sections.length - 1,
                        onTap: () => setState(() => _section = _sections[i].$1),
                      ),
                      if (i < _sections.length - 1) const SizedBox(height: 3),
                    ],
                  ],
                ),
              ),
            if (!narrow) const SizedBox(width: 20),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  AnimatedSwitcher(
                    duration: reducedMotion
                        ? Duration.zero
                        : MetrolistMotion.fastSpatialDuration,
                    reverseDuration: reducedMotion
                        ? Duration.zero
                        : MetrolistMotion.fastEffectsDuration,
                    transitionBuilder: transitionBuilder,
                    layoutBuilder: (currentChild, previousChildren) => Stack(
                      alignment: Alignment.centerLeft,
                      children: [
                        ...previousChildren,
                        if (currentChild != null) currentChild,
                      ],
                    ),
                    child: Text(
                      _sectionTitle(_section),
                      key: ValueKey('title_$_section'),
                      style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.bold,
                        color: cs.onSurface,
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Expanded(
                    child: AnimatedSwitcher(
                      duration: reducedMotion
                          ? Duration.zero
                          : MetrolistMotion.fastSpatialDuration,
                      reverseDuration: reducedMotion
                          ? Duration.zero
                          : MetrolistMotion.fastEffectsDuration,
                      transitionBuilder: transitionBuilder,
                      child: KeyedSubtree(
                        key: ValueKey('body_$_section'),
                        child: _buildSectionBody(context, c, cs),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildSectionBody(
    BuildContext context,
    MetrolistController c,
    ColorScheme cs,
  ) {
    if (_section == 'appearance') {
      return ListView(
        padding: const EdgeInsets.only(bottom: 24),
        children: [
          _groupHeader(cs, 'Theme'),
          _SettingsGroupedRow(
            isFirst: true,
            isLast: false,
            title: 'Theme mode',
            subtitle: 'Follow system appearance or lock light / dark',
            trailing: DropdownButton<String>(
              value: c.themeMode,
              items: [
                for (final mode in ['system', 'light', 'dark'])
                  DropdownMenuItem(
                    value: mode,
                    child: Text(mode[0].toUpperCase() + mode.substring(1)),
                  ),
              ],
              onChanged: (mode) {
                if (mode != null) c.setThemeMode(mode);
              },
            ),
          ),
          const SizedBox(height: 4),
          _SettingsGroupedRow(
            isFirst: false,
            isLast: true,
            title: 'Colors from song artwork',
            subtitle:
                'Tint the app chrome using Material You from the current track',
            onTap: () => c.setDynamicColor(!c.dynamicColor),
            trailing: _expressiveSwitch(
              value: c.dynamicColor,
              onChanged: c.setDynamicColor,
            ),
          ),
        ],
      );
    }

    if (_section == 'playback') {
      return ListView(
        padding: const EdgeInsets.only(bottom: 24),
        children: [
          _groupHeader(cs, 'Playback'),
          _SettingsGroupedRow(
            isFirst: true,
            isLast: false,
            title: c.label('auto_load_more', 'Autoplay'),
            subtitle: 'Automatically queue similar tracks at the end',
            onTap: () => c.send('autoplay'),
            trailing: _expressiveSwitch(
              value: c.autoplay,
              onChanged: (_) => c.send('autoplay'),
            ),
          ),
          const SizedBox(height: 4),
          _SettingsGroupedRow(
            isFirst: false,
            isLast: false,
            title: c.label('lock_queue', 'Lock queue'),
            subtitle: 'Prevent accidental queue reordering or removal',
            onTap: () => c.send('queueLock ${!c.queueLocked}'),
            trailing: _expressiveSwitch(
              value: c.queueLocked,
              onChanged: (v) => c.send('queueLock $v'),
            ),
          ),
          const SizedBox(height: 4),
          _SettingsGroupedRow(
            isFirst: false,
            isLast: false,
            title: c.label('shuffle', 'Shuffle'),
            subtitle: 'Randomize playback order in the active queue',
            onTap: () => c.send('shuffle'),
            trailing: _expressiveSwitch(
              value: c.shuffle,
              onChanged: (_) => c.send('shuffle'),
            ),
          ),
          const SizedBox(height: 4),
          _SettingsGroupedRow(
            isFirst: false,
            isLast: true,
            title: c.label('repeat', 'Repeat'),
            subtitle: _repeatLabel(c),
            onTap: () => c.send('repeat'),
            trailing: FilledButton.tonalIcon(
              onPressed: () => c.send('repeat'),
              icon: Icon(
                c.repeat == 'ONE'
                    ? Icons.repeat_one_rounded
                    : Icons.repeat_rounded,
                size: 18,
              ),
              label: Text(_repeatLabel(c)),
            ),
          ),
        ],
      );
    }

    if (_section == 'account') {
      return ListView(
        padding: const EdgeInsets.only(bottom: 24),
        children: [
          _groupHeader(cs, 'YouTube Music'),
          _SettingsGroupedRow(
            isFirst: true,
            isLast: false,
            title: c.account.isNotEmpty
                ? c.account
                : (c.signedIn ? 'Signed in' : 'Not signed in'),
            subtitle: _authSubtitle(c),
            subtitleColor: (c.authFailed || c.authStatus == 'expired')
                ? cs.error
                : null,
            trailing: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (c.signedIn)
                  FilledButton.tonal(
                    onPressed: c.signing ? null : c.validateAccount,
                    child: const Text('Verify'),
                  ),
                if (c.signedIn)
                  FilledButton.tonal(
                    onPressed: c.signing ? null : c.signOut,
                    child: Text(c.label('logout', 'Sign out')),
                  ),
                if (c.supportsInteractiveAuth && !c.signedIn)
                  FilledButton(
                    onPressed: c.signing ? null : c.signIn,
                    child: Text(c.label('sign_in', 'Sign in')),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 4),
          _SettingsGroupedRow(
            isFirst: false,
            isLast: true,
            title: 'Restore from backup',
            subtitle: c.supportsInteractiveAuth
                ? 'Import YouTube Music credentials from a Metrolist .zip backup'
                : 'Import a Metrolist .zip backup to sign in on Linux',
            onTap: c.signing ? null : () => _showRestoreDialog(context),
            trailing: FilledButton.tonalIcon(
              onPressed: c.signing ? null : () => _showRestoreDialog(context),
              icon: const Icon(Icons.restore_rounded, size: 18),
              label: const Text('Restore'),
            ),
          ),
        ],
      );
    }

    const shortcuts = [
      ('Focus search', 'Ctrl+K'),
      ('Play / Pause', 'Ctrl+P'),
      ('Previous / Next track', 'Ctrl+Left / Ctrl+Right'),
      ('Mute / Unmute', 'Ctrl+M'),
    ];

    return ListView(
      padding: const EdgeInsets.only(bottom: 24),
      children: [
        _groupHeader(cs, 'Metrolist Flutter'),
        const _SettingsGroupedRow(
          isFirst: true,
          isLast: true,
          title: 'Metrolist Flutter 14.2.3',
          subtitle:
              'Flutter 3.38.10 Material 3 Desktop · Metrolist+ v14 Kotlin IPC backend · GPL-3.0',
        ),
        const SizedBox(height: 18),
        _groupHeader(cs, 'Keyboard Shortcuts'),
        for (var i = 0; i < shortcuts.length; i++) ...[
          _SettingsGroupedRow(
            isFirst: i == 0,
            isLast: i == shortcuts.length - 1,
            title: shortcuts[i].$1,
            trailing: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: cs.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                shortcuts[i].$2,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: cs.onSurfaceVariant,
                ),
              ),
            ),
          ),
          if (i < shortcuts.length - 1) const SizedBox(height: 4),
        ],
      ],
    );
  }

  Widget _groupHeader(ColorScheme cs, String title) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(6, 0, 6, 10),
      child: Text(
        title,
        style: TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w600,
          color: cs.primary,
        ),
      ),
    );
  }

  Widget _expressiveSwitch({
    required bool value,
    required ValueChanged<bool>? onChanged,
  }) {
    return Switch(
      value: value,
      onChanged: onChanged,
      thumbIcon: WidgetStateProperty.resolveWith<Icon?>(
        (states) => states.contains(WidgetState.selected)
            ? const Icon(Icons.check_rounded, size: 16)
            : const Icon(Icons.close_rounded, size: 16),
      ),
    );
  }
}

/// Expressive grouped navigation row matching v14 SharedSettingsScreen.SettingsNavigationRow.
class _SettingsNavRow extends StatefulWidget {
  const _SettingsNavRow({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.selected,
    required this.isFirst,
    required this.isLast,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final bool selected;
  final bool isFirst;
  final bool isLast;
  final VoidCallback onTap;

  @override
  State<_SettingsNavRow> createState() => _SettingsNavRowState();
}

class _SettingsNavRowState extends State<_SettingsNavRow> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final reducedMotion = MetrolistMotion.isReducedMotion(context);
    final expanded = _pressed || widget.selected;
    final top = (widget.isFirst || expanded) ? 20.0 : 5.0;
    final bottom = (widget.isLast || expanded) ? 20.0 : 5.0;
    final br = BorderRadius.vertical(
      top: Radius.circular(top),
      bottom: Radius.circular(bottom),
    );
    final bg = widget.selected
        ? cs.secondaryContainer
        : (_pressed ? cs.surfaceContainerHighest : cs.surfaceContainer);
    final iconColor = widget.selected
        ? cs.onSecondaryContainer
        : cs.onSurfaceVariant;
    final titleColor = widget.selected ? cs.onSecondaryContainer : cs.onSurface;

    return AnimatedContainer(
      duration: reducedMotion
          ? Duration.zero
          : MetrolistMotion.fastSpatialDuration,
      curve: MetrolistMotion.fastSpatialCurve,
      decoration: BoxDecoration(color: bg, borderRadius: br),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: br,
          onHighlightChanged: (v) {
            if (_pressed != v) setState(() => _pressed = v);
          },
          onTap: widget.onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
            child: Row(
              children: [
                Icon(widget.icon, size: 20, color: iconColor),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        widget.title,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: titleColor,
                        ),
                      ),
                      Text(
                        widget.subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11,
                          color: cs.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Expressive grouped setting row matching v14 SharedSettingsScreen.SettingsItemRow
/// + ShapeUtils.segmentedGroupShape.
class _SettingsGroupedRow extends StatefulWidget {
  const _SettingsGroupedRow({
    required this.isFirst,
    required this.isLast,
    required this.title,
    this.subtitle,
    this.subtitleColor,
    this.trailing,
    this.onTap,
  });

  final bool isFirst;
  final bool isLast;
  final String title;
  final String? subtitle;
  final Color? subtitleColor;
  final Widget? trailing;
  final VoidCallback? onTap;

  @override
  State<_SettingsGroupedRow> createState() => _SettingsGroupedRowState();
}

class _SettingsGroupedRowState extends State<_SettingsGroupedRow> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final reducedMotion = MetrolistMotion.isReducedMotion(context);
    final activePress = _pressed && widget.onTap != null;
    final top = (widget.isFirst || activePress) ? 20.0 : 5.0;
    final bottom = (widget.isLast || activePress) ? 20.0 : 5.0;
    final br = BorderRadius.vertical(
      top: Radius.circular(top),
      bottom: Radius.circular(bottom),
    );
    final bg = activePress ? cs.surfaceContainerHighest : cs.surfaceContainer;

    final content = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  widget.title,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w500,
                    color: cs.onSurface,
                  ),
                ),
                if (widget.subtitle != null && widget.subtitle!.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    widget.subtitle!,
                    style: TextStyle(
                      fontSize: 12,
                      color: widget.subtitleColor ?? cs.onSurfaceVariant,
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (widget.trailing != null) ...[
            const SizedBox(width: 14),
            widget.trailing!,
          ],
        ],
      ),
    );

    return Align(
      alignment: Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 760),
        child: AnimatedContainer(
          duration: reducedMotion
              ? Duration.zero
              : MetrolistMotion.fastSpatialDuration,
          curve: MetrolistMotion.fastSpatialCurve,
          decoration: BoxDecoration(color: bg, borderRadius: br),
          child: widget.onTap != null
              ? Material(
                  color: Colors.transparent,
                  child: InkWell(
                    borderRadius: br,
                    onHighlightChanged: (v) {
                      if (_pressed != v) setState(() => _pressed = v);
                    },
                    onTap: widget.onTap,
                    child: content,
                  ),
                )
              : content,
        ),
      ),
    );
  }
}
