import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:metrolist_flutter/services/backend_ipc.dart';
import 'package:metrolist_flutter/ui/motion.dart';

/// Debounced suggestion state shared by the inline and floating search fields.
class SearchSuggestions extends ChangeNotifier {
  SearchSuggestions(this.ctrl);

  static const debounce = Duration(milliseconds: 300);

  final MetrolistController ctrl;
  Timer? _timer;
  int _generation = 0;
  String _query = '';
  List<String> _remote = const [];
  bool isOpen = false;
  int selected = -1;

  /// Matching history first (5 when empty, else 3), then live results, 8 rows.
  List<({String text, bool history})> get items {
    final q = _query.toLowerCase();
    final history = ctrl.hideRecent
        ? const <String>[]
        : ctrl.searchHistory
              .where((e) {
                final entry = e.toLowerCase();
                return q.isEmpty || (entry.contains(q) && entry != q);
              })
              .take(q.isEmpty ? 5 : 3)
              .toList();
    final seen = {for (final e in history) e.toLowerCase()};
    return [
      for (final e in history) (text: e, history: true),
      for (final e in _remote)
        if (seen.add(e.toLowerCase())) (text: e, history: false),
    ].take(8).toList();
  }

  String? get selectedText {
    final list = items;
    return isOpen && selected >= 0 && selected < list.length
        ? list[selected].text
        : null;
  }

  void open(String text) {
    final wasOpen = isOpen;
    isOpen = true;
    if (!wasOpen || text.trim() != _query) update(text);
  }

  void update(String text) {
    isOpen = true;
    selected = -1;
    _query = text.trim();
    _remote = const [];
    _timer?.cancel();
    final generation = ++_generation;
    if (_query.isNotEmpty) {
      final query = _query;
      _timer = Timer(debounce, () async {
        List<String> result;
        try {
          result = await ctrl.suggestSearch(query);
        } catch (_) {
          return;
        }
        // A newer query, a dismissal or disposal makes this response stale.
        if (generation != _generation) return;
        _remote = result;
        selected = -1;
        notifyListeners();
      });
    }
    notifyListeners();
  }

  void close() {
    if (!isOpen) return;
    isOpen = false;
    selected = -1;
    _generation++;
    _timer?.cancel();
    notifyListeners();
  }

  void move(int delta) {
    final next = (selected + delta).clamp(-1, items.length - 1);
    if (next == selected) return;
    selected = next;
    notifyListeners();
  }

  void remove(String query) {
    ctrl.removeSearchHistory(query);
    selected = -1;
    notifyListeners();
  }

  @override
  void dispose() {
    _generation++;
    _timer?.cancel();
    super.dispose();
  }
}

/// Arrow and Escape handling for a focused search [TextField].
class SearchKeys extends StatelessWidget {
  const SearchKeys({
    super.key,
    required this.suggestions,
    required this.text,
    required this.onFill,
    required this.child,
  });

  final SearchSuggestions suggestions;
  final TextEditingController text;
  final ValueChanged<String> onFill;
  final Widget child;

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is KeyUpEvent ||
        !suggestions.isOpen ||
        suggestions.items.isEmpty) {
      return KeyEventResult.ignored;
    }
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.arrowDown) {
      suggestions.move(1);
    } else if (key == LogicalKeyboardKey.arrowUp) {
      suggestions.move(-1);
    } else if (key == LogicalKeyboardKey.escape) {
      suggestions.close();
    } else if (key == LogicalKeyboardKey.arrowRight &&
        suggestions.selectedText != null) {
      final value = suggestions.selectedText!;
      text.value = TextEditingValue(
        text: value,
        selection: TextSelection.collapsed(offset: value.length),
      );
      suggestions.update(value);
      onFill(value);
    } else {
      return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) => Focus(
    canRequestFocus: false,
    skipTraversal: true,
    onKeyEvent: _onKey,
    child: child,
  );
}

/// Drops the suggestions panel below [child] while its field has focus.
class SearchSuggestionsAnchor extends StatefulWidget {
  const SearchSuggestionsAnchor({
    super.key,
    required this.suggestions,
    required this.focusNode,
    required this.onSelected,
    required this.child,
  });

  final SearchSuggestions suggestions;
  final FocusNode focusNode;
  final ValueChanged<String> onSelected;
  final Widget child;

  @override
  State<SearchSuggestionsAnchor> createState() =>
      _SearchSuggestionsAnchorState();
}

class _SearchSuggestionsAnchorState extends State<SearchSuggestionsAnchor> {
  final _link = LayerLink();
  final _portal = OverlayPortalController()..show();

  @override
  Widget build(BuildContext context) {
    final s = widget.suggestions;
    return LayoutBuilder(
      builder: (context, constraints) => OverlayPortal(
        controller: _portal,
        overlayChildBuilder: (context) => ListenableBuilder(
          listenable: Listenable.merge([s, s.ctrl, widget.focusNode]),
          builder: (context, _) {
            if (!widget.focusNode.hasFocus || !s.isOpen || s.items.isEmpty) {
              return const SizedBox.shrink();
            }
            return Positioned(
              left: 0,
              top: 0,
              width: constraints.maxWidth,
              child: CompositedTransformFollower(
                link: _link,
                showWhenUnlinked: false,
                targetAnchor: Alignment.bottomLeft,
                offset: const Offset(0, 4),
                // Clicks in the panel must not unfocus the field.
                child: TextFieldTapRegion(
                  child: _FadeIn(
                    child: Material(
                      elevation: 8,
                      color: Theme.of(context).colorScheme.surfaceContainerHigh,
                      borderRadius: BorderRadius.circular(16),
                      clipBehavior: Clip.antiAlias,
                      child: SearchSuggestionsList(
                        suggestions: s,
                        onSelected: widget.onSelected,
                      ),
                    ),
                  ),
                ),
              ),
            );
          },
        ),
        child: CompositedTransformTarget(link: _link, child: widget.child),
      ),
    );
  }
}

