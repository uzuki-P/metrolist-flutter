import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:metrolist_flutter/ui/desktop_shortcuts.dart';
import 'package:metrolist_flutter/ui/queue_panel.dart';
import 'package:metrolist_flutter/services/backend_ipc.dart';
import 'package:metrolist_flutter/ui/bottom_player.dart';
import 'package:metrolist_flutter/ui/history_stats_view.dart';
import 'package:metrolist_flutter/ui/home_view.dart';
import 'package:metrolist_flutter/ui/library_view.dart';
import 'package:metrolist_flutter/ui/motion.dart';
import 'package:metrolist_flutter/ui/now_playing_view.dart';
import 'package:metrolist_flutter/ui/search_overlay.dart';
import 'package:metrolist_flutter/ui/settings_view.dart';
import 'package:metrolist_flutter/ui/widgets.dart';

class AppShell extends StatefulWidget {
  const AppShell({super.key, required this.ctrl});
  final MetrolistController ctrl;

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> with TickerProviderStateMixin {
  final TextEditingController _searchCtrl = TextEditingController();
  final FocusNode _searchFocus = FocusNode();
  late final SearchSuggestions _suggestions = SearchSuggestions(widget.ctrl);
  String? _syncedRoute, _syncedQuery;

  late final AnimationController _sideSheetCtrl;
  late final CurvedAnimation _sideSheetSizeAnim;
  late final CurvedAnimation _sideSheetFadeAnim;
  late final AnimationController _bottomPlayerCtrl;
  late final CurvedAnimation _bottomPlayerAnim;

  String _lastSheetKind = 'queue';
  double get _preferredSidePaneWidth => _lastSheetKind == 'lyrics'
      ? widget.ctrl.lyricsWidth
      : widget.ctrl.queueWidth;
  set _preferredSidePaneWidth(double width) {
    if (_lastSheetKind == 'lyrics') {
      widget.ctrl.lyricsWidth = width;
    } else {
      widget.ctrl.queueWidth = width;
    }
  }

  void _savePaneWidth() => widget.ctrl.send(
    'preference ${_lastSheetKind}Width $_preferredSidePaneWidth',
  );
  bool _compactSearchOpen = false;

  @override
  void initState() {
    super.initState();
    widget.ctrl.queueRemoval.addListener(_removedQueue);
    widget.ctrl.queueSaveResult.addListener(_savedQueue);
    _searchFocus.addListener(_onSearchFocus);
    _sideSheetCtrl = AnimationController(
      vsync: this,
      duration: MetrolistMotion.sidePaneEnterDuration,
      reverseDuration: MetrolistMotion.sidePaneExitDuration,
      value: _shouldShowExternalSideSheet(widget.ctrl) ? 1.0 : 0.0,
    );
    _sideSheetSizeAnim = CurvedAnimation(
      parent: _sideSheetCtrl,
      curve: MetrolistMotion.sidePaneEnter,
      reverseCurve: MetrolistMotion.sidePaneExit,
    );
    _sideSheetFadeAnim = CurvedAnimation(
      parent: _sideSheetCtrl,
      curve: const Interval(0, 200 / 300, curve: Curves.easeOutCubic),
      reverseCurve: const Interval(
        1 - 150 / 220,
        1,
        curve: Curves.easeOutCubic,
      ),
    );
    _bottomPlayerCtrl = AnimationController(
      vsync: this,
      duration: MetrolistMotion.playerVisibilityDuration,
      reverseDuration: MetrolistMotion.playerVisibilityDuration,
      value: widget.ctrl.track.id.isEmpty || widget.ctrl.route == 'now_playing'
          ? 0.0
          : 1.0,
    );
    _bottomPlayerAnim = CurvedAnimation(
      parent: _bottomPlayerCtrl,
      curve: MetrolistMotion.fastEffectsCurve,
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncShellAnimations(context, widget.ctrl);
  }

  @override
  void didUpdateWidget(covariant AppShell oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.ctrl != widget.ctrl) {
      oldWidget.ctrl.queueRemoval.removeListener(_removedQueue);
      oldWidget.ctrl.queueSaveResult.removeListener(_savedQueue);
      widget.ctrl.queueRemoval.addListener(_removedQueue);
      widget.ctrl.queueSaveResult.addListener(_savedQueue);
    }
    _syncShellAnimations(context, widget.ctrl);
  }

  @override
  void dispose() {
    widget.ctrl.queueRemoval.removeListener(_removedQueue);
    widget.ctrl.queueSaveResult.removeListener(_savedQueue);
    _searchFocus.removeListener(_onSearchFocus);
    _suggestions.dispose();
    _searchCtrl.dispose();
    _searchFocus.dispose();
    _sideSheetSizeAnim.dispose();
    _sideSheetFadeAnim.dispose();
    _sideSheetCtrl.dispose();
    _bottomPlayerAnim.dispose();
    _bottomPlayerCtrl.dispose();
    super.dispose();
  }

  void _onSearchFocus() {
    if (_searchFocus.hasFocus) {
      _suggestions.open(_searchCtrl.text);
    } else {
      _suggestions.close();
    }
  }

  // Only library pages filter as you type. Elsewhere the global field stays
  // independent of the page and of the playlist filter.
  void _onSearchChanged(String value) {
    _suggestions.update(value);
    final c = widget.ctrl;
    if (c.isLibraryRoute()) c.setQuery(value);
  }

  void _submitSearch(String value) {
    _suggestions.close();
    _searchFocus.unfocus();
    widget.ctrl.submitSearch(value);
  }

  void _closeCompactSearch() {
    setState(() => _compactSearchOpen = false);
    _searchFocus.unfocus();
  }

  void _removedQueue() {
    final ctrl = widget.ctrl;
    final id = ctrl.queueRemoval.value;
    if (id == null) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: const Text('Removed from queue'),
          action: SnackBarAction(
            label: 'Undo',
            onPressed: () => ctrl.send('queueUndo $id'),
          ),
        ),
      );
  }

  void _savedQueue() {
    final ok = widget.ctrl.queueSaveResult.value;
    if (ok == null) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(ok ? 'Queue saved to playlists' : 'Could not save queue'),
      ),
    );
  }

  void _escape() {
    final c = widget.ctrl;
    final focus = FocusManager.instance.primaryFocus;
    if (_suggestions.isOpen &&
        _searchFocus.hasFocus &&
        _suggestions.hasContent) {
      _suggestions.close();
    } else if (_compactSearchOpen) {
      _closeCompactSearch();
    } else if (focus?.context?.findAncestorWidgetOfExactType<EditableText>() !=
        null) {
      focus!.unfocus();
    } else if (c.sideSheet.isNotEmpty) {
      c.closeSheet();
    } else if (c.fullscreen) {
      c.toggleFullscreen();
    } else if (c.canBack) {
      c.goBack();
    }
  }

  void _onPointerDown(PointerDownEvent event) {
    final c = widget.ctrl;
    if (event.buttons & kBackMouseButton != 0) {
      _escape();
    } else if (event.buttons & kForwardMouseButton != 0) {
      _searchFocus.unfocus();
      if (c.canForward) c.goForward();
    }
  }

  bool _shouldShowExternalSideSheet(MetrolistController c) {
    if (c.sideSheet.isEmpty) return false;
    if (c.route == 'now_playing') return false;
    return true;
  }

  void _syncShellAnimations(BuildContext context, MetrolistController c) {
    final reduced = MetrolistMotion.isReducedMotion(context);

    final layout = AdaptiveLayoutMetrics.of(context);
    final rail = layout.isMedium || c.railCollapsed
        ? AdaptiveLayoutMetrics.railCollapsedWidth
        : AdaptiveLayoutMetrics.railExpandedWidth;
    final overlay = AdaptiveLayoutMetrics.sideSheetOverlaysContent(
      layout.width - ((layout.useBottomNavBar || c.bottomNav) ? 16 : rail + 28),
    );
    _sideSheetCtrl.duration = overlay
        ? MetrolistMotion.overlayDrawerDuration
        : MetrolistMotion.sidePaneEnterDuration;
    _sideSheetCtrl.reverseDuration = overlay
        ? MetrolistMotion.overlayDrawerDuration
        : MetrolistMotion.sidePaneExitDuration;
    final showSheet = _shouldShowExternalSideSheet(c);
    if (showSheet) {
      _lastSheetKind = c.sideSheet;
    }
    final sheetTarget = showSheet ? 1.0 : 0.0;
    if (_sideSheetCtrl.value != sheetTarget || _sideSheetCtrl.isAnimating) {
      if (reduced) {
        _sideSheetCtrl.value = sheetTarget;
      } else if (showSheet) {
        if (_sideSheetCtrl.status != AnimationStatus.forward &&
            _sideSheetCtrl.value < 1.0) {
          _sideSheetCtrl.forward();
        }
      } else {
        if (_sideSheetCtrl.status != AnimationStatus.reverse &&
            _sideSheetCtrl.value > 0.0) {
          _sideSheetCtrl.reverse();
        }
      }
    }

    final showBottomPlayer = c.track.id.isNotEmpty && c.route != 'now_playing';
    final playerTarget = showBottomPlayer ? 1.0 : 0.0;
    if (_bottomPlayerCtrl.value != playerTarget ||
        _bottomPlayerCtrl.isAnimating) {
      if (reduced) {
        _bottomPlayerCtrl.value = playerTarget;
      } else if (showBottomPlayer) {
        if (_bottomPlayerCtrl.status != AnimationStatus.forward &&
            _bottomPlayerCtrl.value < 1.0) {
          _bottomPlayerCtrl.forward();
        }
      } else {
        if (_bottomPlayerCtrl.status != AnimationStatus.reverse &&
            _bottomPlayerCtrl.value > 0.0) {
          _bottomPlayerCtrl.reverse();
        }
      }
    }
  }

  int _selectedNavIndex(MetrolistController c) {
    if (c.route == 'home' || c.route.startsWith('home ')) return 0;
    if (c.isLibraryRoute()) return 1;
    if (c.route == 'history') return 2;
    if (c.route.startsWith('stats')) return 3;
    return 0;
  }

  void _navigateTopDestination(MetrolistController c, int index) {
    switch (index) {
      case 0:
        c.open('home', c.label('home', 'Home'));
      case 1:
        c.openLibraryTab(c.libraryTab);
      case 2:
        c.open('history', c.label('history', 'History'));
      case 3:
        c.open('stats week', c.label('statistics', 'Statistics'));
    }
  }

  void _focusSearch(AdaptiveLayoutMetrics layout) {
    final c = widget.ctrl;
    if (c.floatingSearch || c.route == 'now_playing') {
      showFloatingSearch(context, c).then((value) {
        if (mounted && value != null) c.submitSearch(value);
      });
      return;
    }
    if (layout.hideTopBarSearch && !_compactSearchOpen) {
      setState(() => _compactSearchOpen = true);
    }
    _searchFocus.requestFocus();
    if (_searchFocus.hasFocus) _suggestions.open(_searchCtrl.text);
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.ctrl;
    final cs = Theme.of(context).colorScheme;
    final layout = AdaptiveLayoutMetrics.of(context);
    final reduced = MetrolistMotion.isReducedMotion(context);
    final compact = layout.width < 900.0;
    final expandedPlayer = c.route == 'now_playing';
    final useBottomNav = layout.useBottomNavBar || c.bottomNav;
    if (c.focusStartupSearch) {
      c.focusStartupSearch = false;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _focusSearch(layout);
      });
    }
    final narrowRail = layout.isMedium || c.railCollapsed;

    if (_syncedRoute != c.route || _syncedQuery != c.query) {
      _syncedRoute = c.route;
      _syncedQuery = c.query;
      if (_searchCtrl.text != c.query && !_searchFocus.hasFocus) {
        _searchCtrl.text = c.query;
      }
    }

    final player = AnimatedBuilder(
      animation: _bottomPlayerCtrl,
      builder: (context, child) {
        if (_bottomPlayerCtrl.isDismissed && c.route == 'now_playing') {
          return const SizedBox.shrink();
        }
        return IgnorePointer(
          ignoring: c.route == 'now_playing',
          child: FadeTransition(
            opacity: _bottomPlayerAnim,
            child: SizeTransition(
              sizeFactor: _bottomPlayerAnim,
              axisAlignment: -1.0,
              child: child,
            ),
          ),
        );
      },
      child: BottomPlayer(ctrl: c, compact: layout.isCompact),
    );
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.keyF, control: true): () =>
            _focusSearch(layout),
        const SingleActivator(LogicalKeyboardKey.keyK, control: true): () =>
            _focusSearch(layout),
        const SingleActivator(
          LogicalKeyboardKey.arrowLeft,
          control: true,
        ): () =>
            c.send('previous'),
        const SingleActivator(
          LogicalKeyboardKey.arrowRight,
          control: true,
        ): () =>
            c.send('next'),
        const SingleActivator(LogicalKeyboardKey.comma, control: true): () =>
            _showSettings(context, c),
        const SingleActivator(
          LogicalKeyboardKey.keyL,
          control: true,
          shift: true,
        ): () =>
            c.showDesktopSettings('logs'),
        const SingleActivator(LogicalKeyboardKey.f5): c.refresh,
        const SingleActivator(LogicalKeyboardKey.slash, control: true): () =>
            showDesktopShortcuts(context),
        const SingleActivator(
          LogicalKeyboardKey.backquote,
          control: true,
        ): () =>
            showDesktopShortcuts(context),
        const SingleActivator(LogicalKeyboardKey.escape): _escape,
      },
      // Keep shortcuts in the focus chain after a text field submits.
      child: Listener(
        onPointerDown: _onPointerDown,
        child: FocusScope(
          autofocus: true,
          onKeyEvent: (_, event) {
            final focus = FocusManager.instance.primaryFocus?.context;
            final kb = HardwareKeyboard.instance;
            if (event is KeyUpEvent ||
                kb.isControlPressed ||
                kb.isMetaPressed ||
                kb.isAltPressed ||
                _searchFocus.hasFocus ||
                focus?.findAncestorWidgetOfExactType<EditableText>() != null ||
                c.route == 'settings') {
              return KeyEventResult.ignored;
            }
            final key = event.logicalKey;
            if (kb.isShiftPressed &&
                key != LogicalKeyboardKey.equal &&
                key != LogicalKeyboardKey.add) {
              return KeyEventResult.ignored;
            }
            if (event is KeyRepeatEvent &&
                !{
                  LogicalKeyboardKey.arrowUp,
                  LogicalKeyboardKey.arrowDown,
                  LogicalKeyboardKey.arrowLeft,
                  LogicalKeyboardKey.arrowRight,
                  LogicalKeyboardKey.equal,
                  LogicalKeyboardKey.minus,
                  LogicalKeyboardKey.add,
                  LogicalKeyboardKey.numpadAdd,
                  LogicalKeyboardKey.numpadSubtract,
                }.contains(key)) {
              return KeyEventResult.ignored;
            }
            final pad = key.keyId - LogicalKeyboardKey.numpad0.keyId;
            final digit = pad >= 0 && pad <= 9
                ? pad
                : int.tryParse(key.keyLabel);
            if (digit != null && digit >= 0 && digit < 10) {
              if (c.track.id.isNotEmpty) c.seekToFraction(digit / 10);
            } else {
              switch (key) {
                case LogicalKeyboardKey.space:
                  c.togglePlay();
                case LogicalKeyboardKey.arrowLeft:
                  c.skipSeconds(-1);
                case LogicalKeyboardKey.arrowRight:
                  c.skipSeconds(1);
                case LogicalKeyboardKey.keyM:
                  c.toggleMute();
                case LogicalKeyboardKey.keyN:
                  c.send('next');
                case LogicalKeyboardKey.keyP:
                  c.send('previous');
                case LogicalKeyboardKey.keyR:
                  c.send('repeat');
                case LogicalKeyboardKey.keyS:
                  c.send('shuffle');
                case LogicalKeyboardKey.keyF:
                  c.toggleFullscreen();
                case LogicalKeyboardKey.keyC:
                  c.toggleCaption();
                case LogicalKeyboardKey.keyV:
                  c.toggleVideo();
                case LogicalKeyboardKey.keyT:
                  c.route == 'now_playing'
                      ? c.goBack()
                      : c.open(
                          'now_playing',
                          c.label('now_playing', 'Now playing'),
                        );
                case LogicalKeyboardKey.keyL:
                  c.toggleSheet('lyrics', compact: compact);
                case LogicalKeyboardKey.keyQ:
                  c.toggleSheet('queue', compact: compact);
                case LogicalKeyboardKey.arrowUp:
                case LogicalKeyboardKey.add:
                case LogicalKeyboardKey.equal:
                case LogicalKeyboardKey.numpadAdd:
                  c.setVolume(c.volume + .1);
                case LogicalKeyboardKey.arrowDown:
                case LogicalKeyboardKey.minus:
                case LogicalKeyboardKey.numpadSubtract:
                  c.setVolume(c.volume - .1);
                case LogicalKeyboardKey.slash:
                  _focusSearch(layout);
                default:
                  return KeyEventResult.ignored;
              }
            }
            return KeyEventResult.handled;
          },
          child: Scaffold(
            backgroundColor: cs.surfaceContainer,
            body: Column(
              children: [
                if (!expandedPlayer)
                  _buildTopBar(context, c, cs, layout, reduced),
                if (c.topPlayer) player,
                // Main body: optional left wide navigation rail + inset content + animated side sheet
                Expanded(
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(useBottomNav ? 8 : 3, 4, 8, 0),
                    child: Row(
                      children: [
                        if (!useBottomNav && !expandedPlayer) ...[
                          _buildNavigationRail(
                            context,
                            c,
                            cs,
                            layout: layout,
                            narrowRail: narrowRail,
                            reduced: reduced,
                          ),
                          const SizedBox(width: 12),
                        ],
                        // Primary workspace + docked or modal overlay side sheet
                        Expanded(
                          child: _buildWorkspace(
                            context,
                            c,
                            cs,
                            compact: compact,
                            reduced: reduced,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                if (c.error.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 18,
                      vertical: 2,
                    ),
                    child: Text(
                      c.error,
                      maxLines: 2,
                      style: TextStyle(fontSize: 12, color: cs.error),
                    ),
                  ),
                if (!c.topPlayer) player,
                // Compact bottom navigation bar matching v14 ShortNavigationBarCompact
                if (useBottomNav && !expandedPlayer)
                  NavigationBar(
                    height: 64,
                    backgroundColor: cs.surfaceContainer,
                    indicatorColor: cs.secondaryContainer,
                    selectedIndex: _selectedNavIndex(c),
                    labelBehavior:
                        NavigationDestinationLabelBehavior.alwaysShow,
                    onDestinationSelected: (i) => _navigateTopDestination(c, i),
                    destinations: [
                      NavigationDestination(
                        icon: const Icon(Icons.home_outlined),
                        selectedIcon: const Icon(Icons.home_rounded),
                        label: c.label('home', 'Home'),
                      ),
                      NavigationDestination(
                        icon: const Icon(Icons.library_music_outlined),
                        selectedIcon: const Icon(Icons.library_music_rounded),
                        label: c.label('library', 'Library'),
                      ),
                      NavigationDestination(
                        icon: Icon(Icons.history_rounded),
                        selectedIcon: Icon(Icons.history_rounded),
                        label: c.label('history', 'History'),
                      ),
                      NavigationDestination(
                        icon: Icon(Icons.show_chart_rounded),
                        selectedIcon: Icon(Icons.show_chart_rounded),
                        label: c.label('statistics', 'Stats'),
                      ),
                    ],
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildTopBar(
    BuildContext context,
    MetrolistController c,
    ColorScheme cs,
    AdaptiveLayoutMetrics layout,
    bool reduced,
  ) {
    final hideSearch = layout.hideTopBarSearch || c.floatingSearch;
    final showInlineSearch = !hideSearch || _compactSearchOpen;

    return SizedBox(
      height: 54,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 0, 12, 2),
        child: Row(
          children: [
            IconButton(
              onPressed: c.canBack ? c.goBack : null,
              icon: const Icon(Icons.arrow_back_rounded, size: 20),
              tooltip: c.label('back', 'Back'),
            ),
            if (!hideSearch || !_compactSearchOpen) ...[
              IconButton(
                onPressed: c.canForward ? c.goForward : null,
                icon: const Icon(Icons.arrow_forward_rounded, size: 20),
                tooltip: 'Forward',
              ),
              IconButton(
                onPressed: c.refresh,
                icon: const Icon(Icons.refresh_rounded, size: 20),
                tooltip: c.label('refresh', 'Refresh'),
              ),
            ],
            Expanded(
              child: AnimatedSwitcher(
                duration: MetrolistMotion.duration(
                  context,
                  MetrolistMotion.fastEffectsIn,
                ),
                switchInCurve: MetrolistMotion.fastEffectsCurve,
                switchOutCurve: MetrolistMotion.fastEffectsCurve,
                transitionBuilder: (child, anim) {
                  if (reduced) return child;
                  return FadeTransition(opacity: anim, child: child);
                },
                child: showInlineSearch
                    ? Padding(
                        padding: EdgeInsets.only(
                          right: layout.isExpandedOrWider ? 210 : 0,
                        ),
                        key: const ValueKey<String>('search_pill'),
                        child: Center(
                          child: ConstrainedBox(
                            constraints: BoxConstraints(
                              maxWidth: layout.width < 1200 ? 280 : 420,
                            ),
                            child: SearchSuggestionsAnchor(
                              suggestions: _suggestions,
                              focusNode: _searchFocus,
                              onSelected: _submitSearch,
                              child: Container(
                                height: 38,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                ),
                                decoration: BoxDecoration(
                                  color: cs.surfaceContainerHigh,
                                  borderRadius: BorderRadius.circular(19),
                                ),
                                child: Row(
                                  children: [
                                    Icon(
                                      Icons.search_rounded,
                                      size: 18,
                                      color: cs.onSurfaceVariant,
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: SearchKeys(
                                        suggestions: _suggestions,
                                        text: _searchCtrl,
                                        onFill: _onSearchChanged,
                                        child: TextField(
                                          controller: _searchCtrl,
                                          focusNode: _searchFocus,
                                          onTap: () => _suggestions.open(
                                            _searchCtrl.text,
                                          ),
                                          onChanged: _onSearchChanged,
                                          onSubmitted: (value) => _submitSearch(
                                            _suggestions.selectedText ?? value,
                                          ),
                                          style: const TextStyle(fontSize: 14),
                                          decoration: InputDecoration(
                                            hintText: c.label(
                                              'search_music',
                                              'Search music...',
                                            ),
                                            hintStyle: TextStyle(
                                              color: cs.onSurfaceVariant,
                                            ),
                                            isDense: true,
                                            border: InputBorder.none,
                                          ),
                                        ),
                                      ),
                                    ),
                                    ListenableBuilder(
                                      listenable: _searchCtrl,
                                      builder: (context, _) => Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          if (_searchCtrl.text.isEmpty &&
                                              !c.hideRecent &&
                                              c.searchHistory.isNotEmpty)
                                            PopupMenuButton<int>(
                                              tooltip: c.label(
                                                'recent_searches',
                                                'Recent searches',
                                              ),
                                              icon: const Icon(
                                                Icons.history_rounded,
                                                size: 18,
                                              ),
                                              onSelected: (index) {
                                                if (index < 0) {
                                                  c.clearSearchHistory();
                                                } else {
                                                  _searchFocus.unfocus();
                                                  c.submitSearch(
                                                    c.searchHistory[index],
                                                  );
                                                }
                                              },
                                              itemBuilder: (_) => [
                                                for (final (i, query)
                                                    in c.searchHistory.indexed)
                                                  PopupMenuItem(
                                                    value: i,
                                                    child: Text(
                                                      query,
                                                      maxLines: 1,
                                                      overflow:
                                                          TextOverflow.ellipsis,
                                                    ),
                                                  ),
                                                const PopupMenuDivider(),
                                                const PopupMenuItem(
                                                  value: -1,
                                                  child: Text(
                                                    'Clear recent searches',
                                                  ),
                                                ),
                                              ],
                                            ),
                                          if (_searchCtrl.text.isNotEmpty ||
                                              _compactSearchOpen)
                                            IconButton(
                                              visualDensity:
                                                  VisualDensity.compact,
                                              iconSize: 16,
                                              onPressed: () {
                                                if (_searchCtrl
                                                    .text
                                                    .isNotEmpty) {
                                                  _searchCtrl.clear();
                                                  _suggestions.update('');
                                                  c.setQuery('');
                                                  if (c.route.startsWith(
                                                    'search ',
                                                  )) {
                                                    c.leaveSearch();
                                                  }
                                                } else {
                                                  setState(
                                                    () => _compactSearchOpen =
                                                        false,
                                                  );
                                                  _searchFocus.unfocus();
                                                }
                                              },
                                              icon: const Icon(
                                                Icons.close_rounded,
                                              ),
                                            )
                                          else if (!hideSearch)
                                            Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                    horizontal: 8,
                                                    vertical: 2,
                                                  ),
                                              decoration: BoxDecoration(
                                                color: cs.surfaceContainer,
                                                borderRadius:
                                                    BorderRadius.circular(10),
                                              ),
                                              child: Text(
                                                'Ctrl+K',
                                                style: TextStyle(
                                                  fontSize: 11,
                                                  color: cs.onSurfaceVariant,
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
                          ),
                        ),
                      )
                    : Padding(
                        key: const ValueKey<String>('compact_title'),
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                        child: Text(
                          c.heading.isNotEmpty ? c.heading : 'Metrolist+',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                            color: cs.onSurface,
                          ),
                        ),
                      ),
              ),
            ),
            if (hideSearch && !_compactSearchOpen)
              IconButton(
                onPressed: () => _focusSearch(layout),
                icon: const Icon(Icons.search_rounded, size: 20),
                tooltip: 'Search (Ctrl+K)',
              ),
            const SizedBox(width: 4),
            // Circular Account Avatar + Settings Menu
            PopupMenuButton<String>(
              tooltip: c.account.isNotEmpty ? c.account : 'Account & Settings',
              offset: const Offset(0, 42),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(18),
              ),
              onSelected: (v) {
                if (v == 'desktop') {
                  c.showDesktopSettings('desktop');
                } else if (v == 'settings') {
                  _showSettings(context, c);
                } else if (v == 'login') {
                  c.signIn();
                } else if (v == 'validate') {
                  c.validateAccount();
                } else if (v == 'logout') {
                  c.signOut();
                }
              },
              itemBuilder: (_) => [
                PopupMenuItem(
                  enabled: false,
                  child: Text(
                    c.account.isNotEmpty
                        ? c.account
                        : c.label('account', 'Account'),
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      color: cs.onSurface,
                    ),
                  ),
                ),
                const PopupMenuDivider(),
                PopupMenuItem(
                  value: 'settings',
                  child: ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(Icons.settings_rounded, size: 20),
                    title: Text(c.label('settings', 'Settings')),
                  ),
                ),
                if (c.hasDesktopSettings) ...[
                  const PopupMenuItem(
                    value: 'desktop',
                    child: ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(Icons.tune_rounded, size: 20),
                      title: Text('Advanced settings'),
                    ),
                  ),
                ],
                if (!c.signedIn && c.supportsInteractiveAuth)
                  PopupMenuItem(
                    value: 'login',
                    enabled: !c.signing,
                    child: Text(c.label('sign_in', 'Sign in')),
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
              child: !c.signedIn
                  ? SizedBox.square(
                      dimension: 40,
                      child: Icon(
                        Icons.account_circle_outlined,
                        color: cs.onSurfaceVariant,
                        size: 24,
                      ),
                    )
                  : CircleAvatar(
                      radius: 17,
                      backgroundColor: cs.primaryContainer,
                      foregroundColor: cs.onPrimaryContainer,
                      child: const Icon(Icons.person_rounded, size: 19),
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildNavigationRail(
    BuildContext context,
    MetrolistController c,
    ColorScheme cs, {
    required AdaptiveLayoutMetrics layout,
    required bool narrowRail,
    required bool reduced,
  }) {
    final targetWidth = narrowRail
        ? AdaptiveLayoutMetrics.railCollapsedWidth
        : AdaptiveLayoutMetrics.railExpandedWidth;

    return AnimatedContainer(
      duration: MetrolistMotion.duration(context, MetrolistMotion.railDuration),
      curve: MetrolistMotion.curve(context, MetrolistMotion.spatialStandard),
      width: targetWidth,
      child: Column(
        children: [
          SizedBox(
            height: 40,
            child: Row(
              mainAxisAlignment: narrowRail
                  ? MainAxisAlignment.center
                  : MainAxisAlignment.start,
              children: [
                IconButton(
                  onPressed: layout.isMedium
                      ? () => c.openLibraryTab('playlists')
                      : c.toggleRail,
                  icon: AnimatedSwitcher(
                    duration: MetrolistMotion.duration(
                      context,
                      MetrolistMotion.fastEffectsIn,
                    ),
                    child: Icon(
                      narrowRail ? Icons.menu_rounded : Icons.menu_open_rounded,
                      key: ValueKey<bool>(narrowRail),
                      size: 22,
                    ),
                  ),
                  tooltip: narrowRail ? 'Expand sidebar' : 'Collapse sidebar',
                ),
                if (!narrowRail) ...[
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'Metrolist+',
                      maxLines: 1,
                      overflow: TextOverflow.clip,
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: cs.primary,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (narrowRail) const SizedBox(height: 46),
          if (narrowRail)
            Expanded(
              child: NavigationRail(
                scrollable: true,
                selectedIndex: _selectedNavIndex(c),
                labelType: NavigationRailLabelType.all,
                minWidth: AdaptiveLayoutMetrics.railCollapsedWidth,
                onDestinationSelected: (i) => _navigateTopDestination(c, i),
                destinations: [
                  NavigationRailDestination(
                    icon: const Icon(Icons.home_outlined),
                    selectedIcon: const Icon(Icons.home_rounded),
                    label: Text(c.label('home', 'Home')),
                  ),
                  NavigationRailDestination(
                    icon: const Icon(Icons.library_music_outlined),
                    selectedIcon: const Icon(Icons.library_music_rounded),
                    label: Text(c.label('library', 'Library')),
                  ),
                  NavigationRailDestination(
                    icon: Icon(Icons.history_rounded),
                    selectedIcon: Icon(Icons.history_rounded),
                    label: const Text('History'),
                  ),
                  NavigationRailDestination(
                    icon: Icon(Icons.show_chart_rounded),
                    selectedIcon: Icon(Icons.show_chart_rounded),
                    label: Text(c.label('statistics', 'Statistics')),
                  ),
                ],
              ),
            )
          else
            Expanded(
              child: ListView.builder(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                itemCount: 7 + c.playlists.length,
                itemBuilder: (context, index) {
                  switch (index) {
                    case 0:
                      return _drawerTile(
                        context,
                        icon: Icons.home_rounded,
                        title: c.label('home', 'Home'),
                        active:
                            _selectedNavIndex(c) == 0 &&
                            c.route.startsWith('home'),
                        onTap: () => c.open('home', c.label('home', 'Home')),
                      );
                    case 1:
                      return _drawerTile(
                        context,
                        icon: Icons.library_music_rounded,
                        title: c.label('library', 'Library'),
                        active: c.isLibraryRoute(),
                        onTap: () => c.openLibraryTab(c.libraryTab),
                      );
                    case 2:
                      return _drawerTile(
                        context,
                        icon: Icons.history_rounded,
                        title: c.label('history', 'History'),
                        active: c.route == 'history',
                        onTap: () =>
                            c.open('history', c.label('history', 'History')),
                      );
                    case 3:
                      return _drawerTile(
                        context,
                        icon: Icons.show_chart_rounded,
                        title: c.label('statistics', 'Statistics'),
                        active: c.route.startsWith('stats'),
                        onTap: () => c.open(
                          'stats week',
                          c.label('statistics', 'Statistics'),
                        ),
                      );
                  }
                  final playlistIndex = index - 5;
                  if (playlistIndex < 0) return const Divider(height: 18);
                  if (playlistIndex < c.playlists.length) {
                    final pl = c.playlists[playlistIndex];
                    return MediaMenuTarget(
                      open: (pos) => showPlaylistMenu(context, pos, c, pl),
                      child: _drawerTile(
                        context,
                        art: pl.art,
                        title: pl.title,
                        trailing: '${pl.count}',
                        active: c.route == 'playlist ${pl.index}',
                        onTap: () => c.open('playlist ${pl.index}', pl.title),
                      ),
                    );
                  }
                  if (playlistIndex == c.playlists.length) {
                    return const Divider(height: 18);
                  }
                  return _drawerTile(
                    context,
                    icon: Icons.settings_rounded,
                    title: c.label('settings', 'Settings'),
                    active: c.route == 'settings',
                    onTap: () => _showSettings(context, c),
                  );
                },
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildWorkspace(
    BuildContext context,
    MetrolistController c,
    ColorScheme cs, {
    required bool compact,
    required bool reduced,
  }) {
    final showSheet = _shouldShowExternalSideSheet(c);
    final stats = c.route.startsWith('stats');
    final inset = compact ? 14.0 : (stats || c.isLibraryRoute() ? 16.0 : 24.0);
    final activeSheetKind = showSheet ? c.sideSheet : _lastSheetKind;

    return LayoutBuilder(
      builder: (context, constraints) {
        final workspaceW = constraints.maxWidth;
        final overlaysContent = AdaptiveLayoutMetrics.sideSheetOverlaysContent(
          workspaceW,
        );
        final maxDockedW = AdaptiveLayoutMetrics.maxDockedSidePaneWidth(
          workspaceW,
        );
        final clampedDockedW = _preferredSidePaneWidth.clamp(
          AdaptiveLayoutMetrics.minimumSidePaneWidth,
          maxDockedW,
        );
        final overlaySheetW = math.min(
          _preferredSidePaneWidth,
          math.max(260.0, workspaceW - 16.0),
        );

        return Stack(
          children: [
            Row(
              children: [
                // Primary Inset Rounded Content Sheet with v14 NavigationTransition
                Expanded(
                  child: Container(
                    decoration: BoxDecoration(
                      color: cs.surface,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    clipBehavior: Clip.antiAlias,
                    padding: EdgeInsets.fromLTRB(
                      inset,
                      stats
                          ? 12
                          : compact
                          ? 16
                          : 24,
                      inset,
                      12,
                    ),
                    child: AnimatedSwitcher(
                      duration: MetrolistMotion.duration(
                        context,
                        MetrolistMotion.routeTransitionDuration,
                      ),

                      transitionBuilder: (child, anim) {
                        if (reduced) return child;
                        final scale = Tween<double>(begin: 0.96, end: 1.0)
                            .animate(
                              CurvedAnimation(
                                parent: anim,
                                curve: MetrolistMotion.sidePaneEnter,
                              ),
                            );
                        return FadeTransition(
                          opacity: CurvedAnimation(
                            parent: anim,
                            curve: MetrolistMotion.fastEffectsCurve,
                          ),
                          child: ScaleTransition(scale: scale, child: child),
                        );
                      },
                      child: KeyedSubtree(
                        key: ValueKey<String>(
                          c.route.startsWith("home ")
                              ? "home"
                              : c.route.startsWith("stats ")
                              ? "stats"
                              : c.route,
                        ),
                        child: RepaintBoundary(
                          child: _buildMainContent(context, c, compact),
                        ),
                      ),
                    ),
                  ),
                ),

                // Docked animated & resizable right side sheet (v14 AppLayouts.kt)
                if (!overlaysContent)
                  AnimatedBuilder(
                    animation: _sideSheetCtrl,
                    builder: (context, child) {
                      if (_sideSheetCtrl.isDismissed && !showSheet) {
                        return const SizedBox.shrink();
                      }
                      return IgnorePointer(
                        ignoring: !showSheet,
                        child: ClipRect(
                          child: SizeTransition(
                            sizeFactor: _sideSheetSizeAnim,
                            axis: Axis.horizontal,
                            axisAlignment: -1.0,
                            child: FadeTransition(
                              opacity: _sideSheetFadeAnim,
                              child: child,
                            ),
                          ),
                        ),
                      );
                    },
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        _PaneResizeHandle(
                          onEnd: _savePaneWidth,
                          onDragDelta: (dx) {
                            setState(() {
                              _preferredSidePaneWidth =
                                  (_preferredSidePaneWidth - dx).clamp(
                                    AdaptiveLayoutMetrics.minimumSidePaneWidth,
                                    maxDockedW,
                                  );
                            });
                          },
                          onReset: () {
                            setState(() {
                              _preferredSidePaneWidth =
                                  AdaptiveLayoutMetrics.defaultSidePaneWidth;
                              _savePaneWidth();
                            });
                          },
                        ),
                        _RightSideSheet(
                          ctrl: c,
                          kind: activeSheetKind,
                          width: clampedDockedW,
                        ),
                      ],
                    ),
                  ),
              ],
            ),

            // Modal overlay drawer mode on medium / narrow windows (v14 PersistentPlayerDrawer / LyricsDrawer)
            if (overlaysContent)
              AnimatedBuilder(
                animation: _sideSheetCtrl,
                builder: (context, child) {
                  if (_sideSheetCtrl.isDismissed && !showSheet) {
                    return const SizedBox.shrink();
                  }
                  return Positioned.fill(
                    child: IgnorePointer(
                      ignoring: !showSheet,
                      child: Stack(
                        children: [
                          GestureDetector(
                            onTap: c.closeSheet,
                            child: FadeTransition(
                              opacity: _sideSheetFadeAnim,
                              child: Container(
                                decoration: BoxDecoration(
                                  color: cs.scrim.withValues(alpha: 0.42),
                                  borderRadius: BorderRadius.circular(20),
                                ),
                              ),
                            ),
                          ),
                          Align(
                            alignment: Alignment.centerRight,
                            child: SlideTransition(
                              position:
                                  Tween<Offset>(
                                    begin: const Offset(1.0, 0.0),
                                    end: Offset.zero,
                                  ).animate(
                                    _sideSheetCtrl.drive(
                                      CurveTween(curve: Curves.easeOutCubic),
                                    ),
                                  ),
                              child: FadeTransition(
                                opacity: _sideSheetFadeAnim,
                                child: child,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
                child: Padding(
                  padding: const EdgeInsets.only(left: 8),
                  child: _RightSideSheet(
                    ctrl: c,
                    kind: activeSheetKind,
                    width: overlaySheetW,
                    elevated: true,
                  ),
                ),
              ),
          ],
        );
      },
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
      child: AnimatedContainer(
        duration: MetrolistMotion.duration(
          context,
          MetrolistMotion.fastEffectsIn,
        ),
        curve: MetrolistMotion.fastEffectsCurve,
        decoration: BoxDecoration(
          color: active ? cs.secondaryContainer : Colors.transparent,
          borderRadius: BorderRadius.circular(22),
        ),
        child: Material(
          color: Colors.transparent,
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
                      color: active
                          ? cs.onSecondaryContainer
                          : cs.onSurfaceVariant,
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
                    Text(
                      trailing,
                      style: TextStyle(
                        fontSize: 12,
                        color: cs.onSurfaceVariant,
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  void _showSettings(
    BuildContext context,
    MetrolistController c, {
    bool shortcuts = false,
  }) {
    showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Close settings',
      transitionDuration: MetrolistMotion.duration(
        context,
        MetrolistMotion.fastSpatialDuration,
      ),
      transitionBuilder: (_, animation, secondary, child) {
        final curved = animation.drive(
          CurveTween(curve: MetrolistMotion.emphasizedDecelerate),
        );
        return FadeTransition(
          opacity: curved,
          child: ScaleTransition(
            scale: Tween<double>(begin: .96, end: 1).animate(curved),
            child: child,
          ),
        );
      },
      pageBuilder: (context, _, secondary) => Dialog(
        backgroundColor: Theme.of(context).colorScheme.surface,
        insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
        constraints: const BoxConstraints(maxWidth: 1200, maxHeight: 840),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: ListenableBuilder(
            listenable: c,
            builder: (_, _) => SettingsView(ctrl: c, shortcuts: shortcuts),
          ),
        ),
      ),
    );
  }

  Widget _buildMainContent(
    BuildContext context,
    MetrolistController c,
    bool compact,
  ) {
    if (c.route == 'settings') return SettingsView(ctrl: c);
    if (c.route == 'now_playing') {
      return NowPlayingView(ctrl: c, compact: compact);
    }
    if (c.route == 'lyrics') return _FullPaneLyricsView(ctrl: c);
    if (c.route == 'queue') return _FullPaneQueueView(ctrl: c);
    if (c.route == 'history') return HistoryView(ctrl: c);
    if (c.route.startsWith('stats')) return StatsView(ctrl: c);
    if (c.isLibraryRoute()) return LibraryView(ctrl: c, compact: compact);
    if (c.isShelfRoute()) return HomeBrowseView(ctrl: c, compact: compact);
    return DetailTracksView(ctrl: c, compact: compact);
  }
}

/// Interactive vertical drag handle mirroring v14 PaneResizeHandle (AppLayouts.kt).
class _PaneResizeHandle extends StatefulWidget {
  const _PaneResizeHandle({
    required this.onDragDelta,
    required this.onEnd,
    required this.onReset,
  });

  final VoidCallback onEnd;
  final ValueChanged<double> onDragDelta;
  final VoidCallback onReset;

  @override
  State<_PaneResizeHandle> createState() => _PaneResizeHandleState();
}

class _PaneResizeHandleState extends State<_PaneResizeHandle> {
  bool _hovered = false;
  bool _dragging = false;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final active = _hovered || _dragging;

    return Tooltip(
      message: 'Drag to resize (double-click to reset)',
      waitDuration: const Duration(milliseconds: 600),
      child: MouseRegion(
        cursor: SystemMouseCursors.resizeLeftRight,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onDoubleTap: widget.onReset,
          onHorizontalDragStart: (_) => setState(() => _dragging = true),
          onHorizontalDragUpdate: (d) => widget.onDragDelta(d.delta.dx),
          onHorizontalDragEnd: (_) {
            setState(() => _dragging = false);
            widget.onEnd();
          },
          onHorizontalDragCancel: () => setState(() => _dragging = false),
          child: SizedBox(
            width: AdaptiveLayoutMetrics.resizeHandleWidth,
            height: double.infinity,
            child: Center(
              child: AnimatedContainer(
                duration: MetrolistMotion.duration(
                  context,
                  MetrolistMotion.fastEffectsOut,
                ),
                curve: MetrolistMotion.fastEffectsCurve,
                width: _dragging ? 5 : (active ? 4 : 3),
                height: _dragging ? 56 : (active ? 44 : 32),
                decoration: BoxDecoration(
                  color: active
                      ? cs.primary.withValues(alpha: _dragging ? 0.9 : 0.65)
                      : cs.outlineVariant.withValues(alpha: 0.55),
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _RightSideSheet extends StatelessWidget {
  const _RightSideSheet({
    required this.ctrl,
    required this.kind,
    required this.width,
    this.elevated = false,
  });

  final MetrolistController ctrl;
  final String kind;
  final double width;
  final bool elevated;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final reduced = MetrolistMotion.isReducedMotion(context);
    final isLyrics = kind == 'lyrics';
    return Container(
      width: width,
      decoration: BoxDecoration(
        color: cs.surface,
        borderRadius: BorderRadius.circular(20),
        boxShadow: elevated
            ? [
                BoxShadow(
                  color: cs.shadow.withValues(alpha: 0.28),
                  blurRadius: 24,
                  offset: const Offset(-4, 0),
                ),
              ]
            : null,
      ),
      clipBehavior: Clip.antiAlias,
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  isLyrics
                      ? ctrl.label('lyrics', 'Lyrics')
                      : ctrl.label('queue', 'Queue'),
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                    color: cs.onSurface,
                  ),
                ),
              ),
              if (isLyrics) LyricsToolsButton(ctrl: ctrl),
              IconButton(
                onPressed: ctrl.closeSheet,
                icon: const Icon(Icons.close_rounded, size: 20),
                tooltip: 'Close',
              ),
            ],
          ),
          const SizedBox(height: 10),
          Expanded(
            child: AnimatedSwitcher(
              duration: MetrolistMotion.duration(
                context,
                MetrolistMotion.fastEffectsIn,
              ),
              switchInCurve: MetrolistMotion.fastEffectsCurve,
              transitionBuilder: (child, anim) {
                if (reduced) return child;
                return FadeTransition(opacity: anim, child: child);
              },
              child: isLyrics
                  ? KeyedSubtree(
                      key: const ValueKey<String>('sheet_lyrics'),
                      child: ValueListenableBuilder<int>(
                        valueListenable: ctrl.activeLyric,
                        builder: (context, activeIndex, _) => SyncedLyricsList(
                          progress: ctrl.progress,
                          position: () => ctrl.positionMs,
                          onShare: ctrl.hasDesktopSettings
                              ? ctrl.shareLyrics
                              : null,
                          neutral: ctrl.neutralLyrics,
                          autoScroll: ctrl.lyricsAutoScroll,
                          tapSeek: ctrl.tapSeek,
                          textAlign: ctrl.lyricsAlign,
                          lineSpacing: ctrl.lyricsSpacing,
                          textScale: ctrl.lyricsScale,
                          lines: ctrl.sheetLyrics,
                          activeIndex: activeIndex,
                          waiting: ctrl.sheetLyricsWaiting,
                          trackKey: '${ctrl.track.id}:${ctrl.track.key}',
                          loadingLabel: ctrl.label('loading', 'Loading...'),
                          emptyLabel: ctrl.label(
                            'lyrics_not_found',
                            'Lyrics not found',
                          ),
                          autoScrollLabel: ctrl.label(
                            'lyrics_auto_scroll',
                            'Auto-scroll',
                          ),
                          onSeek: (ms) => ctrl.send('seek $ms'),
                        ),
                      ),
                    )
                  : KeyedSubtree(
                      key: const ValueKey<String>('sheet_queue'),
                      child: QueuePanel(ctrl: ctrl),
                    ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Full-pane Lyrics route view for compact screens.
class _FullPaneLyricsView extends StatelessWidget {
  const _FullPaneLyricsView({required this.ctrl});

  final MetrolistController ctrl;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final lines = ctrl.lyrics.isNotEmpty ? ctrl.lyrics : ctrl.sheetLyrics;
    final waiting =
        ctrl.sheetLyricsWaiting ||
        (lines.isEmpty && ctrl.status == ctrl.label('loading', 'Loading...'));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            IconButton.filledTonal(
              onPressed: ctrl.goBack,
              icon: const Icon(Icons.arrow_back_rounded),
              tooltip: ctrl.label('back', 'Back'),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                ctrl.label('lyrics', 'Lyrics'),
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.bold,
                  color: cs.onSurface,
                ),
              ),
            ),
            LyricsToolsButton(ctrl: ctrl),
          ],
        ),
        const SizedBox(height: 10),
        Expanded(
          child: ValueListenableBuilder<int>(
            valueListenable: ctrl.activeLyric,
            builder: (context, activeIndex, _) => SyncedLyricsList(
              progress: ctrl.progress,
              position: () => ctrl.positionMs,
              onShare: ctrl.hasDesktopSettings ? ctrl.shareLyrics : null,
              neutral: ctrl.neutralLyrics,
              autoScroll: ctrl.lyricsAutoScroll,
              tapSeek: ctrl.tapSeek,
              textAlign: ctrl.lyricsAlign,
              lineSpacing: ctrl.lyricsSpacing,
              textScale: ctrl.lyricsScale,
              lines: lines,
              activeIndex: activeIndex,
              waiting: waiting,
              trackKey: '${ctrl.track.id}:${ctrl.track.key}',
              loadingLabel: ctrl.label('loading', 'Loading...'),
              emptyLabel: ctrl.label('lyrics_not_found', 'Lyrics not found'),
              autoScrollLabel: ctrl.label('lyrics_auto_scroll', 'Auto-scroll'),
              onSeek: (ms) => ctrl.send('seek $ms'),
            ),
          ),
        ),
      ],
    );
  }
}

/// Full-pane Queue route view for compact screens.
class _FullPaneQueueView extends StatelessWidget {
  const _FullPaneQueueView({required this.ctrl});

  final MetrolistController ctrl;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            IconButton.filledTonal(
              onPressed: ctrl.goBack,
              icon: const Icon(Icons.arrow_back_rounded),
              tooltip: ctrl.label('back', 'Back'),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                ctrl.label('queue', 'Queue'),
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.bold,
                  color: cs.onSurface,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Expanded(child: QueuePanel(ctrl: ctrl)),
      ],
    );
  }
}
