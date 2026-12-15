import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:metrolist_flutter/models/models.dart';
import 'package:metrolist_flutter/services/backend_ipc.dart';
import 'package:metrolist_flutter/ui/bottom_player.dart';
import 'package:metrolist_flutter/ui/history_stats_view.dart';
import 'package:metrolist_flutter/ui/home_view.dart';
import 'package:metrolist_flutter/ui/library_view.dart';
import 'package:metrolist_flutter/ui/now_playing_view.dart';
import 'package:metrolist_flutter/ui/settings_view.dart';
import 'package:metrolist_flutter/ui/widgets.dart';

class AppShell extends StatefulWidget {
  const AppShell({super.key, required this.ctrl});
  final MetrolistController ctrl;

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  final TextEditingController _searchCtrl = TextEditingController();
  final FocusNode _searchFocus = FocusNode();

  @override
  void dispose() {
    _searchCtrl.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  int _selectedRailIndex(MetrolistController c) {
    if (c.route == 'home' || c.route.startsWith('home ')) return 0;
    if (c.isLibraryRoute()) return 1;
    if (c.route == 'history') return 2;
    if (c.route.startsWith('stats')) return 3;
    return 0;
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.ctrl;
    final cs = Theme.of(context).colorScheme;
    final compact = MediaQuery.sizeOf(context).width < 900;
    final narrowRail = compact || c.railCollapsed;

    if (_searchCtrl.text != c.query && !_searchFocus.hasFocus) {
      _searchCtrl.text = c.query;
    }

    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.keyK, control: true): () =>
            _searchFocus.requestFocus(),
        const SingleActivator(LogicalKeyboardKey.keyP, control: true): c.togglePlay,
        const SingleActivator(LogicalKeyboardKey.arrowLeft, control: true): () =>
            c.send('previous'),
        const SingleActivator(LogicalKeyboardKey.arrowRight, control: true): () =>
            c.send('next'),
        const SingleActivator(LogicalKeyboardKey.keyM, control: true): c.toggleMute,
      },
      child: Focus(
        autofocus: true,
        child: Scaffold(
          backgroundColor: cs.surfaceContainer,
          body: Column(
            children: [
              // Metrolist+ v14 Top Bar
              SizedBox(
                height: 54,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 8, 14, 4),
                  child: Row(
                    children: [
                      IconButton(
                        onPressed: c.canBack ? c.goBack : null,
                        icon: const Icon(Icons.arrow_back_rounded, size: 20),
                        tooltip: c.label('back', 'Back'),
                      ),
                      IconButton(
                        onPressed: c.canForward ? c.goForward : null,
                        icon: const Icon(Icons.arrow_forward_rounded, size: 20),
                        tooltip: 'Forward',
                      ),
                      IconButton(
                        onPressed: c.refresh,
                        icon: const Icon(Icons.refresh_rounded, size: 20),
                        tooltip: c.label('retry', 'Refresh'),
                      ),
                      Expanded(
                        child: Center(
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 480),
                            child: Container(
                              height: 38,
                              padding: const EdgeInsets.symmetric(horizontal: 14),
                              decoration: BoxDecoration(
                                color: cs.surfaceContainerHigh,
                                borderRadius: BorderRadius.circular(19),
                              ),
                              child: Row(
                                children: [
                                  Icon(Icons.search_rounded, size: 18, color: cs.onSurfaceVariant),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: TextField(
                                      controller: _searchCtrl,
                                      focusNode: _searchFocus,
                                      onChanged: c.setQuery,
                                      onSubmitted: c.submitSearch,
                                      style: const TextStyle(fontSize: 14),
                                      decoration: InputDecoration(
                                        hintText: 'Search music...',
                                        hintStyle: TextStyle(color: cs.onSurfaceVariant),
                                        isDense: true,
                                        border: InputBorder.none,
                                      ),
                                    ),
                                  ),
                                  if (c.query.isNotEmpty)
                                    IconButton(
                                      visualDensity: VisualDensity.compact,
                                      iconSize: 16,
                                      onPressed: () {
                                        _searchCtrl.clear();
                                        c.setQuery('');
                                        if (c.route.startsWith('search ')) {
                                          c.openLibraryTab(c.libraryTab);
                                        }
                                      },
                                      icon: const Icon(Icons.close_rounded),
                                    )
                                  else
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                      decoration: BoxDecoration(
                                        color: cs.surfaceContainer,
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                      child: Text(
                                        'Ctrl+K',
                                        style: TextStyle(fontSize: 11, color: cs.onSurfaceVariant),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                      // Circular Account Avatar + Settings Menu
                      PopupMenuButton<String>(
                        tooltip: c.account.isNotEmpty ? c.account : 'Account & Settings',
                        offset: const Offset(0, 42),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
                        onSelected: (v) {
                          if (v == 'settings') {
                            c.open('settings', 'Settings');
                          } else if (v == 'validate') {
                            c.send('validate');
                          } else if (v == 'logout') {
                            c.send('logout');
                          }
                        },
                        itemBuilder: (_) => [
                          PopupMenuItem(
                            enabled: false,
                            child: Text(
                              c.account.isNotEmpty ? c.account : 'Account',
                              style: TextStyle(fontWeight: FontWeight.w600, color: cs.onSurface),
                            ),
                          ),
                          const PopupMenuDivider(),
                          const PopupMenuItem(
                            value: 'settings',
                            child: ListTile(
                              dense: true,
                              contentPadding: EdgeInsets.zero,
                              leading: Icon(Icons.settings_rounded, size: 20),
                              title: Text('Settings'),
                            ),
                          ),
                          if (c.signedIn) ...[
                            const PopupMenuItem(
                              value: 'validate',
                              child: ListTile(
                                dense: true,
                                contentPadding: EdgeInsets.zero,
                                leading: Icon(Icons.refresh_rounded, size: 20),
                                title: Text('Verify session'),
                              ),
                            ),
                            const PopupMenuItem(
                              value: 'logout',
                              child: ListTile(
                                dense: true,
                                contentPadding: EdgeInsets.zero,
                                leading: Icon(Icons.logout_rounded, size: 20),
                                title: Text('Sign out'),
                              ),
                            ),
                          ],
                        ],
                        child: CircleAvatar(
                          radius: 17,
                          backgroundColor: cs.primaryContainer,
                          foregroundColor: cs.onPrimaryContainer,
                          child: const Icon(Icons.person_rounded, size: 19),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              // Main body: Nav Rail + Inset Content Sheet + Right Side Sheet
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(8, 4, 14, 0),
                  child: Row(
                    children: [
                      // Left Navigation Rail / Drawer
                      AnimatedContainer(
                        duration: const Duration(milliseconds: 220),
                        curve: Curves.easeOutCubic,
                        width: narrowRail ? 76 : 224,
                        child: Column(
                          children: [
                            SizedBox(
                              height: 44,
                              child: Row(
                                mainAxisAlignment: narrowRail
                                    ? MainAxisAlignment.center
                                    : MainAxisAlignment.start,
                                children: [
                                  IconButton(
                                    onPressed: compact
                                        ? () => c.openLibraryTab('playlists')
                                        : c.toggleRail,
                                    icon: const Icon(Icons.menu_rounded, size: 22),
                                    tooltip: 'Toggle sidebar',
                                  ),
                                  if (!narrowRail) ...[
                                    const SizedBox(width: 6),
                                    Text(
                                      'Metrolist+',
                                      style: TextStyle(
                                        fontSize: 18,
                                        fontWeight: FontWeight.bold,
                                        color: cs.primary,
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                            if (narrowRail)
                              Expanded(
                                child: NavigationRail(
                                  selectedIndex: _selectedRailIndex(c),
                                  labelType: NavigationRailLabelType.all,
                                  onDestinationSelected: (i) {
                                    switch (i) {
                                      case 0:
                                        c.open('home', c.label('home', 'Home'));
                                      case 1:
                                        c.openLibraryTab(c.libraryTab);
                                      case 2:
                                        c.open('history', 'History');
                                      case 3:
                                        c.open('stats week', 'Statistics');
                                    }
                                  },
                                  destinations: const [
                                    NavigationRailDestination(
                                      icon: Icon(Icons.home_outlined),
                                      selectedIcon: Icon(Icons.home_rounded),
                                      label: Text('Home'),
                                    ),
                                    NavigationRailDestination(
                                      icon: Icon(Icons.library_music_outlined),
                                      selectedIcon: Icon(Icons.library_music_rounded),
                                      label: Text('Library'),
                                    ),
                                    NavigationRailDestination(
                                      icon: Icon(Icons.history_rounded),
                                      selectedIcon: Icon(Icons.history_rounded),
                                      label: Text('History'),
                                    ),
                                    NavigationRailDestination(
                                      icon: Icon(Icons.show_chart_rounded),
                                      selectedIcon: Icon(Icons.show_chart_rounded),
                                      label: Text('Statistics'),
                                    ),
                                  ],
                                ),
                              )
                            else
                              Expanded(
                                child: ListView(
                                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                                  children: [
                                    _drawerTile(
                                      context,
                                      icon: Icons.home_rounded,
                                      title: 'Home',
                                      active: _selectedRailIndex(c) == 0 && c.route.startsWith('home'),
                                      onTap: () => c.open('home', c.label('home', 'Home')),
                                    ),
                                    _drawerTile(
                                      context,
                                      icon: Icons.library_music_rounded,
                                      title: 'Library',
                                      active: c.isLibraryRoute(),
                                      onTap: () => c.openLibraryTab(c.libraryTab),
                                    ),
                                    _drawerTile(
                                      context,
                                      icon: Icons.history_rounded,
                                      title: 'History',
                                      active: c.route == 'history',
                                      onTap: () => c.open('history', 'History'),
                                    ),
                                    _drawerTile(
                                      context,
                                      icon: Icons.show_chart_rounded,
                                      title: 'Statistics',
                                      active: c.route.startsWith('stats'),
                                      onTap: () => c.open('stats week', 'Statistics'),
                                    ),
                                    const Divider(height: 18),
                                    for (final pl in c.playlists)
                                      _drawerTile(
                                        context,
                                        art: pl.art,
                                        title: pl.title,
                                        trailing: '${pl.count}',
                                        active: c.route == 'playlist ${pl.index}',
                                        onTap: () => c.open('playlist ${pl.index}', pl.title),
                                      ),
                                    const Divider(height: 18),
                                    _drawerTile(
                                      context,
                                      icon: Icons.settings_rounded,
                                      title: 'Settings',
                                      active: c.route == 'settings',
                                      onTap: () => c.open('settings', 'Settings'),
                                    ),
                                  ],
                                ),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      // Main Inset Rounded Content Sheet
                      Expanded(
                        child: Container(
                          decoration: BoxDecoration(
                            color: cs.surface,
                            borderRadius: BorderRadius.circular(24),
                          ),
                          clipBehavior: Clip.antiAlias,
                          padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
                          child: _buildMainContent(context, c, compact),
                        ),
                      ),
                      // Right-side Queue / Lyrics Side Sheet
                      if (!compact && c.sideSheet.isNotEmpty) ...[
                        const SizedBox(width: 10),
                        _RightSideSheet(ctrl: c),
                      ],
                    ],
                  ),
                ),
              ),
              if (c.error.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 2),
                  child: Text(
                    c.error,
                    maxLines: 2,
                    style: TextStyle(fontSize: 12, color: cs.error),
                  ),
                ),
              BottomPlayer(ctrl: c, compact: compact),
            ],
          ),
        ),
      ),
    );
  }

  Widget _drawerTile(
    BuildContext context, {
    IconData? icon,
    String? art,
    required String title,
    String? trailing,
    required bool active,
    required VoidCallback onTap,
  }) {
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 2),
      child: Material(
        color: active ? cs.secondaryContainer : Colors.transparent,
        borderRadius: BorderRadius.circular(22),
        child: InkWell(
          borderRadius: BorderRadius.circular(22),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Row(
              children: [
                if (art != null && art.isNotEmpty)
                  MetrolistArtwork(url: art, size: 24, radius: 6)
                else
                  Icon(
                    icon ?? Icons.queue_music_rounded,
                    size: 20,
                    color: active ? cs.onSecondaryContainer : cs.onSurfaceVariant,
                  ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: active ? FontWeight.w600 : FontWeight.w500,
                      color: active ? cs.onSecondaryContainer : cs.onSurface,
                    ),
                  ),
                ),
                if (trailing != null)
                  Text(trailing, style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant)),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildMainContent(BuildContext context, MetrolistController c, bool compact) {
    if (c.route == 'settings') return SettingsView(ctrl: c);
    if (c.route == 'now_playing') return NowPlayingView(ctrl: c, compact: compact);
    if (c.route == 'history') return HistoryView(ctrl: c);
    if (c.route.startsWith('stats')) return StatsView(ctrl: c);
    if (c.isLibraryRoute()) return LibraryView(ctrl: c, compact: compact);
    if (c.isShelfRoute()) return HomeBrowseView(ctrl: c, compact: compact);
    return DetailTracksView(ctrl: c, compact: compact);
  }
}

class _RightSideSheet extends StatelessWidget {
  const _RightSideSheet({required this.ctrl});
  final MetrolistController ctrl;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final isLyrics = ctrl.sideSheet == 'lyrics';
    final totalSec = ctrl.queueItems.fold<int>(0, (sum, s) => sum + (s.seconds > 0 ? s.seconds : 0));
    final h = totalSec ~/ 3600;
    final m = (totalSec % 3600) ~/ 60;
    final sec = totalSec % 60;
    final durLabel = h > 0
        ? '$h:${m.toString().padLeft(2, '0')}:${sec.toString().padLeft(2, '0')}'
        : '$m:${sec.toString().padLeft(2, '0')}';

    return Container(
      width: 336,
      decoration: BoxDecoration(
        color: cs.surface,
        borderRadius: BorderRadius.circular(24),
      ),
      clipBehavior: Clip.antiAlias,
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      isLyrics ? ctrl.label('lyrics', 'Lyrics') : ctrl.label('queue', 'Queue'),
                      style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: cs.onSurface),
                    ),
                    if (!isLyrics)
                      Text(
                        '${ctrl.queueItems.length} tracks · $durLabel',
                        style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
                      ),
                  ],
                ),
              ),
              if (!isLyrics)
                IconButton.filledTonal(
                  onPressed: () => ctrl.send('queueLock ${!ctrl.queueLocked}'),
                  icon: Icon(
                    ctrl.queueLocked ? Icons.lock_rounded : Icons.lock_open_rounded,
                    size: 18,
                  ),
                  tooltip: ctrl.queueLocked ? 'Unlock queue' : 'Lock queue',
                ),
              IconButton(
                onPressed: ctrl.closeSheet,
                icon: const Icon(Icons.close_rounded, size: 20),
                tooltip: 'Close',
              ),
            ],
          ),
          const SizedBox(height: 10),
          Expanded(
            child: isLyrics ? _buildLyrics(context, cs) : _buildQueue(context, cs),
          ),
        ],
      ),
    );
  }

  Widget _buildLyrics(BuildContext context, ColorScheme cs) {
    if (ctrl.sheetLyricsWaiting) {
      return Center(child: Text(ctrl.label('loading', 'Loading...')));
    }
    if (ctrl.sheetLyrics.isEmpty) {
      return Center(
        child: Text(
          ctrl.label('lyrics_not_found', 'Lyrics not found'),
          style: TextStyle(color: cs.onSurfaceVariant),
        ),
      );
    }
    return ListView.builder(
      itemCount: ctrl.sheetLyrics.length,
      itemBuilder: (context, i) {
        final line = ctrl.sheetLyrics[i];
        final active = ctrl.activeLyricIndex == line.index;
        return InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: line.timeMs >= 0 ? () => ctrl.send('seek ${line.timeMs}') : null,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
            decoration: BoxDecoration(
              color: active ? cs.secondaryContainer.withValues(alpha: 0.5) : Colors.transparent,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Text(
              line.text,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: active ? 18 : 16,
                fontWeight: FontWeight.bold,
                color: active ? cs.primary : cs.onSurfaceVariant.withValues(alpha: 0.72),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildQueue(BuildContext context, ColorScheme cs) {
    if (ctrl.queueItems.isEmpty) {
      return Center(
        child: Text(
          ctrl.label('top_playlist_empty', 'Queue is empty'),
          style: TextStyle(color: cs.onSurfaceVariant),
        ),
      );
    }
    return ReorderableListView.builder(
      buildDefaultDragHandles: !ctrl.queueLocked,
      itemCount: ctrl.queueItems.length,
      onReorder: (oldIndex, newIndex) {
        if (ctrl.queueLocked) return;
        if (newIndex > oldIndex) newIndex--;
        if (oldIndex == newIndex) return;
        final fromKey = ctrl.queueItems[oldIndex].key;
        final toKey = ctrl.queueItems[newIndex].key;
        ctrl.send('move $fromKey $toKey');
      },
      itemBuilder: (context, i) {
        final t = ctrl.queueItems[i];
        final current = t.id == ctrl.track.id && t.key == ctrl.track.key;
        return Material(
          key: ValueKey(t.key),
          color: current ? cs.primaryContainer.withValues(alpha: 0.55) : Colors.transparent,
          borderRadius: BorderRadius.circular(14),
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: () => ctrl.send('queuePlay ${t.key}'),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
              child: Row(
                children: [
                  MetrolistArtwork(url: t.art, size: 40, radius: 8),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          t.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: current ? cs.primary : cs.onSurface,
                          ),
                        ),
                        Text(
                          t.seconds > 0
                              ? '${t.artist} · ${formatClock(t.seconds * 1000)}'
                              : t.artist,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
                        ),
                      ],
                    ),
                  ),
                  if (!ctrl.queueLocked)
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      iconSize: 18,
                      onPressed: () => ctrl.send('queueRemove ${t.key}'),
                      icon: const Icon(Icons.close_rounded),
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