class _FadeIn extends StatelessWidget {
  const _FadeIn({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(begin: 0, end: 1),
    duration: MetrolistMotion.duration(context, MetrolistMotion.fastEffectsOut),
    curve: MetrolistMotion.fastEffectsCurve,
    builder: (_, value, child) => Opacity(opacity: value, child: child),
    child: child,
  );
}

class SearchSuggestionsList extends StatelessWidget {
  const SearchSuggestionsList({
    super.key,
    required this.suggestions,
    required this.onSelected,
  });

  final SearchSuggestions suggestions;
  final ValueChanged<String> onSelected;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final items = suggestions.items;
    return ConstrainedBox(
      constraints: const BoxConstraints(maxHeight: 300),
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(6),
        child: Column(
          children: [
            for (final (i, item) in items.indexed)
              _SuggestionRow(
                key: ValueKey('suggestion ${item.text}'),
                selected: i == suggestions.selected,
                color: cs.primaryContainer,
                child: InkWell(
                  canRequestFocus: false,
                  borderRadius: BorderRadius.circular(8),
                  onTap: () => onSelected(item.text),
                  child: SizedBox(
                    height: 40,
                    child: Row(
                      children: [
                        const SizedBox(width: 12),
                        Icon(
                          item.history
                              ? Icons.history_rounded
                              : Icons.search_rounded,
                          size: 18,
                          color: i == suggestions.selected
                              ? cs.onPrimaryContainer
                              : cs.onSurfaceVariant,
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: Text(
                            item.text,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 14,
                              color: i == suggestions.selected
                                  ? cs.onPrimaryContainer
                                  : cs.onSurface,
                            ),
                          ),
                        ),
                        if (item.history)
                          IconButton(
                            visualDensity: VisualDensity.compact,
                            iconSize: 14,
                            tooltip: 'Remove ${item.text} from search history',
                            onPressed: () => suggestions.remove(item.text),
                            icon: const Icon(Icons.close_rounded),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _SuggestionRow extends StatefulWidget {
  const _SuggestionRow({
    super.key,
    required this.selected,
    required this.color,
    required this.child,
  });

  final bool selected;
  final Color color;
  final Widget child;

  @override
  State<_SuggestionRow> createState() => _SuggestionRowState();
}

class _SuggestionRowState extends State<_SuggestionRow> {
  @override
  void didUpdateWidget(_SuggestionRow old) {
    super.didUpdateWidget(old);
    if (widget.selected && !old.selected) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        Scrollable.ensureVisible(
          context,
          alignment: .5,
          duration: MetrolistMotion.duration(
            context,
            MetrolistMotion.fastEffectsOut,
          ),
        );
      });
    }
  }

  @override
  Widget build(BuildContext context) => Material(
    color: widget.selected ? widget.color : Colors.transparent,
    borderRadius: BorderRadius.circular(8),
    child: widget.child,
  );
}

/// Centered search used when floating search is enabled. Returns the query.
Future<String?> showFloatingSearch(
  BuildContext context,
  MetrolistController ctrl,
) => showDialog<String>(
  context: context,
  builder: (_) => _FloatingSearch(ctrl: ctrl),
);

class _FloatingSearch extends StatefulWidget {
  const _FloatingSearch({required this.ctrl});
  final MetrolistController ctrl;

  @override
  State<_FloatingSearch> createState() => _FloatingSearchState();
}

class _FloatingSearchState extends State<_FloatingSearch> {
  late final _text = TextEditingController(text: widget.ctrl.query);
  late final _suggestions = SearchSuggestions(widget.ctrl)..open(_text.text);
  bool _done = false;

  void _finish([String? value]) {
    if (_done) return;
    _done = true;
    Navigator.pop(context, value);
  }

  @override
  void dispose() {
    _suggestions.dispose();
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.escape): _finish,
        const SingleActivator(LogicalKeyboardKey.keyF, control: true): _finish,
        const SingleActivator(LogicalKeyboardKey.keyK, control: true): _finish,
      },
      child: Listener(
        onPointerDown: (e) {
          if (e.buttons & kBackMouseButton != 0) _finish();
        },
        child: Dialog(
          alignment: Alignment.topCenter,
          clipBehavior: Clip.antiAlias,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SearchKeys(
                  suggestions: _suggestions,
                  text: _text,
                  onFill: (_) {},
                  child: TextField(
                    controller: _text,
                    autofocus: true,
                    textInputAction: TextInputAction.search,
                    decoration: InputDecoration(
                      border: InputBorder.none,
                      prefixIcon: const Icon(Icons.search_rounded),
                      hintText: widget.ctrl.label(
                        'search_music',
                        'Search music',
                      ),
                    ),
                    onChanged: _suggestions.update,
                    onSubmitted: (value) =>
                        _finish(_suggestions.selectedText ?? value),
                  ),
                ),
                Flexible(
                  child: ListenableBuilder(
                    listenable: Listenable.merge([_suggestions, widget.ctrl]),
                    builder: (_, _) => SearchSuggestionsList(
                      suggestions: _suggestions,
                      onSelected: _finish,
                    ),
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
